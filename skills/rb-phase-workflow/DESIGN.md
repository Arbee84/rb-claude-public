# rb-phase-workflow: design

Written 2026-09-22 with the owner, from the None Will Rise loop (`docs/superpowers/phase-lifecycle.md`,
`docs/superpowers/execution-protocol.md`, `.claude/workflows/phase-execution.js`, `tools/review/`) as
it stood after phase 6 was planned. Approach A: one user-level skill owns the loop, every project owns
a small config and its own paper trail. Status: design, approved in conversation, not yet built.

## 1. Purpose

The owner runs the same loop in every project: play and write notes, one session plans with Codex as
the second model, the owner answers, one session executes the plan through a workflow, Codex reviews
the whole branch, the owner gets a handoff. Today the loop exists only inside one repository and in
one Claude session's memory. After this design the owner types `/rb-phase-workflow` in any project
and the skill knows the loop, works out which step is next, does it, and ends by saying exactly what
to paste into the next session.

Fixed everywhere: the roles, the gates, the models, the shapes of the documents. Per project: paths,
commands, the product's name and one-paragraph description, language rules, the review excludes.

## 2. Layout

```
~/.claude/skills/rb-phase-workflow/
  SKILL.md                     the loop, the entry step, the four steps, the closing line rule
  VERSION                      one line, bumped on every change that alters a script or a step
  DESIGN.md                    this file
  references/
    lifecycle.md               the loop and the standing rules (from phase-lifecycle.md, generalized)
    execution-protocol.md      roles, per-task steps, resume rules, the whole-branch review
    planning-protocol.md       half A and half B, what each reads, writes and hands over
    plan-shape.md              what a plan must carry for the execution workflow
    config.md                  the per-project config, field by field, with the None Will Rise example
    brainstorming/             a verbatim copy of superpowers brainstorming 6.3.0; phase 0 follows it
  templates/
    planning-handoff.md        half A to half B
    execution-prompt.md        half B to the execution session
    owner-handoff.md           the execution session to the owner
    results.md                 docs/phase-N-results.md skeleton
    config.json                the config skeleton the first run fills in
  scripts/
    codex-review.ps1           the Codex harness, config-driven (from tools/review/codex-review.ps1)
    profile-check.ps1          the mechanical checks, config-driven (from tools/review/profile-check.ps1)
    README.md                  modes, records, mechanics (from tools/review/README.md)

~/.claude/workflows/
  rb-phase-execution.js        the execution workflow (from .claude/workflows/phase-execution.js)
  rb-review-loop.js            the Codex loop over a spec or a plan until APPROVE

<project>/.claude/rb-phase-workflow.json     the project's config
<project>/CLAUDE.md                          one line: this project runs the rb-phase-workflow loop
```

`~/.claude/workflows/` is the user-level workflows folder Claude Code documents: available in every
project, launched by name, shadowed by a project file of the same name. Scripts live there rather
than in the skill folder so a launch needs no path and no `/add-dir`.

`~/.claude/skills/rb-codex-review/` stays as the ad-hoc entry (`/rb-codex-review` on a diff, a commit
or a document): its own script reviews those in any repository, with no config and no plan, and its
phase-loop modes (a task, a plan, a spec, a branch against its plan) call `rb-phase-workflow/scripts/codex-review.ps1`.

## 3. The per-project config

`.claude/rb-phase-workflow.json`, written by the skill's first run in a project (it asks for what it
cannot infer) and read by the skill, both workflows and both scripts. Fields:

