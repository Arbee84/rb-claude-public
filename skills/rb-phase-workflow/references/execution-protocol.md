# Execution protocol

How a phase plan is executed, from the 2026-09-20 redesign. A phase's execution prompt points here
for the protocol and carries only what is specific to the phase: the plan path, the task table, the
carry-overs, the frozen paths, the owner's answers. Plans no longer repeat the protocol; their
Execution protocol section is one line naming this file and the phase's arguments.

## The one rule

The orchestrator holds the state and the decisions and reads nothing large. It never reads a diff, a
findings file, a test log, the Shared interfaces section, or another phase's prompt. Every such read
happens inside an agent chosen for the job, which returns a fixed compact shape. The orchestrator is
the workflow script `workflows/rb-phase-execution.js`; the session that launches it reads the
returned table and writes the owner's handoff. When the script cannot run, a session plays the script
by hand with the same roles and the same shapes (the manual path below).

(None Will Rise, phase 5.) Why: in phase 5 the orchestrating session read every task's whole diff for the internal reviews, read
the code again to verify each Codex finding, read full test logs, and rewrote thousand-token resume
rows. Its context passed 800k tokens while it wrote no implementation code, and every one of those
tokens was re-sent on every later turn.

## Roles

| Role | Model and effort | Reads | Returns |
|---|---|---|---|
| Config scout | sonnet, low | the config, the skill VERSION | resolved config values, skill version, missing keys |
| Plan scout | sonnet, low | the plan's headings, its model table, `progress.md`, the review folder STOP file | task list with line ranges, the Shared interfaces range, which tasks are done; deletes STOP on launch, in the review folder the script computed, and reports it (1.0.6) |
| Dispatch scout | sonnet, low | `git log`, the task's text | the base sha, foreign commits, the model and effort for this task with the reason, the files the task names |
| Implementer | chosen per task (below) | its task's line range, the Shared interfaces section, the two or three files the task names | commits, suite counts, deviations, files outside the list, blockers, a summary of at most 120 words |
| Profile check | a script, no model | the diff | `scripts/profile-check.ps1`: PASS or FAIL rows |
| Spec-compliance reviewer | opus, high | the whole task diff, the task text, the cited spec sections, the Global Constraints | P1 and P2 findings, ids `S.n` |
| Code-quality reviewer | sonnet, high | the whole task diff, what the script cannot judge | P1 and P2 findings, ids `Q.n` |
| Codex gate | sonnet, low | runs `codex-review.ps1`, parses the review file | exit, verdict, the findings rows, the questions |
| Verifier | sonnet high; opus when a P1 is among the findings | the code each finding names | confirmed or not per id, with file:line evidence; answers to Codex's questions |
| Fixer | the task's model and effort | only the files the confirmed findings name | commits, one response row per id, suite counts |
| Disagreements writer | the task's model, medium | the round 2 review and both responses | the entries written to `open-disagreements.md` |
| Seam mapper (whole branch) | opus, medium | the phase's progress rows, each task's changed-file list, the Shared interfaces and each task's Interfaces block, each task's notes, the task review files and responses | `branch-seams.md` and one count per section |
| Acceptance reader (skipped whole branch) | sonnet, low | the committed `task-NN-acceptance.md` files | every step recorded as FAIL, with its file |
| Record | sonnet, low | `git status` | the review commit and the new head |

The two internal reviewers run side by side; everything else is sequential, because there is one
working tree and Codex reads it during a gate. Nothing runs the test suites while a Codex review runs.

The fixer is a fresh agent each time (a workflow agent cannot be resumed), so it is told the base sha
and the findings and reads only what they name. It never reads the whole diff.

