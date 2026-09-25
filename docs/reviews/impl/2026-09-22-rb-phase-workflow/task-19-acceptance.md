# Task 19 session acceptance: Codex's roles in a live flipped launch

Run 2026-09-23 by the launching session (Opus 5.5) from `C:/Users/you/Dev/rb-claude`, after Task 18's
acceptance and the session's fix 71e9816, with the 1.0.6 workflow launched from its file.

## Step 1: the fixture

`make-fixture.ps1` printed `fixture at C:\Users\you\AppData\Local\Temp\rb-fixture, head 3c6d9d1`.
Its `.claude/rb-phase-workflow.json` gained `"sol_model": "gpt-6-sol",` after the `codex` block's
`"model"` line, and `"implement"` became `"medium"`; `check-config.ps1` printed `complete:`, and the
file was committed in the fixture as e9354a7. PASS.

## Step 2: the launch

`workflows/rb-phase-execution.js` with
`{"plan": "docs/plans/2026-09-22-fixture-two-notes.md", "phase": "fixture", "roles": "flipped", "root": "C:/Users/you/AppData/Local/Temp/rb-fixture"}`
(run wf_7bba02cc-c27, 27 agents, about 21 minutes). PASS.

## Step 3: expected results

- Per task: `implement · sonnet low`; `review:spec · gpt-6-astra high` and `review:quality · gpt-6-sol high`
  started together (journal order, per task: both `started` before either `result`); `codex:r1 · opus high`.
  Both tasks APPROVE in round 1, so no verifier ran (the `verify:r1` labels need a REVISE). PASS.
- Whole branch: `branch:seams · gpt-6-astra medium`, then `branch:r1 · opus high` (APPROVE, no findings)
  and `branch:record · sonnet low`. PASS.
- `stoppedAt` null. PASS.
- Progress rows: task 1 (e9354a7..7727476) and task 2 (2852732..6cb44c9), each noting
  `implementer codex gpt-6-sol at medium through a sonnet runner: 1 commits` and ending
  `skill 1.0.6 roles flipped`. PASS.
- The branch record e0cb737 "Record the whole-branch Codex review of fixture" commits
  `branch-seams.md`, `diff-e9354a7-round-1.md`, its `.sha` and `usage.csv`. PASS.
- The fixture's `git status --porcelain --untracked-files=all` printed nothing after the run. PASS.
- Codex rollouts under `~/.codex/sessions` with the fixture as cwd, first `turn_context` model and
  effort: the two implementer jobs `gpt-6-sol medium`; per task, the spec review `gpt-6-astra high` and
  the quality review `gpt-6-sol high`; the seam map `gpt-6-astra medium`. Each matches its row. PASS.

Result: PASS.
