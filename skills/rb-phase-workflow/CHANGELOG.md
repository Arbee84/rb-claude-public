# Changelog

Every entry ends with its migration line: "Migration from <previous>: automatic." and the template
defaults it changes, the keys it adds and the keys it drops, each also a step of `templates/migrations.json`, which
`scripts/migrate-config.ps1` applies at the entry step of the next session (1.0.7). A release that
changes no default says "nothing but `skill_version`" and still adds its empty step. Entries before
1.0.7 describe a migration by hand; the script now applies each of their default changes itself.

## 1.0.9 (2026-09-25)

Every implementer runs on opus at medium, documentation and scripts included (owner decision
2026-09-25: "opus medium should be the default for implementing code").

- The dispatch scout's rule: every task is opus at medium; opus at high only when the plan raises the
  task as unusually risky; a plan suggestion of sonnet is not followed. Until 1.0.8 a task that changed
  only documentation or scripts ran on sonnet at medium, and since the fixer inherits the implementer's
  model, one such choice ran the whole task on sonnet. Phase 6b task 3 of None Will Rise, billed as
  research but also writing a data table and a GUT test, drew 13 internal, 5 round-1 and 2 round-2
  findings and about a hundred minutes of sonnet fix rounds, more than opus would have cost.
- `plan-shape.md`: a plan's Suggested table never names sonnet for a task. The role tables in the
  README, DESIGN.md and the protocol say opus for every implementer. Scouts, checkpoints, the gate
  runner, the record step, the code-quality reviewer and the ordinary verifier stay on sonnet.
- `check-execution.js` asserts the new rule text and that the scout prompt names no sonnet tier.

Migration from 1.0.8: automatic; nothing but `skill_version`.

## 1.0.8 (2026-09-25)

The run never waits on the owner, and a Codex usage limit is the harness's problem (owner decisions
2026-09-25, after the phase 6b run of None Will Rise stopped at task 3 and its relaunch sat on "Who
writes this launch?" for a morning).

- `scripts/codex-review.ps1` handles a usage limit itself: when Codex exits without a review and its
  JSON event stream, or the session log it wrote since the attempt started (the prompt's echo
  skipped), names `usage_limit_exceeded`, `usage_limit_reached` or a usage limit, the harness switches
  to the other stored login with `codex-account.ps1 -Other`, prints that it did, and runs the review
  once more. A limit on that login too, or no other stored login, is the new exit 5: nothing is
  recorded and the message says to relaunch after the usage window resets. Until 1.0.7 the switch was
  an instruction to the gate agent (read the newest session log, run `-List`, run `-Use`), so it
  depended on the agent doing it, and a limit on both logins had no defined end.
- `scripts/codex-account.ps1 -Other` makes the one stored login that is not live the live one, saving
  the live login's refreshed tokens first as `-Use` does, and exits 3 changing nothing when no other
  login is stored. `-CodexDir` defaults to `$env:CODEX_HOME` when set.
- Both workflows' gate prompts tell the agent that exit 5 is a stop: return NONE with the reason,
  never switch or copy an auth file, never rerun. `rb-phase-execution` names exit 5 in its
  `stoppedAt` reason for a task gate and for the whole-branch gate.
- The Execute step asks the owner nothing: `roles` comes from the execution prompt (`"normal"` unless
  it says `"flipped"`, which the owner sets in the prompt or in the instruction that starts the step),
  and a stop the session can put right is put right and relaunched in the same session. The
  `AskUserQuestion` "Who writes this launch?" is gone from SKILL.md, DESIGN.md and the protocol;
  `templates/execution-prompt.md` carries `"roles": "normal"` in its arguments.
- The suite rules every implementer and fixer receives say how to run a suite that outlasts one
  foreground Bash call (10 minutes): in the background with a polled log, foreground waits under
  9 minutes each, never ending the turn or committing while a suite's exit code is unknown, and the
  narrowest selection while iterating. Phase 6b task 3 of None Will Rise ran a 17-minute GUT suite as
  one foreground call and ended with no commit and no result.
