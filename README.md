# rb-claude-public

My own Claude Code skills and workflows, published as a snapshot of the private repository I use
every day. The main piece is `rb-phase-workflow`: a phase loop in which Claude and Codex plan, build
and review a project together, each checking the other's work, with a fixed model and effort for
every role so nothing silently runs on the most expensive model.

This is a personal setup shared as is, not a supported product. It is built for Windows and
PowerShell, and paths in the docs come from my machine (`C:/Users/you/...`). Point your own Claude at
it and let it adapt what you want to use.

## What you need

- Claude Code, with workflows available (the execution and review loops run as workflow scripts).
- The Codex CLI, logged in (`codex login`). Every review gate and every cross-check runs through it.
- Windows PowerShell 5.1, Git, and Node.js on PATH.
- Optional: bash (Git Bash on Windows) and python, for the agent model hook below.

## Layout

| Folder | What | Where Claude Code sees it |
|---|---|---|
| `skills/rb-*` | one folder per skill, each with its `SKILL.md` | `~/.claude/skills/rb-*` (junctions) |
| `workflows/` | workflow scripts, launched by name | `~/.claude/workflows` (one junction) |
| `docs/` | the plans, reviews and notes from building `rb-phase-workflow` with itself | not installed |

Every skill and workflow carries the `rb-` prefix, so `/rb-` lists them together.
`docs/` is worth a look even if you install nothing: it is the full paper trail (specs, plans, every
Codex review round and how each finding was verified and fixed) of the loop running on itself.

## Install

```
git clone https://github.com/Arbee84/rb-claude-public.git %USERPROFILE%\Dev\rb-claude-public
cd %USERPROFILE%\Dev\rb-claude-public
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
```

`install.ps1` links each skill folder into `~/.claude/skills` and the `workflows` folder into
`~/.claude/workflows` as directory junctions (no administrator rights needed). `install.ps1 -Check`
shows what is linked and what is missing without changing anything. It never replaces a real folder:
if a skill with the same name already exists under `~/.claude/skills`, it stops and tells you.

It also adds a SessionStart hook to `~/.claude/settings.json` that pulls the clone (fast-forward
only, errors ignored) at the start of every Claude Code session, so you get updates without a manual
pull. Remove that hook from `settings.json` if you would rather update by hand.

## The skills

- `rb-phase-workflow`: the phase loop for a project (plan with Codex, execute through the workflow,
  whole-branch review, owner handoff). Its design is in `skills/rb-phase-workflow/DESIGN.md`.
  To start a new project, open a fresh Claude Code session on Fable 5.1 at high effort in its
  repository and type `/rb-phase-workflow`: first-time setup runs, then phase 0's brainstorm (also on
  Fable 5.1 at high). Planning runs on Opus 5.5 at high, the execution launch and the phase close on
  Opus 5.5 at medium; each step names the next one's model in the closing line it ends with.
  After a skill update, a project's config migrates itself at its next session: new defaults are
  taken, the owner's own values are kept, and the config is committed alone.
- `rb-codex-review`: an ad-hoc Codex review of a diff, a commit, the working tree, a plan or a spec.
- `rb-commit`: bump the version, commit, push.
- `rb-parallel-agents`: working in a repository while another session works in it too.
- `rb-subagent-modelpicker`: which model and effort a spawned agent gets.

If you have two Codex logins, `skills/rb-phase-workflow/scripts/codex-account.ps1` stores both and
the review harness switches to the other one by itself when Codex reports a usage limit. With one
login nothing switches: a usage limit stops the run, and you relaunch it after the window resets.

## Credits

