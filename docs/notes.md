# Notes

## 2026-09-22: two follow-ups from the 1.0 build (owner agreed)

- The flipped fix packet should tell Codex to return a `declined` disposition with the reason, not a `blocked` status, for a concern that needs work outside its rules (outside the repository, a commit, a workflow launch). The round 2 gate then judges it as a disagreement and the run continues; today a block stopped the run twice (Tasks 4 and 5) for concerns of that kind.
- The shared harness (`scripts/codex-review.ps1`) should tolerate stderr from `codex --version`: inside the Codex sandbox that call printed an access-denied warning about stale arg0 temporary directories, and `$ErrorActionPreference = "Stop"` turned the warning into a failed review (Task 4's acceptance).
- The runner `codex-task.ps1` should read a Files list line such as "- Create: `a/b/first.md`, `second.md`, `third.md`" as three paths under the first path's folder; it matches each backticked path literally, so Task 7 failed validation on `templates/execution-prompt.md` although Codex had created it where the plan meant. The plan shape reference should also say to spell every path in full.

## 2026-09-22: the remaining flipped-loop gaps found during the 1.0 build (owner agreed: Task 13, v1.0.1)

- No way to give a blocked or rejected Codex job new information: the packet is immutable and `-Resume` re-sends it unchanged. The runner should carry the failure reason, or accept a context note, on resume.
- A fresh job cannot start over pre-existing edits (the no-new-change rule), so recovery from a rejected result needs a defined path; today the session preserved Codex's draft, reverted the tree and re-ran with the draft as context (Tasks 7 and 10).
- Acceptance that only a Claude Code session can perform (workflow launches, `/rb-phase-workflow`) needs a place in the flipped packet and a defined evidence path to the gate; today the session ran them in throwaway repositories and passed an evidence file as `-Context`.
- `scripts/gate-prompt.md` must tell the gate to escape pipes inside table cells (`\|`): the runner's findings parser rejects a row with the wrong cell count (Task 6 round 1).
- Multiple `-Context` files cannot be passed to `codex-task.ps1` through `powershell -File` (the array binds as one string); the workflow's runner agent will hit this.
- The Skill tool cannot launch `rb-review-loop` or `rb-phase-execution` (their Invoke line passes the arguments as one unparseable string); every launching session fell back to the Workflow tool by name.
- Plan text that dictates a commit trailer or an exact commit subject conflicts with a Codex writer (Task 10 round 1, F1.1 and F1.2); plan-shape guidance and the flipped implementer and reviewer prompts must agree on who writes and how subjects are formed.
- A notes-only resolution of a finding cannot be expressed: the runner accepts `fixed` only with an implementation commit, and Codex reports a notes-only resolution as `fixed` every time (Task 10 round 1, F1.3, three sessions). The fix packet must say to return `declined` with the detail for a notes-only or no-change resolution, or the runner must accept it.
- The gate's usage rows say `claude-opus-5` for whatever the `opus` alias resolves to; record the model the harness reports.

## 2026-09-23: follow-ups after the 1.0.1 build (for 1.0.2)

- Owner request: show the effort next to the model in every workflow agent label (for example `review:spec:11 · opus high`), so the `/workflows` view shows it; update the label assertions in `check-execution.js` and `check-review-loop-records.js`.
- `rb-phase-execution` should keep only the first token of a returned commit (`fdcd7bd <subject>` stopped Task 12 twice as a failed fix); fixers never see `carryOvers`, so the prompt alone cannot prevent it.
- `rb-review-loop`'s account switch copies `~/.codex/auth.*.backup.json` over `auth.json` itself; the auto-mode classifier flagged that as credential exploration and blocked the rerun. Call `%USERPROFILE%\.claude\scripts\codex-account.ps1 -Use <other>` instead (it also saves the live login's refreshed tokens first).
- Task 11 Steps 15 and 16 (a fresh session running `/rb-phase-workflow` in a scratch repository) are OPEN by the owner's decision: a headless session cannot approve the `.claude/` write. Run them interactively, for example at the start of the next real project; `task-11-acceptance.md` has the partial evidence.
- The restored ad-hoc `/rb-codex-review` script (O2.1, O2.2 of the whole-branch review): `-Round 2` cannot find round 1 in diff, commit and uncommitted modes because the review name carries the head, the commit or a timestamp; `-OutDir` must already exist.
- The rb-review-loop `onlyTask` plan review of Task 13 wrote its rounds to `reviews_dir/<plan>/plan-round-N.md` numbered from 1, while the plan's earlier rounds 1 to 6 are in `docs/reviews/plan/`; decide one home and one numbering for plan rounds.

