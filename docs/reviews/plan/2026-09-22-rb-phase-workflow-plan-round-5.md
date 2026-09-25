# Review: plan 2026-09-22-rb-phase-workflow round 5

## Verdict
REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | [plan:5599](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:5599), [plan:5611](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:5611) | **F58: Checkpoints create a separate progress group for each task.** | The fixture’s task agents use `Task 1 of 2: Write the first note (50% of the phase, 0% done)`, while checkpoints use `Task 1 of 2 (50%): Write the first note`. Evaluating the prescribed expressions confirms they differ. The workflow reference defines grouping by identical phase strings, contradicting Step 2’s requirement that checkpoints remain inside the task’s group. | Pass `P` into the checkpoint helper and use it unchanged as `phase`. Assert that checkpoint and task-agent phase strings match. |
| P1 | [plan:5627](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:5627), [plan:2348](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:2348), [plan:5790](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:5790) | **F59: The returned task rows omit the promised `fullTitle`.** | Task 12 adds `fullTitle` to the internal row but explicitly leaves the `ran` projection unchanged. That projection selects individual properties and omits `fullTitle`. Evaluating both snippets produces a returned row without it, violating Task 12’s interface and acceptance expectation. | Add `fullTitle: r.fullTitle` to the returned `ran` projection and assert its value using a heading that is shortened. |

## Evidence checked

- Read the revised plan, approved design, round-4 review, response and verifier report.
- Checked the source execution workflow and the workflow-authoring reference’s progress-group semantics.
- Traced F54’s response coverage checks, atomic publication and recovery instructions in both assignments.
- Mocked Task 5’s partial-commit failure: the returned round retains both valid SHAs and leaves unfinished dispositions empty.
- Evaluated Task 12’s group expressions, returned-row projection and all ten subject test cases in memory.
- Exercised the new config-checker logic with six in-memory cases, including bootstrap values, empty required values, missing keys and `commit.push: false`.
- Read the brainstorming reference and checked phase 0’s adaptations against design section 15.
- No files modified; no live model calls or fixture creation.

## Questions for the implementer

None.

## Disposition of previous findings

- **F54 — resolved:** Saved responses now require complete finding coverage; incomplete responses re-enter verification and fixing, and writers publish complete responses atomically.
- **F55 — resolved:** Planning fixer failures now return the failed round and valid successful commit SHAs; the partial-commit mock confirms this.