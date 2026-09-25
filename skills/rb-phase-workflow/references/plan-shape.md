# What a plan must carry

Two lists, kept apart. The first is what a plan must carry: half B writes it, and the plan review
(`rb-review-loop` with kind plan) and the task reviewers hold the plan to it. The second, at the end
of this page, is what the execution workflow and its scripts check for themselves, which is much
less. A missing item outside that second list does not stop a run; the plan review is where it is
caught, so a plan that has not passed it is not ready to execute.

## What a plan must carry

- The header: title, the goal in one sentence, the architecture in two or three, the spec path.
- `## Global Constraints`: the phase-wide rules, one line each, exact values.
- `## Shared interfaces`: every name more than one task uses, with its signature; binding.
- The task headings `### Task N: <title>`, numbered from 1 without gaps; each task with **Files**,
  **Interfaces** (Consumes, Produces), checkbox steps with the code or the exact edit, the verification
  command with its expected output, and a commit step. Lead each heading with its subject, a few words
  a person can read in the progress view, and put the rest after a colon: the execution workflow shows
  the heading up to its first `:`, `;`, `,` or `(` and then at most six words. Plans already written
  are not rewritten for this.
- `## Suggested model and effort per task`: a table the dispatch scout takes as input, one model and effort per task by the rule in `execution-protocol.md` (opus, medium for every task, documentation and scripts included; opus, high only for a task the plan judges unusually risky, with the reason in its row; a plan never suggests sonnet for a task, 1.0.9), with a `Weight` column of integer percents summing to 100, each task's share of the phase's work as the plan author judges it, which the execution workflow shows in its progress view; a plan without the column gets equal shares.
- `## Frozen paths`: pathspecs no task may change (the execution prompt passes them as `frozen`).
- `## Carry-overs`: the text every implementer dispatch states.
- `## Open questions for the owner`: each with a default the plan builds to.
- `## Spec proposals`: what the next planning session folds into the spec; the plan never edits it.
- `## Execution protocol`: one line naming `execution-protocol.md` and the phase's arguments.
- `## Handoffs`: what the last task writes (`config.results`, the play kit or its equivalent).

No placeholders: no "TBD", no "add error handling", no "similar to task N", no step without its code.

Every path in a **Files** line is spelled in full from the repository root, one path per backticks:
`skills/x/templates/a.md`, `skills/x/templates/b.md`, never `a.md` or `templates/b.md` after the
first. The Codex runner also reads the short form under the first path's folder, but the reviewers
and the execution workflow read what is written.

The commit step names the paths and may suggest a subject. Plans do not dictate trailers; commits
carry none. The writer uses a suggested subject verbatim; without one, the runner forms its own (a
fix commit starts with its finding id). Reviewers do not raise a subject that follows this rule,
since no fixer may amend.

Acceptance that only a Claude Code session can perform (a workflow launch, `/rb-phase-workflow`) is
written as its own step, marked "session acceptance", with the launch line and the expected output,
so a Codex writer lists it instead of attempting it.

## What execution validates

- The plan scout reads the plan by its headings and stops the run only when it returns nothing. It
  checks for none of the sections above and names no missing item.
- A task exists for the run only through its `### Task N: <title>` heading: a task without one is
  never dispatched, and a `tasks` argument naming a number the plan lacks runs nothing for it.
- The Codex gate (`scripts/codex-review.ps1`, task mode) stops with exit 1 when `### Task N:` is not
  in the plan. It embeds `## Global Constraints` when present and an empty section when absent.
- Without `## Shared interfaces`, the line range handed to implementers and reviewers is whatever the
  scout found, possibly none, and nothing stops.
- Without the model-and-effort table, the dispatch scout picks each implementer with no suggestion;
  without its `Weight` column, every task gets an equal share of the progress view.
- In the flipped assignment the runner (`scripts/codex-task.ps1`) rejects a changed path outside the
  task's **Files** line unless Codex gives a reason for it.
- `## Frozen paths` and `## Carry-overs` reach the run only through the execution prompt's `frozen`
  and `carryOvers` arguments; the profile check enforces `frozen`.

Everything else on this page (the header, the task's steps and commit step, the open questions, the
spec proposals, the handoffs, no placeholders) is held by the plan review and the reviewers, not by a
script.