`docs/references/brainstorming/` and `skills/rb-phase-workflow/references/brainstorming/` are verbatim
copies of the brainstorming skill from [superpowers](https://github.com/obra/superpowers) by Jesse
Vincent, under its MIT license (the `LICENSE` file in each folder). Everything else is MIT, see `LICENSE`.


## The agent model hook

A subagent spawned without a `model` inherits the session's model, so a Fable session turns every
grep-and-summarize scout into a Fable agent. The `rb-subagent-modelpicker` skill says which model to
pick, but a skill is only advice. The hook makes the choice mandatory: a `PreToolUse` hook on the
`Agent` tool refuses any call that names no model, and the refusal tells Claude the rule (sonnet for
digests, surveys and research; opus for verification and review-style reads; the session's own model
only for judgement work such as a plan or owner-facing writing). Claude then picks one and retries.
The Agent tool has no effort parameter, so the effort goes in the agent's prompt.

The hook lives in its own public repository, [Arbee84/claude-hooks](https://github.com/Arbee84/claude-hooks),
as the plugin `agent-model-guard`, so it installs on any machine without this repository. In a
Claude Code session, once per machine:

```
/plugin marketplace add Arbee84/claude-hooks
/plugin install agent-model-guard@arbee84-hooks
```

It needs bash (Git Bash on Windows) and any python on PATH. Without python it lets the call through
with a warning instead of blocking every agent.

## Who runs what in rb-phase-workflow (1.0.9)

`opus` and `sonnet` are tiers: the project config's `models` block names the model behind each
(Opus 5.5 and Sonnet 5 through the plain aliases by default). The Codex models and efforts come from
the config's `codex` block; the values below are the template defaults. Codex gates on
`gpt-6-astra` and implements on `gpt-6-sol`; where opus gates (flipped), both Codex tiers review.

```
+------------------------------------------+------------------+
| Session (you start it)                   | Model            |
+------------------------------------------+------------------+
| Phase 0: first-time setup and brainstorm | Fable 5.1, high  |
| Planning sessions (spec, plan)           | Opus 5.5, high   |
| Execution launch and phase close         | Opus 5.5, medium |
+------------------------------------------+------------------+

+-----------------------------------+-------------------------+
| Planning review loop (spec, plan) | Model                   |
+-----------------------------------+-------------------------+
| Gate, spec                        | Codex gpt-6-astra, high |
| Gate, plan                        | Codex gpt-6-astra, high |
| Verifier                          | opus, medium            |
| Fixer                             | opus, medium            |
| Gate runner, record               | sonnet, low             |
+-----------------------------------+-------------------------+

+-----------------------------------+---------------------------+-------------------------------------+
| Execution, per task               | Normal (Claude builds)    | Flipped (Codex builds)              |
+-----------------------------------+---------------------------+-------------------------------------+
| Implementer, every task           | opus, medium              | Codex gpt-6-sol, medium             |
| Implementer, risky (plan says so) | opus, high                | Codex gpt-6-sol, high               |
| Fixer                             | the implementer's model   | the implementer's model             |
| Spec-compliance reviewer          | opus, high                | Codex gpt-6-astra, high             |
| Code-quality reviewer             | sonnet, high              | Codex gpt-6-sol, high               |
| Gate                              | Codex gpt-6-astra, high   | opus, high                          |
| Verifier                          | sonnet, high (opus if P1) | Codex gpt-6-sol, high (astra if P1) |
| Scouts, profile check, record     | sonnet, low               | sonnet, low                         |
+-----------------------------------+---------------------------+-------------------------------------+

+-------------------------+--------------------------+---------------------------+
| Execution, whole branch | Normal (Claude builds)   | Flipped (Codex builds)    |
+-------------------------+--------------------------+---------------------------+
| Seam map                | opus, medium             | Codex gpt-6-astra, medium |
| Gate, round 1           | Codex gpt-6-astra, xhigh | opus, high                |
| Gate, round 2           | Codex gpt-6-astra, high  | opus, high                |
| Verifier                | opus, high               | Codex gpt-6-astra, high   |
| Fixer                   | opus, medium             | Codex gpt-6-sol, medium   |
| Disagreements           | opus, medium             | opus, medium              |
+-------------------------+--------------------------+---------------------------+
```

Two rules shape the columns. A reviewer inside the gate's scope never runs on the gate's own model,
and every gate finding is verified by the other vendor: in the normal assignment Codex gates and
Claude verifies, in the flipped one opus gates and Codex verifies.