The table above is the normal assignment: Claude writes and Codex gates. The owner may flip it per
launch with `roles: "flipped"`, when the Codex window has room and the Claude one has not, or the
other way round. Flipped, Codex is the implementer and the fixer (`codex exec`, one fresh session per
task and per concern, `--sandbox workspace-write`, `approval_policy never`, on the sol
tier `config.codex.sol_model` (`codex.model` when absent) at `config.codex.effort.implement`, at high
for a task the plan raises to opus at high, the fixer on its implementer's model and effort), driven by a runner agent on sonnet at low effort that writes the
task packet, reruns every verification command itself, checks that nothing outside the declared paths
changed and that no frozen path did, and makes the commit; a check that fails leaves the tree
untouched, makes no commit, and
reports a blocker carrying the Codex session id, which is the only way to resume that work. The
flipped column mirrors the normal one with sonnet to Codex's sol tier and opus to its astra tier (owner
decision 2026-09-23, 1.0.6): no reviewer inside the gate's scope runs on the gate's model, and every
gate finding is verified by the other vendor. So the spec-compliance reviewer is Codex on
`codex.model` (astra) at high and the code-quality reviewer Codex on `codex.sol_model` (sol) at high,
side by side, each driven by a runner on sonnet at low effort that hands Codex the prompt the Claude
reviewer would have had, in a read-only sandbox, checks the session's model and effort as the
implementer runner does and that nothing in the tree changed, and returns Codex's findings; its row
names the Codex model and effort (`review:spec · gpt-6-astra high`). The gate is an opus agent at high effort, the whole
branch included: Opus 5.5 scores lower at xhigh than at high on Anthropic's FrontierCode chart (owner
decision 2026-09-22), so xhigh would cost more for a worse review. It runs the harness with
`-PromptOnly <file>`, which writes the prompt Codex would
have received and calls nothing, then performs that review itself and writes `task-NN-round-N.md`, its
`.sha` and the `usage.csv` row (model: the exact model ID the gate's own system prompt states, without a suffix such as `[1m]`, `claude-opus-5-5` while the `opus` alias resolves to Opus 5.5; `codex_version` `claude-agent`, token columns 0)
exactly as the harness would, so the verifier, the fixer, the response file and the record step do not
change. The verifier is Codex the same way, on sol at high, on astra at high when a P1 is among the
findings, and it establishes every trigger itself; the whole-branch verifier is Codex on astra at
high, and the seam map Codex on astra at medium, whose runner lets it write only `branch-seams.md` and
its `.part`. Scouts, the
profile check, the disagreements writer and the record step are the same in both assignments, and so
are every label (apart from the model and effort it ends with), every record file and every commit message. The row in `progress.md` ends
`skill <version> roles normal` or `skill <version> roles flipped`, so the assignment is in the record.

Flipped, Codex never blocks on what only a session or the owner can do. A fix concern that needs
work outside its rules (outside the repository, a commit, a workflow launch) or no implementation
change at all (a notes-only answer) comes back `declined` with the reason; the runner commits
nothing for it and writes the declined row, and the round 2 gate judges it as a disagreement.
`blocked` means only that Codex could not finish. Acceptance steps only a Claude Code session can
run are listed by the implementer (Codex, or Claude in the normal assignment) at the end of
`task-NN-notes.md` under `Session acceptance:`. After the workflow returns, the launching session
runs each one in a throwaway clone or worktree, never in the project itself, and commits
`task-NN-acceptance.md` beside the reviews by explicit path: one section per step with the launch
line, where it ran, what it printed, and PASS or FAIL. A FAIL goes into the owner handoff as an open
item. In both assignments the internal reviewers and the gates are told that those steps not having
run and an absent acceptance file are not findings (the normal task gate through the harness's
`-Focus`); flipped, they are also told that the runner's commit subject is not a finding. With `codex-task.ps1` (Task 0's runner) the session runs those steps before
the gate, so the task gate reads the file.

