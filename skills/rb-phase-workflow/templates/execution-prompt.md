# Prompt: execute the <phase> plan

Paste everything below the line into a fresh Claude Code session (Opus 5.5, medium effort) opened in
<repo path>. It runs the rb-phase-execution workflow through the rb-phase-workflow skill.

---

/rb-phase-workflow run the execution workflow for the next phase

## State
`main` is at <sha> or later. Suite at the plan's head: <counts>. Nothing of the phase is implemented.
The owner's answers are decision lines in <config.owner_notes> and in the plan's Open questions;
execute the defaults where no answer was written. No owner step precedes Task 1.

## Arguments
One strict-JSON object (quoted keys, every placeholder replaced by its value), passed as the launch's
`args` either as the object or as this same text in one string. `roles` is the assignment, `"normal"`
(Claude writes, Codex reviews) unless the owner sets `"flipped"` here or says so when starting the
step; the session asks no question before a launch:

```json
{"plan": "<config.plans_dir>/<plan>.md", "phase": "<phase>", "phaseBase": "<sha>", "frozen": ["<a Frozen path of the plan>"], "carryOvers": ["<a Carry-over of the plan, whole>"], "roles": "normal"}
```

## The tasks
| Task | Title | Suggested | Weight |
|---|---|---|---|
| 1 | <title> | <model, effort> | <percent> |

## After the last task
The workflow ends with the whole-branch review. If `stoppedAt` is set, do not push or write the handoff.
On successful live completion: push, confirm CI, write the owner handoff
(templates/owner-handoff.md), report.
