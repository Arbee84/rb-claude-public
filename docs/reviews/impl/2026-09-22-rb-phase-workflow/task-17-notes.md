# Task 17 notes (v1.0.5)

Commit: 56ba576 (base 1a00de6).

## Deviations

None. Every find-and-replace of Steps 1 and 3 to 5 was applied in plan order by a small script
that parsed each "In `<file>`, find/replace" instruction from the plan text and refused to write
unless every quoted old text occurred exactly the number of times its step names (56 edits in
Step 1, 58 in Steps 3 to 5, all counts matched). Step 2's failures matched the plan: `Unexpected
label dispatch:01`, the review loop's `gate:r4 · claude-sonnet-test low` mismatch after its 99 and
4 counts, and the subject checker's `group title is not Task N · <subject> · <percent done>%`.
The CHANGELOG heading is `1.0.5 (2026-09-23)`, the commit's date.

## Files outside the task's list

None. The untracked `task-17-stage.json` is the workflow's own trail file and was not touched.

## Verification

Every verification command exits 0 with the expected counts: execution mocks 453, record mocks
99, dry-run mocks 4, args and models mocks 18, the subject checker's six lines ending with the new
row-wiring line, identical: 8 files, PASS 35 / 16 / 13 / 55, and the extra
`codex-task-recovery.tests.ps1` PASS 48. The Step 7 `git grep` prints only the
execution-protocol.md progress-view line; `git status` listed only the Files, each ` M`.

## For the next task

Labels inside a task no longer carry the task number; anything reading the journal must pair a
label with its group title `Task N · <subject> · <percent>%`. The mocks key task calls `<NN> <name>`.
A normal Codex gate label ends with the Codex model and round effort, not the driving agent's
model. The first real launch of 1.0.5 will show the new view on the PC and the iOS app.

Session acceptance: none
