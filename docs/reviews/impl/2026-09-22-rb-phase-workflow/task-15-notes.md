# Task 15 notes: v1.0.4 part 1, the focused whole-branch review

Commit: 9c6e274.

Deviations: none. Every edit was applied from the task's quoted blocks, extracted by line from the
plan, with each old text asserted to occur exactly the stated number of times (once, or 2 and 4 for
the two journal replacements in check-execution.js). The Shared interfaces section is unchanged.

Files outside the task's list: none.

Test-first: with the new check-execution.js and the v1.0.3 workflow, the checker stopped with
`AssertionError [ERR_ASSERTION]: Expected values to be strictly deep-equal:` and exit 1, as Step 1
expected. After Step 2 it prints `execution mocks: 436 passed, 0 failed, 0 skipped`.

Verification: every command in `.claude/rb-phase-workflow.json` exits 0 and prints its v1.0.3 output
(config complete, both workflows parsed, record 99 / dry-run 4 / args and models 15, identical 8
files, em-dash 13 passed, subjectOf 10 cases, runner 33, harness exit 16, codex-account 13, ad-hoc
55). The two `git grep -c` checks list every named file with a count of at least 1
(branch-seams.md: workflow 3, execution-protocol 4, DESIGN 1; branch-skipped.md: workflow 1,
SKILL 3, execution-protocol 2, DESIGN 2).

For Task 16:
- The config's `suite_shape` still names no execution count; `.claude/rb-phase-workflow.json` was not
  touched.
- The workflow's branch record and fixer prompts still carry `Co-Authored-By: ${CO_AUTHOR}`, and
  `CO_AUTHOR`, `coAuthor` and `codexCoAuthor` are unchanged, so Task 16's quoted old texts about the
  trailer should match as at v1.0.3 apart from the lines this task replaced (the branch section
  comment, EVIDENCE, the two branch gate commands, the record step's staging list and its new 0a
  line, the config scout's staging sentence and the CONFIG schema's codexEffortTask).
- VERSION and CHANGELOG are untouched (Task 16's).

Session acceptance: none