Status 2026-09-23: every follow-up above shipped in 1.0.2 (Task 14), except Task 11 Steps 15 and 16, which stay OPEN for an interactive session.

## 2026-09-23: 1.0.6 (owner decisions; two tasks, one release)

Task 18, the root and the model table:

- Pin the repository root. Workflow agents run in the launching session's current directory, so a
  session that `cd`s into another repository sends them there (Task 17's first run wrote checkpoints
  into None Will Rise). Both workflows resolve the absolute root once at launch and put it at the top
  of every agent prompt, with the rule to work only inside it through absolute paths and `git -C`,
  never `cd`. `codex-task.ps1`, `codex-review.ps1` and `profile-check.ps1` take `-Root` (default:
  today's `git rev-parse --show-toplevel`), and the workflows pass it.
- Codex implements on `gpt-6-sol` at medium (Codex's own advice, 2026-09-23); a task the plan's
  Suggested table raises runs at high in the flipped assignment too; the flipped fixer keeps the
  implementer's model and effort. Codex keeps reviewing on `gpt-6-astra`.
- Review efforts: spec and plan gates at high (were xhigh); the whole-branch round 1 stays at xhigh;
  rechecks, task gates and the whole-branch round 2 stay at high.
- `rb-review-loop`'s verifier and fixer run on opus at medium (were high).
- Sessions: phase 0 on Fable 5.1 at high; planning on Opus 5.5 at high; the execution launch and the
  phase close on Opus 5.5 at medium. The closing lines and templates name these.
- The README's "Who runs what" tables (drafted 2026-09-23, uncommitted) ship with the release.

Task 19, Codex's roles in the flipped assignment (the flipped column mirrors the normal one with
sonnet to sol and opus to astra; no reviewer inside the gate's scope runs on the gate's model; every
gate finding is verified by the other vendor):

- Spec-compliance reviewer: Codex `gpt-6-astra` at high (was sonnet).
- Code-quality reviewer: Codex `gpt-6-sol` at high (was sonnet).
- Task verifier: Codex `gpt-6-sol` at high, `gpt-6-astra` at high when a P1 is among the findings
  (was sonnet high, xhigh on a P1).
- Whole-branch verifier: Codex `gpt-6-astra` at high (was sonnet).
- Seam map: Codex `gpt-6-astra` at medium (was opus; opus is the flipped gate, and the map steers it).
- Unchanged: scouts, profile check and record steps on sonnet at low; the disagreements writer on
  opus at medium (it records both sides for the owner, it does not decide).

Deferred: Codex suggested tightening the gate prompt (separate blockers from suggestions, require a
concrete failure scenario per finding, focus re-checks on the fixes) after plan reviews ran 9 to 12
rounds. Not in 1.0.6.

## 2026-09-23: after the 1.0.6 acceptance (follow-up, shipped in 1.0.7)

- The task record step leaves staging to its agent (sonnet, low), which lists the review files to stage
  "if they exist". In two of three fixture dry runs during the 1.0.6 acceptance it committed only
  `progress.md` and left `task-01-notes.md` or `task-01-profile.md` untracked. The real records of
  Tasks 18 and 19 were complete. The workflow could compute the exact path list itself and have the
  agent stage exactly that list, then check `git status` for any listed path left behind.
  Shipped in 1.0.7: the task record, the whole-branch record and `rb-review-loop`'s record steps run
  staging commands the script computes and stop on any listed file left uncommitted.