- Tests: `codex-review-exit.tests.ps1` runs the switch-and-retry, the limit on every login and the
  single-login cases against a throwaway Codex home (30 assertions); `codex-account.tests.ps1` covers
  `-Other` (19); `check-execution.js` covers the gate prompt's contract, the exit 5 stop for a task and
  for the branch, and the suite rules; `check-review-loop-records.js` the gate prompt.

Migration from 1.0.7: automatic; nothing but `skill_version`.

## 1.0.7 (2026-09-23)

The config migrates itself, and the record steps stage a list the workflow computes (owner decisions
2026-09-23: "I don't want to manually set skill version"; "fix these things").

- `scripts/migrate-config.ps1` migrates a project's config from its `skill_version` to `VERSION` with
  `templates/migrations.json`, one step per version from 1.0.0: a key still at the old template
  default takes the new one, a key the owner set otherwise is kept and reported as the owner's choice,
  an absent added key is written (`codex.sol_model` after `codex.model`), a key a release dropped is
  removed (within a step: changes, then adds, then removals), then `skill_version` is set.
  It edits the text in place, so key order, indentation and inline blocks stay; writes UTF-8 without a
  BOM, LF; prints one line per change; `-DryRun` writes nothing; a second run changes nothing. It exits
  1, writing nothing, on an unreadable config, a `skill_version` newer than `VERSION` or a version with
  no step. `-Root` and a relative `-Config` resolve as in the other scripts.
- The entry step runs it when `skill_version` is behind `VERSION`, tells the owner what it printed in
  one short paragraph, asks nothing, commits the config alone ("Migrate the rb-phase-workflow config
  to <VERSION>") and pushes only when `commit.push` allows. Until 1.0.7 the session read this changelog
  and migrated by hand, and a migration could stop at the version: None Will Rise stayed on the 1.0.5
  efforts and no `sol_model`.
- `templates/migrations.json`, reconstructed from this changelog and the template at each tag: 1.0.1
  moves `commit.co_author` from Fable 5.1 to Opus 5.5 and adds `models.opus` and `models.sonnet`
  (from the template of the Phase 0 commit, the last written at 1.0.0); 1.0.4 removes
  `commit.co_author`, `commit.codex_co_author` and `checks.em_dash`, which it dropped; 1.0.6 adds
  `codex.sol_model` `gpt-6-sol` and moves `codex.effort.spec` and `codex.effort.plan` from xhigh to
  high and `codex.effort.implement` from high to medium; every other step changes nothing.
- `scripts/tests/migrate-config.tests.ps1` migrates copies of both fixtures and a 1.0.0 config, and
  fails when `migrations.json` misses a version up to `VERSION` or disagrees with the template: the
  1.0.0 config migrated to `VERSION` must hold every leaf key and value of `templates/config.json`
  and nothing more, except the keys a project fills in at setup (listed in the test with a reason
  each), and every path a step names must end in the template as its last step leaves it. Codex's
  review of 1.0.7 found the first version of this check blind to a default changed or dropped
  without a step (`codex.model`, `models.sonnet`); both are now regression cases on template copies.
- The record steps stage a list the workflow computes. The task record, the whole-branch record and
  `rb-review-loop`'s round record each get every candidate path from the script and run its commands
  as given: a Bash loop that stages each listed path that exists, the staged-change check on the list
  where a record may have nothing to commit, an explicit-path commit of the listed paths that exist,
  and last `git status --porcelain --untracked-files=all -- <the list>`, returned as `leftover`. A
  non-empty leftover stops the run (`stoppedAt.stage` "record" in `rb-phase-execution`, NEEDS_OWNER
  in `rb-review-loop`) with a reason naming the files. The task record's agent (sonnet, low) had been
  told to stage the files "if they exist" and, in two of three fixture dry runs of the 1.0.6
  acceptance, left `task-01-notes.md` or `task-01-profile.md` untracked.
- A REVISE round of `rb-review-loop` records through its fixer, so the fixer's recording commits (a,
  the review; c, the response) run the same computed commands, and the fixer returns `leftover` over
  both lists; a non-empty one stops the loop with NEEDS_OWNER before another gate, naming the files.
  Commit b, the document edit, keeps its own staging. Codex's review of 1.0.7 replayed a round-1
  `.sha` left untracked that round 2 then passed over to APPROVE. `rb-phase-execution` has no such
  commit: its fixers leave the response files to the record steps.
