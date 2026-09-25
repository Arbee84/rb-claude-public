# Task 12 notes: task subjects in the progress view

Deviations: none. Implemented `subjectOf` as Step 1 gives it, wired into the group title (Step 2),
the task row and `ran` map with `fullTitle` (Step 3), the `progress.md` record prompt with header
widening for older six-column files (Step 4), the plan scout's phaseBase step (Step 5),
`tests/check-subject.js` verbatim (Step 6), `plan-shape.md` and `SKILL.md`'s half B (Step 7), the
config's `verification_commands` and one CHANGELOG bullet (Step 10).

Step 5 asks to confirm four readers of `progress.md` never count columns by position: the record
prompt's guard 0 and the dispatch guard match "a row for task N" as text; the plan scout's
`doneRoles` step reads the Notes tail text; `codex-task.ps1 -Status` locates the `Task` column with
`Table-Cells` plus `[array]::IndexOf`, by header name. None needed a fix.

Step 8's fixture headings needed no edit: both already lead with their subject, six words or fewer.

Outside the task's literal ask, I also added one sentence to the config's `suite_shape` describing
the new checker's output, matching how every other check there is already narrated.

Files outside the task's list: none, besides this uncommitted notes file. An untracked
`task-12-stage.json` was already present before this task started and was left untouched.

What Task 13 needs to know: `subjectOf` sits right after `list` in the workflow; the row/`ran`-map
`fullTitle` shape here is the pattern to follow for any further field additions. Session acceptance
(Step 9, fixture rebuild and dry-run launch) is pending; its `task-12-acceptance.md` still needs
committing before the seven-column `progress.md` shape counts as proven end to end, though all six
verification commands pass now.
