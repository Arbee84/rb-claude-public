# Review: 2026-09-22-rb-phase-workflow diff 8dbc6cc..2214c4d round 2

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F2.1 | P2 | `skills/rb-codex-review/scripts/tests/codex-review-adhoc.tests.ps1:23`; `skills/rb-codex-review/scripts/codex-review.ps1:233-243` | **The restored script’s new failure guarantees lack regression coverage.** A failed Codex invocation must return 4 even if it writes APPROVE; a silent invocation must not reuse a previous APPROVE; missing verdicts must not publish a new `.sha`. The implementation provides these guards, but no test exercises them. | Every ad-hoc test appends `-DryRun`, returning at script line 230 before these branches. Removing stale-output cleanup or the nonzero-exit guard would leave all 24 assertions passing. The shared harness’s exit tests target a different script. | Add process-level cases using a fake Codex in the config-free fixture: nonzero exit with APPROVE output, silent success with a seeded stale APPROVE, missing verdict, and successful controls. Assert exit codes and `.sha` publication. |

## Evidence checked

- Read all 143 changed-file diffs against the plan’s Global Constraints and Shared interfaces, including workflows, scripts, tests, references, templates and review records.
- Inspected all eight commits after `b4303e0`, both gates’ round-1 findings and responses, and their corrections.
- Confirmed O1.2 restores config-free ad-hoc routing and all five modes. F2.1 concerns its newly added failure handling.
- Checked O1.1, O1.4 and O1.5 corrections. Accepted O1.3’s decline: Close already inherits the acceptance-stop handling; the added cross-reference clarifies it.
- Traced workflow arguments, role assignments, recovery, answer persistence, review records and session-acceptance gating across producers and consumers.
- Read `task-11-acceptance.md` and `task-12-acceptance.md`. Task 11 remains OPEN by owner decision; no new transcript verifies the corrected setup opening.
- Parsed eight JavaScript and four JSON files without executing them. Confirmed all eight brainstorming copies match their original Git tree, LF index endings, and permitted em-dash boundaries.
- No `src/sim`, `src/items` or `docs/architecture.md` exists here. PowerShell compatibility was inspected statically; AST parsing was unavailable under ConstrainedLanguage.
- Ran no test suites, workflows or Codex calls. Modified no files.

## Questions for the implementer

None.

## Disposition of previous findings

F1.1 resolved: both prompt-building modes bypass Codex invocation and availability requirements; regression assertions cover both.

F1.2 resolved: nonterminating error reporting permits the documented exits; process-exit assertions cover the shared harness.

F1.3 resolved: normal task fixers now receive and persist verifier answers; coverage includes both assignments and rounds.

F1.4 resolved: launch examples and the execution template use strict JSON; tests exercise the documented skill examples.

F1.5 resolved: setup explicitly requires the announcement and silent successful checks. Session acceptance remains OPEN as recorded.