- The entry step reads the trail with one command, `scripts/trail.ps1` (tested by
  `scripts/tests/trail.tests.ps1`): the plans, the newest plan's review folder and its committed
  `progress.md`, the handoffs, the spec's status line, the spec reviews and the last commits, ending
  with a NEXT line. The step's one-line announcement now starts "Next step:" and is a message of its
  own, written before any other tool call; SKILL.md says so at its top. Task 11's acceptance (run in
  full on 1.0.7) found the announcement skipped: Opus 5.5 writes it with these changes, Fable 5.1
  (phase 0) still went straight to work in all three draft-spec runs, and every session named the
  step and its reason in its closing report.
- The closing block's `Completed:` line now starts with the step taken and the reason from the trail,
  and that line is the binding record of the routing (owner decision 2026-09-24, after Task 11's
  acceptance); the early "Next step:" line stays requested.

Migration from 1.0.6: automatic. Nothing but `skill_version`.

## 1.0.6 (2026-09-23)

The pinned repository root, the Codex tiers and the session models (owner decisions 2026-09-23).

- The pinned root: both workflows take `root`, the absolute path of the repository the launching
  session was opened in, which the config scout confirms git sees as a top level. Every agent prompt,
  the config scout's included, starts with it and the rule to work only inside it, through absolute
  paths and `git -C`, never `cd` outside a subshell. `profile-check.ps1`, `codex-review.ps1` and
  `codex-task.ps1` take `-Root`, which the workflows pass, and the flipped runner starts Codex with
  `--cd` on it. An agent starts in the launching session's directory, and Task 17's first run,
  launched from a session that had changed into None Will Rise, wrote its checkpoints there.
- The Codex tiers: `codex.model` stays the astra tier, which gates; the new optional
  `codex.sol_model`, `gpt-6-sol` in the template, is the model Codex implements and fixes on
  (`codex.model` when absent). Codex implements at `codex.effort.implement`, medium in the template,
  and at high for a task the plan raises to opus at high; the flipped fixer keeps its implementer's
  model and effort.
- Review efforts in the template: the spec and plan gates at high (were xhigh); the whole-branch
  round 1 stays at xhigh; rechecks, task gates and the whole-branch round 2 stay at high.
- `rb-review-loop`'s verifier and fixer run on opus at medium (were high).
- A review round is never written over a recorded one. `rb-review-loop` computes its review folder and
  stem from the config's `reviews_dir` or `spec_reviews_dir` and the document's path, as the harness
  does, and a new rounds scout counts the recorded rounds there; its config scout used to compose the
  folder, once with a stray suffix, found no rounds, and its round 1 overwrote the recorded
  `plan-round-1.md`. `rb-phase-execution`'s stale STOP file is deleted by the plan scout, in the
  folder the script computed. Both review scripts (the skill's harness and `rb-codex-review`'s)
  refuse a live run of a round whose `.sha` exists, exit 1, naming the file; `-DryRun` and
  `-PromptOnly` still build its prompt.
- Sessions: phase 0 on Fable 5.1 at high, planning on Opus 5.5 at high, the execution launch and the
  phase close on Opus 5.5 at medium; the closing line names the effort with the model. An owner
  answer that changes a task of an approved plan is revised and re-reviewed (`onlyTask`) in a
  planning session, `continue planning`, no longer in the execution session.
- Codex's roles in the flipped assignment: its column mirrors the normal one with sonnet to the sol
  tier and opus to the astra tier, so no reviewer inside the gate's scope runs on the gate's model and
  every gate finding is verified by the other vendor. The spec-compliance reviewer runs on Codex
  `gpt-6-astra` at high and the code-quality reviewer on `gpt-6-sol` at high, side by side; the task
  verifier on `gpt-6-sol` at high, `gpt-6-astra` when a P1 is among the findings; the whole-branch
  verifier on `gpt-6-astra` at high; the seam map on `gpt-6-astra` at medium. A runner on sonnet at
  low effort hands Codex the prompt the Claude agent would have had, in a read-only sandbox (the seam
  map may write only its map), checks that the session ran on the model and effort asked and that
  nothing else changed, and returns Codex's JSON; the row names the Codex model and effort
  (`review:spec · gpt-6-astra high`). Scouts, the profile check, the record steps and the
  disagreements writer are unchanged, and so is the normal assignment.

