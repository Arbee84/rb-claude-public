# Review: diff efca5fe..2dc85c5 round 1

## Verdict
REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | [workflows/rb-review-loop.js:286](/C:/Users/you/Dev/rb-claude/workflows/rb-review-loop.js:286), [line 365](/C:/Users/you/Dev/rb-claude/workflows/rb-review-loop.js:365) | Normal REVISE rounds bypass the new recording safeguards. | These rounds record through the fixer, whose commit-a instructions still delegate staging and whose result has no leftover check. An in-memory replay with a round-1 `.sha` reported as leftover continued through round 2 and returned `APPROVE`. Round 2’s candidate list excludes that earlier `.sha`. | Apply the computed recording commands and leftover validation to the fixer’s recording operations. Add a REVISE-path regression asserting that leftovers stop the loop before another gate. |
| P1 | [task-11-acceptance.md:52](/C:/Users/you/Dev/rb-claude/docs/reviews/impl/2026-09-22-rb-phase-workflow/task-11-acceptance.md:52) | The overall PASS contradicts the recorded failure of a required acceptance clause. | Lines 43–48 say the draft-spec session launched work without the announcement. [SKILL.md:49](/C:/Users/you/Dev/rb-claude/skills/rb-phase-workflow/SKILL.md:49) requires that announcement before further tools; the plan’s Step 16 also requires it before the review loop. A final-message explanation does not satisfy that ordering. | Keep this clause OPEN/FAIL and obtain a passing draft-spec run against the revised instructions before marking the acceptance complete. |
| P2 | [migrate-config.tests.ps1:200](/C:/Users/you/Dev/rb-claude/skills/rb-phase-workflow/scripts/tests/migrate-config.tests.ps1:200) | The template-consistency check misses changes it claims to detect. | It checks only paths already mentioned in migrations and skips absent template values. Executing this check with in-memory template mutations still passed after changing `codex.model` without a migration and after removing `models.sonnet`. | Compare the complete default set against a migrated baseline, require mapped paths to exist, and add regression cases for both mutations. |

## Evidence checked

- Read the supplied diff, both workflows, recording schemas and regression tests.
- Ran execution mocks: 469 passed; review-loop mocks: 102 record, 4 dry-run, and 26 argument/model checks passed.
- Replayed the normal REVISE path in memory to check recording safeguards.
- Read the migration implementation and tests; checked historical template changes against the migration steps.
- Ran migration dry runs for both supplied fixtures and the template-consistency mutation checks. Did not run the file-writing migration suite.
- Compared Task 11’s acceptance report with the plan and revised announcement requirement; read the installer hook changes.
- Confirmed the working tree remained clean.

## Questions for the implementer

None.