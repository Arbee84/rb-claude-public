# The lifecycle of a phase

How a phase goes from an idea to a build the owner plays. The owner writes no code: they own the design, the money and the art calls, and every model decision below is the owner's standing setup. Project-specific names (the spec, the notes file, the folders) are the config's keys, written `config.<key>`.

## The loop

1. **The owner plays and thinks.** Between phases the owner walks the previous phase's play kit
   (`config.results`), answers the owner steps of the owner handoff
   (`config.handoffs_dir/<date>-<phase>-owner-session.md`), and writes thoughts into
   `config.owner_notes`. `config.owner_notes` is the owner's notes file: sessions read it, discuss
   it, and append an indented `decided YYYY-MM-DD: ...` line under a bullet once it is decided;
   nobody but the owner deletes a bullet, and a bullet without a decision line is not decided.
2. **Two Opus 5.5 sessions plan.** The owner opens a fresh Claude Code session on Opus 5.5 at high
   effort and asks `/rb-phase-workflow start the first phase` or
   `/rb-phase-workflow start the next phase`. Planning runs in two halves:
   - half A: the notes, the consults, the spec revision through `rb-review-loop` (kind spec), the planning handoff; see [planning-protocol.md](planning-protocol.md#half-a-the-spec).
   - half B: the plan through `rb-review-loop` (kind plan), the execution prompt; see [planning-protocol.md](planning-protocol.md#half-b-the-plan).
   Planning is not unattended the way execution is: a question only the owner can answer is a pause
   or a question at the end of the session, never a guess written as a decision line.
3. **The owner answers.** Decision lines into `config.owner_notes` and the plan's open questions; if an answer
   changes the plan, the planning session (or a fresh one) revises and re-reviews it.
4. **A fresh Opus 5.5 session executes.** The owner opens another fresh session on Opus 5.5 at medium
   effort (1.0.6) and pastes the execution prompt. That session is the orchestrator and reads nothing
   large: it launches the rb-phase-execution workflow (workflows/rb-phase-execution.js), which ends with the whole-branch review.
   Each task runs through a dispatch scout, an implementer (opus at medium for code, sonnet at
   medium for documentation and scripts, opus at high for a task the plan raises),
   the profile check, two internal reviews, two Codex rounds with a verifier and a fixer, and a
   record commit. See [execution-protocol.md](execution-protocol.md) for the workflow's arguments,
   recovery rules and whole-branch review. On successful live completion the session pushes,
   confirms CI, writes `config.results`'s final state if the plan's last task did not, and writes
   the owner handoff. A non-null `stoppedAt` or a fixture dry run never pushes or writes that handoff.
5. **Back to step 1.**

## The standing rules every session applies

- **Models.** Opus 5.5 at both ends of a phase (the owner's decisions of 2026-09-22 and 2026-09-23):
  the planning sessions at high effort, the execution launch and the phase close at medium (1.0.6;
  that session launches a workflow and reads its table, and the workflow's agents carry their own
  models). On Anthropic's FrontierCode chart Opus
  5.5 at medium or high beats Fable 5.1 and Opus 5 at a fraction of the cost, and scores lower at
  xhigh than at high, so no opus role runs at xhigh. The implementer and the fixer of a task that
  changes code run on Opus 5.5 at medium (the owner's decision of 2026-09-23): on the same chart it
  scores slightly higher at medium than at high (54.7 against 54.0) at about 70% of the cost, and a
  plan raises a task to high only when it is unusually risky. Phase 0 is the exception: its brainstorm runs on
  Fable 5.1 at high effort (the owner's decision of 2026-09-23), because shaping a new project from
  nothing is open-ended judgement where the broadest model pays. Fable also stays an owner option for
  a session whose work is prose where voice matters (a spec rewrite, player-facing text). The config's `models` block
  names the model behind each agent tier; sonnet for digests, surveys and research tables; opus for verification
  and review-style reads; every spawned agent names its model (the `agent-model-guard` hook in
  `.claude/settings.json` refuses one that does not).
- **Codex** is the second model on everything that counts as done: consults, the spec, the plan,
  every task. It gates on gpt-6-astra at high: tasks, consults, and the spec's and the plan's
  reviews (1.0.6; their first rounds ran at xhigh before). In the flipped assignment, where opus gates, Codex
  implements on gpt-6-sol at medium (at high for a task the plan raises), reviews code quality and
  verifies on gpt-6-sol at high, and reviews spec compliance, verifies a P1 and the whole branch, and
  maps the seams on gpt-6-astra. Every phase closes with a whole-branch review in diff mode over the phase's base, focused
  on a seam map, round 1 at xhigh and round 2 at high, two rounds at most, before the push: the
  owner's standing rule since 2026-09-22 (before that it ran only when asked). A phase with one task,
  or with nothing on its seam map, records a skip instead (execution-protocol.md). When
  Codex hits a usage limit mid-run, the review harness switches to the other stored login itself
  (`codex-account.ps1 -Other`, 1.0.8) and retries once; when every stored login is limited it exits 5
  and the run stops until a usage window resets. Nobody copies an auth file by hand.
- **The spec is never edited by a plan or by execution**; proposals go to the plan's Spec proposals
  section and to `config.results`, and the next planning session folds them in.
- **No external playtest** until phase 10: the owner plays every phase's build first, with the
  play kit the phase's last task writes.
- **Art** provenance (spec decision 20): nothing under `art/` is written by a phase unless the
  plan says so; provider and art-route choices are the owner's, presented with numbers.
- **Commits**: implementers commit with `git add <paths> && git commit -F <msg> -- <paths>` in one
  step; LF endings; `config.text_rules`.

## Where things live

Paths are relative to the project root. See [config.md](config.md) for the schema and examples.
The skill supplies `execution-protocol.md`, `workflows/rb-phase-execution.js`, and
the harness (scripts/codex-review.ps1); its script usage is in `scripts/README.md`.

| Config key | Purpose |
|---|---|
| `config.skill_version` | The VERSION the config was written or last migrated under. Behind `VERSION`, the entry step runs `scripts/migrate-config.ps1`, which takes the new template defaults and keeps the owner's values, and commits the config alone (1.0.7). |
| `config.product` | The product name, used in prompts and text rules. |
| `config.description` | One paragraph for the first line of every Codex prompt; a new project uses a placeholder until phase 0 derives it from the approved spec. |
| `config.owner_notes` | The owner's notes file. |
| `config.spec` | The design document. |
| `config.plans_dir` | The plans folder. |
| `config.reviews_dir` | Plan and task review records, one folder per plan slug. |
| `config.spec_reviews_dir` | Spec review records. |
| `config.consults_dir` | Codex consult records. |
| `config.handoffs_dir` | Prompts and handoffs. |
| `config.results` | The per-phase results file pattern; {N} is the phase number. |
| `config.phase_pattern` | How a plan or handoff names its phase; {N} is the phase number. |
| `config.verification_commands` | Commands every implementer and fixer runs, in order. Before a suite exists, use the bootstrap command until phase 1 replaces it. |
| `config.suite_shape` | What a passing verification run prints. |
| `config.python_root` | The Python tree. |
| `config.python_allow` | The Python import allowlist. |
| `config.python` | The Python interpreter. |
| `config.exclude` | Pathspecs excluded from reviewed diffs; the plan and its review folder are always added. |
| `config.checks` | Optional profile checks and their roots; an absent check is reported as skipped. |
| `config.checks.randomness` | Optional randomness check configuration. |
| `config.checks.randomness.src_root` | Source tree scanned for randomness. |
| `config.checks.randomness.allowed` | Files allowed to use randomness. |
| `config.checks.sim_types` | Optional simulation type check configuration. |
| `config.checks.sim_types.roots` | Trees scanned for simulation type violations. |
| `config.checks.secret_env_prefix` | Optional project environment-variable prefix for secret checks. |
| `config.text_rules` | Rules every implementer states. |
| `config.commit` | Commit staging and push settings. |
| `config.commit.staging` | Explicit-path staging and commit command. |
| `config.codex` | Codex harness and implementation settings. |
| `config.codex.model` | Codex model. |
| `config.codex.sol_model` | Optional (1.0.6): the model Codex implements on; `codex.model` when absent. |
| `config.codex.effort` | Reasoning effort by mode. |
| `config.codex.effort.spec` | Effort for the first spec review. |
| `config.codex.effort.spec_recheck` | Effort for spec review rounds 2 and later. |
| `config.codex.effort.plan` | Effort for plan reviews. |
| `config.codex.effort.task` | Effort for task reviews and round 2 of the whole-branch review. |
| `config.codex.effort.branch` | Effort for round 1 of the whole-branch review. |
| `config.codex.effort.implement` | Effort for Codex implementation and fixes, used from Task 10. |
| `config.codex.windows_sandbox` | Windows sandbox mode. |
| `config.codex.auth_accounts` | Number of Codex authentication accounts. |
| `config.models` | Optional role table overrides where a project differs from the protocol. |
| `config.commit.push` | Optional boolean, true when absent. First-time setup writes false if there is no origin and the owner declines to add one; push steps then print "no push: this project has no origin remote". Workflows do not read it. |