Migration from 1.0.5: set `skill_version` to `1.0.6`. To take the new defaults, add
`"sol_model": "gpt-6-sol"` to the `codex` block and set `codex.effort.implement` to `medium` and
`codex.effort.spec` and `codex.effort.plan` to `high`; a config without `sol_model` still implements
on `codex.model`. Every workflow launch now passes `root`, and SKILL.md's launch lines carry it.
From 1.0.7 `scripts/migrate-config.ps1` applies these defaults to a 1.0.5 config, keeping any value
the owner set.

## 1.0.5 (2026-09-23)

Opus at medium, a sharper seam map and a progress view that reads on a phone (owner decisions
2026-09-23).

- The implementer rule: every task that writes or changes code runs on opus at medium, documentation
  and scripts on sonnet at medium, and a plan raises one task to opus at high in its Suggested table
  only when it is unusually risky; the fixer keeps the task's model and effort, and the whole-branch
  fixer runs on opus at medium. On Anthropic's FrontierCode chart Opus 5.5 scores slightly higher at
  medium than at high (54.7 against 54.0) at about 70% of the cost.
- The seam map: section (a) lists the files two or more tasks touched, then every file on either side
  of a contract between tasks, even when only one task touched it; section (b) gives each deviation
  from the plan that a task's notes or review rounds record its own entry and names each state
  transition where two contracts meet. A blind check against None Will Rise phase 6 found the branch
  bugs in single-task files on a contract, which the old file section missed.
- The progress view, on the PC `/workflows` view and the iOS app: a task's group title is
  `Task N · <subject> · <percent of the phase done>%`, its weight and share of the phase go to a log
  line, and its labels carry no task number (`review:quality · sonnet high`, `codex:r1`); the profile
  recheck is `profile:recheck`, so every label is unique within its group. A Codex gate row names the
  model that reviews and the effort of that round, not the sonnet agent that drives it:
  `codex:r1 · gpt-6-astra high` in a task, `gate:r1 · gpt-6-astra xhigh` in a plan review. A flipped
  Claude gate keeps its own model.
- An empty `-Frozen` or `-Exclude` list is left out of the profile check and harness commands of both
  workflows instead of being passed as `""`, which PowerShell drops (Task 16's profile check stopped
  on "Missing an argument for parameter 'Frozen'").

Migration from 1.0.4: set `skill_version` to `1.0.5`. Nothing else: a session that watches the journal
reads a task's labels with its group title, since they carry no task number.

## 1.0.4 (2026-09-23)

The focused whole-branch review and no personal rules in the skills (owner decisions 2026-09-23).

- The whole-branch review starts with a seam map: an opus agent at medium effort writes
  `branch-seams.md` in the review folder (the files two tasks touched, the Shared interfaces crossing
  tasks, the task findings deferred, declined or left open, the session acceptance evidence, the task
  gates that stopped without APPROVE) and returns a count per section. The branch gate, Codex in the
  normal assignment and the Claude gate in the flipped one, gets a `-Focus` on that map and still
  reads the full diff. Round 2 runs at `codex.effort.task`; round 1 keeps `codex.effort.branch`.
- The review is skipped when the phase recorded one task, or when the map lists nothing but session
  acceptance evidence: the returned `branch` row says `SKIPPED` with `skipped: <reason>`, the record
  commits `branch-skipped.md` with the seam map, and Close and the owner handoff count it as complete.
- No em-dash rule in the skill: the profile check's em-dash row and its test
  (`profile-check-em-dash.tests.ps1`), the runner's U+2014 check, `checks.em_dash` and the default
  "No em dashes" text rule are gone. `text_rules` stays: a project lists any rule it chooses.
- No co-author trailer: `commit.co_author` and `commit.codex_co_author` left the config contract,
  both workflows and the runner write commits with no `Co-Authored-By` line, and `rb-commit` adds
  none. `plan-shape.md`: plans do not dictate trailers; commits carry none.

