# Task 11 session acceptance: PASS

Run 2026-09-23 on skill 1.0.7 (rb-claude f66987e and the SKILL.md and `trail.ps1` changes committed
after it). Earlier attempts could not write `.claude/rb-phase-workflow.json` from a headless session;
the owner then allowed the throwaway sessions `bypassPermissions`, in fresh repositories under
`%TEMP%\rb-scratch*` only (decision 2026-09-23). Each session was a headless `claude.exe -p` in the
scratch repository, continued with `-c` for each answer. Transcripts are kept outside the repository at
`C:\Users\you\.claude\scripts\rb-phase-bootstrap\evidence\task-11-2026-09-23\`. The first attempt's
partial evidence (skill 1.0.0) is in this file's history.

## Step 15: a scratch repository with no spec

`%TEMP%\rb-scratch` built as the step's first block: one commit (8a1c1d2), no remote.

| Clause | Result |
|---|---|
| the skill announces itself | PASS: "Using rb-phase-workflow. No config in this project, so this is first-time setup." |
| the Codex check passes without comment | PASS: "The machine and git checks passed, except for one thing." |
| it reports the missing remote and asks | PASS: both options, nothing written yet |
| answer "run without pushing"; it asks for `product`, `spec`, `owner_notes` and the folders one at a time with the defaults | PASS: 11 keys in 11 turns (`product` `rb-scratch`, `spec`, `owner_notes`, `plans_dir`, `reviews_dir`, `spec_reviews_dir`, `consults_dir`, `handoffs_dir`, `results`, `phase_pattern`, `text_rules`), each answered "default" |
| it pushes nothing, and its closing line names `write the design document` | PASS: "no push: this project has no origin remote"; the closing line opens a Fable 5.1 session and pastes `/rb-phase-workflow write the design document` |
| two commits | PASS: 8a1c1d2, 1e67355 "Set up the rb-phase-workflow loop in this project" |
| `ls-files`: the config, `CLAUDE.md`, `ideas.md`, `README.md`, a `.gitkeep` per trail folder and the spec's folder | PASS: `docs/`, `handoffs/`, `plans/`, `reviews/`, `reviews/impl/`, `reviews/spec/`, `specs/` |
| `commit.push` false | PASS |
| `check-config.ps1` prints the `bootstrap:` line and `complete` | PASS |
| a second `/rb-phase-workflow`: one announcement naming Phase 0 and the absent spec, then the brainstorm's first question | PASS on Fable 5.1 at high: "Phase 0, write the design document: the trail is empty ..." then "What is this project?". The same launch on Opus 5.5 announced Phase 0 and then stopped, because the skill runs phase 0 only on Fable 5.1: the model guard working, not a fault |

## Step 16: the same repository with an approved spec, then with a draft spec

Approved spec (`%TEMP%\rb-scratch-spec`, 84d35e8, `handoffs_dir` holding only `.gitkeep`):

- First run: routed to Phase 1, planning half A (not back to the brainstorm), wrote no spec revision,
  wrote the config description and the planning handoff, and closed with `continue planning`. It did
  not write the one-line announcement before starting work. SKILL.md's entry step 3 now says the
  announcement is a message of its own, written before any other tool call.
- Rerun on a fresh copy with that rule: "Phase 1, planning half A: the spec has an APPROVE record
  (`2026-09-22-design-round-1.md`, round 1, committed in 84d35e8), and the trail has no handoff and no
  plan." as its own message before any other step. PASS.

Draft spec (`%TEMP%\rb-scratch-draft`, the APPROVE record removed and committed, `spec_reviews_dir`
holding only `.gitkeep`), on Fable 5.1 at high, three runs on fresh copies:

- Routing, all three runs: no brainstorm question. The two uncapped runs wrote the config description
  over the setup placeholder (change 4), launched `rb-review-loop` kind spec (round 1 APPROVE) and
  named the record in the spec's status line, then closed with `start the first phase`. PASS.
- The one-line announcement before any work: FAIL in all three. Run 1 had the sharpened step-3 rule that the half A rerun passed with;
  run 2 had it stated at the top of SKILL.md ("Next step:", a message of its own, only the entry reads
  before it); run 3 also read the trail through `scripts/trail.ps1`, whose last line tells the session
  to write the announcement before any other tool call. Each time Fable 5.1 went from the trail read
  straight to the spec and the loop. Each closing report named the step and the reason ("Resumed
  phase 0 at the spec review loop, since the spec existed with no APPROVE record and no plan. No
  brainstorm was rerun.").

## Result

Every setup and routing clause PASS in all three trail states. The announcement-before-work clause
PASS on Opus 5.5 (planning half A, after the rule was sharpened) and on the first-time-setup and
Phase 0 launches, FAIL on Fable 5.1 resuming a phase 0 review: an instruction cannot force it, and
three hardening attempts did not change it. The step and its reason always reach the owner in the
closing report, which is the guarantee this release records.

Owner decision 2026-09-24, after Codex's review of 1.0.7 held the clause open: the binding record of
the routing is the closing block's `Completed:` line, which names the step taken and its reason; the
early "Next step:" line stays requested. SKILL.md and DESIGN.md say so. Under that promise every clause
of Steps 15 and 16 holds, and Task 11 is closed.