The whole-branch review does read that evidence, so it waits for it. A launch that completes the
phase's last task while any task's notes list session acceptance with no committed
`task-NN-acceptance.md` returns before any branch agent runs, with `stoppedAt` `{ task: "branch",
stage: "session acceptance", tasks, reason }` naming those tasks. The session runs their steps as
above, commits the files and relaunches with the same arguments. That launch has no task to run: it
runs the whole-branch review, and the branch gate is given every committed `task-NN-acceptance.md`
to read (the harness's `-Focus`). No branch record is written before that evidence is committed.

## Model and effort

The dispatch scout picks the implementer's model per task. The plan's suggested table is an input,
not the decision. The rule (owner decision 2026-09-25, 1.0.9):

- every task, documentation and scripts included: opus at medium;
- opus at high only for a task the plan raises in its Suggested table because it is unusually risky.

Until 1.0.8 a task that changed only documentation or scripts ran on sonnet at medium (owner
decision 2026-09-23, 1.0.5). Phase 6b task 3 of None Will Rise ended that: a task billed as
research also wrote a data table and a GUT test, the fixer inherits the implementer's model, and the
sonnet implementer's 20 findings cost three fix rounds and about a hundred minutes on sonnet, more
than the opus run would have. A plan may still write sonnet in its table; the scout does not follow it.

Why medium: on Anthropic's FrontierCode chart Opus 5.5 scores slightly higher at medium than at high
(54.7 against 54.0) at about 70% of the cost. The fixer keeps the task's model and effort; the
whole-branch fixer, and a task entered past its dispatch without a saved model, run on opus at medium.

The verifier steps up to opus when a round carries a P1, because a wrongly declined P1 costs a round.
Scouts, the profile check, the gate and the record step run on sonnet at low effort: they run commands and copy results. Until 2026-09-22 they inherited the launching session's model, Fable, for no gain.
Every `opus` and `sonnet` in this file is a tier: the config's `models` block names the model each runs on, the alias of the same name when absent (`config.md`).

## Per task

1. Dispatch scout: base sha, foreign commits (reported in the result, never absorbed), the model.
2. Implementer: implements, runs the verification commands (each in the background with a polled
   log, since a suite may outlast one foreground call; 1.0.8), commits (new commits, never an amend),
   writes `config.reviews_dir/<plan slug>/task-NN-notes.md` (deviations, files outside the list, what the next
   task needs; at most 300 words; committed by the record step).
3. Profile check with the plan's frozen paths and exclusions, written to `task-NN-profile.md`. A FAIL
   goes to the fixer once and the check reruns.
4. Spec-compliance and code-quality reviews side by side. P1 and P2 findings go to the fixer with a
   failing-first test each. P3 never blocks.
5. Codex round 1 through `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/codex-review.ps1" -Plan <plan path> -Task N -Base <base> -Round 1`, high effort.
   A usage limit is the harness's to handle (1.0.8): it switches to the other stored login itself
   (`codex-account.ps1 -Other`, never a copied auth file) and reruns once; a limit on that login too,
   or no other stored login, is exit 5, and the gate agent returns NONE so the phase stops at this
   gate until a usage window resets. Any exit 4 stops the phase at this gate as well.
6. Verifier: every finding confirmed or declined against the code, with evidence. Codex's questions
   answered from the code.
7. Fixer: confirmed findings fixed and committed; `task-NN-round-1-response.md` written with one row
   per id (fixed with the commit, declined with the verifier's reason, or a question).
8. Round 2 the same way, `-Round 2` passed explicitly. Two rounds at most. A finding confirmed after
   round 2 is still fixed, with a round 2 response; no round 3 runs.
9. What Claude still declines and Codex still asserts after round 2 goes to `open-disagreements.md`
   with both positions, one paragraph each, and the tasks it holds. The owner decides from that file;
   a disputed blocker holds dependent tasks, independent tasks continue.
10. Record: one commit, "Record the Codex reviews of <phase> task N", carrying the review files
    (`task-NN-round-*.md`, `.sha`, the responses, `usage.csv`), the profile and notes files,
    `open-disagreements.md` when it changed, and one row appended to `progress.md`. The script lists
    every file the record may commit, and the record agent runs the commands the script gives it:
    stage each listed file that exists, commit the listed files that exist, then
    `git status --porcelain --untracked-files=all -- <the list>`, whose output it returns as
    `leftover`. A non-empty leftover stops the run, naming the files (1.0.7); the whole-branch record
    and `rb-review-loop`'s record steps work the same way, and so do the review-loop fixer's two
    recording commits (the review, the response), whose leftover stops the loop before another gate.

## Resume

`config.reviews_dir/<plan slug>/progress.md` is still the done list, but only a row in its committed
HEAD version skips a task. A working-tree-only row after a failed record is pending, its stage is
preserved, and recording replaces that pending row without duplication. Each progress row and the
returned table carry `skill <VERSION>`.

Every stage of a task also writes `config.reviews_dir/<plan slug>/task-NN-stage.json`: task, stage,
base, head, model, effort, roles, session, and `written` (the time it was written). The record step
deletes it and any `task-NN-session.txt`. The runner saves the session id as soon as Codex reports it
and resumes that exact interrupted session (Task 0 uses `-Resume`), preserving the tree.

A launch whose assignment differs from a saved task's roles stops with `stoppedAt` and must be
relaunched with the saved assignment, including when a resume override is supplied. Before the
whole-branch gate, recover every done task's assignment from its Notes tail and stop on mixed or
unknown writers instead of launching a gate that may have written part of its scope. Preserve the
trail until an independent assignment is resolved.

A launch with no resume argument re-enters each task without a committed row at the point its stage
file names:

| Stage | Entry point |
|---|---|
| `dispatched` | the implementer, continued from the uncommitted tree |
| `implemented` | the profile check and the internal reviews |
| `reviewed` | Codex round 1 |
| `codex-rN` | that round's verification |
| `fixed-r1` | round 2 |
| `fixed-r2` | the record step |

A round whose `.sha` exists is read from its recorded review instead of run again. A round whose
response file carries exactly one Disposition row for every id in that review's Findings table is
passed over in either assignment. An incomplete response returns the full saved findings to
verification and fixing, reusing existing fix commits and replacing the response through
`<stem>-response.md.part` only after every row is present, by atomic rename. Before recording,
recover the latest unresolved declined/question dispositions from the saved reviews and responses
for both task and branch scopes, including an unresolved review id with no Disposition row in any
response.

A file named `STOP` in the review folder ends the run at the next checkpoint. The plan scout,
handed the review folder the script computed, deletes it at the next launch and says so (1.0.6). `startAtGate`, `startAtReviews` and `resumeImplementer`
remain overrides that win over a stage file:

- `startAtGate: { "N": { base, model, effort } }` enters task N at Codex round 1, skipping dispatch,
  implementer, profile and internal reviews.
- `startAtReviews: { "N": { base, model, effort } }` enters at the profile check and internal reviews.
- `resumeImplementer: { "N": true }` continues an interrupted implementer from its preserved tree.

A failed run is continued with a fresh launch, never with the Workflow tool's `resumeFromRunId` after
an edit. The tool's resume replays cached results only for the longest unchanged prefix of agent calls;
the first edited or added call and every call after it run live. On 2026-09-20 an edit to the gate
prompt and a resume re-ran the Codex gates of three finished tasks against the wrong tree, re-dispatched
their implementers and wrote three duplicate record commits, about a million tokens for nothing.
The rules that follow from it:

- Resume with `resumeFromRunId` only when the script and the arguments are byte-for-byte what the run
  started with. After any edit, launch fresh with `tasks` set to the task numbers that remain.
- A named launch (`name: "rb-phase-execution"`) runs the script as the session registered it at start.
  After editing `workflows/rb-phase-execution.js` in the same session, pass the file's text
  inline; a named launch would run the old text.
- After every launch the session reads the journal's first `started` labels within a minute and stops
  the run (TaskStop) the moment a label is not the expected next step. For a fresh unattended run that
  is `scout:config`, `scout:plan`, then, per task, the entry its stage file names, which may be
  `checkpoint:<stage>` or `codex:r1` rather than `dispatch`. A task's labels carry no task number:
  they sit in the task's group, titled `Task N · <subject> · <percent of the phase done>%`, so read
  the label with its group. Every label ends with ` · <model> <effort>`, the model and effort that
  agent runs on, except a Codex gate's in the normal assignment, which ends with the Codex model and
  the effort of that round (`codex:r1 · gpt-6-astra high`), and in the flipped one a Codex reviewer's,
  verifier's or seam map's (`review:spec · gpt-6-astra high`, 1.0.6); compare the part before it.
- The script carries three live guards that stop a run which reaches work an earlier run finished:
  the dispatch scout returns STOP when the task has a progress row, a notes file or a round `.sha`;
  the gate returns NONE without running Codex when the round's `.sha` exists; the record step returns
  ALREADY_RECORDED when the progress row exists. Each stops the phase at that task. They are the
  backstop, not the rule: a stopped run still cost the agents that ran before the guard.
- The gate agent never ends its turn before the Codex exit code is known: it waits in a foreground
  loop, never on a monitor or a background handoff. The first failure of 2026-09-20 was a gate agent
  that parked on a monitor and returned nothing, which is what led to the edit.

## Running it

The owner pastes the phase's execution prompt into a fresh session on Opus 5.5 at medium effort (1.0.6: the session launches the workflow and reads its table, and the workflow's agents carry their own models). The
prompt says, in the owner's words, to run the `rb-phase-execution` workflow with the phase's
arguments; that is the opt-in the Workflow tool needs. The session passes the arguments as a JSON
object; through the Skill tool, which hands a workflow one string, it passes the same object as a
JSON string, which the script parses (any other string stops the launch before the config scout).
Arguments:

| Argument | Meaning | Default |
|---|---|---|
| `plan` | the plan path | required |
| `root` | the absolute path of the repository the launching session was opened in (1.0.6, below) | required |
| `config` | the config path | `.claude/rb-phase-workflow.json` |
| `tasks` | task numbers to run, in order | every task without a committed HEAD `progress.md` row |
| `startAtGate` | `{ "N": { base, model, effort } }`: enter task N at Codex round 1, skipping dispatch, implementer, profile and internal reviews | none |
| `startAtReviews` | `{ "N": { base, model, effort } }`: enter task N at the profile check and internal reviews | none |
| `resumeImplementer` | `{ "N": true }`: continue an interrupted implementer from the preserved tree | none |
| `phase` | the phase name in commit messages | the plan's slug |
| `phaseBase` | the phase's base sha | the first progress base, then the lowest-numbered task stage base, then HEAD |
| `frozen` | pathspecs no task may change | none |
| `exclude` | pathspecs left out of the reviewed diff; the plan and review folder are also excluded | default: the config's `exclude` |
| `pythonRoot` | the Python tree | default: the config's `python_root` |
| `pythonAllow` | the Python dependency allowlist | default: the config's `python_allow` |
| `carryOvers` | the text every implementer dispatch states | none |
| `verificationCommands` | the suite commands | default: the config's `verification_commands` |
| `dryRun` | normal fixture only: every review gate uses harness `-DryRun`, DRYRUN branches as APPROVE, implementer/fixer commits and record steps still run, no Codex or push; DESIGN.md section 7 | false |
| `roles` | `"normal"` (Claude implements, Codex gates) or `"flipped"` (Codex implements, Claude gates) | `"normal"` |

The run returns `stoppedAt: { task, stage }` when a checkpoint found a `STOP` file; the stage is where the next launch resumes, so the three resume arguments are needed only when no stage file exists.

`root` pins the repository (owner decision 2026-09-23, 1.0.6). A workflow agent starts in the
launching session's directory, and Task 17's first run, launched from a session that had changed into
another repository, wrote its checkpoints there. So the session passes the repository it was opened
in, and the config scout confirms that git sees it as a repository's top level; a path git does not
confirm stops the launch at the scout. Every agent prompt, the config scout's included, starts with the
root and the rule to work only inside it, through absolute paths and `git -C`, never `cd` outside a
Bash subshell; `profile-check.ps1` and `codex-review.ps1` get `-Root`, and the flipped runner starts
Codex with `--cd` on it. When the session's own directory is elsewhere, the run logs so and goes on in
the root. `rb-review-loop` takes `root` the same way.

The progress view, the `/workflows` view on the PC and the iOS app alike, names each task's group `Task N · <subject> · <percent of the phase done>%` and gives its rows short labels without the task number (`review:quality · sonnet high`, `codex:r1 · gpt-6-astra high`), each unique within its group. When a task starts, the run logs one line, `Task N of T: <subject>: <share>% of the phase (weight <w>), <done>% done before it.` and every task's state, so an owner watching from the web or a phone sees where the run stands without opening the plan.

Attended mode is `tasks: [N]`: one task, then the owner reads the returned row and launches the next.
Unattended mode leaves `tasks` out.

The session passes the execution prompt's `roles` (`"normal"` unless the prompt or the owner's
instruction says `"flipped"`) and asks the owner nothing before a launch (1.0.8; until 1.0.7 it asked
"Who writes this launch?" with `AskUserQuestion` before every launch, and a relaunch waited on the
answer). The assignment holds through a task's fixes. A saved task's roles must match the new launch:
otherwise the workflow returns `stoppedAt` and the session relaunches with the saved assignment, even
with a resume override.
Before the whole-branch gate, every recorded task's assignment recovered from the Notes tail must match this launch's `roles`; mixed or unknown writers stop with `stoppedAt` and an unresolved independent gate assignment, preserving the trail and prohibiting push or handoff.
A flipped launch needs `codex.model`, `codex.effort.implement` and
`codex.windows_sandbox` in the config; the workflow stops at its first
agent when one of them is missing, rather than half way through a task. `codex.sol_model` is
optional (1.0.6): without it Codex implements on `codex.model`.