| Field | Meaning | None Will Rise value |
|---|---|---|
| `skill_version` | the VERSION the config was written or last migrated under | `1.0.0` |
| `product` | the product's name, used in prompts and text rules | `None Will Rise` |
| `description` | one paragraph for the first line of every Codex prompt; a new project carries a placeholder until phase 0 writes it from the approved spec (section 15) | A tower defense game in Godot 4.7.2, statically typed GDScript under a strict profile with GUT tests, and a Python backend under tools/forge with pytest on SQLite locally and Postgres in CI. |
| `owner_notes` | the owner's notes file | `ideas.md` |
| `spec` | the design document | `docs/superpowers/specs/2026-09-13-game-design.md` |
| `plans_dir` | plans | `docs/superpowers/plans` |
| `reviews_dir` | plan and task review records, one folder per plan slug | `docs/superpowers/reviews/impl` |
| `spec_reviews_dir` | spec review records | `docs/superpowers/reviews/spec` |
| `consults_dir` | Codex consults | `docs/superpowers/reviews` |
| `handoffs_dir` | prompts and handoffs | `docs/superpowers/handoffs` |
| `results` | the per-phase results file pattern, `{N}` for the phase | `docs/phase-{N}-results.md` |
| `phase_pattern` | how a plan or handoff names its phase, `{N}` for the number | `phase-{N}` |
| `verification_commands` | run by every implementer and fixer, in order; a project with no suite yet carries the bootstrap value of section 15 until phase 1's plan replaces it | the import, `test.ps1 -Summary`, the two pytest lines |
| `suite_shape` | what a passing run prints, one sentence | no `SCRIPT ERROR`, the Totals block, forge skips Postgres without the env var |
| `python_root`, `python_allow`, `python` | the Python tree, its import allowlist, the interpreter | `tools/forge`, requests/PIL/pytest/psycopg, `tools/art/.venv/Scripts/python.exe` |
| `exclude` | pathspecs left out of every reviewed diff (the plan and its review folder are always added) | `addons/gut` |
| `checks` | optional profile checks with their roots: `randomness` (`src_root`, `allowed`), `sim_types` (`roots`), `secret_env_prefix` | `src`/`src/sim/rng.gd`; `src/sim`,`src/items`; `NWR` |
| `text_rules` | rules every implementer states | the game is called None Will Rise everywhere; LF endings |
| `commit` | the staging rule, and `push`: false when the project has no `origin` remote, so every push step becomes a no-op that says so; commits carry no trailer (owner decision 2026-09-23, revision in 1.0.4) | `git add <paths> && git commit -F <msg> -- <paths>`; push true |
| `codex` | `model`, the optional `sol_model` (revision in 1.0.6: the model Codex implements on, `model` when absent), `effort` per mode (`spec`, `plan`, `task`, `recheck`, `branch`, each `low` to `max`, never `ultra`), `windows_sandbox`, `auth_accounts` | gpt-6-astra; xhigh/xhigh/high/high/xhigh; unelevated; 1 |
| `models` | `opus` and `sonnet`: the model each Claude tier of the role tables runs on, the alias of the same name when absent; both workflows apply it to every agent after the config scout, so a new Claude model is a config edit | none (the aliases) |

A field the scripts need and the config lacks is an error naming the field, never a silent default,
except `models` and `checks`, which are optional, and `commit.push`, which is optional and true when
absent. `python_root`, `python_allow`, `python` and `exclude` are required to be present and may be
empty; a project with no Python tree and nothing to exclude leaves them so and the checks that need
them are skipped and reported as skipped.

## 4. The entry step

`/rb-phase-workflow [hint]` in any session. The skill:

1. Reads the config; if absent, runs first-time setup: checks the machine and the repository, infers
   what it can from the tree (a spec under `docs/`, a plans folder, a test script), asks the owner for
   the rest one field at a time, writes the config, the owner notes file, the trail folders and the
   CLAUDE.md line, and stops with the closing line for the step the trail now calls for. Section 15
   has the whole of it.
2. Reads the trail, small files only: the plans folder listing, the newest plan's review folder listing
   and its `progress.md`, the handoffs listing, the spec's status line, the spec reviews listing. Never
   a plan body, a review body or a diff.
