"""Regression checks for brain's routing, indexing, Git writes, and task state."""
import importlib.machinery
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


CLI = Path(__file__).resolve().parents[1] / "bin" / "brain"
brain = importlib.machinery.SourceFileLoader("brain_under_test", str(CLI)).load_module()


class BrainRepo(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name) / "brain"
        self.root.mkdir()
        (self.root / ".brain").mkdir()
        (self.root / "global").mkdir()
        (self.root / "projects").mkdir()
        (self.root / "inbox").mkdir()
        subprocess.run(["git", "init", "-q", str(self.root)], check=True)
        subprocess.run(["git", "-C", str(self.root), "config", "user.name", "Test"], check=True)
        subprocess.run(["git", "-C", str(self.root), "config", "user.email", "test@example.invalid"], check=True)
        (self.root / ".brain" / "agents.json").write_text(json.dumps({"agents": {
            "sender": {"capabilities": ["review"]},
            "worker": {"capabilities": ["review"]},
        }}))
        subprocess.run(["git", "-C", str(self.root), "add", "-A"], check=True)
        subprocess.run(["git", "-C", str(self.root), "commit", "-qm", "initial"], check=True)

    def run_brain(self, *args, agent="worker", input_text="", extra_env=None):
        env = dict(os.environ, BRAIN_HOME=str(self.root), BRAIN_NO_SYNC="1",
                   BRAIN_AGENT=f"{agent}/test", PYTHONDONTWRITEBYTECODE="1")
        env.update(extra_env or {})
        return subprocess.run([sys.executable, str(CLI), *args], input=input_text,
                              text=True, capture_output=True, env=env, cwd=self.root)

    def task(self, tid="T20261230-120000-aaaa"):
        fm = {"id": tid, "title": "Review", "from": "sender", "to": "worker",
              "capability": "review", "status": "open", "depth": "0", "expires": "2099-01-01T00:00:00Z"}
        path = self.root / "tasks" / (tid + ".md")
        path.parent.mkdir(exist_ok=True)
        path.write_text(brain.dump(fm, "## Request\nReview this.\n"))
        subprocess.run(["git", "-C", str(self.root), "add", "-A"], check=True)
        subprocess.run(["git", "-C", str(self.root), "commit", "-qm", "task"], check=True)
        return path

    def test_concurrent_claim_has_one_winner_and_scoped_commit(self):
        path = self.task()
        (self.root / "scratch.txt").write_text("unrelated")
        env = dict(os.environ, BRAIN_HOME=str(self.root), BRAIN_NO_SYNC="1",
                   BRAIN_AGENT="worker/test", PYTHONDONTWRITEBYTECODE="1")
        command = [sys.executable, str(CLI), "task", "claim", path.stem]
        p1 = subprocess.Popen(command, cwd=self.root, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        p2 = subprocess.Popen(command, cwd=self.root, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        outputs = [p1.communicate(), p2.communicate()]
        self.assertEqual(sorted([p1.returncode, p2.returncode]), [0, 1], outputs)
        changed = subprocess.run(["git", "-C", str(self.root), "show", "--pretty=", "--name-only", "HEAD"],
                                 check=True, text=True, capture_output=True).stdout.splitlines()
        self.assertEqual(changed, [f"tasks/{path.name}"])
        self.assertTrue((self.root / "scratch.txt").exists())

    def test_commit_leaves_unrelated_staged_file_alone(self):
        scratch = self.root / "scratch.txt"
        scratch.write_text("staged separately")
        subprocess.run(["git", "-C", str(self.root), "add", "scratch.txt"], check=True)
        result = self.run_brain("propose", "--type", "learning", "--project", "global",
                                "--title", "Scoped write", "--summary", "Only this page should be committed.",
                                input_text="A useful detail.")
        self.assertEqual(result.returncode, 0, result.stderr)
        changed = subprocess.run(["git", "-C", str(self.root), "show", "--pretty=", "--name-only", "HEAD"],
                                 check=True, text=True, capture_output=True).stdout.splitlines()
        self.assertEqual(changed, ["global/learnings/scoped-write.md"])
        staged = subprocess.run(["git", "-C", str(self.root), "diff", "--cached", "--name-only"],
                                check=True, text=True, capture_output=True).stdout.splitlines()
        self.assertEqual(staged, ["scratch.txt"])

    def test_dispatch_keeps_worker_rejection(self):
        path = self.task()
        runner = self.root / "runner.py"
        runner.write_text("import os, subprocess, sys\n"
                          "subprocess.run([sys.executable, os.environ['BRAIN_CLI'], 'task', 'done', "
                          "os.environ['BRAIN_TASK'], '--status', 'rejected'], "
                          "input='Out of scope', text=True, check=True)\n")
        agents_path = self.root / ".brain" / "agents.json"
        data = json.loads(agents_path.read_text())
        data["agents"]["worker"]["runner"] = [sys.executable, str(runner)]
        agents_path.write_text(json.dumps(data))
        subprocess.run(["git", "-C", str(self.root), "add", "-A"], check=True)
        subprocess.run(["git", "-C", str(self.root), "commit", "-qm", "runner"], check=True)
        result = self.run_brain("task", "dispatch", path.stem,
                                extra_env={"BRAIN_CLI": str(CLI)})
        self.assertEqual(result.returncode, 0, result.stderr)
        fm, body = brain.parse(path.read_text())
        self.assertEqual(fm["status"], "rejected")
        self.assertEqual(body.count("## Result"), 1)

    def test_import_memory_preserves_same_named_sources(self):
        home = self.root / "home"
        for folder in ("a", "b"):
            path = home / ".claude" / "projects" / folder / "memory" / "note.md"
            path.parent.mkdir(parents=True)
            path.write_text("---\nname: Shared note\ndescription: A note\n---\n" + folder)
        first = self.run_brain("import-memory", extra_env={"HOME": str(home)})
        self.assertEqual(first.returncode, 0, first.stderr)
        self.assertEqual(len(list((self.root / "inbox").glob("*.md"))), 2)
        second = self.run_brain("import-memory", extra_env={"HOME": str(home)})
        self.assertEqual(second.returncode, 0, second.stderr)
        self.assertIn("queued 0", second.stdout)

    def test_context_selects_latest_same_day_handover(self):
        project = self.root / "projects" / "sample"
        handovers = project / "handovers"
        handovers.mkdir(parents=True)
        (self.root / ".brain" / "registry.json").write_text(json.dumps({"sample": {
            "remotes": [], "paths": [str(project)]}}))
        for name, when in (("z-older", "2026-12-30T09:00:00Z"), ("a-newer", "2026-12-30T10:00:00Z")):
            fm = {"id": f"sample/handovers/{name}", "type": "handover", "title": name,
                  "summary": name, "project": "sample", "updated": "2026-12-30", "updated_at": when}
            (handovers / (name + ".md")).write_text(brain.dump(fm, "## TL;DR\n" + name))
        result = self.run_brain("context", "--project", "sample")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("Last handover [[sample/handovers/a-newer]]", result.stdout)

    def test_reindex_updates_fts_without_duplicates(self):
        page = self.root / "global" / "learnings" / "sample.md"
        page.parent.mkdir()
        fm = {"id": "global/learnings/sample", "type": "learning", "title": "Sample",
              "summary": "Old text", "project": "global", "updated": "2026-12-30"}
        page.write_text(brain.dump(fm, "old body"))
        self.assertEqual(self.run_brain("reindex").returncode, 0)
        fm["summary"] = "New text"
        page.write_text(brain.dump(fm, "new body"))
        self.assertEqual(self.run_brain("reindex").returncode, 0)
        con = sqlite3.connect(self.root / ".brain" / "brain.db")
        self.assertEqual(con.execute("select count(*) from fts where id='global/learnings/sample'").fetchone()[0], 1)
        self.assertEqual(con.execute("select summary from fts where id='global/learnings/sample'").fetchone()[0], "New text")


class PureFunctions(unittest.TestCase):
    def test_quoted_hash_round_trip(self):
        fm, _ = brain.parse(brain.dump({"summary": "Issue #123 resolved"}, ""))
        self.assertEqual(fm["summary"], "Issue #123 resolved")

    def test_route_matches_exact_remote_and_longest_path(self):
        reg = {"base": {"remotes": ["org/app"], "paths": ["/tmp/nested"]},
               "mobile": {"remotes": ["org/app-mobile"], "paths": ["/tmp/nested/deeper"]}}
        with patch.object(brain, "registry", return_value=reg), patch.object(
                brain.subprocess, "run", return_value=subprocess.CompletedProcess([], 0,
                    stdout="origin\thttps://github.com/org/app-mobile.git (fetch)\n")):
            self.assertEqual(brain.route("/tmp/nested/deeper"), "mobile")
        with patch.object(brain, "registry", return_value=reg), patch.object(
                brain.subprocess, "run", return_value=subprocess.CompletedProcess([], 1, stdout="")):
            self.assertEqual(brain.route("/tmp/nested/deeper"), "mobile")

    def test_failed_push_reports_local_commit(self):
        calls = iter([subprocess.CompletedProcess([], 0, stdout="", stderr=""),
                      subprocess.CompletedProcess([], 1, stdout="", stderr="denied")])
        with patch.object(brain, "git", return_value=subprocess.CompletedProcess([], 0, stdout="origin\n")), \
             patch.object(brain.subprocess, "run", side_effect=lambda *a, **kw: next(calls)), \
             patch.dict(os.environ, {"BRAIN_NO_SYNC": ""}):
            from io import StringIO
            with patch("sys.stderr", new_callable=StringIO) as err:
                brain.remote_sync(push=True)
                self.assertIn("push failed: denied", err.getvalue())

    def test_failed_claim_push_preserves_local_commit(self):
        with patch.object(brain, "commit", return_value=True), \
             patch.object(brain, "git", return_value=subprocess.CompletedProcess([], 0, stdout="origin\n")) as git_call, \
             patch.object(brain.subprocess, "run", return_value=subprocess.CompletedProcess(
                 [], 1, stdout="", stderr="rejected")), \
             patch.dict(os.environ, {"BRAIN_NO_SYNC": ""}):
            from io import StringIO
            with patch("sys.stderr", new_callable=StringIO) as err:
                self.assertFalse(brain.tcommit("claim", Path("/tmp/task.md"), strict=True))
                self.assertIn("local commit preserved", err.getvalue())
                self.assertFalse(any(call.args[0] == "reset" for call in git_call.call_args_list))


if __name__ == "__main__":
    unittest.main()
