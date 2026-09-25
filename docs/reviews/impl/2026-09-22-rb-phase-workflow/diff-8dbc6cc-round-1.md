# Review: 2026-09-22-rb-phase-workflow diff 8dbc6cc..b4303e0 round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `skills/rb-phase-workflow/scripts/codex-review.ps1:121–124` | **Prompt-building modes violate the no-Codex contract.** With Codex installed, both `-DryRun` and `-PromptOnly` execute `codex --version` before their early returns. These modes promise no Codex invocation. | Task 4 explicitly fixed this guard and documents it in `task-04-notes.md:8,17`; later changes restored the unconditional probe. The current script still promises no calls at lines 13–14. | Skip executable checks and invocation for both prompt-building modes. Add a fake-CLI regression that fails on any invocation, including `--version`. |
| F1.2 | P1 | `skills/rb-phase-workflow/scripts/codex-review.ps1:388–391` | **Failed reviews return the wrong exit code, bypassing account recovery.** When Codex fails, writes nothing, or omits a verdict, `Write-Error` terminates the script under `ErrorActionPreference = Stop` before `exit 4`. Expected: exit 4 so the workflow can inspect usage-limit evidence and retry. | An isolated Windows PowerShell 5.1 probe of this sequence returned **1**. Both workflows restrict account-switch recovery to exit 4 (`workflows/rb-phase-execution.js:704,817`; `workflows/rb-review-loop.js:174`). The missing-Codex exit 2 has the same problem at line 115. | Make these error messages nonterminating before the explicit exits, as the config-error paths already do. Cover nonzero Codex exit, missing output, missing verdict and missing executable with process-exit assertions. |
| F1.3 | P1 | `workflows/rb-phase-execution.js:635–644` | **Normal task reviews discard the verifier’s answers.** When a task gate asks questions, line 736 supplies `verify.answers`, but the normal fixer prompt never includes them or requests an answers section. The workflow nevertheless records that the questions were answered at line 740. Expected: preserve those answers in the response consumed by the next round. | An in-memory evaluation of the actual fixer confirmed the supplied answer is absent from its prompt. Tests cover flipped tasks (`check-execution.js:255`) and both branch assignments (`:288`), leaving normal tasks uncovered. | Forward the answers and response-section instructions through the normal task fixer. Extend the existing question-response cases to normal tasks in both rounds. |
| F1.4 | P2 | `skills/rb-phase-workflow/SKILL.md:116,124,136,154,176` | **Copyable launch examples conflict with string-args parsing.** A session copying the shown JavaScript object literal into string args gets rejected before the config scout because its keys are unquoted. Expected: the documented launch representation works with the supported JSON-string interface. | `task-12-acceptance.md:18–21` records exactly this failed first launch and a successful JSON retry. Both workflows deliberately use `JSON.parse`; an in-memory parse of the skill’s example also rejects it. | Write all launch examples as strict JSON with quoted keys, and distinguish object-valued tool args from JSON-string args. Keep the strict parser; verify the exact documented examples. |
| F1.5 | P1 | `skills/rb-phase-workflow/SKILL.md:208–217`; `docs/reviews/impl/2026-09-22-rb-phase-workflow/task-11-acceptance.md:60–61` | **The exercised setup opening fails two explicit acceptance requirements.** On a fresh repository without config, the session omitted the skill/no-config announcement and reported successful Codex detection/login. Expected: announce setup, perform the successful Codex check silently, then ask about the remote. These failures precede the protected write and are separate from the skipped remainder. | Plan Step 15 specifies that sequence at `docs/plans/2026-09-22-rb-phase-workflow.md:5488–5489`. The committed acceptance marks both clauses **NOT MET**; setup lacks an explicit instruction to suppress successful probe reporting. | Consolidate the required opening sequence in First-time setup, explicitly make successful Codex checks silent, and verify the initial reply independently of the deferred write-dependent steps. |

## Evidence checked

- Read all 141 changed-file diffs, including the plan’s Global Constraints and Shared interfaces, both workflows, scripts, tests, templates, references and committed review records.
- Compared workflow producers and consumers, recovery paths, response persistence, config contracts and documentation.
- Read both session-acceptance files. Task 12’s corrected launch passes its listed checks. Task 11’s owner-approved skip is not a finding.
- Parsed eight JavaScript and four JSON files in memory; verified all eight brainstorming copies match their repository sources, LF index endings, and permitted em-dash boundaries.
- Checked README and installation context. No `src/sim`, `src/items` or `docs/architecture.md` exists in this repository.
- PowerShell AST parsing was unavailable under ConstrainedLanguage. No test suites, live workflows or Codex calls were run; no files were modified by this review.

## Questions for the implementer

None.