# Review: 2026-09-22-rb-phase-workflow task 5 internal self-check round 1

## Verdict

REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | workflows/rb-review-loop.js:154 | A dry run can dispatch writing agents if the gate returns APPROVE or REVISE with an accepted exit code. This violates the requirement that document-review dry runs write nothing. | An in-memory mock with `dryRun: true` and gate `{exit: 0, verdict: "APPROVE"}` dispatched `record:r4`. The validation rejects DRYRUN during live runs but does not reject live verdicts during dry runs. | When `DRY` is true, require verdict DRYRUN and exit 0 before proceeding. Return NEEDS_OWNER for other combinations. Cover both APPROVE and REVISE responses in dry-run mocks. |
| F1.2 | P2 | workflows/rb-review-loop.js:183-185 | Record results are not validated as successful commit SHAs. A failed APPROVE record includes an empty string in `commits`, and a non-SHA string can produce final APPROVE without a valid record. The shared return contract requires valid successful SHAs. | In-memory mocks returned `commits: [""]` for the documented empty-commit failure shape, and final APPROVE with `commits: ["FAILED"]` for a schema-valid non-SHA result. The recordOnly and verifier-failure branches use the same truthiness check. | Validate record SHAs before adding them to the table or declaring success. Return an empty commits array on failure; resolve ALREADY_RECORDED to a validated `head`. Apply consistently across record paths and add corresponding mocks. |

## Evidence checked

- Reviewed base `e14c2afdb193f021faebde46ad5f5a2a51b3dc34` through head `75e879dcc9613ee35c3947b83f6036426b6b57b1`, covering all three changed files.
- Read `.claude/rb-phase-workflow.json`: product **rb-claude**, description **the owner's Claude Code skills and workflows: markdown skills, Windows PowerShell 5.1 scripts, Claude Code workflow scripts in JavaScript, no application code**.
- Read Task 5, the plan's global constraints and shared interfaces, relevant DESIGN.md sections, the harness, fixture config, and gate prompt.
- Parsed and evaluated the workflow in memory with mocked agents. Confirmed partial fixer failure preserves both successful SHAs and leaves disposition arrays empty.
- Implementation notes report that the None Will Rise dry-run and live acceptance launches were not performed. Live acceptance remains unverified.
- Referenced execution and planning protocol files are absent, scheduled for Task 7.
- No files were edited, test suites run, or live agents launched.

## Questions for the implementer

None.