The launching session's job after the run: read the returned table, push, confirm CI, write the
owner's handoff (one line per task with its Codex verdicts, the whole-branch rows of the returned
table, the owner steps, the open disagreements, each session acceptance FAIL a skipped whole-branch
row names, the `config.owner_notes` bullets without a decision line) and give the final report. It reads `progress.md` and `open-disagreements.md` for that,
nothing larger. Any missing agent result or failed check, including a failed task or branch record,
sets `stoppedAt`; any non-null `stoppedAt` means do not push and do not write the handoff; preserve
the recovery trail and report the stop; a successful fixture dry run also never pushes or writes a
real-phase owner handoff (DESIGN.md section 7). The one stop the session resolves itself is
`stoppedAt.stage` "session acceptance": it runs the named tasks' steps, commits their
`task-NN-acceptance.md` and relaunches, as the Roles section says; it pushes only after that
relaunch records the whole-branch review.

## The whole-branch review

Every phase closes with one Codex review of the whole branch, the owner's standing rule since
2026-09-22. It runs after the last task's record commit, once every `task-NN-acceptance.md` the notes call for is committed (see Roles), and before the push, inside `rb-phase-execution` as its last step; the manual path below plays the same roles when the script cannot run:

1. The base is `phaseBase` when supplied, otherwise the first committed progress base, then the
   lowest-numbered task stage base, then HEAD, as in the arguments table.
