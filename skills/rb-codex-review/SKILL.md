---
name: rb-codex-review
description: Use when the user asks for a Codex, GPT, or Astra review of a diff, commit, uncommitted changes, or a plan or spec document, when a plan's execution protocol calls for the Codex gate, or when a second independent model should check work before it counts as done.
---

# Codex Review

## Overview

Runs OpenAI Codex, logged in with the user's ChatGPT account, as an independent reviewer through `codex exec` in a read-only sandbox, with explicit model and reasoning effort, and writes a markdown review ending in an APPROVE or REVISE verdict. Codex is a reviewer you argue with in writing, not an oracle: every finding is verified before it is acted on, and disagreements are recorded.

## When to use

- The user says `/rb-codex-review`, or asks Codex, GPT, or Astra to review something.
- A plan says a task is done only after the Codex gate.
- Before accepting a plan, spec, or architecture document written in this session.

Do not use for reviewing prose the user wrote for other people, or when the user wants Claude's own review only.

## Quick reference

Two scripts, both run with `powershell -NoProfile -ExecutionPolicy Bypass -File` from inside the repository. Pick by what is reviewed:

- **Ad-hoc reviews, any repository** (a range, a commit, uncommitted changes, a plan or spec document): `%USERPROFILE%\.claude\skills\rb-codex-review\scripts\codex-review.ps1`. It needs no config and no plan.
- **Phase-loop reviews** (a plan task, a plan, a spec, the whole branch against its plan) in a repository that has `.claude/rb-phase-workflow.json`: the shared harness `%USERPROFILE%\.claude\skills\rb-phase-workflow\scripts\codex-review.ps1`, the one the loop itself uses. It reads that config (or `-Config <path>`) and exits 2 without one. Without the config, review a plan task with the ad-hoc script's `-Mode task` and a plan with its `-Mode plan`.

Ad-hoc script:

| Want | Command |
|---|---|
| Review commits since a base | `-Mode diff -Base <ref> [-Head HEAD]` |
| Review one commit | `-Mode commit -Commit <sha>` |
| Review the working tree (staged, unstaged, untracked) | `-Mode uncommitted` |
| Review a plan or spec document, against a spec if given | `-Mode plan -Plan <file> [-Spec <file>]` |
| Review one plan task's diff (no config) | `-Mode task -Plan <file> -Task <n> -Base <ref>` |
| Extra documents Codex must see | `-Context <file> [-Context <file>]` |
| Second and later rounds with responses | `-Round N` (reads the previous review and `*-response.md` beside it) |
| Build the prompt without running a review | `-DryRun` (prints mode, model, effort and prompt size; needs no Codex) |
| Where reviews land | `docs/reviews/codex/` by default; `-OutDir` to change (a missing folder is created) |

A review keeps its file stem across rounds: `diff-<base>`, `commit-<sha>`, `uncommitted-<HEAD>`, `<plan>-plan`, `<plan>-task-NN`. So a later round passes round 1's `-Base` or `-Commit` as a sha (a relative ref such as `HEAD~1` names another commit once a fix is committed), and the fixes of an uncommitted review stay uncommitted until its last round. A round whose `.sha` is already in the output folder is recorded: both scripts refuse to run it again (exit 1, naming the file; 1.0.6), so run the next `-Round`, or delete that round's review and `.sha` to repeat it; `-DryRun` still builds it.

Shared harness (phase loop, config required):

| Want | Command |
|---|---|
| Review one plan task's diff | `-Plan <file> -Task <n> -Base <ref>` |
| Review a plan against the spec | `-Plan <file> [-Spec <file>]` |
| Review a spec as a design document | `-SpecReview [-Spec <file>]` |
| Review the whole branch | `-Plan <file> -Base <ref> [-Head HEAD]` |
| Second and later rounds with responses | `-Round N` |
| Exclude paths from the reviewed diff | `-Exclude <pathspecs>` (comma-separated) |
| Build the prompt without running a review | `-DryRun` (prints prompt size and fallbacks) |
| Where reviews land | `reviews_dir/<plan slug>` for task, plan, and whole-branch reviews; `spec_reviews_dir` for spec reviews, from the config |

Exit codes, both scripts: 0 APPROVE (or dry run), 3 REVISE, 1 usage error, 2 Codex not found (the shared harness also for a missing config or key), 4 the review did not complete or has no verdict line (a Codex that is not logged in fails here; run `codex login`), and for the shared harness 5 when Codex's usage limit is reached on every stored login (it switched with `codex-account.ps1 -Other` and retried once first).

## Model and effort

Ad-hoc script: model gpt-6-astra; effort xhigh for a plan or spec document, high for round 1 of any code review, medium for round 2 and later. Shared harness: the model and the effort per mode come from the config's `codex` block. In both, `-Model` and `-Effort` override for one call.

Plan reviews at xhigh take five to ten minutes; run them in the background. Every round re-reads the full material (Codex has no memory between calls), and from round 2 both scripts also include the diff since the previous round's commit so Codex knows where the changes are.

## Protocol

1. Run the review. Read the whole file, not only the verdict.
2. Verify each finding against the code or document before acting. **REQUIRED SUB-SKILL:** superpowers:receiving-code-review. Codex is usually right and occasionally wrong about context it did not have; both happen.
3. Fix accepted P1 and P2 findings, rerun the tests, commit.
4. Write `<review stem>-response.md` next to the review: one line per finding, saying fixed (with commit), declined (with reason), or a question.
5. Run again with the next `-Round`. Codex sees its review and the response and marks each finding resolved, unresolved, or withdrawn.
6. Plan reviews continue until APPROVE. Task and code reviews during execution stop after round 2; unresolved items go to `open-disagreements.md` in the same folder so work is never blocked on a disagreement. P3 never blocks.
7. Commit the review and response files; they are the record. The user is not consulted during the loop unless a finding needs a decision only they can make.

## Common mistakes

- Reviewing without a spec or plan when one exists. Pass `-Spec` or `-Context` to the ad-hoc script; pass `-Plan` to the shared harness, which takes the spec from the config or `-Spec`. A reviewer without the requirements grades style.
- Calling the shared harness in a repository without `.claude/rb-phase-workflow.json` for a commit, a range or the working tree. It has no such modes and exits 2; use the ad-hoc script.
- Treating REVISE as a command. It is a list of claims to check.
- Letting round 3 happen on a task during execution. Log the disagreement and move on.
- Assuming one effort applies to every mode or re-check. Effort follows the defaults above, or the config's `codex` block for the shared harness, unless overridden.
- Forgetting that the diff is embedded in the prompt, so a `-Base` that is not the true start of the work reviews the wrong thing. Record the base sha before the work begins.
