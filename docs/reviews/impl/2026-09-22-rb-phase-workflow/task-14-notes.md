# Task 14 notes (v1.0.2)

## Deviations

None. Every edit is the plan's text at the anchor it names; every anchor occurred the number of times
the task says. The Shared interfaces section is unchanged (the new names are Task 14's own).

## Files outside the task's list

None. `git status --porcelain --untracked-files=all` after the commit lists only the untracked
`task-14-stage.json`, which the record step owns.

## Counts

`execution mocks: 412 passed`; `record mocks: 95`, `dry-run mocks: 4`, `args and models mocks: 15`;
`PASS 13 codex-account assertions`; `PASS 55 ad-hoc review assertions`; the others as at v1.0.1
(33 runner behavior, 16 review harness exit, identical: 8 files, em-dash 13 passed, subjectOf 10
cases). No U+2014 in the touched files, no `backup.json` left in `workflows` or the references, and
`i/lf` for the three new files.

## What the next task needs to know

- Every agent label now ends with ` · <model> <effort>`; a journal check or a mock compares the part
  before ` · `. `ask()` also reduces every returned `commit`, `commits` entry and `head` to its first
  whitespace-separated token.
- The skill's `scripts/codex-account.ps1` is a byte copy of the owner's
  `%USERPROFILE%\.claude\scripts\codex-account.ps1` plus `-CodexDir` and two comment edits. The
  user-level file was left untouched: the session replaces it with a one-line pointer to the skill's
  copy after this task, as Step 4 says.
- The ad-hoc `/rb-codex-review` stems changed (`diff-<base>` with no head, `uncommitted-<HEAD7>`
  instead of a timestamp); any old `diff-<base>-<head>-round-N.md` file in a project is not found by a
  new `-Round 2`.
- Not pushed; the session pushes after the whole-branch review.

Session acceptance: none
