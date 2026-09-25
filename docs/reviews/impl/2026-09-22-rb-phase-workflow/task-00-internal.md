# Review: 2026-09-22-rb-phase-workflow task 0 internal self-check round 1

## Verdict

REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | `skills/rb-phase-workflow/scripts/codex-task.ps1:476-480,512-514` | A task’s own config edit prevents recovery. Task 1 must update `.claude/rb-phase-workflow.json`. If interrupted after that edit, `-Resume` recomputes the fingerprint from the modified config and rejects the saved job before reaching session recovery. The same rejection prevents response recovery when a completed fix job changed the config. Task 0 requires interrupted jobs and completed-job logs to remain recoverable. | The fingerprint includes the current config’s content hash, and line 514 unconditionally rejects any difference. Task 1 Step 7 explicitly changes that config. The saved integration fixture tests rejection of an external config edit, but never recovery after a job’s authorized config edit. | Preserve the original execution inputs and resolved config in the journal. Allow recovery to use those immutable inputs while accounting for authorized implementation edits to their working-tree paths. Add coverage for interruption after Task 1 changes the config and for response publication recovery after a config-changing fix commit. |

## Evidence checked

- Supplied Task 0 requirements and commit-range diff; repository HEAD is `d163af4a5e00383c3a69c4afd36de742f8b122ea`.
- Runner, result schema, config, gate prompt, plan Shared interfaces and Global Constraints, and Task 1’s config replacement.
- Codex consult and the source review prompt in `NoneWillRise/tools/review/codex-review.ps1`.
- Saved Task 0 result and temporary unit, guard, and integration fixture sources. The result explicitly defers live fix-loop acceptance; integration checks mock Codex and Git.
- Working tree is clean; `git diff --check` passed. No files were changed or test suites run. In-memory PowerShell AST parsing was blocked by ConstrainedLanguage.

## Questions for the implementer

None.