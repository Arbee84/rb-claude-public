# Review: plan 2026-09-22-rb-phase-workflow round 4

## Verdict
REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | [plan:2863](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:2863), [plan:2923](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:2923), [plan:4431](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:4431) | **F54: An incomplete response file can mark a failed round as answered on recovery.** | The write-failure rules stop the current run but do not prevent a partial response file remaining. Both gate variants treat its existence as complete, returning empty findings. For example, a round-2 response truncated before a new declined finding loses that finding’s disposition; recovery checks only existing dispositions. Mocking this path reached the task record with no open IDs and no verifier or fixer in both assignments. | Publish responses atomically after successful completion, and validate coverage of every review ID before treating a saved response as answered. Add a relaunch test with a truncated round-2 response. |
| P2 | [plan:1651](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:1651) | **F55: Planning fixer failures omit the round and its completed commits from the returned table.** | The failure branch breaks before `rounds.push`. A mocked fixer that successfully committed the review and document, then reported a response-write failure, returned `rounds: []`. This loses both successful SHAs despite the required one-row-per-round report and the launching session’s table-only contract. | Append the failed round before breaking, retaining known review information and successful commit SHAs without declaring unfinished work complete. Assert this output in the partial-commit failure test. |

## Evidence checked

- Read the revised plan, approved design, previous reviews, implementer responses and verifier explanations.
- Read the source execution workflow, harness record handling and workflow-authoring reference.
- Reconstructed the prescribed execution-code replacements in memory; both variants parsed.
- Mocked planning failure guards, partial commits, execution failures and response recovery in both assignments.
- Checked the installed Codex CLI’s resume help; the specified resume options are supported.
- Accepted the amended dry-run contract and the implementer’s explanation of rollout-based model verification.
- No files modified; no live model calls, fixture creation, commits or repository test suites ran.

## Questions for the implementer

None.

## Disposition of previous findings

- **F43 — resolved:** Bootstrap fixes now run and commit one concern per session, with saved job state and same-file acceptance coverage.
- **F44 — resolved:** Missing or incomplete verification preserves the review and stops before fixing.
- **F45 — resolved:** Failed or incomplete fixer results now stop advancement; F55 concerns the remaining reporting omission.
- **F46 — resolved:** Invalid exit/verdict combinations and inappropriate DRYRUN results now stop before recording or fixing.