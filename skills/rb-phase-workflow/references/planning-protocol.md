# Planning protocol

Planning is two sessions, split at the approved spec, so neither carries the other's context. Both
run on Opus 5.5 at high effort (Fable only when the owner picks it for prose where voice matters; see lifecycle.md). Phase 0, which writes the first design document, runs on Fable 5.1 at high effort. Both delegate every large read to an agent that names its model
(sonnet for a digest or a survey, opus for a verification or a review-style read) and keep only
judgement work in the session: the consult questions, the spec's wording, the plan's skeleton and
Shared interfaces, the argument with Codex.

## Half A: the spec

Reads: `config.owner_notes`; the previous phase's `config.results` file and owner handoff; the spec's
status line and section list (an agent digests the sections the notes touch); `lifecycle.md`.

Does, in order, committing each piece:
1. Every notes bullet without a decision line: a Codex consult where a second opinion is worth it
   (`codex exec` directly, prompt and answer verbatim under `config.consults_dir`), a decision line
   only where the owner already decided in words, otherwise a recommendation or a plan question.
2. The spec revision: the previous phases' Spec proposals folded in, the status line bumped, the
   decisions section extended with the new decisions marked Pending where the owner has not answered.
3. `rb-review-loop` with `kind: "spec"` until APPROVE. A `NEEDS_OWNER` result ends the half with the
   closing line addressed to the owner.
4. The planning handoff (`templates/planning-handoff.md`) at
   `config.handoffs_dir/<date>-<phase>-planning-handoff.md`.
5. Push. Closing line: next is half B, or the owner when questions are open.

Half A never writes a decision the owner did not give.

## Half B: the plan

Reads: the planning handoff; the spec sections it names (an agent digests them); `plan-shape.md`;
the previous plan from its head through its model table as the format example.

Does, in order, committing each piece:
1. The plan skeleton: header, Global Constraints, Shared interfaces, the task list with one line each,
   the model table with its Weight column (each task's share of the phase, summing to 100), frozen paths, carry-overs, open questions with a default each, spec proposals,
   handoffs.
2. The tasks: drafted by opus agents in parallel from one brief (the skeleton, the Shared interfaces,
   the task format, the source files each group reads); a second wave for tasks that modify what the
   first wave defined; an opus consistency pass over the assembled plan; a mechanical check for
   placeholders, step numbering and every interface name used against its definition.
3. `rb-review-loop` with `kind: "plan"` until APPROVE. Every plan review round, an `onlyTask`
   re-review included, lands at `config.reviews_dir/<plan slug>/plan-round-N.md` beside the plan's
   task reviews, numbered on from the last round recorded there.
4. The execution prompt (`templates/execution-prompt.md`) at
   `config.handoffs_dir/<date>-<phase>-execution-prompt.md`.
5. Push. Closing line: next is the owner when the plan carries open questions whose defaults the
   owner may change, else the execution session.

An owner answer that changes a task of an approved plan comes back here (1.0.6: planning runs at high,
the execution launch at medium). The Execute step launches nothing and closes with
`continue planning`; this half edits that task, commits it, runs `rb-review-loop` with `onlyTask` (one
round), and closes with the execution argument.

## One session for both halves

When half A ends with the session's context under 150k tokens, its closing line offers
`continue planning` in the same session; the owner chooses.
