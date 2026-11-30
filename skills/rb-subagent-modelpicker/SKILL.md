---
name: rb-subagent-modelpicker
description: Use when delegating work to subagents or spawning agents and deciding which model (haiku/sonnet/opus/fable) and reasoning effort to assign, especially before presenting a todo or task plan that dispatches multiple agents. Prevents defaulting to one model or reaching for the most expensive one by reflex.
---

# Subagent Model Picker

## Overview

Match each subagent to its task instead of defaulting to one model. The wrong
default wastes money (opus for a log digest, fable for a rename) or produces weak
work (haiku in a long agentic loop, sonnet on a hard migration because it has a
spec). Pick along two independent axes: **model** (task *nature*) and **effort**
(task *difficulty and cost of error*).

Source: Anthropic's model guide of 2026-11-09, "Which Claude model should you
build with?" (claude.dev/blog). Its one-line rule: start most work on Opus 5.5 at
medium, move down for scoped or checkable work, move up only when Opus at high
falls short.

**Core rule:** no dispatch without a deliberate (model, effort), and every todo
or task plan that spawns agents must show the chosen (model, effort) per task.

## Axis 1: Model = the nature of the task

| Model | Use for | Signals |
|---|---|---|
| **haiku** (5.5) | High-volume or side work where a wrong answer is cheap to spot | Finding files, reading logs, running tests or known commands and reporting the result, classification, routing, extraction, renames and formatting with a check behind them. Weak in long agentic loops. |
| **sonnet** (5.5) | Well-scoped work and repeated tasks, at half the opus price | A bug fix or feature against a clear spec, digests, code surveys, research tables, repeated reviews, investigation and drafting, everyday documents and slides. A clear spec alone does not make a migration or a performance job a sonnet task. |
| **opus** (5.5) | The default: everyday engineering and anything where a mistake is costly | Debugging, multi-file or multi-PR features, code edits that matter, verification and review-style reads, planning a normal feature, computer use. **When unsure, opus at medium.** |
| **fable** (5.2) | The hardest, most open-ended work, at twice the opus price | Major refactors and migrations, architecture planning, leading many subagents, deep research or quantitative analysis, long unattended runs, a task where opus at high fell short; also prose where voice IS the deliverable (brand copy, naming, narrative, a design document's first draft). |

**Fable is the top tier, not a default.** It is no longer just the creative model:
on hard coding benchmarks Fable 5.2 at high matches Opus 5.5 at max for about half
the cost. But per token it costs twice opus, so reach for it when the task is on
its list or opus at high has fallen short, not because a task sounds important or
mentions "write". A project or the owner may require asking before a fable
dispatch; that rule wins.

## Axis 2: Effort = difficulty and cost of error

Effort tracks how hard the task is to get right and how expensive a mistake is,
**independently of the model.**

| Effort | Use when |
|---|---|
| **low** | Deterministic, well-specified, little to reason about; a wrong result is cheap and obvious |
| **medium** | Normal implementation or writing with some judgment (the common case) |
| **high** | Tricky logic, subtle bugs, nontrivial design, notable ambiguity or blast radius |
| **xhigh / max** | Rarely. Past high, one more level can cost as much as the next model up; test that model at a lower effort first (opus xhigh -> fable high) |

When a result is not good enough, escalate in this order: make sure the agent can
check its own work (a test, a build, a script that hits the endpoint); raise
effort one level; then move up a model, starting at a lower effort than you used
on the smaller one. Higher effort does not add knowledge or skill the model lacks.

A model and an effort are not locked together. A well-specified task in an
opus-domain can be medium; a risky change in a haiku-domain can be medium.
Each model's own default is a fine starting point: medium for opus and haiku,
high for sonnet and fable on the API (medium in Claude Code). Decide
each axis on its own.

## How the two axes are set on a dispatch

The Agent tool has a `model` parameter and no effort parameter. Effort is set only
by an agent definition's `effort` frontmatter, so every dispatch names one of the
worker definitions this repository ships (`agents/worker-{low,medium,high,xhigh}.md`,
linked to `~/.claude/agents` by `install.ps1`) and passes the model beside it:

```
Agent(subagent_type: "worker-high", model: "opus", prompt: ...)
```

A line in the prompt saying "think hard" does not change the effort; only the
`worker-<effort>` type does. The built-in types (`Explore`, `Plan`,
`claude-code-guide`) keep their own effort; still pass `model`. An agent spawned
without `model` inherits the session's model, which the `agent-model-guard` hook
refuses.

## Required output: show your choices

Whenever you present a todo list or task plan that will dispatch subagents,
annotate each dispatched task with its model and effort:

```
- [ ] Stitch clips into one video + tests   [sonnet · medium]
- [ ] Rename config keys across repo         [haiku · low]
- [ ] Design live-stream state machine       [opus · high]
- [ ] Write channel "about" blurb            [fable · medium]
```

No dispatched task line without a stated `[model · effort]`. This makes the
choice reviewable instead of silent.

## Quick decision procedure

1. Is it among the hardest open-ended work (major migration, architecture,
   leading many agents, deep research), did opus at high fall short, or is
   voice the deliverable? -> **fable**. Checked first, so a clear spec or a
   small scope never routes these cases to a smaller model.
2. Is a wrong answer cheap to spot (search, logs, test runs, extraction, a
   checked mechanical edit)? -> **haiku**, or **sonnet** if it needs a few steps
   of reasoning.
3. Is it well scoped against a clear spec, or a repeated review, digest or
   draft? -> **sonnet**, unless it is a migration or a performance job, which
   goes to opus.
4. Otherwise, and whenever unsure -> **opus** at medium.
5. Then set **effort** from difficulty + cost of error, independent of the model.

## Common mistakes

- **Defaulting every agent to one model** (all sonnet, or all opus "to be safe").
  Match the task; opus-for-everything burns budget, haiku-for-everything drops
  quality.
- **Reaching for fable by reflex** because a task sounds important or mentions
  "write." Writing a script or a routine spec is not a fable task.
- **Raising opus to xhigh or max** instead of testing fable at a lower effort.
- **Sonnet because there is a spec.** A clear spec does not make a hard
  migration easy.
- **Judgment edits on haiku.** Haiku edits only when a check catches its
  mistakes (a rename the build verifies); a scoped fix against a clear spec goes
  to sonnet, and any edit that needs judgment beyond that goes to opus or above.
- **Copying effort from the model.** A simple opus-domain task can be medium; set
  effort from difficulty, not from the model tier.
- **Dispatching without showing the choice.** If the todo/plan hides the
  (model, effort), no one can catch a bad pick.
