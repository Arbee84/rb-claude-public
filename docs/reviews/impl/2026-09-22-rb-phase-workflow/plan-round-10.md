# Review: 2026-09-22-rb-phase-workflow plan round 10

## Verdict

REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F10.1 | P2 | [plan:12715](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12715) | **The selected harness does not supply the finding IDs the handoff consumes.** On REVISE, subsequent steps require one response row per ID and carried-forward open IDs. A conforming ad-hoc review supplies no such IDs, leaving that mapping undefined. | [The ad-hoc prompt:163](C:/Users/you/Dev/rb-claude/skills/rb-codex-review/scripts/codex-review.ps1:163) requires a five-column Findings table without `Id`. The consumers require IDs at [plan:12725](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12725) and [plan:12729](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12729). | Define stable ID assignment in the gate step, persist the mapping with the review, and pass it unchanged to verification, responses and round 2. |
| F10.2 | P1 | [plan:12734](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12734) | **Failed session acceptance is recorded as PASS.** If Step 10 fails, the prescribed progress row still says `task-09-acceptance.md PASS` and marks Task 9 complete. The actual outcome and any failed acceptance must remain visible as an open item. | [Step 2:12710](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:12710) explicitly permits a FAIL record; Step 6 hardcodes PASS. No whole-branch review follows. [Execution protocol:297](C:/Users/you/Dev/rb-claude/skills/rb-phase-workflow/references/execution-protocol.md:297) requires failed acceptance to reach the owner when that review is skipped. | Populate the progress row from the actual acceptance result. Carry every FAIL into the row’s open items and the migration’s owner-facing result. |

## Evidence checked

- Confirmed checkout `d2189f65dd1d1ab275e109d992e10e9adf22d2c9`, skill baseline `v1.0.5` (`b9276e9`), and NWR baseline `bfca149`.
- Read the approved design, Task 9 in full, its execution handoff, shared contracts, and relevant producer/consumer sections.
- Checked config validation, both review harnesses, profile checks, workflow dry-run behavior, references, progress records, NWR CI and references to the retired files.
- Matched replacement anchors and hashes; reconstructed config, CLAUDE.md, settings and memory edits in memory. Expected text counts matched; JSON and the hook’s Python parsed; preserved conventions remained unchanged.
- Confirmed phase 6’s twelve progress rows, two branch reviews and round-4 plan approval.
- Read the previous review and response; confirmed F6.1’s corrected guard inputs remain intact.
- All required sources were available. Bash syntax-only parsing was blocked by a Windows/MSYS access error; commands were reviewed as text. No test suites or live workflows ran, and no files were modified.

## Questions for the implementer

None.

## Disposition of previous findings

F6.1 resolved