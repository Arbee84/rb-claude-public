---
name: rb-phase-workflow
description: The owner's phase loop for any project. Use when the owner says "start the first phase", "start the next phase", "continue planning", "run the execution workflow", "close the phase", or invokes /rb-phase-workflow. Works out which step is next from the project's paper trail, does it, and ends by saying exactly what to paste into the next session.
---

# rb-phase-workflow

One loop, every project: the owner plays and writes notes, one session plans half A (the spec, with
Codex), one plans half B (the plan, with Codex), the owner answers, one session executes through the
`rb-phase-execution` workflow, which ends with the whole-branch review; the owner gets a handoff.
The loop, the roles and the models are fixed and live in `references/`; everything project-specific
is `.claude/rb-phase-workflow.json` (`references/config.md`).

Announce "Using rb-phase-workflow" and do the entry step before anything else.

The step taken and its reason from the trail are always stated in the closing block's `Completed:`
line: that is the binding record of the routing (owner decision 2026-09-24). The owner also asks to
see it early: the entry step ends with one line that starts "Next step:" and names the phase, the
step and the reason from the trail (entry step 3). Write that line, as a message of its own, before reading the
step's references and before any edit, commit, question to the owner or launch for that step. Entry
steps 1 and 2 come before it and keep their own actions: the config check, its repair questions and
writes, the migration and its commit, and the trail read. With no config, the line is "Next step:
first-time setup", written before setup's first check.

Paths under `references/`, `templates/` and `tests/`, plus `VERSION`, `CHANGELOG.md` and `DESIGN.md`,
are relative to this installed skill, not the project. In PowerShell, `SKILL_DIR` is
`$env:USERPROFILE/.claude/skills/rb-phase-workflow`; use forward slashes in Git Bash too.
Config paths are relative to the project's git root. Run the config check from that root with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/tests/check-config.ps1" -Config .claude/rb-phase-workflow.json
```

## The entry step

1. Read `.claude/rb-phase-workflow.json`. Absent: run First-time setup below and stop.
   Present: run `tests/check-config.ps1 -Config .claude/rb-phase-workflow.json`; every `missing <key>`
   or `empty <key>` line is asked about one at a time and written before going on, and a line
   beginning `bootstrap:` is information, not a fault. Recheck until it exits 0; an unreadable or
   invalid config must be repaired before proceeding. If `skill_version` is behind `VERSION`, the
   config migrates itself, with no owner step and no question (1.0.7). From the root run
   `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/migrate-config.ps1" -Config .claude/rb-phase-workflow.json`:
   it moves every key still at an old template default to the new one, keeps every value the owner
   set, adds the new keys and sets `skill_version`, one printed line each. Tell the owner those lines
   in one short paragraph, commit the config alone by its explicit path per `config.commit.staging`
   with the message "Migrate the rb-phase-workflow config to <VERSION>", push only when
   `config.commit.push` allows it (the push rule below), then go on. An exit 1 (an unreadable config,
   or a `skill_version` newer than `VERSION`) is reported and stops the session.
2. Read the trail with one command, `powershell -NoProfile -ExecutionPolicy Bypass -File
   "$SKILL_DIR/scripts/trail.ps1" -Root "<the repository root>"`: it prints the listing of
   `config.plans_dir`; the newest plan's folder under `config.reviews_dir` and its committed
   `progress.md`; the listing of `config.handoffs_dir`; the spec's status line; the listing of
   `config.spec_reviews_dir`; the last commits; and last a NEXT line, which step 3 obeys at once.
   Read more only when the table cannot be decided from that. Never a plan body, a review body or a diff; an
   Explore agent (sonnet) locates a line when one is needed. Ask it for task numbers, Pending
   questions or approval metadata when routing needs them, returning only those facts. Use committed
   HEAD progress rows to decide which tasks are done; read columns by header name, never position.
   Use commit order to establish whether an APPROVE was committed after the owner handoff.
3. Decide the next step from the table and announce it in one line before doing anything, for
   example "Next step: phase 7, planning half A: the trail shows phase 6 handed off on 2026-09-30
   and no spec revision since." The announcement is a message of its own, written as soon as the trail is read
   and before any other tool call: reading the step's reference files, editing or launching
   anything all come after it. A hint in the owner's words overrides the table; say so when they differ.
   A hint selects a step, never the wrong phase.

