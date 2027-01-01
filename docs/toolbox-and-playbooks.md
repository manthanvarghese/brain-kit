# Toolbox and playbooks

The brain can help an agent choose a tool and carry out a repeatable task without loading every instruction at session start. Store the short routing guidance in `brain context` and the detail in searchable pages.

## Toolbox: what can do the work?

Create one `entity` page tagged `toolbox` for each tool or capability. Put cross-project tools in `global/entities/` and project-specific tools in `projects/<slug>/entities/`. A toolbox entry records:

- **Use when:** the tasks this tool handles and a concrete example.
- **Access:** the skill, CLI command, connector, app or repository path to use. Verify availability in the current session; a catalog entry does not grant access.
- **Inputs and outputs:** what the tool needs and what it returns or changes.
- **Limits and checks:** known failure modes, permissions, and how to verify the result.
- **Owner and last verified:** who maintains the entry and when access or behavior was last checked.

Keep credentials and bulky reference material out of the brain. Link to their authorized location instead. Update an existing entry when a tool changes; mark it superseded when it is replaced.

## Playbooks: how is the work done?

Create a `spec` page tagged `playbook` for a reusable sequence of work. Put cross-project playbooks in `global/specs/` and project-specific ones in `projects/<slug>/specs/`. Include the trigger, prerequisites, steps, linked toolbox entries, verification, recovery or escalation, owner, and current state. Add a `review_by` date; review a playbook after a failed or changed run and at least every 90 days.

A scheduled or otherwise repeatable operational job is a `spec` tagged `runbook`. A runbook can also carry the `playbook` tag. Keep its schedule and current state with its exact steps. Link existing runbooks rather than copying them into a general playbook.

## How agents use and maintain them

1. At session start, use the context pointer, then search for the task: `brain search "<task> toolbox playbook"` (add `--all` when necessary). Open the relevant pages with `brain get ID --full`.
2. Check project rules and current tool availability. Follow the relevant playbook, verify its output, and record any new state in the project handover.
3. If a tool or workflow is missing, the agent that used it drafts an entry from observed behavior. A `brain propose` for an `entity` or `spec` goes to the human review inbox; agents do not accept their own proposals.
4. The page owner maintains accepted entries. Change an existing page when facts change, and propose a replacement if a prior decision or spec must be superseded.

Start with one global playbook describing the brain workflow and toolbox entries for tools already verified in use. Add task-specific playbooks when work becomes repeatable. Search and generated indexes provide the catalog; add a dedicated CLI listing command only if discovery through search proves insufficient.