3. Decides the next step from this table, in order, and announces it in one line ("Phase 7, planning
   half A: the trail shows phase 6 handed off on <date> and no spec revision since.") before doing
   anything. The hint overrides the reading when the two differ, and the skill says so.
   `start the first phase` means half A; if the trail already has a handoff for phase N, the
   announcement says so and half A runs for N+1 anyway. A hint never runs the wrong phase.

| Trail | Next step |
|---|---|
| no file at `config.spec`, or the spec exists with no APPROVE record in `config.spec_reviews_dir` and no plan in `config.plans_dir` | phase 0 (section 15): the brainstorm when the file is absent, otherwise resume at the spec review loop |
| the spec has an APPROVE record and `config.handoffs_dir` holds no handoff of any kind | phase 1, planning half A (step 1) |
| newest plan has an execution prompt, its review folder has no `progress.md` | execute (step 4) |
| `progress.md` lacks a row for some task | execute, resumed (step 4) |
| every task has a row, no `diff-*-round-*.md` and no `branch-skipped.md` in the folder | close (step 4's tail: whole-branch review, push, handoff) |
| whole-branch record exists, no owner handoff for that phase | close, handoff only |
| owner handoff exists for phase N, no spec review APPROVE committed after it | plan N+1, half A (step 1) |
| spec APPROVE after the handoff, no planning handoff for N+1 | half A again, to write its handoff (a cut-off session) |
| planning handoff for N+1, no plan APPROVE | plan N+1, half B (step 2) |
| plan APPROVE, no execution prompt | half B, to write the prompt |
| execution prompt, owner decisions still marked pending in the plan | the owner (step 3), then execute |

A row that names a plan, an execution prompt, a results file or an owner handoff does not match when
the trail has none of them, so the first two rows are the whole of an empty trail. With no owner
handoff yet the phase is 1, and phase 0 is the only step that runs before a phase exists. The hint
never skips the first two rows: on a project with no approved spec, `start the first phase` and
`start the next phase` both still mean phase 0, and the skill says so.

4. Runs the step. Every step ends with the closing line of section 5.

## 5. The closing line

Every step, including a cut-off recovery and first-time setup, ends with this block and nothing after it:

```
Completed: <the step taken and the reason from the trail>; <what this session finished, with the commits>.
Next: <who>.
<if the next actor is a session> Open a fresh session on <model> at <effort> effort in <repo path> and paste:
    /rb-phase-workflow <argument>
<if the next actor is the owner> <the owner steps, one line each; then the paste line for after them>
```

The arguments are fixed strings so the owner never has to compose them: `write the design document`
(phase 0, section 15), `start the first phase` (phase 1, half A, on a project whose trail has no
handoff yet), `start the next phase` (half A for every later phase), `continue planning` (half B),
`run the execution workflow for the next phase` (step 4), `close the phase` (the tail of step 4 on
its own). The execution argument carries the word
"workflow" because the Workflow tool accepts a launch only from words the owner typed; the skill
never rephrases it. `start the first phase` and `start the next phase` run the same step and differ
only in what the owner reads. The model and the effort follow the argument (owner decision
2026-09-23, revision in 1.0.6): Fable 5.1 at high for phase 0, Opus 5.5 at high for planning, Opus
5.5 at medium for the execution launch and the phase close.

## 6. The steps

### Step 1: planning half A (Opus 5.5, high)

Reads: the owner notes, the previous phase's results and owner handoff, the spec, the lifecycle
reference. Does: handles every undecided owner-notes bullet (a Codex consult where a second opinion
is worth it, recorded verbatim under `consults_dir`; a decision line only where the owner already
decided; otherwise a recommendation or a plan question); writes the spec revision (previous phases'
spec proposals folded in, the status line bumped, the decisions section extended); runs
`rb-review-loop` with `kind: "spec"` until APPROVE; writes the planning handoff
(`handoffs_dir/<date>-phase-N-planning-handoff.md` from the template: the decisions taken, the
consult paths, the spec revision number and its APPROVE record, the questions for the owner, the
questions half B must settle); commits each piece as it goes; pushes when `config.commit.push`.
Closing line: next is half B.

Half A never writes a decision line the owner did not give; a question only the owner can answer is a
pause or a line in the handoff.

On phase 1 the previous phase does not exist: there is no results file and no owner handoff, and half
A says so and reads the owner notes and the spec alone. It runs the spec loop only when it changed the
spec; when it changed nothing and the current revision already carries an APPROVE record, it names
that record in the handoff and goes straight on, so the same revision is never reviewed twice.

### Step 2: planning half B (Opus 5.5, high, fresh session)

Reads: the planning handoff, the spec's changed sections it names, the plan-shape reference, the
previous plan's head through its model table as the format example. Does: writes the plan (skeleton
and Shared interfaces by the session; task groups drafted by opus agents in parallel from a common
brief; an opus consistency pass; a mechanical check for placeholders and step numbering);
runs `rb-review-loop` with `kind: "plan"` until APPROVE; writes the execution prompt from the
template; commits, and pushes when `config.commit.push`. Closing line: next is the owner when the plan has open questions with
defaults the owner may want to change, else the execution session.

Half A and half B may run in one session when half A ends with the session's context under 150k
tokens; half A's closing line then says `continue planning` may be typed in the same session, and the
owner chooses.

### Step 3: the owner

Decision lines into the owner notes and the plan's open questions. An answer that changes a task is a
revision of that task before it is dispatched, and planning work (revision in 1.0.6): the execution
session launches nothing and sends the owner to `continue planning`, whose session edits that task's
text itself (judgement work, so the session and not an agent), commits it, and runs `rb-review-loop`
on the plan with `onlyTask` set (one round, the changed task named); then the execution session
launches.

### Step 4: execution (Opus 5.5, medium, fresh session)

Reads: the execution prompt, the execution-protocol reference, the config. Does: notes
`git rev-parse HEAD` as the phase base; launches `rb-phase-execution` with the prompt's arguments;
watches the journal's first labels; reads the returned table; pushes and confirms CI when
`config.commit.push`, and says "no push: this project has no origin remote" when it is false; writes the owner
handoff from the template; gives the final report. The whole-branch review runs inside the workflow as
its last step, so the session does not run it by hand. Closing line: next is the owner (play the
build, answer the owner steps, write notes), then `start the next phase`.

## 7. The workflows

### rb-phase-execution.js

The current script with these changes:

- A config scout (sonnet, low) is the first agent: it reads `.claude/rb-phase-workflow.json` and
  returns it as an object; every path, command and rule the script used to hard-code comes from it.
  Workflow scripts orchestrate agents and do not read files themselves.
- The five command-and-copy roles are pinned to sonnet at low effort (done in the repo on 2026-09-22).
- The repository root is pinned (owner decision 2026-09-23, revision in 1.0.6): the launching session
  passes `root`, the repository it was opened in; the config scout confirms git sees it as a top
  level; every agent prompt starts with it and the rule to work only inside it (absolute paths,
  `git -C`, never `cd` outside a subshell); the scripts get `-Root`. An agent starts in the session's
  directory, and a session that had changed into another repository sent Task 17's first run there.
- The implementer's model (owner decision 2026-09-25, revision in 1.0.9): every task on opus at
  medium, documentation and scripts included, opus at high only for a task the plan raises in its
  Suggested table as unusually risky; the fixer keeps the task's model and effort. From 1.0.5 to
  1.0.8 documentation and scripts ran on sonnet at medium; the fixer's inheritance made one sonnet
  choice cost three sonnet fix rounds (phase 6b task 3 of None Will Rise, 2026-09-25). On Anthropic's FrontierCode chart Opus 5.5 scores slightly higher at medium than
  at high (54.7 against 54.0) at about 70% of the cost.
- The harness and the profile check are called at
  `$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/`.
- After the last task's record: the whole-branch review, focused on the seams between tasks (owner
  decision 2026-09-23, revision in 1.0.4). A seam mapper (opus, medium, read-only) writes
  `branch-seams.md`: the files two or more tasks touched and then every file on either side of a
  contract between tasks (revision in 1.0.5), the Shared interfaces one task produces and another
  consumes with each deviation from the plan and each state transition where two contracts meet, the
  task findings deferred, declined or left open, the session acceptance
  evidence, and the tasks whose gate stopped at round 2 without APPROVE. A phase that recorded one
  task, or whose map has nothing but evidence, skips the review and records `branch-skipped.md`, which
  Close and the handoff count as complete; an acceptance reader (sonnet, low) then lists every FAIL
  in the session acceptance evidence, and the skipped row's note carries each to the handoff as an
  open item; `branch-skipped.md` records that whole note, so a handoff-only Close in a fresh session
  still lists each FAIL. Otherwise the gate (sonnet, low) runs the harness in diff
  mode over the phase base with a `-Focus` on the map (the full diff stays the gate's to read), round
  1 at the config's `branch` effort and round 2, which checks the fixes, at its `task` effort;
  verifier (opus, high); fixer (opus, medium, one commit per concern, a failing-first test each);
  response file; two rounds at most; unresolved to `open-disagreements.md` under "## Whole branch,
  <id>"; record commit "Record the whole-branch Codex review of <phase>". Why: round 1 found 4 to 6
  P1s per phase after every task gate approved, mostly on seams, and only repeated the task gate on
  one-task ranges. The phase base is an argument (`phaseBase`), defaulting to the `base` of
  `progress.md`'s first row.
- The returned table gains the whole-branch rows and the skill version; every `progress.md` row carries
  `skill vX.Y.Z`.
- A subject per task in the progress view (the owner's call of 2026-09-22: "right now the GUI just
  says 'task 2'. I'd rather see something like 'task 2: extending the forge menu'"). A deterministic
  `subjectOf(title)` takes the task heading up to its first `:`, `;`, `,` or `(`, then at most the
  first six words, trimmed; that subject is in the task's group title in the progress view in both
  assignments, its `Subject` cell in `progress.md` and its `title` in the returned table, while the
  whole heading stays on `task.title` for the prompts that quote the task. Plans written from now on
  lead each heading with that subject and put the rest after a colon.
- A progress view that reads on a phone (owner request 2026-09-23, revision in 1.0.5; the `/workflows`
  view on the PC and the iOS app render the same labels, group titles and log lines). A task's group
  title is `Task N · <subject> · <percent of the phase done>%`, and the task's weight and share of the
  phase go to a log line when it starts. A task's labels carry no task number, since the group title
  does, and each is unique within its group (`review:quality · sonnet high`, `codex:r1`). A Codex
  gate's label names the model that reviews and the effort of that round (`codex:r1 · gpt-6-astra
  high`), not the sonnet agent that drives the call; only a flipped Claude gate keeps its own model.
- An empty list argument (`-Frozen`, `-Exclude`) is left out of a script's command line (revision in
  1.0.5): passed as `""`, PowerShell drops it and the flag before it fails with "Missing an argument
  for parameter", which stopped Task 16's profile check.
- `dryRun: true` runs every review agent with the harness's `-DryRun` (no Codex call, a `DRYRUN`
  verdict that counts as APPROVE for branching) and never pushes; the implementer and the fixer still
  commit, so the whole chain including the record steps runs end to end. It is for testing the chain
  without Codex on a fixture repository, never for real work on a phase.

Everything else (arguments, resume rules, guards, shapes) is unchanged; the resume rules move into
`references/execution-protocol.md` word for word. A per-call `effort` on `agent()` is not documented
for workflow scripts; the scripts keep passing it, and every prompt also states the effort in words,
so the option is at worst advisory.

### rb-review-loop.js

Arguments: `kind` (`spec` or `plan`), `path`, `spec` (for a plan; default the config's), `maxRounds`
(default 6 for a plan, 4 for a spec), `effort` (default the config's for the kind), `exclude`,
`dryRun`, `phase` (the name used in commit messages), `onlyTask` (a plan re-review after an owner
answer: one round, the changed task named in the prompt).

Per round: gate (sonnet, low) runs the harness for the kind and round and returns the verdict and the
findings rows; on APPROVE the loop records and stops. Verifier (opus, medium; revision in 1.0.6) checks every finding
against the document and the code it cites and returns confirmed or declined with evidence; a finding
that needs a decision only the owner can make is returned as `needsOwner` and stops the loop after
the record. Fixer (opus, medium) edits the document for the confirmed findings, writes the response
file (one row per id: fixed, declined with the verifier's reason, or the owner's question), and
commits in the established three-commit shape (record the review; answer the review; record the
response). Round N+1 follows. The loop returns one row per round (round, verdict, findings, fixed,
declined, needsOwner, commits) and the final state.

The session that launched it reads the table only. A `needsOwner` row ends the session's step with a
closing line addressed to the owner.

The review folder and the stem are the script's (revision in 1.0.6): `spec_reviews_dir` and the spec
file's name, or `reviews_dir/<the plan file's name>` and `plan`, computed from the config's raw values
and the document's path as the harness computes its own output folder; a rounds scout (sonnet, low)
counts the recorded rounds there and nowhere else. A config scout that composed the folder once wrote
it with a stray suffix, found no rounds, and its round 1 overwrote the recorded one; the harness now
also refuses to run a round whose `.sha` exists.

## 8. The scripts

`codex-review.ps1` takes `-Config <path>` (default `.claude/rb-phase-workflow.json` under the git
root) and reads from it the spec path, the output folders, the product name and description for the
prompt's first paragraph, the Codex model, efforts, sandbox mode and account count. Modes, rounds,
records, the `.sha` files, `usage.csv`, the fail-closed rule and the prompt bodies are unchanged.
Acceptance: on None Will Rise, `-DryRun` output for task, plan, spec and diff mode is byte-identical
to the repo harness's `-DryRun` output for the same arguments.

Both take `-Root <repository>` (revision in 1.0.6): the repository they work on and the base of a
relative `-Config`, the git root of the current directory when absent; the workflows pass the pinned
root.

`profile-check.ps1` takes `-Config` too and reads the Python root, allowlist, interpreter, excludes,
the secret env prefix and the optional `checks` block; a check whose block is absent is skipped and
listed as skipped in the report. Acceptance: on None Will Rise, the report for a finished task's base
equals the committed `task-NN-profile.md` for that task.

First-time setup and phase 0 add no script of their own; they are steps of SKILL.md. They lean on
three small test scripts that ship with the skill: `tests/check-config.ps1` lists the required keys a
config lacks or leaves empty, recognizes the bootstrap verification value of section 15 and says so,
and accepts the optional keys empty; `tests/check-brainstorming-copy.ps1` proves the skill's
`references/brainstorming/` still matches the repository's copy file for file; and
`tests/check-subject.js` proves the execution workflow's `subjectOf` on a long heading and a short one.

## 9. Versioning and drift

`VERSION` in the skill; the harness prints it in its first line; the execution workflow stamps it in
`progress.md`; the config records the version it was set up under. When the skill's version is ahead
of the config's, the entry step migrates the config before doing anything else: `scripts/migrate-config.ps1`
applies `templates/migrations.json` (the template defaults each version changed and the keys it
added), moving a key still at its old default and keeping every value the owner set, and the session
tells the owner what it printed and commits the config alone (1.0.7; before it the session read
`CHANGELOG.md` and migrated by hand, which could leave a project on old defaults). A change to a script or a step bumps the version.

## 10. Migrating None Will Rise

After phase 6 has been executed on the repo's current copies (the owner's call of 2026-09-22):

1. Write `.claude/rb-phase-workflow.json` from the table in section 3.
2. Delete `.claude/workflows/phase-execution.js` (the user-level `rb-phase-execution` takes over),
   `tools/review/codex-review.ps1` and `tools/review/profile-check.ps1`; `tools/review/README.md`
   becomes a pointer to the skill's scripts README.
3. `docs/superpowers/phase-lifecycle.md` and `execution-protocol.md` become one-paragraph pointers to
   the skill's references, with the note that their history is in git.
4. `CLAUDE.md`'s "How work happens here" section becomes the one line of section 2.
5. The memory notes that describe the loop are replaced by one note: this project runs
   `rb-phase-workflow`; conventions live in the config and the skill.

Phase 7 is the first phase run entirely from the skill.

## 11. Testing before phase 7

- `node --check` on both workflow scripts.
- The two acceptance comparisons of section 8, run on None Will Rise.
- `rb-review-loop` with `dryRun: true` on the phase 6 plan: the chain runs, the table comes back, no
  Codex call, no commit.
- One live round of `rb-review-loop` on the approved phase 6 plan: expected APPROVE in one round,
  which proves the gate, the record commit and the table with a real Codex call.
- `rb-phase-execution` with `dryRun: true` against a fixture repository under the skill
  (`tests/fixture/`: one two-task plan, a trivial test command, no Codex): every stage runs in order,
  the guards fire on a second launch, the whole-branch step runs, the table has the expected rows.
- First-time setup on an empty scratch repository with one commit and no remote: the machine and git
  checks pass, the owner notes file, the trail folders with their `.gitkeep` files, the config (with
  the bootstrap verification value, the description placeholder and `commit.push: false`) and the
  CLAUDE.md line are written and committed, nothing is pushed, and the closing line names
  `write the design document`.
- The entry step on that repository announces phase 0; on a copy of it with an approved spec and an
  empty handoffs folder it announces phase 1, planning half A.
- `check-config.ps1` on a bootstrap config: `complete`, with the bootstrap line. On the same config
  with `spec` emptied: `empty spec`, exit 1.

## 12. Out of scope

Changing the roles, the gates or the two-round rule; any change to how None Will Rise's phase 6 runs;
configs for other projects (each is written by the skill's first run there); renaming the game's own
documents.

## 13. The skills on every machine

Claude Code does not sync personal skills or workflows between machines (the `synced` folder is the
one-way download of skills enabled on the claude.ai account). The owner's own skills and workflows
therefore live in a private git repository, `github.com/Arbee84/rb-claude`, cloned to
`~/Dev/rb-claude` on each machine:

```
rb-claude/
  skills/rb-phase-workflow/, rb-codex-review/, rb-commit/, rb-home-server/,
         rb-parallel-agents/, rb-subagent-modelpicker/
  workflows/rb-phase-execution.js, rb-review-loop.js
  docs/references/  verbatim copies of documents the skills need but the clone does not otherwise
                    hold: workflow-authoring.md, brainstorming/
  install.ps1     one directory junction per skill folder into ~/.claude/skills, and one for
                  ~/.claude/workflows; refuses to replace a real folder; idempotent; -Check lists
  README.md
```

Every machine also has the Codex CLI (the ChatGPT VS Code extension's `codex.exe`) signed in to the
owner's account, because every gate in the loop is a Codex call. First-time setup checks for it
before it writes anything and stops with one line when it is missing or signed out.

The real folders are in the clone and `~/.claude` holds junctions, so every path Claude Code and
`settings.json` know stays valid. A plugin was considered and set aside: it would namespace the
commands under the plugin name and a private-repo plugin needs a credential workaround for its
background updates. The global `CLAUDE.md` in the home folder and `~/.claude/rules/` are not in the
repo unless the owner asks.

## 14. The flipped assignment (Codex implements, Claude reviews)

Decided 2026-09-22 after the consult `docs/consults/2026-09-22-model-roles-codex-consult.md`.
Implementation costs far more than review (a Codex task round is a median 515k input tokens at 88%
cached and two minutes; an implementation is dozens of Claude turns), and the two subscriptions empty
at different times, so the roles can flip while the rule holds that the gate is a different model from
every writer in its scope.

- **Chosen per launch, by the owner, without a question.** The Execute step passes the execution
  prompt's `roles: "normal" | "flipped"` to `rb-phase-execution`; the owner flips it in the instruction
  that starts the step or in the prompt. Until 1.0.7 the step asked with `AskUserQuestion` before every
  launch, and on 2026-09-25 a relaunch after a stop sat waiting for that answer; since 1.0.8 the
  Execute step asks nothing (owner decision 2026-09-25). The assignment holds through a task's fixes and
  is written into its `progress.md` row.
- **Flipped roles**, from the consult's matrix: implementer and fixer Codex (gpt-6-sol, the config's
  `codex.sol_model`, revision in 1.0.6; effort `codex.effort.implement`, default medium, high for a
  task the plan raises); gate opus high, the whole branch included. The reviewers, the verifiers and
  the seam map mirror the normal assignment with sonnet to Codex's sol tier and opus to its astra tier
  (owner decision 2026-09-23, revision in 1.0.6), so no reviewer inside the gate's scope runs on the
  gate's model and every gate finding is verified by the other vendor: spec-compliance reviewer
  Codex astra high; code-quality reviewer Codex sol high; verifier Codex sol high, astra high when a
  P1 is among the findings; whole-branch verifier Codex astra high; seam map Codex astra medium. Each
  runs as one `codex exec` driven by a runner (sonnet, low) that hands it the prompt the Claude agent
  of the role would have had, in a read-only sandbox (the seam map may write only its map), checks
  the session's model and effort and that nothing else changed, and returns Codex's JSON. Scouts,
  profile check, record and the disagreements writer unchanged.
- **Codex as implementer.** One fresh `codex exec` per task and per fix, `--sandbox workspace-write`,
  `approval_policy never`, `--output-schema` with the result shape below, the task packet on stdin
  (the same text the Claude implementer prompt carries: the task, the Shared interfaces, the Global
  Constraints, the carry-overs, the verification commands, the frozen paths, the commit rules, the base
  sha). Codex edits and runs the suites; it does not commit (its sandbox protects `.git`). A runner
  agent (sonnet, low) validates and commits: `git status` shows only paths inside the task's files or
  its declared `unexpected_paths` with reasons; the verification commands rerun green; the commit is
  `git add <changed_paths> && git commit -F <msg> -- <changed_paths>`, with no trailer (revision in
  1.0.4). Any check that fails stops the task as `blocked` with the tree preserved; a session id is
  kept so an interrupted task resumes that exact session.
- **Result shape** returned by Codex and completed by the runner:
  `{ status: "ready" | "blocked" | "interrupted", session_id, changed_paths, unexpected_paths,
  checks: [{ id, exit, passed, failed, skipped }], deviations, blockers, notes, summary }`.
- **The Claude gate.** The harness gains `-PromptOnly <file>`: it builds exactly the prompt it would send
  to Codex and writes it to the file instead. The flipped gate agent (opus) reads that file, reviews
  under the same severity definitions and the same fixed markdown, and writes `task-NN-round-N.md`,
  the `.sha` file and a `usage.csv` row with the exact model id the agent's system prompt states (`claude-opus-5-5` today), so every later step (verifier,
  fixer, response, record) is unchanged. The verifier establishes trigger reachability on its own;
  agreement between two Claude models is not evidence, and from 1.0.6 the verifier is Codex.
- **Effort changes from the consult**, in both directions: end-to-end wiring rises from medium to high;
  everything else stays.
- **Not in this version:** automatic routing from a remaining-window estimate, mixed assignments
  inside one launch, metering. The consult's admission rule (allowance at least 1.5 times the task's
  estimated cost plus the branch-review reserve) is the design for a later version.

