# Review: plan 2026-09-22-rb-phase-workflow round 3

## Verdict
REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | [plan:187](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:187), [plan:206](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:206) | **F43: Bootstrap fixes cannot produce separate commits for concerns touching the same file.** | One Codex run leaves all fixes in the working tree. Each proposed commit contains only a subject and paths. If two concerns modify the same file, the first file-based commit captures both fixes; the second has nothing to commit and fails. The runner then stops without completing the response. | Run and commit one concern at a time, as Task 10 does, or supply separate patches for the proposed commits. Check the two-concerns-in-one-file case. |
| P1 | [plan:1612](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:1612) | **F44: The planning loop treats missing verification as confirmation.** | A null verifier or an omitted finding produces `confirmed: true, needsOwner: false`. In-memory execution dispatched the fixer and ultimately returned APPROVE despite verification never occurring. This also bypasses the required owner-decision classification. | Apply Task 6’s missing/incomplete-verifier guard here: stop with `NEEDS_OWNER` before fixing, and preserve the review. Test null and omitted verdicts. |
| P1 | [plan:1636](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:1636) | **F45: Failed planning fix/record operations still advance the loop.** | Only a null fixer stops execution. A schema-valid result with `commits: []`, `rows: []` and a failure summary marks every confirmed finding fixed, sets `prevResponse = true`, and launches another round. The mock reached APPROVE with the preceding round unrecorded. | Require successful required commits and a disposition for every finding before advancing. Derive reported fixes from successful returned dispositions; return `NEEDS_OWNER` on failure. Add failure-path checks. |
| P1 | [plan:1561](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:1561) | **F46: The planning gate ignores its command’s exit status.** | The guard checks only null/NONE. A returned `{ exit: 2, verdict: "APPROVE" }` is recorded as approval; the mock returned `final: "APPROVE"`. Task 6’s F37 correction does not update this workflow. | Validate exit/verdict combinations here too, including permitting DRYRUN only during a successful dry run. Stop before recording an invalid result. |

## Evidence checked

- Read the revised plan, approved design, round 2 review, implementer response and verifier explanations.
- Read the source execution workflow, relevant harness sections and workflow-authoring reference.
- Applied 86 prescribed replacements in memory; both execution variants and the planning workflow parsed successfully.
- Mocked execution failures, record failures, role conflicts and recovery paths; checked the planning-loop counterexamples above.
- Reasoned through the bootstrap runner’s schema, staging commands and response ownership.
- Respected the explicit dry-run deferral.
- No files modified; no live model calls, fixture creation, commits or test suites ran.

## Questions for the implementer

- Which concrete `codex exec --json` event supplies the model required by [plan:187](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:187)? The [official OpenAI documentation’s stream example](https://learn.chatgpt.com/docs/non-interactive-mode#make-output-machine-readable) does not show a model field. Identify the event and field before implementing that mandatory check.

## Disposition of previous findings

- **F01 — resolved:** Task 0 uses a self-contained parse check; Task 1 replaces it after creating the checker.
- **F24 — resolved:** Both result schemas close their objects and require every declared property.
- **F25 — resolved:** Codex returns dispositions; the runner writes responses after obtaining commit SHAs.
- **F26 — resolved:** Snapshots and validation now request individual untracked files.
- **F27 — resolved:** Failed task and branch records stop advancement; the normal dry-run exception remains explicit.
- **F28 — resolved:** Completed assignments are recovered and conflicting or unknown branch writers stop the gate.
- **F29 — resolved:** The dispatch prompt and protocol now assign wiring high effort.
- **F30 — resolved:** Both previously incomplete fix commands now include the required arguments.