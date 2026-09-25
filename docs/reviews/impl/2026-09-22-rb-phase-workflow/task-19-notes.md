# Task 19 notes: v1.0.6 part 2, Codex's roles in the flipped assignment

Commit: 4917645.

## Deviations

None. All 31 quoted old texts matched exactly once and were replaced verbatim; Step 1's tests
failed as Step 2 says before Step 3.

## Outside the file list

Nothing.

## Verification

Every working-tree verification command plus the recovery tests exited 0 with the Task 18 counts and
`execution mocks: 463 passed, 0 failed, 0 skipped`; the Step 6 `git grep` printed nothing.

## For the next task

The flipped reviewers, verifiers and seam map now go through `byRole`; their labels keep the name and
only the part after ` · ` names the Codex tier. `branchVerifierFor` takes only `roles`.

Session acceptance:
- Live flipped launch on the throwaway fixture (a flipped dry run is rejected by design). Build it with
  `powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-phase-workflow/tests/fixture/make-fixture.ps1`,
  add `"sol_model": "gpt-6-sol",` after the fixture config's `codex` `"model"` line, set `"implement"` to
  `"medium"`, commit it in the fixture, then launch `rb-phase-execution` with
  `{"plan": "docs/plans/2026-09-22-fixture-two-notes.md", "phase": "fixture", "roles": "flipped", "root": "C:/Users/you/AppData/Local/Temp/rb-fixture"}`.
  Expected: per task `implement · sonnet low`; `review:spec · gpt-6-astra high` and
  `review:quality · gpt-6-sol high` started together; `codex:r1 · opus high`; after a REVISE
  `verify:r1 (<n> findings) · gpt-6-sol high` (astra on a P1); then `branch:seams · gpt-6-astra medium`
  and `branch:r1 · opus high` or the recorded skip; `stoppedAt` null; progress rows name
  `implementer codex gpt-6-sol at medium through a sonnet runner` and end `skill 1.0.6 roles flipped`;
  the branch record commits `branch-seams.md`; the fixture's status is empty afterwards; each Codex
  job's rollout first `turn_context` names the model and effort its row shows.
