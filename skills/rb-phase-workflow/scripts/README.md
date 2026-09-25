# The Codex review gate

`codex-review.ps1` asks Codex, logged in with the owner's ChatGPT account, to review work without the
owner in the loop. Claude runs it, reads the verdict, and answers Codex in writing; the files under
the config's `reviews_dir` and `spec_reviews_dir` are the record of that conversation. The pipeline
itself was reviewed by Codex on 2026-09-14, in None Will Rise at
`docs/superpowers/reviews/2026-09-14-codex-pipeline-consult.md`; this version applies its accepted
recommendations.

Both scripts in this folder are config-driven. Every project value comes from
`.claude/rb-phase-workflow.json` under the git root, or from the file `-Config <path>` names. A
missing config file, a config that is not JSON, or a missing key is an error that names it and exits
2; there is no silent default. `references/config.md` in the skill documents every key.

`-Root <repository>` (1.0.6) names the repository a script works on, for `codex-review.ps1`,
`profile-check.ps1` and `codex-task.ps1` alike. Without it a script takes the git root of the current
directory, as before; with it, a relative `-Config` (and the harness's `-Plan`, `-Spec` and `-PromptOnly`) resolves
against that root only, so the directory the caller happens to be in never decides: a plan or spec
missing under the root is an error (exit 1), never read from the caller's folder, and an absolute
path is used as given. Both workflows pass the root
the launching session pinned.

The scripts live at `%USERPROFILE%\.claude\skills\rb-phase-workflow\scripts\`, a junction into the
`rb-claude` clone. Write that path with forward slashes when calling from a bash shell
(`$USERPROFILE/.claude/skills/rb-phase-workflow/scripts/codex-review.ps1`); the Bash tool strips
backslashes. The examples below run in Windows PowerShell 5.1 and spell out the skill folder.

## Modes

Task mode reviews one plan task's diff:

    powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/codex-review.ps1" -Plan <plans_dir>/<plan>.md -Task 4 -Base <sha before the task>

Plan mode reviews a whole plan against the approved spec:

    powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/codex-review.ps1" -Plan <plans_dir>/<plan>.md

Spec mode reviews the config's `spec` as a design document:

    powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/codex-review.ps1" -SpecReview

Diff mode reviews a whole branch as one body of work, with no task text: `-Base` without `-Task`
selects it. It embeds the plan's Global Constraints and the diff from the base to the head (or a
`git diff` instruction above 400,000 characters), names the Shared interfaces section by path, and
asks for what a per-task review cannot see: contradictions between tasks, documentation that drifted
from the code, stated behavior without a test. It is the review that runs after a plan's last task.

    powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/codex-review.ps1" -Plan <plans_dir>/<plan>.md -Base <sha the branch grew from>

Add `-Round N` for the second and later rounds of any mode.

Output: `task-04-round-1.md`, `plan-round-1.md` or `diff-<base>-round-1.md` (the base's seven
characters; the head each round reviewed is in the `.sha` file) under `<reviews_dir>/<plan slug>/`,
and `<spec>-round-1.md` under `<spec_reviews_dir>/`. Exit 0 is APPROVE, 3 is REVISE, 4 means the
review did not complete (Codex failed, wrote nothing, or wrote no verdict); nothing is recorded then,
so a failed run can never surface a stale verdict. Exit 5 is Codex's usage limit on every stored
login after the harness switched and retried (1.0.8, below); nothing is recorded then either. Exit 1
is a usage error and 2 is Codex or the config missing. `-DryRun` builds the prompt, prints its size and the fallbacks applied, and exits
without calling Codex. `-PromptOnly <file>` writes that same prompt to the file and exits 0 without
calling Codex and without writing a review, a `.sha` or a `usage.csv` row; the flipped assignment's
Claude gate reads it and writes those three records itself (`references/execution-protocol.md`).
Neither mode invokes Codex in any way, not even `codex --version` (the version prints as `dry-run`),
so neither needs Codex on the machine.

The first console line names the review, the round, the model, the effort, the Codex CLI version, the
skill version read from `VERSION` beside this folder, the head, the prompt size and the fallbacks.

## What the config decides

| Key | What the harness uses it for |
|---|---|
| `product`, `description` | the prompt's first sentence, "an independent reviewer for the `<product>` project (`<description>`)" |
| `spec` | the spec embedded or named by path in plan mode, and the document under review in spec mode; `-Spec` overrides |
| `reviews_dir` | plan, task and diff records, in `<reviews_dir>/<plan slug>/` |
| `spec_reviews_dir` | spec records |
| `codex.model` | the model; `-Model` overrides |
| `codex.effort.plan` | plan mode, every round |
| `codex.effort.task` | task mode, every round |
| `codex.effort.branch` | diff mode, every round |
| `codex.effort.spec` | spec mode, round 1 |
| `codex.effort.spec_recheck` | spec mode, round 2 and later |
| `codex.windows_sandbox` | Codex's native Windows sandbox mode; `-WindowsSandbox` overrides |

Effort follows the reasoning scope, not the round number: a round 2 fix that touches interfaces,
ordering, persistence or several files stays at the mode's effort. Pass `-Effort medium` explicitly
for a local, mechanical re-check, and `-Model` to try another model for one call.

## What the prompt carries

Every prompt embeds the review contract, the commit under review (Codex's checkout is pinned to it and
it may run `git diff` and `git show`), the plan's Global Constraints in task mode, and the task text with
its plan line number. Codex is told it has read-only access and must not run the test suites (they write
files); it parses and reasons in memory. Every finding carries an id (`F<round>.<n>`), which survives
into later rounds.

- Plan mode, round 1: the spec and the whole plan are embedded, since a first review has to read all of it.
- Plan mode, round 2 and later: the previous review, the response and the delta since the previous
  round are embedded; the plan and the spec are named by path, and Codex is told to read every task the
  delta touches and everything that produces or consumes what it touches. `-EmbedPlan` forces the round 1 shape.
- Spec mode: the spec is embedded in round 1 and named by path afterwards, with the delta embedded.
- Task mode: the task text, the changed-file list (unfiltered, then the reviewed subset when `-Exclude`
  is used) and the diff up to 400,000 characters are embedded; above that Codex is told to diff file by
  file, never to skip one.

Codex refuses prompts above 1,048,576 characters. When a prompt is over budget the harness drops the
embedded delta to a `git diff` instruction, then the embedded spec to a path, and stops with an error if it
is still too long; it never truncates the document under review. The console prints the prompt size and
the fallbacks applied.

`-Exclude <pathspec>[,<pathspec>]` leaves paths out of the embedded diff and says so in the prompt, with the
unfiltered changed-file list still shown; use it only with a reason (vendored addons, another plan's files
committed in the same range by a parallel session) and never for shared configuration the change depends on.
The config's `exclude` is the project's standing list; the workflows add the plan and its review folder.

## Rounds

Round 2 and later need the previous review and `<stem>-response.md` next to it (one line per finding id:
fixed with the commit, declined with the reason, or a question); the harness refuses to start without them.
Codex receives both and must mark every previous id resolved (it checked the correction), unresolved, or
withdrawn (it says why the finding was mistaken), carrying unresolved ids forward as findings.

Task reviews during execution stop after round 2: accepted findings are still fixed and verified, and an
unresolved disagreement goes to `open-disagreements.md` in the same folder so independent work is never
blocked on it; dependent work and the phase's acceptance wait for a written decision (the owner's when
Claude and Codex still disagree). Plan and spec reviews continue until APPROVE, but an unchanged
disagreement is not repeated: the next round asks for a counterexample, a reproducer, or an owner decision.
P3 never blocks.

## Records

Every completed review writes `<stem>.sha` (the commit it reviewed; the next round diffs from it) and
appends a row to `usage.csv` in the same folder: timestamp, review, round, model, effort, Codex CLI version,
head, prompt characters, fallbacks, elapsed seconds, input, cached input, output and reasoning tokens (from
the CLI's `turn.completed` event; `unknown` when absent), and the verdict. Prompt characters are not the
cost; the token columns are. The owner's login is a subscription, so no dollar figure is derived.

A round whose `.sha` exists is recorded, and a live run of it exits 1 before Codex reviews, naming the
file (1.0.6): a second run would overwrite the review the next round diffs from. `-DryRun` and
`-PromptOnly` write no record and still build a recorded round's prompt; the workflows' gates read a
recorded round instead of running it. The ad-hoc script of `rb-codex-review` refuses the same way.

## Profile check

`profile-check.ps1` is the mechanical half of the code-quality review, decided by a script so no model
reads a diff for it. It runs before the internal reviews and its report is committed with the task's
review files as `task-NN-profile.md` (`references/execution-protocol.md` in the skill).

    powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/profile-check.ps1" -Base <sha before the task> -Frozen <the plan's untouched paths> -Exclude <exclude>,<reviews_dir>/<plan>,<plans_dir>/<plan>.md -Out <reviews_dir>/<plan>/task-NN-profile.md

| Check | Fails when |
|---|---|
| frozen | a file under a `-Frozen` pathspec changed (the plan's untouched paths) |
| eol | a changed file is CRLF or mixed in the index |
| secrets | an added line or a commit message carries a key, a token, a bearer, or a connection string with a password to a non-local host; or an env file changed |
| randomness | under `checks.randomness.src_root` a file outside `checks.randomness.allowed` names the engine's random functions; under `python_root` anything imports `random` |
| imports | an added import in a changed `.py` under `python_root` is neither stdlib, nor on `python_allow`, nor a local module |
| sim-types | warns only: an added line under one of `checks.sim_types.roots` names a Node type or iterates `.keys()` or `.values()` |

`-Exclude`, `-PythonRoot`, `-PythonAllow` and `-Python` default to the config's `exclude`,
`python_root`, `python_allow` and `python`. `checks` is optional: a check whose block is absent is
reported as `SKIP` with the reason `no checks.<name> in the config` and decides nothing, and without
`checks.secret_env_prefix` the secrets check runs its generic patterns and `OPENAI_API_KEY` only.

Exit 0 is PASS (warnings allowed), 1 is FAIL, 2 a usage or config error. `-Exclude` keeps vendored and
review paths out of the line checks; the frozen check always looks at every changed file. The eol check
reads the index, so `-Head` other than the checkout is checked for everything but line endings.

## Mechanics

Codex runs `codex exec` with `--json`, `--color never`, `--sandbox read-only`, `--cd <repo>` and
`--output-last-message`, so it needs no command access beyond reading files and running git. On
Windows it also passes `-c windows.sandbox="unelevated"` (the config's `codex.windows_sandbox`;
`-WindowsSandbox elevated` to change it for one call): since Codex CLI 0.152 the read-only sandbox
rejects every command, `git` and `Get-Content` included, with "blocked by policy" unless a native
sandbox mode is named, and Codex then reviews the embedded text alone and reports a partial review
(the phase 3 plan's round 1 on 2026-09-15 did exactly that). The machine's own `~/.codex/config.toml`
may set `[windows] sandbox = "elevated"` too; the flag makes the gate independent of it. Sessions are
kept, so the owner can read them in their Codex app. The prompt tells Codex that "No findings" is
welcome, to avoid review churn, and that anything it could not read goes under Evidence checked
rather than into a guess.

A usage limit is handled by the harness itself (1.0.8). When Codex exits without a review and its
JSON event stream, or the session log it wrote since the attempt started (the prompt's own echo
skipped), carries `usage_limit_exceeded`, `usage_limit_reached` or "usage limit", the harness runs
`codex-account.ps1 -Other`, prints `Codex usage limit on the live login '<a>'; switched the login to
'<b>' and retrying.`, and runs the review once more. A limit on that login too, or no other stored
login, is exit 5 (`Codex usage limit on every stored login`): nothing is recorded, and both workflows
stop the run at that gate until a usage window resets; no agent switches, copies or edits an auth
file. `codex-account.ps1` is the only thing that touches a login: `-List` prints each stored login
(`%USERPROFILE%\.codex\auth.<name>.backup.json`) with its email and plan and marks the live one
`* live`; `-Other` makes the one stored login that is not live the live one, exit 3 when there is
none; `-Use <name>` makes `<name>` live; both save the live `auth.json` over its own backup first, so
tokens Codex refreshed are kept; `-Add <name>` stores another login. It prints no token.
`-CodexDir <folder>` works on another Codex home, `$env:CODEX_HOME` when set and otherwise
`%USERPROFILE%\.codex`; `tests/codex-account.tests.ps1` uses a throwaway one.

## The Codex runner

`codex-task.ps1` has Codex implement or fix one plan task while the runner validates, reruns the
config's `verification_commands` and commits, on `codex.sol_model` (`codex.model` when absent, 1.0.6)
at `codex.effort.implement` unless `-Model` or `-Effort` says otherwise (`-Plan <plan> -Task N -Base <sha>`, plus
`-Fix <review file>` for one fresh session per finding). `-Status -Plan <plan>` prints where every
task stands. The rest of its contract:

- `-Context` and `-Frozen` take an array or one comma-separated string, since `powershell -File`
  binds `a.md,b.md` as a single argument.
- A Files line may spell later paths short (`a/b/first.md`, `second.md`); they are read under the
  first path's folder as well as literally. Plans should still spell paths in full.
- A job that stopped keeps its session. `-Resume` continues that session and sends, after the
  unchanged packet, why the last attempt stopped (the journal's `failure`); `-Note <file>` adds new
  information, such as session evidence. A new job takes new information through `-Context`.
- A rejected result whose draft should not be continued: `-Restart [-Note <file>]` saves the draft
  as `<id>-attempt-N-draft.md` in the journal folder, puts the job's own paths back to its start
  (restoring tracked files, deleting new ones; never a pre-existing change), and runs the job in a
  fresh session whose packet quotes the failure, the note and the draft. Completed jobs stay.
- A fix Codex cannot make inside its rules, or one that changes no implementation file, is
  `declined` with the reason or the note in detail, never `blocked` and never `fixed`: `fixed`
  always means one implementation commit.
- A `-Note` file may lie inside the repository as a new untracked file or a clean tracked one: the
  runner reads it before any cleanup, and never stages, restores or deletes it. The job journal keeps
  its path and hash (`note_files`), so a change Codex makes to it is rejected before anything is
  staged, on that run and on every later recovery of the job.
- The runner writes each commit: the subject is the first line of `summary`, kept whole when the
  task names it (in backticks or double quotes) and otherwise cut to 70 characters, or the finding
  id's commit subject, the body the first notes paragraph that is not a
  heading, and no trailer.
- Codex ends the notes with `Session acceptance:` and the steps only a Claude Code session can run.
  The session runs them in a throwaway clone and writes `task-NN-acceptance.md` beside the reviews
  before the gate, which judges those steps from it.

## Config migration

`migrate-config.ps1` (1.0.7) migrates a project's config to the skill's `VERSION`; the entry step runs
it when `skill_version` is behind, so no owner edits a version by hand.

    powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE/.claude/skills/rb-phase-workflow/scripts/migrate-config.ps1" [-Root <repository>] [-Config .claude/rb-phase-workflow.json] [-DryRun]

It applies the steps of `../templates/migrations.json` from the config's version on: a key still at
an old template default takes the new one, a key the owner set otherwise is kept and printed as the
owner's choice, an absent added key is written, and a key a release dropped is removed. The file keeps its key order and formatting and is
written UTF-8 without a BOM, LF. One line per change; `-DryRun` writes nothing; a current config
prints `nothing to migrate`. Exit 1, with nothing written, on an unreadable config, a
`skill_version` newer than `VERSION` or a version with no step. `-Migrations <file>` names another
steps file, for the tests.

## The trail

`trail.ps1 [-Root <repository>] [-Config <path>]` prints what the entry step routes on, small facts
only: the config's `skill_version`, the listing of `plans_dir`, the newest plan's review folder and its
committed `progress.md` (HEAD, never the working tree), the listing of `handoffs_dir`, the spec's
status line, the listing of `spec_reviews_dir` and the last ten commits. A repository without a config
reports first-time setup. Every report ends with a NEXT line telling the session to write its
"Next step:" announcement before any other tool call. It writes nothing.
