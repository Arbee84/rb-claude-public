# Codex consult: model roles, the flipped assignment and effort levels

Run 2026-09-22 by the session designing the rb-phase-workflow skill: `codex exec`, gpt-6-astra, effort xhigh, read-only sandbox, working directory the None Will Rise repository at 818c542, 321 seconds. Prompt and answer verbatim. The owner's question: implementation costs more than review, so the roles should be able to flip (Codex implements, Claude reviews) when one subscription window is nearly empty; how should models and effort be assigned per task type in both directions?

## Prompt

You are Codex, consulted as a second opinion on the design of a development loop, not as a reviewer of a diff. You have read-only access to the None Will Rise repository at the working directory; read `docs/superpowers/execution-protocol.md` (the roles table and the per-task steps), `.claude/workflows/phase-execution.js` (the orchestration script), `tools/review/codex-review.ps1` (how you are invoked today) and `docs/superpowers/reviews/impl/2026-09-20-phase-5b-formation-and-maps/usage.csv` (your own cost per round) before answering. Do not modify anything. Answer in markdown, at most 1,500 words, with the two tables asked for below; be concrete and prefer numbers to adjectives.

## The loop as it stands

The owner (a solo developer who writes no code) runs every phase of a project through the same loop: one Claude session plans (a spec revision and a plan, each reviewed by you until APPROVE), the owner answers open questions, and one Claude session executes the plan through a workflow script that runs each task through a dispatch scout, an implementer, a mechanical profile check, two internal Claude reviews (spec compliance on opus, code quality on sonnet), then your review as the gate (up to two rounds, each finding verified by a Claude verifier and fixed by a Claude fixer), then a record commit. The phase ends with your review of the whole branch. The loop is being moved into a reusable skill so any project can run it; the per-project config will carry a `roles` block.

Today's model assignments (Claude side): implementer opus at high for interfaces, persistence, concurrency, simulation and money, sonnet at high for ports and adapters over settled interfaces, sonnet at medium for documentation and wiring; spec-compliance reviewer opus high; code-quality reviewer sonnet high; verifier sonnet high, opus high when a P1 is among the findings; fixer the task's model and effort; scouts, gate runner and record step sonnet low. Your side: gpt-6-astra at high for task rounds, xhigh for plan, spec and whole-branch rounds. Effort levels available on the Claude side are low, medium, high, xhigh and max on sonnet 5, opus 5 and fable 5.1; on your side low, medium, high and xhigh.

Costs observed (phase 5b, this repository): one of your task review rounds is 200k to 420k input tokens of which 80 to 85 percent are cached, 1k to 3k output, 60 to 120 seconds. A plan round is 0.8M to 1.8M input, 6k to 14k output, 4 to 9 minutes. The Claude side is not metered per task in the records, but one implementer plus the two internal reviewers, the verifier and the fixers run dozens of turns each per task, and the orchestrating session of phase 5 reached 800k tokens of context before the script took over the orchestration.

Both sides run on subscriptions with usage windows (a ChatGPT account for you, a Claude account for Claude), and the windows empty at different times. The owner wants the loop to keep going when one side is nearly out: the roles should be able to flip so that you implement and fix while Claude gates and verifies, keeping the rule that a different model reviews than implemented.

## The questions

1. **Role assignment by task type.** Give a decision table: rows are task types (new interface or schema, persistence and migrations, concurrency or determinism-sensitive simulation code, money and settlement logic, a port or adapter over a fixed interface, a mid-size feature over settled interfaces, content and data files, documentation and scripts, end-to-end wiring, a bug fix from a review finding); columns are the role (implementer, spec-compliance reviewer, code-quality reviewer, gate reviewer, verifier, fixer); cells give the model and the effort level for the normal assignment (Claude implements, you review) and for the flipped assignment (you implement, Claude reviews). Say which cells you are unsure about and why.

2. **Driving you as an implementer.** Today you run through `codex exec` in a read-only sandbox with one prompt. As an implementer you would need to edit files, run the verification commands and commit. State the invocation you recommend (sandbox mode, whether one `codex exec` per task or a session, how the task text, the Shared interfaces section, the verification commands and the commit rules should be given to you, how your result should be reported back in a fixed compact shape so an orchestrator that reads nothing large can continue), the effort level you would want for implementation work versus review work, and the failure modes to guard against (partial edits, an uncommitted tree, a suite left red, a commit that sweeps unrelated files, the usage limit mid-task).

