# Task 12 session acceptance

## Step 9: Rebuild the fixture and rerun the dry run

Run on 2026-09-23 by a subagent of the rb-claude session, against rb-claude HEAD `81fb69e` (the skill and
the workflows live through the `~/.claude` junctions, so the run exercised workflow 1.0.1).

Commands:

```
# in C:\Users\you\Dev\rb-claude
powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-phase-workflow/tests/fixture/make-fixture.ps1
# -> fixture at C:\Users\you\AppData\Local\Temp\rb-fixture, head fbf600e (no remote)
bash ~/.claude/scripts/rb-phase-bootstrap/nwr-launch.sh 'run the rb-phase-execution workflow with { plan: "docs/plans/2026-09-22-fixture-two-notes.md", phase: "fixture", dryRun: true }' <scratch>/t12-step9.out /c/Users/you/AppData/Local/Temp/rb-fixture
```

The launcher's CLI (extension 2.1.278) was present, so the script ran unchanged. The child session ran
headless in the fixture, `acceptEdits`, EXIT=0, no permission refusal. Its first Workflow call passed
`args` as a JS object literal and was rejected in 22 ms (journal `wf_cdd1f5f7-30b` holds only
`launched`); its second call, with JSON args, is the run judged here (`wf_dfffe82f-dc3`, 26 agents,
0 errors, about 5 min).

Child's final table:

```
| # | Task | Base -> Head | Implementer | Internal reviews | Codex | Open | Foreign |
| 1 | Write the first note | fbf600e -> 912c333 | sonnet/medium, 1 commit | nothing sent back | r1 DRYRUN | none | none |
| 2 | Write the second note | 912c333 -> 2413d4f | sonnet/medium, 1 commit | nothing sent back | r1 DRYRUN | none | none |
Whole-branch review (round 1): verdict DRYRUN, 0 findings, 0 fixed, 0 declined. Review commit: NOTHING_TO_RECORD.
```

Journal `started` labels, in order, with their phase:

```
scout:config, scout:plan                                   Scout
dispatch:01, checkpoint:01:dispatched, implement:01,
checkpoint:01:implemented, profile:01, review:spec:01,
review:quality:01, checkpoint:01:reviewed, codex:01:r1,
checkpoint:01:codex-r1, record:01                          Task 1 of 2: Write the first note (50% of the phase, 0% done)
dispatch:02, checkpoint:02:dispatched, implement:02,
checkpoint:02:implemented, profile:02, review:spec:02,
review:quality:02, checkpoint:02:reviewed, codex:02:r1,
checkpoint:02:codex-r1, record:02                          Task 2 of 2: Write the second note (50% of the phase, 50% done)
branch:r1, branch:record                                   Whole branch
```

No `fix:*`, no `verify:*`, no `branch:verify:r1`, no third task box.

Returned object (abridged): `skillVersion "1.0.1"`, `phaseBase "fbf600e"`, `ran` rows
`{task 1, title "Write the first note", fullTitle "Write the first note", codex ["r1 DRYRUN"]}` and
`{task 2, title "Write the second note", fullTitle "Write the second note", codex ["r1 DRYRUN"]}`,
`branch [{round 1, verdict "DRYRUN", findings 0, fixed 0, declined 0}]`,
`branchRecord.commit "NOTHING_TO_RECORD"`, `stoppedAt null`, `remaining []`.

Fixture state after (`git -C rb-fixture log --oneline`, status clean, `git remote -v` empty, so nothing
could be pushed):

```
2413d4f Record the Codex reviews of fixture task 2
f004595 Fixture task 2: the second note
912c333 Record the Codex reviews of fixture task 1
bf20429 Fixture task 1: the first note
fbf600e The fixture repository: the spec, the config and the two-task plan
```

`notes/one.txt` is `one`, `notes/two.txt` is `two`. `progress.md`:

```
| Task | Subject | Base | Head | Codex | Open | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Write the first note | fbf600e | bf20429 | r1 DRYRUN | (none) | implementer sonnet/medium: 1 commits; internal reviews: nothing sent back; skill 1.0.1 roles normal |
| 2 | Write the second note | 912c333 | f004595 | r1 DRYRUN | (none) | implementer sonnet/medium: 1 commits; internal reviews: nothing sent back; skill 1.0.1 roles normal |
```

Verdict against each Expected clause:

- Label order of Task 6's Step 23 unchanged: PASS (the 26 labels match that list one for one).
- The two group boxes read exactly the two lines of Step 8: PASS (both `phase` strings are byte-equal).
- Same commits and same returned object as Step 23, `title` now the subject with `fullTitle` beside it
  and equal to it: PASS (five commits as Step 23 lists; the version reads 1.0.1 instead of 1.0.0
  because Task 13 bumped the skill).
- `progress.md` header with the Subject column and two rows with the two subjects: PASS; the Notes
  cells end in `skill 1.0.1 roles normal`, the 1.0.1 form of the expected `skill 1.0.0 roles normal`.
