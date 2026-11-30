---
name: rb-codex-consult
description: Use when the user asks what Codex, GPT or Astra thinks about a question, design choice, diagnosis or plan of action, asks to "check with Codex" or "see if Codex agrees", or when Claude wants an independent second opinion before a decision and there is no diff, plan document or spec to review.
---

# Codex Consult

## Overview

A conversation between Claude and OpenAI Codex (the user's ChatGPT login) about one question, through `codex exec` in a read-only sandbox with an explicit model and effort. Claude states its own position first; Codex answers on its own, then says AGREE, PARTLY or DISAGREE and where the two differ; Claude verifies, answers back once if needed, and reports to the user. One markdown record per round holds the exact prompt sent (brief, context and earlier rounds included) and the answer verbatim, so it stands alone.

Codex is a colleague you argue with in writing, not an oracle. It reads the repository itself, so tell it where to look.

## When to use

- The user says `/rb-codex-consult`, or asks what Codex thinks, or to check with Codex whether they (or Claude) are right.
- Claude is about to recommend one of two viable paths and wants a second model on record before the user decides.
- A diagnosis rests on reasoning rather than a reproduction, and a second reading of the same code is cheap.

Do not use for a diff, a commit, the working tree, a plan or a spec: that is **rb-codex-review**, which has the modes and the verdict format for review work.

## Quick reference

Script, run with `powershell -NoProfile -ExecutionPolicy Bypass -File` from inside the repository:
`%USERPROFILE%\.claude\skills\rb-codex-consult\scripts\codex-consult.ps1`

| Want | Command |
|---|---|
| Round 1 | `-Brief <file>` |
| Extra documents Codex must see verbatim | `-Context <file>[,<file>...]` (one comma-separated list; a repeated `-Context` fails to bind) |
| Round 2 with Claude's response | `-Round 2` (reads `<stem>-round-1.md` and `<stem>-round-1-response.md` beside it) |
| Another repository, or no repository | `-Root <dir>` (default: the git root of the current directory, else the current directory) |
| Model and effort for one call | `-Model gpt-6.2-astra` (default), `-Effort high` (default); `xhigh` for a design question with many files |
| Name of the record | `-Stem <name>` (default: the brief's file name without extension) |
| Where records land | `docs/consults/` by default; `-OutDir` to change (created if missing) |
| Build the prompt without calling Codex | `-DryRun` |

Exit codes: 0 AGREE (or dry run), 3 PARTLY or DISAGREE, 1 usage error (also a round that is already recorded), 2 no Codex CLI on the machine runs the model (none found, or none lists it in its own catalog: the one error line names each CLI checked and what to install), or a proxy page stands in front of Codex (see below), 4 the consult did not complete (nothing recorded; a Codex that is not logged in fails here, run `codex login`).

**Behind a proxy page.** An exit-2 line beginning `Codex is behind a proxy page at` means a corporate proxy answers Codex's endpoint with a caution page that a CLI cannot accept, and nothing has been opened yet. Before anything opens, ask the owner with `AskUserQuestion`: a proxy page is in front of Codex; yes opens it in their browser, and Codex starts as soon as they accept it there (within 100 seconds); the acceptance may last only minutes, so a long run can still be cut short. Options: "Open the page and run (Recommended)", "Already approved" and "Skip Codex this time". On "Already approved" the owner opened the page themselves: run the same command again with nothing set, and when it still prints the proxy line, ask once more. On a yes, run the same command again with `$env:RB_CODEX_PROXY_OPEN = '1'` set in the same PowerShell call. Never set it without asking, and ask every time the line appears: an earlier yes, in this session or another, never carries over, and a subagent or a workflow agent never sets it at all (1.0.18). A line beginning `Codex is blocked by a proxy page at` means the page was opened and not accepted in time: ask again the same way. Where no proxy stands in front of Codex, none of this happens.

A consult at high takes one to four minutes, at xhigh up to ten; run it in the background and read the whole record, not only the verdict.

## Protocol

1. **Form your own position first.** Read the code the question touches. Decide what you would do and why. A consult without a position is a question, and Codex can only agree or disagree with something concrete.
2. **Write the brief** to `docs/consults/<date>-<topic>.md` (the stem becomes the record's name). It has exactly these sections:
   - `# Question`: the user's question in one or two sentences, with the constraints that matter.
   - `# My position`: what Claude would do and the reasoning, with the file paths and line numbers it rests on.
   - `# What to read`: the files Codex should open, one per line, with why. Codex reads the repository itself; do not paste file contents into the brief unless they live outside the repository (then use `-Context`).
   - `# What I am unsure about` (optional): the points where a second opinion changes the decision.
3. **Run the script** in the background and wait for it. Read the record in full.
4. **Verify each point under Where we differ** against the code before adopting or rejecting it. Codex is usually right and occasionally answers from a wrong assumption about a file it did not open; both happen, and only the code decides.
5. **On PARTLY or DISAGREE**, when after verification you still hold your position on at least one point: write `<stem>-round-1-response.md` next to the record, one bullet per point (accepted with what changes, or held with the evidence), and run `-Round 2`. Stop after round 2; what is still open goes to the user as a disagreement with both sides stated. When verification shows Codex is right, adopt it and skip round 2.
6. **Report to the user**: the verdict, each point of difference with who turned out right and the evidence, and the recommendation Claude now makes. Name the record file. The user decides; do not present the consult as settled when it is not.

The record files are the paper trail; whether they are committed follows the repository's own conventions. Ask the user only for a decision only they can make.

## Common mistakes

- Sending the question without a position. The answer then cannot be compared with anything, and "see if they agree" has no meaning.
- Sending a position without pointers. A Codex that has to guess which files matter grades the prose. Name the files.
- Treating a wrong Codex claim as grounds to discard the whole answer. Verify point by point; a wrong premise on one point leaves the others standing.
- Treating DISAGREE as a command. It is a claim to check against the code.
- Letting round 3 happen. Two rounds settle what evidence can settle; the rest is the user's call.
- Reporting "Codex agrees" when the verdict was PARTLY. Say which parts.
