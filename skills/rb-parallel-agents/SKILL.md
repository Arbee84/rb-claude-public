---
name: rb-parallel-agents
description: Use when more than one agent or Claude session is working in the same repository at the same time, when the user says "other agents are working in parallel", or when git status shows modified or untracked files you did not create.
---

# Parallel Agents

## Overview

Other agents are editing this working tree right now. Their uncommitted files are
live work, not clutter. The only safe posture: **touch nothing you were not asked
to touch, and never change shared state (branch, index, stash, servers, database)
underneath them.**

**Violating the letter of these rules is violating the spirit of them.** "It was
only a quick stash" has destroyed hours of a sibling agent's work.

## Hard rules

**Git: never run any of these**, in the main tree or from a subagent:
`git stash`, `git checkout <branch|file>`, `git switch`, `git restore`,
`git reset`, `git clean`, `git rebase`, `git merge`, `git pull`, `git commit -a`,
`git add -A` / `git add .`.

- Stage by explicit path only: `git add path/to/file`. Commit only when the user asked.
- Never commit, delete, or "tidy" untracked or modified files you did not create. Assume they belong to another agent.
- Before touching any file: `git status --short`. A file already modified by someone else is off limits. If your task needs it, stop and tell the user which file and why.
- Do not switch branches. If you need isolation, create a worktree on a new branch (`git worktree add <dir> -b <branch>`) and work only inside it, never `checkout`.
- Regenerated/shared artifacts (lockfiles, generated DB types, snapshots, formatting sweeps) only if the task requires them and nobody else has them modified.

**Processes and ports:**
- Never kill a process you did not start (dev servers, Metro, Supabase, watchers).
- Start your own servers on a port you picked after checking what is listening (`netstat -ano | grep LISTEN`), e.g. `expo start --port 8099`.
- Never run `supabase stop`, `supabase db reset`, or anything that restarts a shared local service.

**Database migrations:**
- Pick a timestamp slot only after listing both the hosted migrations (`supabase migration list --linked`) and the untracked local `supabase/migrations/*` files another agent may have just added. Re-check right before you finish.

**Tests:**
- Run targeted tests for your change. A red result in a file you did not touch is probably another agent's work in progress: report it as "not mine, pre-existing", do not fix it, and do not revert it.

**Subagents:** every subagent you dispatch inherits these rules. Paste the Hard rules section into its prompt; a subagent that stashes is your stash.

## Finishing

Report the exact list of files you created or modified, and nothing else. The
user merges the parallel streams; make that possible.

## Rationalizations

| Excuse | Reality |
|--------|---------|
| "I'll stash, test on a clean tree, then pop" | The pop lands on top of another agent's mid-edit files. Test with what is there. |
| "Those untracked files look like leftovers" | They are someone's in-flight migration or test. Leave them. |
| "Just a quick `git add -A` for my commit" | Commits the other agent's half-written work under your message. Add by path. |
| "The dev server on 8081 is stale, I'll kill it" | It is the other agent's verification run. Use another port. |
| "The failing test is trivial, I'll fix it while I'm here" | It is being rewritten by someone else right now. Report, don't touch. |
| "Reformatting the file won't matter" | It creates a conflict on every line of their diff. |

## Red flags: STOP

- Any git command from the forbidden list in your plan
- Deleting or editing a file that appeared in `git status` before you started
- Killing a process by port
- "I'll clean this up for them"