| Hint | Next step |
|---|---|
| `start the first phase` | Half A: phase 1 with no handoff; with a handoff for phase N already in the trail, say so in the one-line announcement and run half A for N+1 anyway |
| `start the next phase` | Half A for the phase the trail calls for |

| Trail | Next step |
|---|---|
| no file at `config.spec`, or the spec exists with no APPROVE record in `config.spec_reviews_dir` and no plan in `config.plans_dir` | Phase 0: the brainstorm when the file is absent, otherwise resume at the spec review loop |
| the spec has an APPROVE record and `config.handoffs_dir` holds no handoff of any kind | Phase 1, planning half A |
| newest plan has an execution prompt, its review folder has no `progress.md` | Execute |
| `progress.md` lacks a row for some task | Execute, resumed |
| every task has a row, no `diff-*-round-*.md` and no `branch-skipped.md` in the folder | Close: the whole-branch review is missing (a run that stopped before it); run `rb-phase-execution` with `tasks: []` and `phaseBase`, which performs the branch review alone, then push, handoff |
| whole-branch record exists, no owner handoff for that phase | Close: push, handoff |
| owner handoff exists for phase N, no spec APPROVE committed after it | Plan N+1, half A |
| spec APPROVE after the handoff, no planning handoff for N+1 | Half A, its handoff only |
| planning handoff for N+1, no plan APPROVE | Plan N+1, half B |
| plan APPROVE, no execution prompt | Half B, the prompt only |
| execution prompt, decisions still marked Pending in the plan's Open questions | The owner, then Execute |

   Apply the Pending-decisions row before launching execution. A completed phase's owner handoff
   takes precedence over its older execution artifacts. With no handoff, planning starts at phase 1.
   An uncommitted or incomplete branch review file is not a whole-branch record: resume Close's
   branch-only workflow before push or handoff. Never treat a stopped run as successful completion.

   A row that names a plan, an execution prompt, a results file or an owner handoff does not match
   when the trail has none of them, so the first two rows are the whole of an empty trail. A hint
   never skips the first two rows: with no approved spec, `start the first phase` and
   `start the next phase` both still mean Phase 0, and say so.

4. Do the step (below). End with the closing line.

## The closing line

Every step, including First-time setup and a resumed step, ends with this block and nothing after it:

    Completed: <the step taken and the reason from the trail>; <one line, with the commits>.
    Next: <who>.
    Open a fresh session on <model> at <effort> effort in <repo path> and paste:
        /rb-phase-workflow <argument>

`<model>` and `<effort>` follow the argument (owner decision 2026-09-23, 1.0.6): Fable 5.1 at high
for `write the design document` (phase 0's brainstorm is open-ended design judgement and prose, where
the broadest model pays); Opus 5.5 at high for `start the first phase`, `start the next phase` and
`continue planning`, the planning sessions; Opus 5.5 at medium for
`run the execution workflow for the next phase` and `close the phase`, whose session launches a
workflow, watches it and writes the handoff while the workflow's agents carry their own models.

Arguments, never rephrased: `write the design document` (Phase 0),
`start the first phase` (phase 1, half A, when the trail has no handoff),
`start the next phase` (half A for every later phase), `continue planning` (half B),
`run the execution workflow for the next phase` (Execute),
`close the phase` (Close). The execution
argument carries the word "workflow" because the Workflow tool accepts a launch only from words the
owner typed. When the next actor is the owner, list the owner steps one per line after `Next:` and
before the paste line. `start the first phase` and `start the next phase` run the same step and differ
only in what the owner reads. Report actual commits, or "no commits" when none were made.
For a stopped step, name the stop and use the argument for the unfinished step, not the next phase.

## Phase 0: `write the design document`

