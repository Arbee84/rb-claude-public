# Task 11 notes

Commit: 9d82d0b, "rb-phase-workflow: Phase 0: first-time setup on an empty project".

## Deviations

- `references/config.md`: the `commit.push` row already existed at HEAD (last row of the table); it
  was reworded in place to the plan's text rather than added a second time. The row also keeps one
  sentence from HEAD ("First-time setup writes it; neither workflow reads it").
- The required-keys paragraph also names the `invalid commit.push: must be true or false` line, so
  all three new checker lines are documented. The fourth paragraph opens with a bold
  "The bootstrap values." since the file's other paragraphs have no headings.
- `suite_shape` in `.claude/rb-phase-workflow.json` is unchanged although a sixth verification
  command was appended; its "Every command exits 0" already covers it. (Review fix Q.2 later
  named the copy check's and the em-dash test's summary lines in it.)

## Outside the file list

A plan defect, commit 8a9ae2b (written after these notes first said None). The profile check's
em-dash row failed the task on the em dashes of `references/brainstorming/`, the verbatim copy the
text rules let keep its sources' text; the plan exempted the copy only in its grep
(`--exclude-dir=brainstorming`) and in Task 0's runner. The fix added the optional config key
`checks.em_dash.allowed`, a name the plan's Shared interfaces did not define, and touched files the
Files block does not list:

- `skills/rb-phase-workflow/scripts/profile-check.ps1` (the exemption)
- `skills/rb-phase-workflow/scripts/README.md` and `skills/rb-phase-workflow/references/config.md`
  (the key documented)
- `skills/rb-phase-workflow/scripts/tests/profile-check-em-dash.tests.ps1` (new, 9 cases)
- `.claude/rb-phase-workflow.json` (the `checks.em_dash` block, beyond the one entry and one line
  the Files block names; the review fix Q.2 adds a seventh verification command for the new test)
- `skills/rb-phase-workflow/CHANGELOG.md` (listed, but for this key too)

Recorded in the plan by the review fix S.1: the Shared interfaces paragraph for `profile-check.ps1`
now declares `checks.em_dash.allowed`, and Task 11's Files and Produces lines name the files and
the key. DESIGN.md section 8 does not name the key yet; adding it is the owner's call (spec change).

The task-11-stage.json was untracked before the task and is left untouched.

## For the next task

- `check-config.ps1` now fails any real config with an empty required value (except the four Python
  and exclude keys); `templates/config.json` must be checked with `-Template`. Task 13's line 7373
  already does.
- Two source files (`scripts/frame-template.html`, `scripts/server.cjs`) under
  `docs/references/brainstorming/` sit in the working tree with CRLF although the index holds LF
  (a pre-existing checkout state). The copies were taken from the working tree, so both working
  trees match; the committed trees are identical too (`git rev-parse HEAD:<both folders>` gives the
  same hash, a95ba5c).
- Verification commands now include `check-brainstorming-copy.ps1` (prints `identical: 8 files`).
- Session acceptance not run by the implementer: Step 15 (scratch repository with no spec, fresh
  session, `/rb-phase-workflow`, expect setup then Phase 0 announced) and Step 16 (the copy with an
  approved spec, expect Phase 1, planning half A). Review fix Q.1 adds a third case to Step 16:
  the approved copy with its APPROVE record removed, expect Phase 0 on the written spec and no
  brainstorm question.
