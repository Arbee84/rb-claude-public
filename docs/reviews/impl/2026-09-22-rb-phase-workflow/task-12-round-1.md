# Review: 2026-09-22-rb-phase-workflow task 12 round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P2 | `skills/rb-phase-workflow/tests/check-subject.js:31` | Task 12 Steps 3–4 require shortened subjects in `ran.title` and the progress row, but no assertion catches removal of the row’s shortening. With a heading such as `Phase 0: first-time setup`, reverting `workflows/rb-phase-execution.js:502` to `title: task.title` would pass these checks while both outputs receive the full heading instead of `Phase 0`. The current implementation is correct; its output wiring lacks regression coverage. | Lines 31 and 34 check only `fullTitle`; line 42 checks interpolation of `row.title`, not its value. `check-execution.js:9` uses headings unchanged by shortening, and its assertions do not check returned titles. The prescribed acceptance fixture likewise cannot distinguish these values. | Add a case with a heading that shortens, asserting the record prompt’s subject and returned `title`, while `fullTitle` retains the original. Ensure reverting the row initializer makes that case fail. |

## Evidence checked

- Compared all six changed files across `5aa0658..fdcd7bd` against Task 12 and DESIGN.md section 7.
- Traced group and checkpoint titles, row creation, returned projection, and preservation of full headings in implementation prompts.
- Confirmed the record guard, dispatch guard, `doneRoles` recovery, and `codex-task.ps1:492` status reader do not depend on shifted column positions.
- Read `check-subject.js`, `check-workflow.js`, and `check-execution.js`; assessed coverage statically. No tests were run and no files were modified.
- Checked commit messages, configured trailer, version `1.0.0`, branch/remote, LF index endings, and `git diff --check`.
- Read the untracked Task 12 notes and profile report. `task-12-acceptance.md` is absent; the execution protocol explicitly schedules it after the workflow returns, so its absence is not a finding.

## Questions for the implementer
None.