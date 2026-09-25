# Review: 2026-09-22-rb-phase-workflow task 15 round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `workflows/rb-phase-execution.js:983` | A skipped review must carry acceptance FAILs into the owner handoff. When the acceptance reader finds FAILs, the returned note includes them, but the committed skip record contains only the reason. If the session ends after recording and a fresh session takes the handoff-only Close path, that record loses the FAIL summary. | Line 900 appends `acceptanceFails` to the returned note; line 983 omits it from `branch-skipped.md`. `references/execution-protocol.md:291–294` explicitly promises to commit that note. Tests at `tests/check-execution.js:586–597` check the returned note and logs, but not the record content. | Write the complete returned note into `branch-skipped.md`. Extend the FAIL tests to assert that the record prompt preserves every failure’s file and step, and ensure handoff-only Close reads that persisted note. |

## Evidence checked

- Reviewed all eight changed files in `6ecb6e5..466b6ac` against Task 15 and the global constraints.
- Read surrounding workflow logic for config scouting, task completion, acceptance evidence, gate roles, recovery, and recording.
- Checked the harness’s `-Focus`, `-Effort`, and `-PromptOnly` handling.
- Inspected mock coverage for seam-map guards, skip conditions, both assignments, round-two effort, and acceptance failures.
- Read Task 15 notes/profile, Task 16 dependencies, and the launch protocol’s trailer exception. The notes/profile cover the initial `9c6e274` implementation.
- Parsed both changed JavaScript files without executing them. `git diff --check` passed; all changed files have LF endings; no added em dashes.
- No files modified, suites run, or session acceptance attempted. No required source was unavailable.

## Questions for the implementer

None.