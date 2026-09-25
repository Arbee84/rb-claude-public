# Task 04 notes

Updated rb-codex-review to call the shared rb-phase-workflow harness with config-driven modes, output paths, model, and effort. Removed the duplicate script and preserved the Protocol section.

Deviations:
- Deleted the old script without git rm, and did not commit or push, because the runner owns all Git mutations.
- Also corrected stale Common mistakes references to -Context and the removed effort table, and aligned the exit-code description with the existing shared harness.
- Fixed a shared-harness dependency defect: -DryRun still called codex --version, whose access-denied warning caused Windows PowerShell to terminate. Dry runs now skip that probe and exit before creating output directories, honoring the no-Codex and no-write contract.

Files outside the task Files list:
- This notes file is required by the runner.
- skills/rb-phase-workflow/scripts/codex-review.ps1 contains the minimal dry-run guards needed for acceptance.
- Existing task-04-session.txt and task-04-stage.json are runner-owned and were left untouched.

Validation: the required config checker and skill validator passed. The exact documented command from None Will Rise exited 0: prompt 414955 characters, fallbacks none, skill 1.0.0. Comparing review-directory paths and file paths, modification times, and SHA-256 hashes found zero changes.

Next task: consume the documented shared harness and config interface. Dry-run summaries identify the Codex version as dry-run and do not invoke the CLI. Live review behavior is unchanged. The trusted runner owns the commit and push.
