---
name: rb-workflow
description: The owner's small workflow for any project. Claude builds, Codex reviews, up to four rounds, sized to the change. Use when the owner invokes /rb-workflow, says "job <what to do>", "continue the job", "continue with the open list", "stop after this task", "without Codex" or "Codex on".
---

# rb-workflow

Claude builds, a second model reviews, and the job ends. A small fix takes minutes, not hours. This file is the whole skill, with four helpers:

- `models.json` here: the model and effort of every step. The owner edits it.
- `review-rules.md` here: what the reviewer is told about this flow.
- `scripts/secrets-check.ps1` here: the key and password check before a merge.
- `~/.claude/workflows/rb-workflow.js`: runs the steps of a bigger job and shows them live under /workflows.
- The review script of rb-codex-review: `$env:USERPROFILE\.claude\skills\rb-codex-review\scripts\codex-review.ps1`.

## Three rules that hold in every job

1. **Up to four rounds.** Round 1 reviews the work. Every later round only checks the fixes of the round before, and follows only when that round's review led to a fix. The rounds end when a review approves or its findings need no fix. A round that finds as much as the one before does not stop the job (owner 2026-11-28). When round 4 still asks for a change, nothing is fixed: every finding is checked and written for the owner in `open-after-review.md`. Then the job goes on.
2. **Normal use decides.** The project says who uses it and what can reach it. A finding that happens in that situation is fixed, however small. A finding that cannot happen there, and every remark about tests, wording or notes, is listed for the owner and not fixed. A finding that is wrong about the code is answered with what the code does.
3. **The job stops itself** (see "When the job stops itself"). It never keeps going to reach an approve.

Tests: only for behaviour someone would notice breaking, a handful per task. No test is written only to prove a review point.

## Start

1. Read the project's `.claude/rb-workflow.md`. When it is missing, write it with the owner before anything else, with three headings: **Situation** (three lines: who uses the project, what can reach it, what cannot happen), **Checks** (the commands that must pass, in order) and **Rules** (text, language and commit rules); a project that keeps a list of open work also gets **Next** (the list's file, and the part of it that holds work the owner has decided). Draft the three Situation lines from the project's own documents and put them to him with AskUserQuestion, to confirm or change; never work with lines he has not seen.
2. Read `models.json` in this folder, then the project's `.claude/rb-workflow-models.json` when it exists; its lines win one by one. The `session` line names the model and effort the owner wants this session on. A session cannot switch itself or see its own effort, so before building say in one line what that line names and which model this session runs on.
3. Look in `docs/jobs/` for a `job.md` whose Status is open, and for a `job/` branch that is not merged into main. When there is one and the owner gave no new request, go on with it (see "Stopping and going on later"); a closed job on a branch that is not merged was cut off in its close: first finish what step 1 of Close left undone (the tick in the open list, the commit), then go on at the key check.
4. With no open job, and no request or a request to continue with the open list: the owner chooses the item; never take one by yourself, not even the first. Read the part that **Next** names and pass over its ticked items. When his message names or describes an item, take the unticked item that matches and say in one line which one it is; when more than one could match, ask. Otherwise show the unticked items as a numbered list, one line each, marking those that say they wait for something, and ask him which one with AskUserQuestion (a few as options; he can name any other). The item's text is the request, and `job.md` names the list and the item under Request, so a later session knows the job came from the list. A request that names its own work is checked against that part as well: when it matches one unticked item, the job is that item (say so, record it, tick it at the close); when it could be more than one, ask; when it matches none, it is a job of its own. Never offer work from a part of the list the owner has not decided; when the project names no list, or nothing decided is left, say so and ask him what to do.
5. Size the request and say the size in one line. The owner can overrule it in a word.

| Size | When | Steps |
|---|---|---|
| Small | a fix, a wording change, one screen: one task | the session does the steps itself: build, checks, review, fixes, the look at the fixes |
| Normal | a feature of two to eight tasks | a task list, then the workflow: each task built and reviewed, the full checks, the whole-branch review |
| Large | a new area, or money, data, security or a migration at its centre | a one-page design the owner OKs, a task list that Codex reviews once, then as Normal |

More than eight tasks is two jobs.

## The job folder

`docs/jobs/<yyyy-mm-dd>-<slug>/` holds everything of one job: `job.md`, `review-context.md` and the reviews with their responses. Work on a branch `job/<slug>` from main in the main checkout, and write the commit it grew from into `job.md` before the first change. Use a git worktree only when the owner says another session is at work in this repository.

`review-context.md` is a copy of `review-rules.md` with the project's Situation and Rules pasted under its last heading. Write it once, at the start.

`job.md`:

