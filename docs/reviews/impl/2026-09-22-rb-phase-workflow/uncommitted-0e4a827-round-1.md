# Review: uncommitted changes on 0e4a827 round 1

## Verdict
REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | `skills/rb-phase-workflow/SKILL.md:85–86` | First-time setup can direct Phase 0 to Opus despite the new Fable requirement. | With an existing spec, no approval record and no plan, setup emits `start the first phase` (`SKILL.md:271–272`). The new mapping selects Opus, but entry routing selects Phase 0 (`SKILL.md:52`), which requires Fable (`SKILL.md:101–103`). | Make setup emit `write the design document` whenever the entry rules would select Phase 0, including an existing unapproved spec. Update the matching setup rule in `DESIGN.md:492–493`. |

## Evidence checked

- Read the complete nine-file diff against HEAD `0e4a827`.
- Checked setup, entry routing, resumed Phase 0 and closing instructions against the lifecycle, planning protocol and design.
- Parsed both changed JSON files and confirmed their versions match `VERSION` at `1.0.3`.
- `git diff --check` passed.
- Config checker attempts were blocked by a PowerShell language-mode error; no passing result is claimed.

## Questions for the implementer

None.