The project has no approved design document at `config.spec` yet, so there is nothing for half A
to revise. This step runs on Fable 5.1 at high effort, the one step of the loop that does not run on
Opus 5.5 (the owner's decision of 2026-09-23); the closing line that leads here names it.
Follow `references/brainstorming/SKILL.md`, a verbatim copy of the superpowers brainstorming skill
6.3.0, on its architectural path, with these five changes and no edit to the copy:

1. The design document goes to `config.spec`. The copy's own default path is ignored.
2. The copy's internal paths (`skills/brainstorming/visual-companion.md`, `scripts/`) mean its own
   folder here, `references/brainstorming/`.
3. When the spec is first written, add the conventions the rest of the loop reads: a title line, then
   `Status: revision 1, <date> (written by phase 0 from the owner's brainstorm)`, and a last numbered
   `Decisions` section whose table is `| # | Decision | Date | Fixed |`, one row per decision the
   owner made in the brainstorm, `Fixed` yes where the owner settled it and no where the value is a
   starting point. The entry step reads the status line; half A extends the table from phase 1 on.
4. Write `config.description` from the spec, one paragraph, and commit the config: first-time setup
   left a placeholder there because the description is the first line of every Codex prompt and
   nothing could fill it before the brainstorm. Do this before the review loop, so the spec's own
   review runs with the real description, and rewrite it after APPROVE if the approved spec differs.
5. In place of the copy's "user reviews the written spec" gate, launch `rb-review-loop` with
   `{"kind": "spec", "phase": "Phase 0", "root": "C:/Dev/project"}` until APPROVE, read only the returned table, then name the
   APPROVE record in the status line and ask the owner to read the approved file. A `NEEDS_OWNER`
   result ends the step with the closing line addressed to the owner.

When `config.spec` already exists with no APPROVE record in `config.spec_reviews_dir` and no plan in
`config.plans_dir`, an earlier phase 0 stopped after writing it: do not start the brainstorm again.
Say so in the announcement, skip the copy's dialogue and changes 1 to 3, make sure
`config.description` is no longer the setup placeholder (change 4), and resume at change 5, launching
`rb-review-loop` with `{"kind": "spec", "phase": "Phase 0", "root": "C:/Dev/project"}` on the spec as it stands.

Drop the copy's last checklist item, the writing-plans skill: half B writes the plan later in this
loop, and phase 0 never writes one. Phase 0 writes no planning handoff either; half A for phase 1
runs normally and writes its own. Commit the spec, the config and each review record as they come.
Closing line: `start the first phase`.

## Planning half A: `start the first phase` or `start the next phase`

Follow `references/planning-protocol.md`, Half A, and `references/lifecycle.md`. Judgement work stays
in the session; every large read is an agent that names its model. Run the spec loop in the owner's
words: the session says "running the rb-review-loop workflow with kind spec" and launches it with
the phase's own name in `phase`, for phase 3 `{"kind": "spec", "phase": "Phase 3", "root": "C:/Dev/project"}`. Read only the
returned table. Write the planning handoff from
`templates/planning-handoff.md`. Closing line: `continue planning`, or the owner first when the table's
final is NEEDS_OWNER or the handoff lists questions. If the session's context is under 150k tokens,
add one line before the closing block: "Small revision: `continue planning` may be pasted in this session."
On a stopped review or MAX_ROUNDS, preserve the unfinished half A state and close with its original
half A argument; do not describe the spec as approved or hand off to half B.

On phase 1 there is no previous phase: no results file and no previous owner handoff. Say so and read
`config.owner_notes` and the spec alone; do not hunt for files that cannot exist. Run the spec loop
only when this session changed the spec; when it changed nothing and the current revision already has
an APPROVE record, name that record in the handoff and go on, so one revision is never reviewed twice.

## Planning half B: `continue planning`

Follow `references/planning-protocol.md`, Half B, and `references/plan-shape.md`. Lead every task
heading with its subject, a few words a person can read in the progress view, and put the rest after
a colon; the execution workflow shows the heading up to its first `:`, `;`, `,` or `(` and then at
most six words. Launch
`rb-review-loop` with the plan's path and the phase, for example
`{"kind": "plan", "path": "docs/plans/2026-09-22-phase-3.md", "phase": "Phase 3", "root": "C:/Dev/project"}`. Write the execution prompt
from `templates/execution-prompt.md` after APPROVE; a stopped review or MAX_ROUNDS keeps this half
unfinished. Closing line: the owner when the plan's Open questions carry defaults the owner may
change (list them), else `run the execution workflow for the next phase`.

When the plan already has its execution prompt and an owner answer changes a task (Execute sends the
owner here, since revising a plan is planning work, 1.0.6), edit that task's text in the plan (the
session, not an agent), commit, and run `rb-review-loop` with the plan's path and that task's number,
for task 4
`{"kind": "plan", "path": "docs/plans/2026-09-22-phase-3.md", "onlyTask": 4, "root": "C:/Dev/project"}`.
Closing line: `run the execution workflow for the next phase`, or the owner when the re-review ends
NEEDS_OWNER.

