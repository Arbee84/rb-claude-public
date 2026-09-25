# Review: 2026-09-22-rb-phase-workflow plan round 18

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F18.1 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:15233`, `:15238` | **Clean tracked files escape the content check.** Task 19 permits the mapper to change only its two map files. If it rewrites an unrelated, initially clean tracked text file from LF to CRLF, Git normalization can keep its status clean. Neither snapshot hashes that path, so the runner accepts the forbidden edit. Expected: return a blocker. | Step 2 hashes only paths printed by status. This checkout demonstrates the gap: `docs/references/brainstorming/scripts/server.cjs` has empty porcelain status and `i/lf w/crlf`; its filtered hash equals its index blob, while its unfiltered hash differs. The assertions at `:15082–15084` still permit this restricted snapshot. | Snapshot and compare unfiltered hashes for all tracked files plus non-ignored untracked files, retaining the map and STOP exceptions. Update the prompt assertions to require that coverage. |

## Evidence checked

- Confirmed HEAD `10cdc051fe00fcd3f937c3da455ea8cb5ab3cb58`; read the round-17 delta and implementer response.
- Read Task 19 in full, `DESIGN.md`, the owner’s 1.0.6 decisions, shared interfaces, relevant Task 18 dependencies, and session-acceptance instructions.
- Traced role schemas, callers, blockers, STOP checkpoints, resume behavior, seam counts, and branch-review consumers.
- Applied 56 Task 18/19 workflow and test edits in memory; all anchors and counts matched, and both resulting JavaScript files parsed.
- Checked `.gitattributes`, fixture rules, porcelain status, index entries, and filtered versus unfiltered hashes using read-only commands.
- No files modified, test suites run, or workflows launched. The existing README modification remains unchanged.

## Questions for the implementer
None.

## Disposition of previous findings
F16.1 resolved  
F16.2 resolved — unfiltered hashes catch the previously reported untracked-file LF/CRLF rewrite; F18.1 concerns omitted clean tracked files.  
F16.3 resolved