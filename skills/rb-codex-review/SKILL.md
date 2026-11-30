---
name: rb-codex-review
description: Use when the user asks for a Codex, GPT, or Astra review of a diff, commit, uncommitted changes, or a plan or spec document, when a job's steps call for the Codex review, or when a second independent model should check work before it counts as done.
---

# Codex Review

## Overview

Runs OpenAI Codex, logged in with the user's ChatGPT account, as an independent reviewer through `codex exec` in a read-only sandbox, with explicit model and reasoning effort, and writes a markdown review ending in an APPROVE or REVISE verdict. Codex is a reviewer you argue with in writing, not an oracle: every finding is verified before it is acted on.

## When to use

- The user says `/rb-codex-review`, or asks Codex, GPT, or Astra to review something.
- A job of rb-workflow reaches a review step (that skill names the exact command).
- Before accepting a plan, spec, or architecture document written in this session.

Do not use for reviewing prose the user wrote for other people, or when the user wants Claude's own review only.

## Quick reference

One script, run with `powershell -NoProfile -ExecutionPolicy Bypass -File` from inside the repository: `%USERPROFILE%\.claude\skills\rb-codex-review\scripts\codex-review.ps1`. It needs no config and works in any git repository.

| Want | Command |
|---|---|
| Review commits since a base | `-Mode diff -Base <ref> [-Head HEAD]` |
| Review one commit | `-Mode commit -Commit <sha>` |
| Review the working tree (staged, unstaged, untracked) | `-Mode uncommitted` |
| Review a plan or spec document, against a spec if given | `-Mode plan -Plan <file> [-Spec <file>]` |
| Review one task's diff against its text | `-Mode task -Plan <file> -Task <n> -Base <ref>` (the file holds the task under a heading `### Task <n>:`) |
| An extra document Codex must see | `-Context <file>` |
| Round 2 of a code review: check the fixes | `-Round 2 -FixesOnly` (reads round 1's review and its `-response.md`, which must exist; Codex checks only the fixes) |
| Build the prompt without running a review | `-DryRun` (prints mode, model, effort and prompt size; needs no Codex) |
| Where reviews land | `docs/reviews/codex/` by default; `-OutDir` to change (a missing folder is created) |

A review keeps its file stem across rounds: `diff-<base>`, `commit-<sha>`, `uncommitted-<HEAD>`, `<plan>-plan`, `<plan>-task-NN`. So a later round passes round 1's `-Base` or `-Commit` as a sha (a relative ref such as `HEAD~1` names another commit once a fix is committed), and the fixes of an uncommitted review stay uncommitted until its last round. A round whose `.sha` is already in the output folder is recorded: the script refuses to run it again (exit 1, naming the file), so run the next `-Round`, or delete that round's review and `.sha` to repeat it; `-DryRun` still builds it.

Exit codes: 0 APPROVE (or dry run), 3 REVISE, 1 usage error, 2 no Codex CLI on the machine runs the model (none found, or none lists it in its own catalog: the one error line names each CLI checked and what to install), or a proxy page stands in front of Codex (see below), 4 the review did not complete or has no verdict line. A Codex that is not logged in fails here: run `codex login`. So does a Codex that is out of usage: logging in again does not help, so in a job of rb-workflow follow its Codex switch (a Claude reviewer takes over), and in a review on its own tell the owner the limit is reached.

**Behind a proxy page.** An exit-2 line beginning `Codex is behind a proxy page at` means a corporate proxy answers Codex's endpoint with a caution page that a CLI cannot accept, and nothing has been opened yet. Before anything opens, ask the owner with `AskUserQuestion`: a proxy page is in front of Codex; yes opens it in their browser, and Codex starts as soon as they accept it there (within 100 seconds); the acceptance may last only minutes, so a long run can still be cut short. Options: "Open the page and run (Recommended)", "Already approved" and "Skip Codex this time". On "Already approved" the owner opened the page themselves: run the same command again with nothing set, and when it still prints the proxy line, ask once more. On a yes, run the same command again with `$env:RB_CODEX_PROXY_OPEN = '1'` set in the same PowerShell call. Never set it without asking, and ask every time the line appears: an earlier yes, in this session or another, never carries over, and a subagent or a workflow agent never sets it at all. A line beginning `Codex is blocked by a proxy page at` means the page was opened and not accepted in time: ask again the same way. Where no proxy stands in front of Codex, none of this happens.

## Model and effort

Model gpt-6.2-astra; effort xhigh for a plan or spec document, high for round 1 of any code review, medium for round 2. `-Model` and `-Effort` override for one call; a job of rb-workflow passes both from its `models.json`.

A review at high effort takes about four minutes, at max up to fifteen; run it in the background. Every round re-reads the full material (Codex has no memory between calls), and round 2 also includes the diff since the previous round's commit so Codex knows where the changes are.

## Protocol

1. Run the review. Read the whole file, not only the verdict.
2. Verify each finding against the code or document before acting: open the code it cites and check whether the problem really occurs in this codebase. When a finding is unclear, ask rather than guess at the fix. Codex is usually right and occasionally wrong about context it did not have; both happen.
3. Sort each finding (the owner's rule of 2026-11-22):
   - real, and it can happen in the project's situation (who uses it, what can reach it; a project on rb-workflow writes this in `.claude/rb-workflow.md`): fix it, however small;
   - real, but it cannot happen there, or a remark about tests, wording or notes: list it for the owner, do not fix it;
   - wrong about the code: say what the code does.
4. Write the response next to the review, under the review's own file name with `-response` before `.md` (`<stem>-round-1-response.md`), one line per finding: `fixed` (what you did), `listed` (why), or `not real` (what the code does). Rerun the tests that touch the fixes, then commit the fixes: in the `diff`, `commit` and `task` modes round 2 reads commits, so a fix left in the working tree is not seen. Only in `uncommitted` mode do the fixes stay uncommitted.
5. When something was fixed, run round 2, for code with `-FixesOnly`: Codex checks only whether each fix resolves its finding. **Two rounds, never a third.** What round 2 still finds is sorted the same way and fixed once more or listed, and the owner is told which fixes nobody reviewed again. A plan or spec document gets one round.
6. Commit the review and response files; they are the record. Tell the owner everything that was listed or refused, in plain words.

## Common mistakes

- Reviewing without the requirements when they exist. Pass `-Spec`, `-Context` or the task file. A reviewer without the requirements grades style.
- Treating REVISE as a command. It is a list of claims to check.
- Running a third round, or a second round as a fresh hunt. Round 2 checks the fixes.
- Fixing a finding that cannot happen in the project's situation, or adding a test only to prove a review point. Both make the next review longer.
- Leaving a real finding that can happen because it is small. It is fixed.
- Forgetting that the diff is embedded in the prompt, so a `-Base` that is not the true start of the work reviews the wrong thing. Record the base sha before the work begins.
