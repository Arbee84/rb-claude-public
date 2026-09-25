# Review: 2026-09-22-rb-phase-workflow plan round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:6571` | A valid declined fix fails the new unchanged-status check. On the first fix job, the runner creates its session file after taking the snapshot, so the complete porcelain output differs even when Codex makes no edits. Expected: accept the decline without committing. | `workflows/rb-phase-execution.js:340` snapshots before launch; line 344 creates the untracked session file; cleanup follows successful validation. Step 13 only checks that the new instruction appears in the prompt. | Exempt verified runner-owned trail changes from this comparison while checking implementation paths and hashes. Add coverage for a declined job that creates its session file. |
| F1.2 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:6117` | `-Restart -Note restart-note.md` can delete its own input. If the caller creates that file inside the repository after the failed attempt, it enters `$draft`, is deleted during restoration, and cannot be read when constructing the restart packet. Expected: preserve and deliver the supplied note. | Lines 6099–6103 collect every newly dirty non-trail path; line 6119 deletes new files; line 6127 reads `-Note` afterward. The proposed test places its note outside the repository. | Validate and capture the note before cleanup, and preserve caller-owned note paths throughout restoration and snapshot comparison. Add a repository-local note case. |
| F1.3 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:6891` | Session acceptance evidence does not reach the generic workflow’s whole-branch review as promised. When a launch completes the last task, the branch review finishes before the workflow returns; acceptance runs afterward. Relaunching reuses the saved review. | The requirement is explicit at lines 5930–5933 and 6900–6902. `workflows/rb-phase-execution.js:740` starts the branch tail before the return at line 835; line 750 reuses existing records. This plan’s deferred Task 9 avoids that path, but ordinary completed phases do not. | Use an explicit stop/resume handoff before the branch tail when session acceptance remains. Commit its evidence before the first branch gate, and assert that ordering. |
| F1.4 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:6030` | The new verbatim-subject requirement is not implemented in the bootstrap runner. A named subject longer than 70 characters is still silently truncated, despite the packet and plan-shape guidance promising preservation. | `skills/rb-phase-workflow/scripts/codex-task.ps1:655` unconditionally truncates every subject. Task 13 changes the following body extraction but leaves that line intact. This plan’s Task 0 subject is 81 characters. | Preserve named subjects; apply the length limit only to generated fallback subjects. Add a named subject longer than 70 characters to the behavior fixture. |

## Evidence checked

- Confirmed checkout `915fbb9c0d98ec5190b09ecf9fc957cb4b158eca` and a clean working tree.
- Read Task 13, its shared contracts, prerequisite edits and execution handoff; checked relevant DESIGN.md requirements and `docs/notes.md`.
- Read both workflows, runner, harness, recovery fixtures, affected tests, configuration and protocol references.
- Checked the preceding plan review: round 6 approved with no unresolved findings.
- PowerShell AST parsing was unavailable because the shell enforced ConstrainedLanguage; findings rely on static source tracing.
- No test suites run and no files modified.

## Questions for the implementer

None.