# Review: diff efca5fe..9bc0921 round 2

## Verdict
REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | `skills/rb-phase-workflow/scripts/trail.ps1:45` | A plan without committed `progress.md` aborts the trail report. | With `$ErrorActionPreference = "Stop"`, PowerShell 5.1 treats Git’s missing-path stderr as a terminating error despite `2>$null`. Reproduced against a nonexistent HEAD path: neither the line-46 fallback nor NEXT executes. This affects the normal pre-execution state. | Handle the expected missing-file failure locally and continue printing the trail. Add a regression with a plan whose progress file has never been committed. |
| P1 | `skills/rb-phase-workflow/SKILL.md:16` | The new announcement restriction contradicts required entry-step actions. | Lines 16–19 prohibit edits, commits and questions until step 3’s announcement. Step 1 requires config repair, migration and its commit before proceeding; an absent config instead enters setup and stops before step 3. These paths cannot satisfy both instructions. | Define when setup, repair and migration announce their next step, or explicitly exempt entry maintenance from the restriction. Make the required ordering consistent. |
| P1 | `docs/reviews/impl/2026-09-22-rb-phase-workflow/task-11-acceptance.md:46` | The required announcement-before-work behavior remains failing. | The revised report honestly records three failures, but `SKILL.md:55` still requires the announcement before further tools, and the plan’s draft-spec acceptance requires it before the review loop. A closing explanation does not satisfy that ordering. | Keep Task 11’s overall acceptance OPEN/FAIL, retaining the passing subclauses, until a draft-spec run demonstrates the required ordering. Do not substitute the closing report for that requirement. |

## Evidence checked

- Read the supplied diff and implementer responses; checked the revised entry instructions against the routing table and Task 11 acceptance steps.
- Checked the fixer’s computed recording commands, required `leftover` field and stop branches.
- Ran execution mocks: **469 passed**.
- Ran review-loop mocks: **107 record, 4 dry-run and 26 argument/model checks passed**.
- Read the migration baseline comparison and both mutation regressions; ran migration dry runs for the None Will Rise and legacy fixtures successfully.
- Reproduced the missing-progress Git failure under Windows PowerShell 5.1 using read-only commands.
- `git diff --check` passed. Did not run suites that create temporary files. Working-tree status remained unchanged.

## Questions for the implementer

None.

## Disposition of previous findings

- **R1.1 — resolved:** REVISE fixers now use computed recording commands and stop before another gate when either recording list has leftovers; the regression checks pass.
- **R1.2 — unresolved:** The reporting is more accurate and the additional runs are useful evidence, but they confirm that the still-required ordering fails.
- **R1.3 — resolved:** The comparison now checks migrated defaults against the template in both directions, and explicit regression cases cover both previously missed mutations.