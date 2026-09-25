# Response: plan 2026-09-22-rb-phase-workflow round 1

Ids F01 to F23 are the review table rows in order (F01 the first P1 row, F20 the first P2 row). Every finding was verified by one opus agent at high effort, read-only, before it was acted on; its verdicts and evidence are in `2026-09-22-rb-phase-workflow-plan-round-1-verifier.md` beside this file (21 CONFIRMED, 2 PARTIAL, 0 REJECTED). The fixes were applied by Codex gpt-6-astra at high effort in one workspace-write run, editing only the plan, and committed as 8dc22b7.

| Id | Disposition | Detail |
|---|---|---|
| F01 | fixed (commit 8dc22b7) | Lines 216, 333-336, 1682-1684, 3028-3030: bootstrap verification now grows as each workflow is created. |
| F02 | fixed (commit 8dc22b7) | Lines 1665-1684, 3023-3030, 4482-4489: replaced ineffective syntax checks with the async-wrapper checker. PARTIAL per the verifier: the prescribed `node --check` never rejects anything (it exits 0 for a broken copy too), so the fix replaces it with an async-wrapper checker rather than an ES-module check. |
| F03 | fixed (commit 8dc22b7) | Line 1110: parenthesized the complete concatenated secrets regex. |
| F04 | fixed (commit 8dc22b7) | Lines 277-278, 500-520, 1048-1057: diagnostic errors permit the explicit exit code 2. |
| F05 | fixed (commit 8dc22b7) | Lines 1852-1861, 4558-4574, 4664-4666: labeled flipped testing live and recorded the dry-run deviation pending the owner's spec amendment. Applied as the verifier prescribed: Task 10 Step 21 drops `dryRun` and is a live Codex test; Task 6 records the normal dry run's implementer commits as a deviation from DESIGN.md:204, listed under Open questions for the owner. The spec amendment itself is the owner's decision; the plan does not authorize it silently. |
| F06 | fixed (commit 8dc22b7) | Lines 2198-2199, 3276: branch review requires every task to be recorded and supports branch-only recovery. |
| F07 | fixed (commit 8dc22b7) | Lines 4203-4219, 4287-4321: implementation and fixer failures stop advancement while preserving the tree. |
| F08 | fixed (commit 8dc22b7) | Lines 2215-2264, 3346, 3658-3660: branch failures set `stoppedAt`, skip recording, and prohibit push and handoff. |
| F09 | fixed (commit 8dc22b7) | Lines 1581-1585: failed recording returns `NEEDS_OWNER` instead of final approval. |
| F10 | fixed (commit 8dc22b7) | Lines 4226-4236, 4380: flipped gates reuse recorded reviews and responses. |
| F11 | fixed (commit 8dc22b7) | Lines 178-186, 2632-2633, 4174-4183, 4717-4719: persist session IDs before completion, resume exact sessions, and clean up recovery files. |
| F12 | fixed (commit 8dc22b7) | Lines 2667-2672, 3349, 4551-4554: reject recovery with a conflicting saved role assignment, including explicit overrides. |
| F13 | fixed (commit 8dc22b7) | Lines 2588-2605, 3484, 3642-3645, 4696-4698: preserve the phase base through durable arguments and stage-file fallback. |
| F14 | fixed (commit 8dc22b7) | Lines 2869-2886, 2939-2943, 3349: recover unresolved dispositions before recording task or branch results. |
| F15 | fixed (commit 8dc22b7) | Lines 186, 4107, 4156, 4184: enforce task file boundaries and require reasons for additional implementation paths. |
| F16 | fixed (commit 8dc22b7) | Lines 117, 465, 598-602, 1536: pass the changed task's review scope through `-Focus` to the reviewer. |
| F17 | fixed (commit 8dc22b7) | Lines 1401, 1622-1626: skip the document-answer commit when no document edit occurred. |
| F18 | fixed (commit 8dc22b7) | Lines 125, 1425, 1589-1595, 1716-1735: live acceptance uses `recordOnly` and stops on REVISE without editing the approved plan. |
| F19 | fixed (commit 8dc22b7) | Lines 4713-4723: added round-2 fixes and responses, renumbered recording, and corrected recovery mappings. |
| F20 | fixed (commit 8dc22b7) | Lines 182-186, 4174-4184: snapshot existing changes and distinguish workflow trail files from implementation changes. PARTIAL per the verifier: severity is P1, not P2, since every untracked trail file would fail the flipped runner's status check; fixed together with F15. |
| F21 | fixed (commit 8dc22b7) | Lines 630, 1204: parser checks preserve child variables and fail when diagnostics exist. |
| F22 | fixed (commit 8dc22b7) | Lines 817-818, 851: compare the description exactly and limit the console comparison's stated guarantee. |
| F23 | fixed (commit 8dc22b7) | Lines 3239-3256, 3276, 4582-4605, 4628: aligned checkpoint labels and repeat-launch guard expectations with generated state. |
