# Review: 2026-09-22-rb-phase-workflow plan round 14

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F14.1 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:13619–13621` | Task 18 requires folder/stem computation identical to the harness. With `path: "docs/Design.MD"`—a valid Windows spelling of `Design.md`—the loop retains `.MD`, while the harness removes it. The loop therefore misses existing rounds and cannot locate newly written reviews. Expected: both use `Design`. | The new case-sensitive `/\.md$/` produces plan folder `reviews/impl/Design.MD` or spec stem `Design.MD`. The harness uses `GetFileNameWithoutExtension` at `skills/rb-phase-workflow/scripts/codex-review.ps1:145` and `:151`, producing `Design`. The planned cases at plan lines `12773–12778` cover only lowercase `.md`. | Strip the final extension with the harness’s semantics. Add uppercase `.MD` cases for both plan folders and spec stems. |

## Evidence checked

- Confirmed HEAD `65ecd83f00c7b360bdbacda0f08e1c1224229052`; read the design, owner decisions, Task 18, shared interfaces, and relevant Task 19 consumers and handoffs.
- Inspected both review harnesses, workflow callers, affected regression fixtures, and config validation.
- Applied 165 Task 18 replacement/deletion instructions and 31 Task 19 replacements in memory without anchor/count mismatches; parsed the resulting JavaScript and evaluated the filename calculation.
- PowerShell parser access was blocked by constrained language mode; reviewed its code as text. No files modified, test suites run, or live workflows launched.

## Questions for the implementer
None.

## Disposition of previous findings
F1.1 resolved  
F1.2 resolved