2. Seam map (opus, medium; flipped, Codex astra at medium through a sonnet runner, 1.0.6; read-only apart from its one file): `branch-seams.md` in the review
   folder, five sections, each "None." when empty: (a) the files on the seams: first the files two
   or more tasks of the phase touched, with the tasks, then every file on either side of a contract
   of (b), even when only one task touched it; (b) the contracts crossing tasks: the Shared
   interfaces whose producer and consumers are different tasks, then, each as its own entry, every
   deviation from the plan that a task's notes or review rounds record, and every state transition
   where two contracts meet; (c) every task-round finding deferred to a later task, declined or left open, and every
   entry of `open-disagreements.md`, each with its file; (d) the committed `task-NN-acceptance.md`
   files; (e) every task whose gate stopped at round 2 without APPROVE. It returns one count per
   section. The map is written as `branch-seams.md.part` and renamed to `branch-seams.md` only once
   all five sections are in it, so an interrupted write never leaves a partial map. On a relaunch a
   leftover `.part` is deleted, a complete map an earlier run wrote is read, never rewritten, and an
   incomplete one is written afresh; a mapper that cannot confirm a complete map stops the run at
   the seam map rather than skip the review.
3. Skip rule: the review is skipped when the phase recorded exactly one task (its task gate already
   reviewed that whole range), or when sections (a), (b), (c) and (e) are all empty. Session
   acceptance evidence alone never forces a review: its steps exercise code the task gates judged,
   and a FAIL in it is an open item of the owner handoff. With no gate to read that evidence, a
   skipped review runs an acceptance reader (sonnet, low, read-only) over the committed
   `task-NN-acceptance.md` files; it returns every step recorded as FAIL, and a reader that returns
   no list stops the run at `stoppedAt.stage` "acceptance evidence" rather than drop one. A skipped
   review returns one `branch` row with the verdict `SKIPPED` and the note `skipped: <reason>`,
   followed, when the reader found any, by ". Session acceptance FAIL, an open item for the owner
   handoff: <file>: <step>", each entry folded onto one line and the entries joined by "; "; its
   record commits `branch-skipped.md` (a title line, then that whole note, FAILs included, as its
   second line) and the seam map when there is one, in place of review files. Close and the owner
   handoff treat a skipped review as complete; a handoff-only Close in a fresh session, with no
   `branch` row to read, takes the note from that second line.