When the config still carries the bootstrap `verification_commands` and `suite_shape` (the checker
says so with its `bootstrap:` line), the plan must carry a task whose steps replace both keys with the
suite this phase builds and commit `.claude/rb-phase-workflow.json` with it.

## Execute: `run the execution workflow for the next phase`

Follow `references/execution-protocol.md`. Read the execution prompt and preserve its `phaseBase`.
If absent, recover the first Base in committed `progress.md`, otherwise the base of the lowest-numbered
task stage file, otherwise `git rev-parse HEAD`; save it in the execution prompt before the first launch.
This step asks the owner nothing (owner decision 2026-09-25, 1.0.8: a relaunch that waited for an
answer to "Who writes this launch?" cost a morning): never use `AskUserQuestion` here, and where the
trail leaves something open take the default this step names and say so in the reply. The assignment
is the execution prompt's `roles`, `"normal"` unless the prompt says `"flipped"`; the owner changes it
by saying "flipped" in the instruction that starts this step or by editing the prompt, and a task with
a saved stage file keeps the assignment that stage file records, whatever the prompt says. Launch
`rb-phase-execution` with the prompt's arguments plus `root`, `config`, `phaseBase` and `roles`, for example
`{"plan": "docs/plans/2026-09-22-phase-3.md", "phase": "Phase 3", "phaseBase": "8dbc6cc", "frozen": [], "carryOvers": [], "root": "C:/Dev/project", "config": ".claude/rb-phase-workflow.json", "roles": "normal"}`.
A stop is not a question either: after a `stoppedAt` whose reason names something this session can
put right (an implementer that never committed, a review file left uncommitted, a `roles` mismatch),
put it right and relaunch with the same arguments in this same session, as the paragraph below says;
a usage limit on every Codex login (exit 5) and a branch failure are reported and left. Within a minute read the journal's first labels
and stop the run if they are not `scout:config`, `scout:plan`, then `dispatch` in the group of the
first task without a row on a fresh run (a task's labels carry no task number: its group title,
`Task N · <subject> · <percent done>%`, does; every label ends with ` · <model> <effort>`, a normal
Codex gate's with the Codex model and its round's effort, and a flipped Codex reviewer's, verifier's
or seam map's with its Codex model and effort; compare the part before it). A resumed run follows the saved stage as described below.
When an owner answer changes a task, that revision is planning work, on Opus 5.5 at high (1.0.6):
launch nothing, and end with the closing line for `continue planning`, whose half B revises the task
and re-reviews it before this step runs again.
When the owner says "stop after this task" or "stop after this step", create
`<reviews_dir>/<plan slug>/STOP` and say the run will end at the next checkpoint, with the task and
the stage in the returned table. To continue after any stop or crash, relaunch with the same
arguments and no resume argument: the plan scout deletes the stale STOP file and reads
the stage files, and every task resumes where it stopped, so the first label after `scout:plan`
may be a checkpoint or a gate rather than `dispatch`.
After the run: read the returned table. Any non-null `stoppedAt`, including a branch failure,
means do not push and do not write the handoff; report the stop and preserve the recovery trail.
The one exception is `stoppedAt.stage` "session acceptance": for each task it names, run the steps
its `task-NN-notes.md` lists under `Session acceptance:` in a throwaway clone under `$env:TEMP`,
commit `task-NN-acceptance.md` beside the reviews by explicit path, and relaunch with the same
arguments; that launch runs only the whole-branch review, which reads those files.
A fixture dry run never pushes or writes a real-phase owner handoff (`DESIGN.md` section 7).
An attended launch with tasks still unfinished closes with the execution argument for the remaining
tasks; it does not hand off the phase. Only after successful live completion of all tasks and the
whole-branch review, push, confirm CI, finalize `config.results` using `templates/results.md` if the
last task did not, write the owner handoff from `templates/owner-handoff.md`, and give the final report.
A whole-branch review the workflow skipped is complete: its one `branch` row has the verdict
`SKIPPED` and the note `skipped: <reason>`, its record commits `branch-skipped.md`, and the handoff's
whole-branch section gives that note (`references/execution-protocol.md`, the whole-branch review).
When that note names a session acceptance FAIL, list each FAIL step it names, with its file, as an
open item in the handoff's whole-branch section.
Closing line: the owner (play the build, the owner steps, the notes), then `start the next phase`.

## Close: `close the phase`

For a run that ended before its whole-branch review or its handoff: the Close rows of the table.
For a missing or incomplete whole-branch record, use Execute's base recovery, Roles question and
launch safeguards with the execution prompt's arguments plus `"tasks": []`, `root`, `config`, `phaseBase` and
`roles`, for example
`{"plan": "docs/plans/2026-09-22-phase-3.md", "phase": "Phase 3", "phaseBase": "8dbc6cc", "frozen": [], "carryOvers": [], "tasks": [], "root": "C:/Dev/project", "config": ".claude/rb-phase-workflow.json", "roles": "normal"}`. After `scout:config` and `scout:plan`, expect the branch review path, not a task dispatch.
Apply the same stoppedAt and dry-run guards, including Execute's "session acceptance" exception. Only a successfully recorded live whole-branch review
permits push, CI confirmation and the owner handoff; a recorded skip (`branch-skipped.md`) is one.
When the whole-branch record exists and only push and handoff remain, there is no `branch` row: for a
recorded skip, the handoff's whole-branch note is the second line of `branch-skipped.md`, and each
session acceptance FAIL it names is listed, with its file, as an open item.
Closing line: the owner, then `start the next phase`;
if Close stops, use `close the phase` again.

## First-time setup

No config in this project. The reply opens with exactly "Using rb-phase-workflow. No config in this
project, so this is first-time setup." Then do these in order, stopping at the first that fails, and
writing nothing until 1 and 2 have passed (DESIGN.md section 15). A check that passes is silent: do
not report the Codex path, the login or a found commit; say only what fails, step 2's no-commit line
and its remote question.

1. **The machine.** Resolve the Codex CLI with
   `(Get-ChildItem "$env:USERPROFILE\.vscode\extensions\openai.chatgpt-*\bin\windows-x86_64\codex.exe" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending)[0].FullName`.
   Nothing found: stop with "The Codex CLI is not on this machine. Install the ChatGPT extension for
   VS Code, sign in, and run /rb-phase-workflow again." Found: run `& $Codex login status`; when that
   exits non-zero, or when it is not a verb in this build (a usage message) and
   `$env:USERPROFILE\.codex\auth.json` does not exist, stop with "The Codex CLI is not signed in: run
   codex login and start again." Every gate of this loop is a Codex call, so nothing is written first.
   A found and signed-in Codex CLI is not reported.
2. **Git.** `git rev-parse --git-dir` must succeed, or stop with "This folder is not a git repository:
   run git init here and start again." Then `git rev-parse --verify HEAD`: when it fails, say "this
   repository has no commit yet, so the files of this setup will be its first commit" and go on. Then
   `git remote get-url origin`: when it fails, ask with `AskUserQuestion`, header "Remote", "This
   project has no origin remote. Add one now, or run the loop without pushing?" On an added remote,
   run `git remote get-url origin` again to confirm; on a decline, record `"push": false` in the
   config's `commit` block and say that every push step will say so instead of pushing.
3. **The config.** Copy `templates/config.json` to `.claude/rb-phase-workflow.json`, creating
   `.claude` when absent, and fill it, asking one key at a time and writing each answer before the
   next question:
   `skill_version` from `VERSION`; `product` asked, defaulting to the repository folder's name;
   `description` the exact placeholder "(placeholder: phase 0 writes this from the approved design
   document)"; `spec` asked, defaulting to the one markdown file under a `specs` folder when there is
   exactly one, otherwise `docs/superpowers/specs/<today>-<product slug>-design.md`; `owner_notes`
   asked, defaulting to `ideas.md` at the root; `plans_dir`, `reviews_dir`, `spec_reviews_dir`,
   `consults_dir`, `handoffs_dir`, `results` and `phase_pattern` asked one at a time, defaulting to
   what the tree already has and otherwise to `docs/superpowers/plans`,
   `docs/superpowers/reviews/impl`, `docs/superpowers/reviews/spec`, `docs/superpowers/reviews`,
   `docs/superpowers/handoffs`, `docs/phase-{N}-results.md` and `phase-{N}`; `text_rules` asked with
   the default of "The product is called <product> everywhere." and "LF line endings in every
   committed file."; `verification_commands` and
   `suite_shape` the bootstrap values of DESIGN.md section 15, not asked; `python_root`,
   `python_allow`, `python`, `exclude`, `checks` and `models` left as the template's empty values,
   with one line saying they stay empty until the project has a Python tree or something to exclude.
   Say what was inferred and what was asked.
