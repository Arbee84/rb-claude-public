# Review: 2026-09-22-rb-phase-workflow plan round 13

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:12462–12465` | The pinned-root requirement remains incomplete. With `-Root A` while running from B, a relative plan or spec missing in A but present in B is read from B. Expected: report the missing document under A. | The unchanged fallbacks in `skills/rb-phase-workflow/scripts/codex-review.ps1:140–150` replace missing rooted paths with the original relative arguments; lines 268–275 read them from the caller’s directory. Read-only evaluation confirmed this resolution. | With explicit `-Root`, keep relative plan/spec paths anchored there even when missing. Preserve absolute arguments explicitly. Add a decoy-directory case with the document present only in the caller’s directory. |
| F1.2 | P2 | `docs/plans/2026-09-22-rb-phase-workflow.md:14013–14016`, `:14140–14149` | The promised rejection of invalid `codex.sol_model` has no check that would catch its absence. Removing the entire new validation block would still pass the planned verification. | The added template check supplies valid `"gpt-6-sol"`; the legacy configs omit the key. The new script tests exercise valid model selection, not checker rejection. | Add checker invocations with an empty and a non-string `sol_model`, asserting exit 1 and the specified diagnostic; retain valid-value and absent-key acceptance checks. |

## Evidence checked

- Confirmed HEAD `526cdc9812675b85f0a8c1178353dcf2fbeb6494`.
- Read DESIGN.md, owner decisions, Task 18, shared interfaces, and relevant Task 19 consumers and execution handoffs.
- Inspected both workflows, the three scripts, affected config and test code, and skill/reference/template instructions.
- Applied 114 Task 18 replacements and 31 Task 19 consumer replacements in memory: no anchor/count mismatches. Parsed the resulting workflow JavaScript without executing it.
- Evaluated the harness’s path fallback using read-only commands. No files modified, test suites run, or workflow/Codex launches performed.

## Questions for the implementer

None.