3. **When to flip.** Propose the rule the config should encode: per phase or per task, and what signal decides it (the owner's word, a remaining-window estimate, a fixed alternation). If you recommend a mixed assignment inside one phase (for example you implement the ports and Claude the simulation code), say so and why.

4. **The flipped review.** When Claude is the gate, what should its review prompt keep from your current review prompt (the severity definitions, the fixed markdown output, "No findings is welcome", the evidence-checked section) and what should change because the reviewer is now the model that did not implement but shares a vendor with the verifier?

5. **Effort levels.** For each role, is the current effort right? Where would a lower level lose nothing (cite what the role reads and produces), and where would a higher level pay for itself?

Close with a table of every recommendation as one line each, marked "recommend" or "option", so the owner can decide from the table alone.

## Answer

**Choose roles per task, preserve an independent gate, and make completion a script-checked condition.** Changing effort levels comes after those three decisions.

I read the [protocol](C:/Users/you/Dev/NoneWillRise/docs/superpowers/execution-protocol.md), [workflow](C:/Users/you/Dev/NoneWillRise/.claude/workflows/phase-execution.js), [review wrapper](C:/Users/you/Dev/NoneWillRise/tools/review/codex-review.ps1), and [usage records](C:/Users/you/Dev/NoneWillRise/docs/superpowers/reviews/impl/2026-09-20-phase-5b-formation-and-maps/usage.csv). No files were modified.

The CSV contains **17 task rounds: 10.93M input tokens, 88.1% cached, median 515k input and 119 seconds**. The largest round used 2.26M input and 312 seconds. Three plan rounds consumed 3.83M input and 17.5 minutes. These are usage measurements, not a conversion into subscription allowance.

Each cell below is **normal / flipped**. **O** = Opus 5; **S** = Sonnet 5; **G** = gpt-6-astra. **m/h/x** = medium/high/xhigh. These are proposed starting assignments, not measured comparative rankings.

| Task type | Implementer | Spec-compliance reviewer | Code-quality reviewer | Gate reviewer | Verifier | Fixer |
|---|---|---|---|---|---|---|
| New interface or schema | O-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | O-h / G-h |
| Persistence and migrations | O-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | O-h / G-h |
| Concurrency or deterministic simulation | O-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | O-h / G-h |
| Money and settlement | O-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | O-h / G-h |
| Port or adapter, fixed interface | S-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | S-h / G-h |
| Mid-size feature, settled interfaces | S-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | S-h / G-h |
| Content and data files* | S-m / G-m | O-m / S-m | S-m / S-m | G-m / O-m | S-m† / S-m† | S-m / G-m |
| Documentation and scripts* | S-m / G-m | O-m / S-m | S-m / S-m | G-m / O-m | S-m† / S-m† | S-m / G-m |
| End-to-end wiring | S-h / G-h | O-h / S-h | S-h / S-h | G-h / O-h | S-h† / S-h† | S-h / G-h |
| Local bug fix from a finding* | S-m / G-m | O-m / S-m | S-m / S-m | G-m / O-m | S-h† / S-h† | S-m / G-m |

Here, independence is mandatory for the **gate versus every implementer/fixer contributing to its scope**. Internal checks can share the implementation model, as today.

\* Classify by consequences: settlement data belongs under money; migration scripts under persistence. A bug fix inherits its affected domain unless its cause and correction are local and demonstrated.

† Normal P1 verification: **O-h**. Flipped P1 verification: **S-x**, keeping it distinct from the Opus gate; unresolved disputes need another independent assessment or the owner.

I am least certain about **S-h flipped spec review, S-x P1 verification, and medium review cells**: the records contain no controlled comparisons. Fable 5.1 and Claude max have no demonstrated advantage here; I would not make either a default.

For implementation, use **one fresh `codex exec` per task**, plus fresh fixer calls. Save the session ID and resume that exact session only for interrupted work on the same task. Avoid a phase-long Codex conversation.

Using the executable resolution already in your wrapper:

```powershell
$TaskPrompt | & $Codex exec --model gpt-6-astra `
  -c 'model_reasoning_effort="high"' `
  -c 'windows.sandbox="unelevated"' `
  -c 'approval_policy="never"' `
  --sandbox workspace-write --cd $TaskRoot `
  --json --output-schema $Schema `
  --output-last-message $Result - > $Events
```

The installed CLI supports these flags; structured output and explicit-session resume are documented in [OpenAI’s non-interactive guide](https://learn.chatgpt.com/docs/non-interactive-mode).

**Put committing in a trusted runner.** Codex edits, tests, and supplies the proposed paths/message; the runner validates and commits them. Default `workspace-write` protects `.git`, so it does not guarantee unattended `git commit`. This avoids widening the agent’s permissions merely to record its work. [Sandbox documentation](https://learn.chatgpt.com/docs/agent-approvals-security)

Generate an immutable task packet without a model reading the whole plan. Include:

- Exact task text, Shared interfaces, Global Constraints, cited spec paths/ranges, carry-overs, base SHA, and input hashes.
- Starting files, allowed changes, frozen paths, and permission to inspect relevant dependencies.
- Exact verification commands, required environments, success markers, and permitted skips.
- Explicit staging paths; new commits only; no amend, push, or unrelated cleanup; correct model attribution.

Keep detailed logs on disk. Extend today’s compact report to:

```text
task, attempt, status[ready|blocked|interrupted],
base, head, session_id, commits[],
checks[{id,exit,passed,failed,skipped,environment,log}],
changed_paths[], unexpected_paths[], dirty_paths[],
deviations[], blockers[], notes_path, summary<=120_words
```

The runner supplies authoritative Git fields and promotes `ready` to `done` only after validation.

Guard the failure cases mechanically:

- **Partial edits/usage limit:** persist attempt, stage, session ID, base, and worktree; preserve changes; never blindly redispatch.
- **Uncommitted tree:** distinguish expected notes/logs from unfinished code; prohibit advancement with unexplained changes.
- **Red suite:** require command exits and failure-marker checks; missing results mean unknown, never zero failures.
- **Unrelated commits:** use a clean isolated checkout, explicit staging, and inspect the staged path list before committing.
- **Failed calls:** stop on missing reviewer/verifier output, blockers, or persistent profile failures.

These checks matter because today’s workflow logs implementer blockers and persistent profile failures without necessarily stopping.

For routing, encode `normal`, `flipped`, and `auto`, with an owner override. Decide **before each task**, then retain that assignment through fixes. An interrupted task requires recovery and writer-provenance checks before reassignment.

Initially, use the owner’s window report. Later, meter both providers and estimate each assignment’s **complete task cost**, including two gates, verification, and fixes. A provisional admission rule is:

`remaining allowance >= 1.5 × estimated task cost + reserved branch-review cost`

Evaluate that separately for both providers and each binding window. Calibrate estimates from observed allowance changes; cached token counts alone do not establish them. Fixed alternation ignores task size and reset times. If neither assignment fits, wait.

Mixed phases are useful: start by trialling Codex on ports while retaining Claude on simulation. This is a bounded experiment, not an established capability ranking. For mixed branches, assign review ownership by writer and have both reviewers inspect cross-task interactions.

The flipped gate should retain the current **P1/P2/P3 definitions, exact Markdown, “No findings” instruction, evidence checked, questions, stable IDs, and resolved/unresolved/withdrawn dispositions**. Replace vendor-specific wording with role names and bind evidence to a commit.

Use a fresh gate session without internal reviewers’ conclusions on round one. The verifier must independently establish trigger reachability and expected behavior; agreement between Claude models is not independent evidence. Missing material must prevent approval through a separate completeness status. After round-two fixes, require targeted independent closure; the two-round cap must not turn unresolved blockers into success.

Current high effort is appropriate for behavioral implementation, semantic reviews, and verification. Raise end-to-end wiring from medium to high: ordering, lifecycle, and error propagation span settled interfaces. Reserve xhigh implementation for demonstrated invariant difficulty or repeated failed attempts.

Scouts read headings/task metadata and return ranges or routing decisions; low is sufficient. Gate runners parse output, record steps stage prescribed files, and profile checks are mechanical: replace these with scripts where possible. Disagreement writing remains medium because it synthesizes positions. Keep plan/spec/branch review xhigh initially; your wrapper already lowers later spec rounds to high. No semantic effort reduction can honestly promise zero loss without measurement.

| Decision | Recommendation |
|---|---|
| recommend | Route per task; retain the assignment through its fixes; allow owner override. |
| recommend | Keep gate models distinct from all writers in their reviewed scope. |
| recommend | Start with the role matrix; use high for behavioral work and wiring, medium for bounded mechanical work. |
| recommend | Use one fresh Codex execution per task/fix; resume interruptions by exact session ID. |
| recommend | Use workspace-write; let a trusted runner validate paths and create commits. |
| recommend | Supply immutable task packets and schema-validated compact results. |
| recommend | Persist task stages and partial trees; stop on missing evidence, blockers, or failed checks. |
| recommend | Keep review semantics and formatting vendor-neutral; require independent evidence and final-fix closure. |
| recommend | Meter both providers; reserve complete-task and branch-review capacity before dispatch. |
| recommend | Replace mechanical agent roles with scripts; retain low effort where agents remain. |
| recommend | Keep xhigh for broad plan/spec/branch reasoning; escalate implementation selectively. |
| option | Trial mixed phases on ports first; divide branch-review ownership by writer. |
| option | Trial lower semantic-review effort or Fable on matched tasks before changing defaults. |
| option | Combine internal spec and quality reviews for bounded tasks if measured gate escapes do not increase. |
