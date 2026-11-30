# rb-claude-public

My own Claude Code skills and workflows, published as a snapshot of the private repository I use
every day. The main piece is `rb-workflow`: Claude builds a change, Codex reviews it, and the job
ends. A review takes up to four rounds, and the size of the job decides how much process it gets, so a
small fix takes minutes, not hours. Every role has a fixed model and effort, so nothing silently runs on
the most expensive model.

This is a personal setup shared as is, not a supported product. It is built for Windows and
PowerShell. Point your own Claude at it and let it adapt what you want to use.

## What you need

- Claude Code, with workflows available (a job of several tasks runs as a workflow script).
- The Codex CLI, signed in (`codex login`). Every review runs through it. When Codex is down or out of
  usage, rb-workflow carries on with Claude reviewers.
- Windows PowerShell 5.1, Git, and Node.js on PATH.
- Optional: bash (Git Bash on Windows) and python, for the agent model hook below.

## Layout

| Folder | What | Where Claude Code sees it |
|---|---|---|
| `skills/rb-*` | one folder per skill, each with its `SKILL.md` | `~/.claude/skills/rb-*` (junctions) |
| `workflows/` | workflow scripts, launched by name | `~/.claude/workflows` (one junction) |
| `agents/` | the `worker-<effort>` agent definitions that set a subagent's reasoning effort | `~/.claude/agents` (one junction) |
| `docs/` | the paper trail of `rb-phase-workflow`, the runner before rb-workflow | not installed |

Every skill and workflow carries the `rb-` prefix, so `/rb-` lists them together.

## Installing

```
git clone https://github.com/Arbee84/rb-claude-public.git %USERPROFILE%\Dev\rb-claude-public
cd %USERPROFILE%\Dev\rb-claude-public
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
```

`install.ps1 -Check` shows what is linked and what is missing without changing anything. It never
replaces a real folder: if a skill with the same name already exists as a plain folder under
`~/.claude/skills`, move it out of the way first. Junctions need no administrator rights.

`install.ps1` also adds a SessionStart hook to `~/.claude/settings.json` that pulls this repository
(fast-forward only, errors ignored) at the start of every Claude Code session. Remove that hook if you
would rather pull by hand.

Install the Codex CLI from npm; the copies bundled with the Codex app and the ChatGPT VS Code extension
lag behind new models:

```
npm install -g @openai/codex
codex login
```

A Codex model needs a CLI build that knows it. An older build fails with "The '<model>' model is not
supported when using Codex with a ChatGPT account", which reads like an account problem but is a
version one. So the Codex scripts keep no version table: each finds its CLI through the `codex-cli.ps1`
beside it, which asks every CLI on the machine, PATH first, for its model catalog (`codex debug models`)
and runs the first that lists the model and the effort. When none does, it stops with one line naming
each CLI it checked and saying to run `npm install -g @openai/codex@latest`.

Behind a corporate proxy that answers Codex's endpoint with a caution page of its own, a CLI cannot
click the page's Continue, so the same script asks the endpoint once first. When a proxy page answers,
it stops and Claude asks you before anything opens; on a yes it runs again with
`RB_CODEX_PROXY_OPEN=1`, which opens the page in your browser and starts Codex once you have accepted
it. `RB_CODEX_PROXY_CHECK_URL=off` skips the check.

## The skills

- `rb-workflow`: the workflow for any project. Claude builds, Codex reviews, up to four rounds, sized to
  the change. A Small job (one task) is done by the session itself; a Normal job (two to eight tasks)
  runs through `workflows/rb-workflow.js`, which shows every step under /workflows; a Large job (a new
  area, or money, data, security or a migration at its centre) first gets a one-page design you OK. A
  review finding is fixed when it can happen in the project's own situation (three lines in the
  project's `.claude/rb-workflow.md`, written with you on the first job) and listed for you otherwise.
  One `job.md` per job under `docs/jobs/` is the memory, with git, so a new session picks up where the
  last one stopped. "Stop after this task", "without Codex" and "Codex on" work in the middle of a job.
  Before a merge a key check looks for keys, tokens and passwords in the branch.
  `skills/rb-workflow/SKILL.md` is the whole procedure.
- `rb-codex-review`: a Codex review of a diff, a commit, the working tree, a task, a plan or a spec.
  rb-workflow runs every Codex review through its script.
- `rb-codex-consult`: a second opinion from Codex on one question, with no plan, spec or diff. Claude
  writes a brief (the question, its own position, what to read), Codex answers and says AGREE, PARTLY
  or DISAGREE, and one record per round lands in `docs/consults/`.
- `rb-commit`: bump the version, commit, push.
- `rb-parallel-agents`: working in a repository while another session works in it too.
- `rb-subagent-modelpicker`: which model and effort a spawned agent gets, and how to set them
  (`model` on the Agent call, a `worker-<effort>` definition from `agents/` for the effort).

## Who runs what in rb-workflow

The model and effort of every step are in one file, `skills/rb-workflow/models.json`, for Claude and
Codex both. Edit a line there and the next job uses it. A project can keep its own
`.claude/rb-workflow-models.json`, whose lines win one by one.

| Step | Start value |
|---|---|
| The session that runs the job | Opus 5.5, high (you set it; the session says when it runs on another) |
| Builder of a task | picked per task with the rules of rb-subagent-modelpicker, never below Opus 5.5 medium |
| Fixer of review findings | Opus 5.5, medium |
| Runner (only runs a command and reports) | Sonnet 5.5, low |
| Task review, round 1 | Codex gpt-6.2-astra, high; with Codex off Opus 5.5, high |
| Task review, later rounds (the fixes) | Codex gpt-6.2-astra, medium; with Codex off Opus 5.5, medium |
| Plan review (Large jobs) | Codex gpt-6.2-astra, high; with Codex off Opus 5.5, high |
| Whole-branch review, round 1 | Codex gpt-6.2-astra, max; with Codex off Fable 5.2, high |
| Whole-branch review, later rounds (the fixes) | Codex gpt-6.2-astra, high; with Codex off Opus 5.5, high |

`models.json` is the source of truth; this table is only where it started.

## The agent model hook

A subagent spawned without a `model` inherits the session's model, so an expensive session turns every
grep-and-summarize scout into an expensive agent. `rb-subagent-modelpicker` says which model to pick,
but a skill is only advice. The hook makes the choice mandatory: a `PreToolUse` hook on the `Agent`
tool refuses any call that names no model, and the refusal tells Claude the rule. Claude then picks one
and retries.

The hook lives in its own public repository, [Arbee84/claude-hooks](https://github.com/Arbee84/claude-hooks),
as the plugin `agent-model-guard`. In a Claude Code session, once per machine:

```
/plugin marketplace add Arbee84/claude-hooks
/plugin install agent-model-guard@arbee84-hooks
```

It needs bash (Git Bash on Windows) and any python on PATH. Without python it lets the call through
with a warning instead of blocking every agent.

## rb-phase-workflow (retired)

The first public release of this repository (2026-09-25) carried `rb-phase-workflow`, a phase loop of
about 18,000 lines: two workflow programs, twelve scripts and 7,000 lines of tests. rb-workflow replaced
it on 2026-11-22, after a timed trial in which the same two-task job took 33 minutes against 2 hours 23
minutes. Its code stays in this repository's history (commit `d24ad9f`), and `docs/` keeps its plans,
reviews and notes.
