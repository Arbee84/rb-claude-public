# Review: 2026-09-22-rb-phase-workflow task 11 round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P2 | `skills/rb-phase-workflow/scripts/tests/profile-check-em-dash.tests.ps1:54-74` | The requirement that exemptions affect **only** the em-dash check lacks regression coverage. When an allowed file also violates another check, that check must still report it. The fixtures contain only em-dash violations, so the tests would also pass if allowed files were incorrectly removed from the shared added-line collection. | The Shared interfaces contract at `docs/plans/2026-09-22-rb-phase-workflow.md:149` requires every other check to retain these files. The nine assertions cover exemption, absence of configuration, and prefix boundaries; none exercises another violation inside an allowed path. | Add an isolated case containing an em dash and a synthetic secret-pattern match under the allowed folder. Assert em-dash PASS, secrets FAIL naming that file, and exit 1. Update the expected assertion count. |

## Evidence checked

- Read the complete task diff, including the excluded plan changes, against Task 11 and `DESIGN.md` section 15.
- Read the entry routing, Phase 0, setup, planning protocol, and review-loop interfaces; checked bootstrap handling and push rules.
- Read both checkers, the profile-check implementation and new tests, config documentation, template, repository config, and changelog.
- Confirmed both committed brainstorming directories have the identical Git tree hash and eight files.
- Checked commit trailers, `VERSION` (`1.0.0`), and LF index metadata. `git diff --check` reported no errors. No `src/sim` changes.
- Read the available task notes, profile report, and stage metadata. Fresh-session acceptance evidence is absent and explicitly deferred until the workflow returns.
- Ran no test suites and modified no files. PowerShell constrained language blocked the attempted parser and working-tree hash checks; committed-copy identity was verified through Git.

## Questions for the implementer

None.