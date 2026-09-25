# Review: 2026-09-22-rb-phase-workflow task 10 internal self-check round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P2 | `workflows/rb-phase-execution.js:578` | A flipped task gate’s questions lose their verifier answers before the response is saved. When a REVISE round includes questions, the next review receives an incomplete response despite the progress notes claiming the questions were answered. | The task call at line 683 never passes `verify.answers` through `fixer`. Consequently, `codexFixPrompt` uses its default `answers = []` at line 372. Line 687 nevertheless records the answers as saved. The branch call at line 790 forwards them correctly; the added answer-forwarding tests cover only that branch path. | Pass `verify.answers` through the task fixer into `codexFixPrompt`, and cover a flipped task round with nonempty questions and answers. |

## Evidence checked

- `.claude/rb-phase-workflow.json`: product `rb-claude`; description: “the owner's Claude Code skills and workflows: markdown skills, Windows PowerShell 5.1 scripts, Claude Code workflow scripts in JavaScript, no application code”.
- Task 10, the supplied gate prompt, and commit range `bb55b1ac6efd928e76175dda9954e9c1155ece4c..f6f8772a58d99d0c389f8245c320daa24a789725`.
- Workflow role routing, runner recovery instructions, gate records, response handling, and added mock coverage.
- Harness changes, shipped config keys, fixture changes, execution protocol, changelog, and DESIGN.md section 14.
- Workflow syntax parsed in memory. PowerShell parsing was blocked by constrained language mode. No test suites were run.
- Task 10 notes and existing fixture records: live flipped acceptance and the four-mode comparison were not established by the available records.

## Questions for the implementer
None.