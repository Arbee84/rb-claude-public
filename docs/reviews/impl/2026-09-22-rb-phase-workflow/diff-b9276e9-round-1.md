# Review: 2026-09-22-rb-phase-workflow diff b9276e9..9536614 round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `workflows/rb-phase-execution.js:51`, `:343`; `workflows/rb-review-loop.js:190`; `skills/rb-phase-workflow/scripts/codex-review.ps1:172` | Review-folder naming remains inconsistent across planning, execution and the harness. With `plan: "docs/Plan.MD"`, execution uses `<reviews_dir>/Plan.MD`, while planning and the harness use `<reviews_dir>/Plan`. Execution consequently looks for reviews and recorded-round guards in the wrong folder. Expected: all consumers use the same plan slug. | Read-only evaluation confirmed execution produces `Plan.MD`, while the updated planning calculation produces `Plan`. The harness uses `GetFileNameWithoutExtension`. Execution reads task review records from its own `REVIEW_DIR` at line 838; a retry can also miss the existing `.sha` and encounter the new harness refusal. | Apply the harness-equivalent extension removal to execution’s `SLUG`. Add an execution case using `.MD` that checks the folder passed to scouts, checkpoints and gates against the harness folder. |
| F1.2 | P2 | `docs/reviews/impl/2026-09-22-rb-phase-workflow/task-18-acceptance.md:36`, `:49`, `:62`; `workflows/rb-review-loop.js:160` | Task 18’s required foreign-directory acceptance remains unverified after correction. Launching the spec review from the decoy reported “outside any git repository” instead of naming the decoy. Expected: preserve and report the scout’s actual git root. The committed evidence still concludes FAIL. | The record says the scout returned empty `cwdRoot` despite git printing the decoy root. Commit `71e9816` strengthens the prompt, but no subsequent acceptance records this check passing. The mocks supply `cwdRoot` directly, so they cannot establish that this observed failure was corrected. | Rerun Task 18 Step 9’s failed spec-review acceptance on the corrected workflow and commit the observed log and result. If it still fails, correct the scout behavior before recording PASS. |

## Evidence checked

- Confirmed HEAD `95366147c9fcc1d4e7776c2717028de2e5b1946a`; reviewed the supplied diff and repository context.
- Read the plan’s Global Constraints, Shared interfaces, task acceptance requirements and execution exceptions.
- Read the supplied working-tree seam map, task notes, review records and acceptance files. Task 19 records PASS; Task 18 retains the failure above.
- Traced root propagation, folder naming, recorded-round refusal, model selection, flipped runners, provenance checks, STOP handling and their test assertions.
- Compared README, skill instructions, references, templates, configuration and changelog with implementation.
- Parsed changed JavaScript and JSON in memory; evaluated filename calculations without executing workflows. PowerShell AST parsing was blocked by constrained language mode; scripts were reviewed as text.
- No files modified or test suites run. No `src/sim`, `src/items` or `docs/architecture.md` exists in this repository. The seam map was already modified when review began.

## Questions for the implementer
None.