4. **The files.** Create `config.owner_notes` with the single line `# Notes` when it does not exist.
   Create, when absent, each distinct folder among `plans_dir`, `reviews_dir`, `spec_reviews_dir`,
   `consults_dir`, `handoffs_dir`, the folder of the `results` pattern and the folder of `spec`, each
   with an empty `.gitkeep`, one per distinct path, so the trail's shape is in git from the start.
5. **The check.** `tests/check-config.ps1 -Config .claude/rb-phase-workflow.json`, with the
   installed-skill command above. It must print `complete`; its `bootstrap:` line is expected.
   Anything else is asked about and fixed here.
6. **CLAUDE.md.** Append to the project's (create it when absent), substituting the configured owner
   notes path, preserving its existing content and never adding the line twice on a resumed setup:
   "This project runs the rb-phase-workflow loop: `/rb-phase-workflow` in a fresh session works out
   the next step. Config: `.claude/rb-phase-workflow.json`. Owner notes: `<owner_notes>`."
7. **The commit** of exactly those paths, with `config.commit.staging`,
   subject "Set up the rb-phase-workflow loop in this project"; push when `config.commit.push`.

Closing line: `write the design document` whenever the entry step's table would pick Phase 0 (nothing
at `config.spec`, or a spec with no APPROVE record in `config.spec_reviews_dir` and no plan in
`config.plans_dir`), so the owner opens that session on Fable 5.1; otherwise `start the first phase`
if the trail has no handoff, and `start the next phase` when it has one.