Migration from 1.0.3: set `skill_version` to `1.0.4`. `commit.co_author`, `commit.codex_co_author`
and `checks.em_dash` may be deleted; a config that keeps them still passes the checker, and nothing
reads them (`tests/legacy-1.0.3.config.json`).

## 1.0.3 (2026-09-23)

- Phase 0 runs on Fable 5.1 at high effort (owner decision 2026-09-23): the closing line names
  `<model>`, Fable 5.1 for `write the design document` and Opus 5.5 for every other argument. The
  Phase 0 section, `references/lifecycle.md`, `references/planning-protocol.md` and DESIGN.md
  section 15 say so, and the repository README tells a new project to start on Fable 5.1 at high.
- First-time setup's closing line follows the entry routing: `write the design document` whenever
  phase 0 would run (no spec, or a spec with no APPROVE record and no plan), not only when no spec
  exists, so a phase 0 session is never announced on Opus 5.5.

## 1.0.2 (2026-09-23)

Follow-ups from the 1.0.1 build (owner request 2026-09-23).

- Every agent label of both workflows ends with ` · <model> <effort>`, the model (as the `models`
  block resolves it) and the effort the call runs on, so the `/workflows` view shows both. Code and
  sessions that read a label compare the part before it.
- Both workflows keep only the first token of every returned commit, so a fixer, an implementer or a
  record step that returns `<sha> <subject>` no longer fails validation.
- A Codex usage limit switches accounts through the skill's `scripts/codex-account.ps1` (`-List`,
  then `-Use` the stored login not marked live), which saves the live login's refreshed tokens first
  and prints no token; the workflows no longer copy auth files. `-CodexDir` points it at another Codex
  home, and `scripts/tests/codex-account.tests.ps1` tests it on a throwaway one.
- The ad-hoc `/rb-codex-review` script keeps one file stem across rounds (`diff-<base>`,
  `commit-<sha>`, `uncommitted-<HEAD>`), so `-Round 2` finds round 1 in every mode, and `-OutDir`
  may name a folder that does not exist yet.
- `planning-protocol.md` says every plan round lands at `reviews_dir/<plan slug>/plan-round-N.md`.

Migration from 1.0.1: set `skill_version` to `1.0.2`. No config key is added or removed.

## 1.0.1 (2026-09-23)

The flipped-loop fixes found building 1.0 in the flipped assignment, and the Opus 5.5 defaults
(owner decision 2026-09-22).

- A fix concern Codex cannot resolve inside its rules (work outside the repository, a commit, a
  workflow launch) comes back `declined` with the reason, never `blocked`; `blocked` means only that
  Codex could not finish.
- A notes-only or no-change resolution is `declined` with the note in its detail: `fixed` always
  means one implementation commit, and the runner's rejection says so.
- `codex-task.ps1` reads the short later paths of a Files line (`a/b/first.md`, `second.md`) under
  the first path's folder as well as literally; `plan-shape.md` asks for full paths.
- `-Context` and `-Frozen` take one comma-separated string as well as an array, since
  `powershell -File` binds `a.md,b.md` as a single argument.
- `-Resume` sends the unchanged packet and why the last attempt stopped (the job journal's new
  `failure` field); `-Note <file>` adds new information to a resume or a restart.
- `-Restart [-Note <file>]` recovers from a rejected result: it keeps the draft, puts the job's own
  paths back where the job began, and runs the job in a fresh session whose packet quotes the
  failure, the note and the draft. The runner reads the note before the cleanup, so a note inside
  the repository survives it, and the job journal keeps a local note's path and hash
  (`note_files`), so Codex changing the note, even a clean tracked file in the Files list, is
  rejected before anything is staged, on every later recovery too.
- Acceptance only a Claude Code session can run is listed by the implementer (Codex, or Claude in
  the normal assignment) under `Session acceptance:` in `task-NN-notes.md`; the launching session
  runs it in a throwaway clone (after the execution workflow returns, or before the gate with
  `codex-task.ps1`) and commits `task-NN-acceptance.md`, which the gates judge. In both assignments
  the task's reviewers and gates are told that those steps not having run is not a finding; the
  normal task gate hears it through `-Focus`.
- A launch that completes the phase's last task while any task's session acceptance has no
  committed `task-NN-acceptance.md` stops before the whole-branch review, `stoppedAt.stage`
  "session acceptance" naming the tasks; the relaunch after the session commits the files runs that
  review, and its gate is told to read them. The harness applies `-Focus` in task and diff mode too.
