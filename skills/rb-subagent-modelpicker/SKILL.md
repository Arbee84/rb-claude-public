---
name: rb-subagent-modelpicker
description: Use when delegating work to subagents or spawning agents and deciding which model (haiku/sonnet/opus/fable) and reasoning effort to assign, especially before presenting a todo or task plan that dispatches multiple agents. Prevents defaulting to one model or misusing the creative model.
---

# Subagent Model Picker

## Overview

Match each subagent to its task instead of defaulting to one model. The wrong
default wastes money (opus for a rename) or produces weak work (haiku for
architecture, sonnet for prose that needs to move a reader). Pick along two
independent axes: **model** (task *nature*) and **effort** (task *difficulty and
cost of error*).

**Core rule:** no dispatch without a deliberate (model, effort), and every todo
or task plan that spawns agents must show the chosen (model, effort) per task.

## Axis 1: Model = the nature of the task

| Model | Use for | Signals |
|---|---|---|
| **haiku** | Mechanical, well-specified, low-ambiguity, low-blast-radius work | Bulk edits, renames, formatting, file/dir ops, running known commands, simple lookups, glue, data reshaping |
| **sonnet** | The workhorse for real coding and analysis | Implementing a specced feature, writing tests, normal debugging, refactors needing judgment, most multi-step tasks. **When torn between haiku and opus, pick sonnet.** |
| **opus** | Deep reasoning, high ambiguity, or high cost of error | Architecture/design, subtle concurrency or security bugs, cross-cutting decisions, ambiguous requirements needing judgment, planning |
| **fable** | Creative/narrative/persuasive **writing** where voice and prose quality ARE the deliverable | Marketing copy, brand/about stories, naming, taglines, UX microcopy, narrative. **Never for code or analysis.** |

**Fable is a scalpel, not a default.** Use it only when the output is prose meant
to move a human. If the task has a correctness criterion (code, config, data,
analysis), it is not a fable task, no matter how much "writing" it involves.
Equally: when writing quality genuinely IS the point, do not settle for sonnet
out of habit, reach for fable.

## Axis 2: Effort = difficulty and cost of error

Effort tracks how hard the task is to get right and how expensive a mistake is,
**independently of the model.**

| Effort | Use when |
|---|---|
| **low** | Deterministic, well-specified, little to reason about; a wrong result is cheap and obvious |
| **medium** | Normal implementation or writing with some judgment (the common case) |
| **high** | Tricky logic, subtle bugs, nontrivial design, notable ambiguity or blast radius |
| **xhigh / max** | The genuinely hardest reasoning: novel architecture, gnarly root-cause hunts, security-critical or expensive-to-get-wrong correctness. Reserve **max** for the hardest few |

A model and an effort are not locked together. A well-specified task in an
opus-domain can be medium; a risky change in a haiku-domain can be medium. Decide
each axis on its own.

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

1. Does the deliverable have a correctness criterion (code, config, data)?
   - No, and prose quality is the point -> **fable**.
   - Yes -> continue.
2. Is it mechanical and well-specified with low blast radius? -> **haiku**.
3. Does it need real design judgment, or is a mistake expensive/subtle? -> **opus**.
4. Otherwise -> **sonnet** (the default for real work).
5. Then set **effort** from difficulty + cost of error, independent of the model.

## Common mistakes

- **Defaulting every agent to one model** (all sonnet, or all opus "to be safe").
  Match the task; opus-for-everything burns budget, haiku-for-everything drops
  quality.
- **Reaching for fable by reflex** because a task mentions "write." Writing a
  script or a spec is not a fable task.
- **Missing fable when it fits.** Brand voice, naming, and narrative prose are
  where sonnet reads as competent-but-generic; that is the fable case.
- **Copying effort from the model.** A simple opus-domain task can be medium; set
  effort from difficulty, not from the model tier.
- **Dispatching without showing the choice.** If the todo/plan hides the
  (model, effort), no one can catch a bad pick.
