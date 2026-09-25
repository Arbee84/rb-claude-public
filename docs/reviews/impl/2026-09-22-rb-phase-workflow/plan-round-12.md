# Review: 2026-09-22-rb-phase-workflow plan round 12

## Verdict

REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F11.1 | P1 | [plan:12744](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12744) | **Location matching can still leave a fixed round-1 ID open.** The latest fix must close the corresponding earlier finding. If another round-1 fix inserts lines above declined `R1.1`, round 2 can reassert it as `R2.1` with its new line number and mark `R1.1` unresolved. The Locations no longer match, so `Repeats` cannot connect them. Fixing `R2.1` then leaves `R1.1` open under the unrepeated-ID rule, and Steps 6–7 report the fixed issue as open. | The harness requires file-and-line citations but does not require repeated findings to retain their earlier Location ([codex-review.ps1:163](C:/Users/you/Dev/rb-claude/skills/rb-codex-review/scripts/codex-review.ps1:163)). The new mapping requires a shared Location; an unrepeated declined/unresolved round-1 ID remains open ([plan:12751](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12751)). | Populate `Repeats` by matching the finding itself against the previous review and response, using the intervening diff to account for moved lines. Treat Location as supporting evidence, not identity; retain the corresponding round-1 ID when its location changes. |

## Evidence checked

- Confirmed checkout `941a93b34da8da2b179b23550d8f8b13c416f249` and read the plan delta from round 11.
- Read the approved design, complete Task 9 and its execution handoff, shared contracts, and relevant Task 6 and Task 14 producer/consumer sections.
- Read the ad-hoc harness and its tests; traced review filenames, response embedding, ID assignment, repeat matching, and propagation into the progress row and owner-facing result.
- Read the previous review and implementer response. Checked the revised rules for fixes, declines, resolved/withdrawn findings, and findings whose cited lines move.
- No required source was unavailable. No files modified, test suites or live workflows run.

## Questions for the implementer

None.

## Disposition of previous findings

F11.1 unresolved — the correction closes repeated findings when their Locations match, but line movement between rounds can still leave the fixed issue’s earlier ID open.