4. Gate (sonnet, low; flipped, the Claude gate at high): `scripts/codex-review.ps1 -Plan <plan> -Base <base> -Round 1`
   with the phase's `-Exclude` list and a `-Focus` naming `branch-seams.md`: the full diff is the
   gate's to read; every task was already reviewed on its own; it spends its depth on the seams listed
   there and still reports any defect it meets elsewhere. Committed session acceptance evidence is
   named in the same `-Focus`. Diff mode, round 1 at `codex.effort.branch` (xhigh) by the harness's
   own default; it records `diff-<base>-round-N.md` in the review folder. The gate agent waits in
   the foreground for the exit code, exactly as a task gate does.
5. Verifier (opus, high: a branch finding can name anything; flipped, Codex astra at high, 1.0.6): every finding confirmed or declined
   against the code with file:line evidence.
6. Fixer (opus, medium): confirmed findings fixed and committed, one commit per concern, with a
   failing-first test each; `diff-<base>-round-1-response.md` with one row per id.
7. Round 2 the same way, with `-Effort` set to `codex.effort.task` (high): it checks the fixes, so it
   runs at the task effort, not the branch effort. Two rounds at most; what is still disputed goes to
   `open-disagreements.md` under a "## Whole branch, <id>" heading, and never blocks the push.