```
# Job: <title>
Status: open
Size: small | normal | large
Started: <date and time>   Base: <sha>   Branch: job/<slug>   Codex: on

## Request
<the owner's words, and what done looks like>

## Tasks
### Task 1: <title>
<what to build, the files it touches, how to tell that it works>
Builder: opus medium
- [ ] done

## For the owner
<listed findings, fixes that were not reviewed again, questions>

## Log
<one line per finished step, with the time>
```

The heading `### Task N: <title>` is written exactly so: the review script reads a task's text under it. Nothing else in the folder is read by a program, so write the rest for a person. A task is ticked only when its review and its fixes are done. Commit `job.md` whenever a task is ticked.

## A Small job

1. Write the folder, `job.md` with one task, and `review-context.md`. Branch.
2. Build it, yourself or with one agent at the model of the `build` line. Run the checks that touch the change. Commit, subject `<slug>: <what changed>`.
3. Review, round 1 (the `task_review` line), with the Bash tool in the background as `(<command>; echo EXIT=$?) > <log> 2>&1`, the log in your scratchpad, so a REVISE does not show as a failed task; every review command in this file is run so. The command:
   `powershell -NoProfile -ExecutionPolicy Bypass -File "$USERPROFILE/.claude/skills/rb-codex-review/scripts/codex-review.ps1" -Mode task -Plan <dir>/job.md -Task 1 -Base <base> -Model <model> -Effort <effort> -OutDir <dir> -Context <dir>/review-context.md`
   The log's `EXIT=` line: 0 is APPROVE, 3 is REVISE. Anything else: see "The Codex switch". An approving review can still hold findings: copy them under "For the owner".
4. On REVISE, sort every finding (below), fix what must be fixed, and write `<dir>/job-task-01-round-1-response.md`. Commit the fixes, the review and the response together, subject `<slug>: review fixes, round <n>, <n> findings, <n> fixed`.
5. When something was fixed, review the fixes (the `task_review_recheck` line): the same command with `-Round <n> -FixesOnly`. Sort and fix what it finds as in step 4 and review again, up to round 4. A round 4 that still says REVISE fixes nothing: check every finding and write it into `<dir>/open-after-review.md` for the owner, who is not a programmer (what the reviewer says, what the code does, whether it can happen in normal use and what it would cost, what you would do), with the response file beside the review as always; commit the three together, subject `<slug>: round 4 written up for the owner, <n> findings`.
6. Run the checks that touch the change again, on the last commit. Then close.

## Sorting the findings of a review

Read the whole review, then for each finding open the code and check the claim.

- Real, and it happens in the project's Situation: fix its cause, not only the reviewer's example, checking every path that changes the same state and what the fix could break. Response line: `fixed`, with what you did.
- Real, but it cannot happen there; or a remark about tests, wording or notes: do not fix it. Response line: `listed`, with why. Copy it under "For the owner".
- Wrong about the code: response line `not real`, with what the code does. Copy it under "For the owner" too: the reviewer gets no second say, so the owner sees what was refused and why.

One line per finding in `<stem>-round-<n>-response.md` beside the review. The next round refuses to run without it. When the fixes of one review turn into a rebuild of the task, stop and tell the owner; that is no longer a fix.

## A Normal or a Large job

1. **Large only.** Write a one-page design in the job folder and get the owner's OK with AskUserQuestion before any task is written.
2. Write the tasks in `job.md`. Each is small enough for one agent and names how to tell that it works. Pick each task's builder with the rules of rb-subagent-modelpicker, never below the floor of the `build` line, and show the picks as `[model · effort]` per task.
3. **Large only.** One review of the task list (the `plan_review` line): the review script with `-Mode plan -Plan <dir>/job.md -Model <model> -Effort <effort> -OutDir <dir> -Context <dir>/review-context.md`. Correct what is real. There is no second round.
4. Start the workflow `rb-workflow` with the Workflow tool; this skill is the owner's standing permission for it. Args:

```
{ "root": "<repository>", "dir": "docs/jobs/<folder>", "slug": "<slug>",
  "base": "<the full 40-character commit id the branch grew from, as git rev-parse prints it>", "codex": true, "checks": ["<each command of Checks>"],
  "tasks": [{ "n": 1, "title": "<title>", "model": "opus", "effort": "medium" }], "total": <the number of tasks in job.md>,
  "names": <for haiku, sonnet, opus and fable, the full name your own instructions give, such as { "opus": "Opus 5.5" }>,
  "models": <the "steps" object of models.json after the project's lines> }
```

The live view then shows "Task 2 of 5" and the model and effort behind every step.

