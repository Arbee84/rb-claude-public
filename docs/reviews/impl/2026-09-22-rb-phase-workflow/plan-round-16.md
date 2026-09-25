# Review: 2026-09-22-rb-phase-workflow plan round 16

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F16.1 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:15199–15212` | **The new tree check breaks STOP checkpoint semantics.** If the owner creates `STOP` after the snapshot during successful flipped internal reviews, the runner treats that new file as a forbidden tree change. `byRole` returns null, stopping before the `reviewed` checkpoint. Expected: save that checkpoint and stop there; actual: retain `implemented`, so relaunch repeats the reviews. | The STOP contract is at plan lines 2739 and 3618. The null-reviewer guard exits before `mark('reviewed')` (`workflows/rb-phase-execution.js:734–745`). STOP is not ignored in this repository or the fixture. | Exempt the STOP control file from the snapshot comparison while continuing to prohibit Codex from writing it. Add coverage for STOP appearing during internal reviews and resuming from `reviewed`. |
| F16.2 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:15194–15199` | **Porcelain status cannot enforce the promised file-change restriction.** When the workspace-write seam mapper changes an unrelated file that was already modified or untracked, its status line can remain identical. HEAD also remains unchanged, so the runner accepts the forbidden edit instead of returning a blocker. | Task 19 requires changes confined to the map and `.part` (lines 14918–14921), but snapshots only HEAD and status. For example, replacing an existing untracked file’s contents leaves `?? scratch.txt` unchanged. Existing workflow record steps explicitly preserve unrelated changes (`workflows/rb-phase-execution.js:820–821`). | Snapshot and compare contents of pre-existing dirty/untracked paths, and index entries where applicable, outside the allowed paths. Reuse the existing implementer runner’s status-and-content approach; cover a content change with unchanged porcelain output. |
| F16.3 | P2 | `docs/plans/2026-09-22-rb-phase-workflow.md:15064–15071` | **The seam-count validation has no regression assertion.** Deleting the count-comparison clause from `SEAM_CHECK` leaves the new assertions satisfied. A mapper could then return zero counts for a nonempty map and incorrectly skip the branch gate. Expected: removing this required check fails verification. | Line 15309 requires each returned count to equal its section’s bullets. Line 15067 checks only the completion prefix. Existing count guards check types and completeness, then trust zero counts to skip (lines 9168–9173); Step 7 also does not compare counts with map contents. | Extend the generated seam-runner prompt assertion to require the count-to-section comparison, and verify that deleting that clause makes the assertion fail. |

## Evidence checked

- Confirmed HEAD `cf3bc8f96500fa6314e2b0bc7eaef077f7e2c033`. The plan has no diff from round 15’s recorded SHA; reviewed Task 19 as the requested scope.
- Read Task 19 in full, the approved design, owner decisions, shared interfaces, Task 18 dependencies, and execution/session-acceptance handoff instructions.
- Traced role schemas, parallel reviews, blockers, checkpoints, resume behavior, seam counts, branch skipping, and record consumers through the existing workflow and tests.
- Applied 109 scoped Task 18/19 edits in memory without anchor/count mismatches. Parsed the resulting workflow and test JavaScript without executing them.
- Inspected the fixture, ignore rules, README/CHANGELOG instructions, and round-15 review and response.
- No files modified, test suites run, or workflows launched.

## Questions for the implementer
None.

## Disposition of previous findings
None; round 15 reported no findings.