8. Record: one commit, "Record the whole-branch Codex review of <phase>", carrying the seam map, the
   review files, the responses and `usage.csv`, or for a skip the seam map and `branch-skipped.md`.

The suites never run while the review runs, and no implementer is dispatched between the last
record commit and round 1, so Codex reads the tree the tasks left.

Why the seam map (owner decision 2026-09-23, 1.0.4). Across None Will Rise phases 3, 4 and 6 and
rb-claude 1.0.1, round 1 found 4 to 6 P1s each after every task gate had approved. Most sat on seams
between tasks: a later task undoing an earlier fix, a finding deferred to a later task and never
done, a contract one task wrote and another consumed, parallel code paths added by different tasks.
One was a plain bug inside one task's code, so the gate keeps the full diff. On one-task or few-task
ranges round 1 found one P2 and repeated the task gate. A round costs 6 to 9M input tokens, 90 to 95%
of them cached (about 0.35 to 0.5M uncached, roughly a third of a phase's task gates), and round 2
costs about 80% of round 1 while it only checks fixes.

Why section (a) reaches past the shared files (1.0.5). A blind check of the map against None Will
Rise phase 6 found that its contract section named every branch finding while its file section,
which listed only the files two tasks touched, missed the single-task files where the bugs were. So
(a) also lists every file on either side of a contract, and (b) gives each deviation and each state
transition where two contracts meet its own entry.

## Manual path

When the workflow cannot run, the session plays the script: the same roles as Agent tool calls with
the same models, prompts (each starting with the root line of `Running it`) and return shapes, the implementer and the fixer as `general-purpose`
agents, the reviewers side by side, the profile script and the gate run through low-effort agents.
The session still reads no diff, no findings file and no test log; if it catches itself doing so, it
delegates instead. The Explore agent is the way to locate a line range, a file or a symbol; the
session never runs a chain of greps in its own context.

The same model rule holds while a phase is planned, not only while it is executed: every agent a
session spawns names its model, sonnet for a digest, a code survey or a research table, opus for a
verification or review-style read, and the session's own model only for judgement work (the consult,
the plan, the owner-facing writing). `.claude/settings.json` carries a hook that refuses an Agent call
without a model, so an unset model never inherits the session's model by accident.

## What a plan must carry

Task headings `### Task N: <title>`, a `## Global Constraints` section, a `## Shared interfaces`
section, a model-and-effort table (suggestions for the dispatch scout), the frozen paths and the
carry-overs (the execution prompt passes them as arguments), and in every task the interfaces, rules
and test assertions the implementer builds to. The Execution protocol section of a plan says: this
file, plus the phase's arguments.

## Tooling

Paths under `scripts/` name the skill's scripts. Run them with
`powershell -NoProfile -ExecutionPolicy Bypass -File` and the installed skill path
`$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/<script>.ps1`.

- `scripts/profile-check.ps1 -Base <sha> [-Frozen ...] [-Exclude ...] [-Out <file>]`: the
  deterministic checks (`scripts/README.md`, Profile check). The workflows leave out a list argument
  (`-Frozen`, `-Exclude`) whose list is empty, never passing it as `""`, which PowerShell drops so
  the flag takes the next flag as its value or fails with "Missing an argument for parameter".
- `config.verification_commands`: the configured suite commands; `config.suite_shape` describes a passing run.
- `scripts/codex-review.ps1`: the gate, unchanged; its console output is read by the gate agent,
  never by the orchestrator.
- `-Root <repository>` (1.0.6) on `profile-check.ps1`, `codex-review.ps1` and `codex-task.ps1`: the
  repository the script works on, and the base of a relative `-Config`; the workflows pass the pinned
  root, and without it a script takes the git root of the current directory, as before.
