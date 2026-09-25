# Review: 2026-09-22-rb-phase-workflow plan round 2

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F2.1 | P2 | `docs/plans/2026-09-22-rb-phase-workflow.md:6604`, `:6658` | The new normal-assignment acceptance deferral does not reach its task reviewers. With `roles: "normal"` and a session-only acceptance step, the implementer must leave that step for the launching session, but its reviewers receive no corresponding exemption. They can therefore raise missing acceptance evidence and send it to a fixer before the workflow returns. Expected: the non-finding rule promised at lines 7141–7143 reaches both assignments. | Step 10 retains the `FLIPPED` condition around `writerNote()` in `reviewBase`. The normal task gate command at `workflows/rb-phase-execution.js:653` passes no `-Focus`; Step 10(p) adds it only to branch commands. The new normal mock at plan line 6992 checks the implementer and record prompts, but supplies empty review findings without checking the reviewers’ deferral instructions. | Add the session-acceptance exemption to both assignments’ internal review prompts and pass it to the normal task gate through `-Focus`. Keep the Codex-specific commit metadata conditional. Assert the exemption in normal reviewer prompts and the generated task-gate prompt. |

## Evidence checked

- Confirmed checkout `5feec46cdd4c022bdb03f06ebc7d7be79f400f94` and a clean working tree.
- Read Task 13 in full, the changed handoff, shared contracts, relevant prerequisite tasks, approved `DESIGN.md`, and the previous review response.
- Traced runner snapshots, note preservation, restart cleanup, subject selection, declined fixes, task recording, acceptance discovery, branch ordering and gate prompt construction.
- Read the affected workflow mocks, recovery fixtures, configuration, SKILL.md and execution protocol.
- Matched 24 workflow edit anchors and parsed the layered JavaScript and proposed acceptance mock block in memory.
- PowerShell was reviewed statically; the shell uses ConstrainedLanguage. No test suites run and no files modified.

## Questions for the implementer

None.

## Disposition of previous findings

F1.1 resolved  
F1.2 resolved  
F1.3 resolved  
F1.4 resolved