## Rules that never bend

- The spec is never edited by a plan or an execution; proposals go to the plan and the results file.
- Codex is the second model on everything that counts as done; the whole-branch review closes every
  phase; no round 3 on a task; P3 never blocks; disagreements go to `open-disagreements.md`.
- No decision line the owner did not give; a question only the owner can answer is a pause or a line
  in the handoff, never a guess.
- Every spawned agent names its model; the session's own model is for judgement work only.
- Launch `rb-review-loop` and `rb-phase-execution` with `args` passed either as an object or as a
  strict-JSON string of that object: the Workflow tool takes the object, and the Skill tool, which
  hands a workflow one string, takes the string. Every launch example in this skill is strict JSON
  (quoted keys, concrete values) so it can be copied unchanged into either form. A string that is
  not strict JSON, such as a JavaScript literal with bare keys (`{ kind: "spec" }`), stops the launch
  before an agent runs with `args must be an object or a JSON object string`.
- Every launch of either workflow passes `root`: the absolute path of the repository this session was
  opened in (its primary working directory, with forward slashes; never the Bash tool's current
  directory, which a `cd` may have moved). The examples write `C:/Dev/project` for it. A launch
  without it stops before any agent runs; with it, every agent works inside that repository (1.0.6).
- Commits: `config.commit.staging`, LF; `config.text_rules` in every
  implementer dispatch. Every `git status --porcelain` uses `--untracked-files=all`.
- Every push step, including those in the planning protocol, honors `config.commit.push` (true when
  absent). When false, print "no push: this project has no origin remote" instead of pushing; report
  CI as not run and do not claim the handoff was pushed.
