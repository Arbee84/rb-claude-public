# Review: 2026-09-22-rb-phase-workflow diff 3f5e0d7..ebeffa9 round 1

## Verdict

REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P2 | `skills/rb-phase-workflow/tests/check-execution.js:501`; `skills/rb-phase-workflow/tests/check-review-loop-records.js:30` | Task 14 requires normalization of returned `head` values as well as `commit` and `commits`. The implementation does this, but the tests never supply `head: "<sha> <subject>"`. Removing `head` normalization would therefore pass the checks while a reused record returning `commit: "ALREADY_RECORDED"` and that head would incorrectly stop the workflow. | Both new cases add subjects only to `commit` or `commits`. Existing reused-record cases supply bare heads. `workflows/rb-review-loop.js:58` validates `head` for `ALREADY_RECORDED`; `workflows/rb-phase-execution.js:920` does likewise. Neither regression is exercised. | Add a reused-record case with a subject-bearing head in each checker, asserting successful completion and the normalized SHA. Also assert normalized heads in the execution result. These cases must fail if `head` is removed from `shaOnly`. |

## Evidence checked

- Reviewed all 30 changed files against Task 14, Global Constraints, Shared interfaces and the release execution protocol.
- Traced both workflows’ labels, model resolution, commit normalization, validation guards and three account-switch prompts through their callers and mocks.
- Read the account helper and tests; checked token preservation, switching and refusal paths. Read the ad-hoc harness and tests for stable stems, prior-round context, deltas and `-OutDir`.
- Checked documentation, configs, versioning, review records and commit history. No `src/sim`, `src/items` or architecture changes are in scope.
- Parsed both workflows, three changed JavaScript checkers and both configs without executing them. Committed LF endings, added-line em-dash scan and `git diff --check` passed.
- PowerShell AST parsing was blocked by constrained language mode; assessed compatibility from source. The original user-level account helper is now a forwarding wrapper, so its historical byte-copy claim could not be independently repeated.
- No test suites or Codex calls run. No files modified; working tree remains clean.

## Questions for the implementer

None.