- The runner writes every commit: the trailer `commit.codex_co_author`, the subject the task names
  (kept whole, whatever its length) or its own (cut to 70 characters), the body the first notes paragraph that is not a heading. The flipped result shape gains
  `declined`; the packet, the reviewers and the gates are told the trailer and the subject are not
  findings, and `plan-shape.md` says a commit step never dictates a trailer.
- The harness tolerates stderr from `codex --version`.
- The harness reaches its documented exit codes under `$ErrorActionPreference = "Stop"`: 4 when
  Codex fails, writes nothing or writes no verdict (the code the account switch is keyed to), 2 when
  no codex exists. `scripts/tests/codex-review-exit.tests.ps1` asserts them through `powershell -File`.
- First-time setup opens with a fixed line that announces the skill and says the project has no
  config, and a check that passes is silent: a found, signed-in Codex CLI is not reported.
- `plan-shape.md` no longer claims the plan scout stops on a missing item: it lists what a plan must
  carry apart from what the execution workflow and its scripts check for themselves.
- The normal task fixer carries the verifier's answers to the gate's questions into the saved
  response under "## Answers to Codex questions", as the flipped and whole-branch fixers already did.
- `-DryRun` and `-PromptOnly` invoke no Codex at all, not even `codex --version`, and need none on
  the machine.
- `gate-prompt.md` tells the gate to write a pipe inside a table cell as `\|`.
- Both workflows accept `args` as an object or as the same object in a JSON string, so the Skill tool
  can launch them. Every launch example in `SKILL.md` and the execution prompt's Arguments are strict
  JSON (quoted keys, concrete values), so a copied example launches in either form;
  `check-review-loop-records.js` feeds each `SKILL.md` example to its workflow's parser as a string.
- The flipped gate's `usage.csv` row names the exact model id its system prompt states.
- The sessions run on Opus 5.5 at high effort; Fable is an owner option for prose where voice matters.
- The `commit.co_author` default is `Claude Opus 5.5 <noreply@anthropic.com>`.
- The optional `models` block (`opus`, `sonnet`) names the model each Claude tier runs on; both
  workflows apply it to every agent after the config scout.
- The flipped whole-branch gate runs at high, not xhigh.
- `codex.effort` accepts `max` and rejects `ultra` in the checker, the harness and the runner.

Migration from 1.0.0: set `skill_version` to `1.0.1`. No required key is added or removed;
`commit.co_author` stays the project's choice; an absent `models` block means the aliases.

## 1.0.0 (2026-09-22)

First version: the loop from None Will Rise's phase-lifecycle.md, execution-protocol.md and
phase-execution.js as a skill, with the config contract, the config-driven harness and profile check,
the rb-review-loop and rb-phase-execution workflows, and the whole-branch review inside execution.

The flipped assignment: `rb-phase-execution` takes `roles: "flipped"`, which makes Codex the
implementer and the fixer through a runner agent that validates and commits, and an opus agent the
review gate, reading the prompt the harness writes with its new `-PromptOnly` switch.

- Phase 0 and the fuller first-time setup: on a project with no design document,
  `write the design document` runs the brainstorm from `references/brainstorming/` (a verbatim copy
  of superpowers brainstorming 6.3.0) and the spec review loop, and on a written spec with no APPROVE
  record resumes at the review loop without a second brainstorm; first-time setup checks the Codex CLI
  and git, creates the owner notes file and the trail folders, and commits. The optional config key
  `commit.push` (false when the project has no origin remote), the bootstrap verification value, and
  the checker's `empty <key>`, `invalid commit.push` and `bootstrap:` lines and `-Template` mode.
- The optional config key `checks.em_dash.allowed`: the profile check's em-dash row skips added
  lines under those folders or files, so verbatim copies such as `references/brainstorming/` keep
  their sources' em dashes.
- A subject per task in the progress view: `subjectOf(title)` shortens the task heading in the group
  title, the `progress.md` Subject column and the returned table's `ran` rows, while `task.title` and
  `fullTitle` still carry the whole heading for the prompts that quote the task.
