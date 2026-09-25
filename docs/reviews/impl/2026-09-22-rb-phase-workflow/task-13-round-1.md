# Review: 2026-09-22-rb-phase-workflow task 13 round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `skills/rb-phase-workflow/scripts/codex-task.ps1:435-439` | Step 4 requires a repository-local `-Note` to remain caller-owned and never be staged. With `-Resume -Note docs/context.md`, where the note is a clean tracked file in the task’s Files list, a subsequent Codex edit to that note can be accepted and committed. Expected: reject changes to the supplied note and preserve it outside implementation commits. | Clean tracked files are absent from `Get-Snapshot`, so `$entry` is null and this block adds no protection. If Codex modifies and reports that path, `Assert-Paths` accepts it because `$before` is absent (`:251-261`), and the commit block stages it (`:782-784`). The new tests cover external and untracked notes, not clean tracked notes. | Persist the supplied local note’s path and hash independently of the dirty-file snapshot; reject changes before validation/commit and preserve that protection across recovery. Add a regression where Codex edits a clean tracked note named in Files and verify rejection without staging or committing it. |

## Evidence checked

- Compared `3e3ed3751346acc8a882396c1f2a3e95258b6224..8b9deabd28d28d8cde1e086efffbec2479e5e4f3`, all 27 changed files, against Task 13 and the global constraints.
- Read runner snapshot, validation, resume, restart and commit paths; recovery fixtures and behavior tests.
- Inspected both workflows, acceptance gating, model mapping, declined-fix prompts, and their mock assertions.
- Read config, documentation, VERSION, CHANGELOG, commit metadata, and task-13 notes/profile. Notes report `Session acceptance: none`.
- Parsed both workflows and four JSON files in memory. Agent-call counts are 3 and 2. Diff whitespace checks passed; changed files have LF endings and no U+2014.
- Ran no test suites and modified no files. PowerShell AST parsing was unavailable because the shell uses Constrained Language Mode; PowerShell compatibility was inspected statically.

## Questions for the implementer
None.