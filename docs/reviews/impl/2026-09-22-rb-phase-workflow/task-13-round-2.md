# Review: 2026-09-22-rb-phase-workflow task 13 round 2

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F2.1 | P1 | `skills/rb-phase-workflow/scripts/codex-task.ps1:475-495` | Step 4 requires caller-owned notes never to be restored or deleted. After supplying a clean tracked `-Note` on a resume, let that attempt fail, change the note, then invoke `-Restart` without repeating `-Note`. Restart treats the protected note as draft and restores it to HEAD, overwriting its current contents. Expected: reject the changed protected note before cleanup and leave it untouched. | `Read-Note` persists `note_files`, but clean tracked notes remain absent from `job.snapshot`. `Restart-Job` consults only that snapshot, adds the modified note to `$draft` at line 480, and restores it at line 495. The hash guard at lines 237-238 runs only later, after cleanup. The new regression at `scripts/tests/codex-task-behavior.tests.ps1:131-147` covers repeated resumes, not restart. | Check all persisted note guards before restart performs any cleanup; reject changed notes without restoring, deleting or quoting them as draft. Add a regression using `-Restart` without `-Note` after a guarded tracked note changes, asserting its contents remain untouched and no restore targets it. |

## Evidence checked

- Reviewed the supplied full Task 13 diff and the five-file correction from `8b9deab` to `2ab5b13` against the task and global constraints; confirmed HEAD is `2ab5b131a67f7baec0dd7603b08f7e119e428ec9`.
- Read the runner’s snapshot, note registration, validation, resume, restart and commit paths; inspected the behavior regression and Git fixture.
- Checked the implementer’s response, notes, profile, correction commit metadata, README, CHANGELOG and assertion-count update.
- Parsed both workflows and four JSON files in memory. Workflow `agent(` counts remain 3 and 2. Diff whitespace checks passed; the runner and behavior test have LF endings.
- `task-13-acceptance.md` is absent; the notes state `Session acceptance: none`.
- Ran no test suites and modified no files. Runtime behavior was assessed statically.

## Questions for the implementer

None.

## Disposition of previous findings

F1.1 resolved: persisted note hashes now reject the original tracked-note edit before staging, including a subsequent resume without `-Note`; the added regression covers both attempts.