## 15. A new project: phase 0 and first-time setup

Decided 2026-09-22, after the owner asked what happens on a repository where nothing of the loop
exists yet. Sections 1 to 14 assume the design document is already written; nothing in the loop
writes it. Phase 0 is that missing step, and first-time setup grows from "write the config" into
"make the project able to run the loop at all". Both ship in 1.0.0.

Phase 0 runs on Fable 5.1 at high effort, and the closing line that leads to it names Fable (the
owner's decision of 2026-09-23, revision in 1.0.3): the brainstorm is open-ended design judgement
from nothing, where the broadest model pays. Planning runs on Opus 5.5 at high effort, the execution
launch and the phase close on Opus 5.5 at medium (revision in 1.0.6).

### The brainstorming procedure

Phase 0's conversation is the superpowers brainstorming skill, version 6.3.0, copied verbatim into
`references/brainstorming/` (SKILL.md, `visual-companion.md`, `spec-document-reviewer-prompt.md` and
`scripts/`) from `~/.claude/plugins/cache/claude-plugins-official/superpowers/6.3.0/skills/brainstorming/`,
with a two-line header on SKILL.md naming the source, the version and the date, the same way
`docs/references/workflow-authoring.md` in the rb-claude repository notes its copy. The copy keeps its
own text and its own internal paths; a machine without the plugin still has the
procedure. Refresh it when the plugin's version changes.

Phase 0 follows that copy's architectural path and adapts it in five places, all of them in the
skill's own step and none of them an edit to the copy:

- The spec goes to `config.spec`, not to the copy's default `docs/superpowers/specs/<date>-<topic>-design.md`.
  On a new project setup has already set `config.spec` to a path of that shape.
- The copy's own paths (`skills/brainstorming/visual-companion.md` and `scripts/`) mean the copy's
  folder, `references/brainstorming/`.
- After the spec is written, phase 0 adds the conventions the rest of the loop reads: the status line
  with a revision number, which the entry step reads, and the decisions section, which half A extends.
- The copy's "user reviews the written spec" gate becomes `rb-review-loop` with `kind: "spec"` until
  APPROVE, followed by the owner's read of the approved file. The gate is unchanged: Codex is still
  the second model on the spec before anything is built on it.
- The copy's last checklist item, invoking the writing-plans skill, is dropped. Half B writes the
  plan later in this loop, under `references/plan-shape.md`, and phase 0 never writes one.

### What phase 0 does

1. The brainstorm, as above, ending in a design document at `config.spec`. It opens with a title
   line, then `Status: revision 1, <date> (written by phase 0 from the owner's brainstorm)`, and it
   ends with a numbered `Decisions` section: a table of `#`, decision, date and whether the owner
   fixed it or it is still a starting value. Half A extends that table from phase 1 on.
2. `config.description` from the approved spec, one paragraph, committed with the config. Setup wrote
   a placeholder there because the description is the first line of every Codex prompt and nothing
   could fill it before the brainstorm; phase 0 writes it as soon as the spec exists, so the spec's
   own review loop already runs with the real description, and rewrites it after APPROVE if the
   approved spec says something different.
3. `rb-review-loop` with `kind: "spec"` until APPROVE, then the status line names the APPROVE record.
4. The closing line: `start the first phase`.

**Phase 0 does not write the phase 1 planning handoff** (the owner's call of 2026-09-22). Half A for
phase 1 runs normally instead, for three reasons: the planning handoff is half A's own output and
lists the consults, the decision lines and the owner questions that only half A produces, so writing
a stub of it would skip the consult step forever on a new project; every phase then starts at the
same place, so there is one path through the loop and no special case in half B; and the closing line
stays one of the fixed arguments. Half A tolerates the missing previous phase as section 6 says.

### First-time setup

In order, stopping at the first check that fails, and writing nothing before the first two pass:

1. **The machine.** The Codex CLI is present and signed in (section 13). Missing or signed out is a
   stop with one line saying which and what to do.
2. **Git.** The folder is a git repository, or a stop. A repository with no commit at all is not a
   stop: setup says so and its own files become the first commit. Then `origin`: when there is no
   remote, setup asks the owner whether to add one now; a decline writes `commit.push: false` and
   every push step in both workflows and in SKILL.md becomes the line "no push: this project has no
   origin remote". Absent, `commit.push` is true, which is what every existing config means.
3. **The config**, copied from `templates/config.json` and filled: `product` asked with the
   repository folder name as the default; `description` the placeholder phase 0 replaces; `spec`,
   the five trail folders, `results` and `phase_pattern` asked one at a time with the defaults of the
   None Will Rise layout; `owner_notes` with the default `ideas.md`; `text_rules` asked with the
   default of the product's name everywhere and LF endings; `verification_commands` and
   `suite_shape` the bootstrap value below, not asked;
   `python_root`, `python_allow`, `python`, `exclude`, `checks` and `models` left empty, with one
   line saying so.
4. **The files.** `config.owner_notes` created with the single line `# Notes` when it does not exist.
   Each distinct folder of `plans_dir`, `reviews_dir`, `spec_reviews_dir`, `consults_dir`,
   `handoffs_dir`, the folder of the `results` pattern and the folder of `spec` created when absent,
   each with an empty `.gitkeep`, so the trail's shape is in git from the first commit.
5. **The check**, `tests/check-config.ps1`, which must print `complete`.
6. **CLAUDE.md**, the one line of section 2, appended or created.
7. **The commit** of exactly those files, and the push when `config.commit.push`.
8. The closing line: `write the design document` whenever the entry table would pick phase 0 (no
   spec, or a spec with no APPROVE record and no plan), so that session opens on Fable 5.1;
   otherwise `start the first phase` if the trail has no handoff, and `start the next phase` when it
   has one.

### The bootstrap verification value

A new project has no suite, and `verification_commands` is run by every implementer, every fixer and
the Codex runner before a task may finish. Round 1's finding F01 met the same problem in this
repository's own config, where the configured commands named workflow files that later tasks create,
and solved it by configuring one command that already works and letting the tasks that build the
suite append to it. A new project takes the same shape, with the one command that works before
anything is built:

```
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-Content .claude/rb-phase-workflow.json -Raw | ConvertFrom-Json | Out-Null"
```

with `suite_shape` "The bootstrap config parse exits 0". `check-config.ps1` recognizes exactly that
one-command list, prints one `bootstrap:` line and still exits 0, so a bootstrap config is complete
and not a fault. Phase 1's plan replaces both keys: half B writes into it a task whose steps set
`verification_commands` and `suite_shape` to the suite that phase builds and commit the config, the
way F01 had Tasks 5 and 6 append their own checks.
