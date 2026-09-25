# Review: plan 2026-09-22-rb-phase-workflow round 2

## Verdict

REVISE

## Findings

| Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| P1 | [plan:216](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:216) | **F01 remains partly unresolved: Task 0 fixes require a checker that does not exist yet.** | Task 0 configures `check-config.ps1`, created by Task 1. Task 0’s gate sends findings through the runner, whose validation requires every configured verification command to pass. A Task 0 REVISE therefore cannot complete its fix. | Configure an executable JSON-parse check during Task 0; add the config checker after Task 1 creates it. |
| P1 | [plan:193](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:193) | **F24: The bootstrap result schema does not satisfy Structured Outputs requirements.** | Every object lacks `additionalProperties: false`; `commits` and several check fields are omitted from `required`. These violate the schema requirements used by structured model output. [OpenAI requirements](https://developers.openai.com/api/docs/guides/structured-outputs#supported-schemas). | Close every object and require every declared property, using empty arrays or nullable values where appropriate. Validate this schema before the first implementation call. |
| P1 | [plan:186](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:186), [plan:4714](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:4714) | **F25: Fixes must write response files that the runner expressly forbids.** | Runner validation permits Codex to write only the notes file among workflow trail files. The execution protocol requires Codex to write `task-NN-round-N-response.md`. A compliant fix therefore violates its runner contract. Additionally, commit IDs become available only after the runner commits. | Have Codex return response dispositions and have the runner write the response after committing, inserting the actual commit IDs. |
| P1 | [plan:182](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:182), [plan:4185](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:4185) | **F26: Path validation rejects correctly reported files in new directories.** | Plain `git status --porcelain` collapses untracked directories. In the flipped fixture, creating `notes/one.txt` yields `?? notes/`, which does not match `changed_paths: ["notes/one.txt"]`. Read-only comparison confirmed directory output versus individual files with `--untracked-files=all`. | Use `git status --porcelain --untracked-files=all` consistently for snapshots and validation in both runners. |
| P1 | [plan:2186](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:2186), [plan:2259](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:2259) | **F27: Execution still reports completion when recording fails.** | Mocked `record:01 = null` still adds task 1 to `results` and permits subsequent work. A null `branch:record`, or live `NOTHING_TO_RECORD`, returns `stoppedAt: null`. The skill consequently permits push and handoff without the required record. | Validate both record results before advancing. Set `stoppedAt` on failure; allow branch `NOTHING_TO_RECORD` only for the explicitly permitted dry-run case. Add failure-path checks. |
| P1 | [plan:4393](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:4393) | **F28: Whole-branch gate selection ignores earlier tasks’ writers.** | Attended launches may choose different assignments. If task 1 was written by opus under normal roles and task 2 uses flipped roles, the final branch gate is opus, reviewing its own model’s implementation. Selection uses only the latest launch’s `ROLES`; completed tasks’ writers are not checked. This violates DESIGN §14’s independence requirement. | Recover writer models across the branch scope and reject a conflicting branch-gate assignment before launching it. Preserve the trail and report the unresolved gate assignment. |
| P1 | [plan:1773](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:1773), [source workflow:212](C:/Users/you/Dev/NoneWillRise/.claude/workflows/phase-execution.js:212) | **F29: Normal end-to-end wiring remains at medium effort.** | The retained dispatch prompt explicitly assigns wiring to sonnet medium. None of the prescribed replacements changes it, although Shared interfaces and DESIGN §14 require high effort for wiring in both assignments. | Add the precise dispatch-prompt replacement assigning wiring high effort, and update the corresponding protocol table. |
| P1 | [plan:224](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:224), [plan:4712](C:/Users/you/Dev/rb-claude/docs/plans/2026-09-22-rb-phase-workflow.md:4712) | **F30: Two fix commands omit mandatory arguments.** | Task 0’s fix command omits `-Plan`. The self-check fix command supplies only `-Fix`, omitting `-Plan`, `-Task` and `-Base`. All three are mandatory in the runner’s Run parameter set, so these commands cannot execute unattended as written. | Expand both commands with the required plan, task and original base arguments. |

## Evidence checked

- Read the revised plan, approved design, previous review, implementer response and verifier’s explanations.
- Read the source execution workflow, relevant harness/profile-check sections, and workflow-authoring reference.
- Applied 72 exact workflow replacements in memory, added the prescribed prose insertions, and parsed both resulting workflows.
- Simulated attended execution, blocked implementations and fixes, failed gates and records, saved-role conflicts, disposition recovery, and `recordOnly`.
- Checked the installed Codex resume help and [official non-interactive documentation](https://learn.chatgpt.com/docs/non-interactive-mode).
- Checked Git’s untracked-directory reporting without writing files. No implementation, live model calls, commits or fixture creation ran; the working tree remains unchanged.

## Questions for the implementer

None.

## Disposition of previous findings

- **F01 — unresolved:** Tasks 1–4 are unblocked, but Task 0’s fix path still requires Task 1’s checker.
- **F02 — resolved:** The async-wrapper parser matches the runtime; the verifier’s correction concerning the original `.js` check is accepted.
- **F03 — resolved:** The complete concatenated regex is parenthesized.
- **F04 — resolved:** The new diagnostic paths permit the explicit exit code.
- **F05 — resolved as an explicit deferral:** Flipped testing is live; differing dry-run semantics require the owner’s amendment before use.
- **F06 — resolved:** The branch guard now requires all plan tasks; record failure is separately reported as F27.
- **F07 — resolved:** Blocked flipped implementations and fixes stop before advancement.
- **F08 — resolved:** Failed branch gates and fixers set `stoppedAt` and skip recording.
- **F09 — resolved:** Failed planning-review recording returns `NEEDS_OWNER`.
- **F10 — resolved:** Flipped gates reuse recorded reviews and responses.
- **F11 — resolved:** Session IDs are saved during execution and exact-session resume commands are specified.
- **F12 — resolved:** Saved task roles are checked even when a resume override is supplied.
- **F13 — resolved:** Durable phase-base recovery precedes the HEAD fallback.
- **F14 — resolved:** Task and branch recovery reconstruct saved unresolved dispositions.
- **F15 — resolved:** Additional implementation paths now require explicit reasons.
- **F16 — resolved:** `-Focus` passes the changed-task scope into the reviewer’s prompt.
- **F17 — resolved:** The document-answer commit is skipped when no document edit occurred.
- **F18 — resolved:** `recordOnly` stops after one gate and record without editing the plan.
- **F19 — resolved:** Round-2 fixes and responses are now explicit; response ownership conflicts are reported as F25.
- **F20 — resolved:** Unchanged existing trail files are allowed; directory aggregation is separately reported as F26.
- **F21 — resolved:** Parser diagnostics now cause failure, and child variables are preserved.
- **F22 — resolved:** The false prompt-equivalence claim was removed; the exact description assertion and console comparison cover the stated acceptance.
- **F23 — resolved:** Checkpoint labels and repeat-launch guard expectations now match the generated state.