5. When it returns, write its table into `job.md`: tick any finished task the workflow did not tick itself. Under "For the owner" go every `listed` and `not real` line of the response files, every finding of a review that approved, every fix that was not reviewed again, and a line that points to `open-after-review.md` when a row of the table has `open`. `codexDropped` not empty: tell the owner and set `Codex: off` in `job.md`. `stopped` not empty: see "When the job stops itself".
6. Close.

## Close

1. Set `Status: closed <date>` in `job.md` with the time the job took. When the job came from the project's open list, tick its item there with one line on what was built. Commit both with the job folder. Nothing changes on the branch after this.
2. Run the key check: `powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\skills\rb-workflow\scripts\secrets-check.ps1" -Base <base>` (add `-EnvPrefix <PREFIX>` when the project's Rules name one). Only exit 0 lets the job go on. On a hit (exit 1) nothing is merged or pushed: show the owner the lines with AskUserQuestion; a real key must leave the history and be replaced at its provider. On exit 2 the check did not finish: run it once more, then tell the owner.
3. Merge into main (`git merge --no-ff job/<slug>`). When main moved since the base, run the full Checks on the merged result before the push. Push when the project's Rules say so.
4. Tell the owner in plain words: what was built, how long it took, how many review rounds, and everything under "For the owner". When `open-after-review.md` holds a real defect, ask him with AskUserQuestion whether it becomes a job of its own.
5. When the job came from the open list, the next item is again his choice: ask him which one, as in Start, step 4. Never go on to another item by yourself.

## The Codex switch

Codex is on unless `job.md` says `Codex: off`. "Without Codex" turns it off from that point, "Codex on" turns it back; write it into `job.md` at once so a new session keeps it. While it is off, every review is done by a fresh Claude agent that did not build the work, at the claude side of the review line, under the same rounds and with the same files. Note under "For the owner" which tasks Codex has not seen.

When the review script fails (any exit other than 0 or 3: Codex is down, not logged in, or out of usage), do not wait and do not retry in a loop. Tell the owner, turn the switch off for the rest of the job and carry on. The workflow does the same by itself and reports it as `codexDropped`. A catch-up review by Codex of what it missed is run only when the owner asks.

To switch in the middle of a running workflow: stop it and start it again as below, with `"codex"` set to what the owner asked for.

## Stopping and going on later

"Stop after this task": the session cannot see where a running workflow is, so stop the workflow, bring the task under way to its end with the rules below, tick it, commit `job.md`, and stop.

To go on, in this session or a new one: read `job.md`, the git log of the branch and the job folder. A review is made when its file has a verdict line (a Codex review also has a `.sha` beside it); a file without one is a run that was cut off and is deleted. Walk the tasks that are not ticked, in order:

- Its newest review approved, or the response to it fixed nothing, or round 4 is made and answered (a REVISE of round 4 also has its section in `open-after-review.md`): it is finished. Tick it.
- A review of it is made and its fixes or the next round are not: finish it yourself with steps 4 to 6 of a Small job, then tick it.
- Its build is committed and no review is made: give it `"base": "<the commit before its build>"` in the args; the workflow starts it at the review.
- Nothing of it is committed: the workflow builds it.

Then start the workflow once with the tasks that are left, `"total"` still the number of tasks in `job.md`; to finish one task and stop, give it that task alone and `"skipBranch": true`. When every task is ticked and no whole-branch review is made, start it with `"tasks": []`. A whole-branch review that is made and not finished is finished by hand at its first missing step: sort and fix as in steps 4 and 5 of a Small job, with the review command `-Mode diff -Base <base> -Head HEAD` in place of `-Mode task ...`, the `branch_review_recheck` line for the later rounds, and the files `diff-<short>-round-<n>`, where `<short>` is copied from the name of the review file the script wrote, never typed, and `<slug> branch:` at the start of each commit subject; then the full Checks. A Small job is always finished by its own steps, never by the workflow.

A recorded review round is never run again; the script refuses it.

## When the job stops itself

Stop, report what is done and what is open, and wait for the owner when:

- a builder or a fixer is blocked, a review could not be made at all, or the Checks still fail after one repair. The workflow reports these as `stopped`; in a Small job you see them yourself;
- the job has taken twice its normal time: 30 minutes for Small, 2 hours for Normal, twice the estimate written in `job.md` for Large. Look at the clock whenever the turn is yours;
- a fix would change what the product does for its users, or what something costs. That is the owner's decision: ask it with AskUserQuestion.

Never run a fifth round, weaken a test, or widen the job to get past a stop. A weakness found in older code goes under "For the owner", not into this job.

## Changing this skill

A mishap earns at most one sentence here. No new script and no new check. This file stays under 200 lines and the workflow under 150: when one is full, something goes out before anything comes in. A change to this skill is itself a Small job.
