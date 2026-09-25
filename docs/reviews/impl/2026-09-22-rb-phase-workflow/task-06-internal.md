# Review: 2026-09-22-rb-phase-workflow task 6 internal self-check round 1

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P2 | workflows/rb-phase-execution.js:620-622 | The branch record checks the entire index when deciding whether it staged review changes. During a dry run with an unrelated file already staged, this bypasses the required `NOTHING_TO_RECORD` result and directs a commit despite having no review changes. | `git diff --cached --quiet` includes unrelated staged files. The commit instruction supplies no path restriction, and the retrieved `cfg.staging` rule is never passed to the writer. | Scope the staged-change check and commit to the listed review paths, applying the configured explicit-path staging rule. Preserve unrelated staged changes. |
| F1.2 | P2 | workflows/rb-phase-execution.js:590-599 | Whole-branch verification discards answers to Codex’s questions. When a REVISE review contains questions, the verifier answers them, but the response writer receives neither the questions nor their answers, so the next round cannot read those answers. | An in-memory probe returned a distinct question and answer from `branch:verify:r1`; neither appeared in any subsequent prompt or the returned result. The fixer receives only confirmed and declined findings. | Pass `verify.answers` to the response writer and require their inclusion in the saved response. Add coverage with nonempty questions and answers. |

## Evidence checked

- Reviewed `34dcad8d7ea6877ed9cc2933d60945adbf7f0028..c0708988e81aad6035eb504e2b75cfaf82a3c147`, including all four changed files.
- Read the config for rb-claude: the owner's Claude Code skills and workflows: markdown skills, Windows PowerShell 5.1 scripts, Claude Code workflow scripts in JavaScript, no application code.
- Read Task 6, the shared interfaces, design, harness, profile script, config reference, and original execution workflow.
- Inspected failure and resume mocks and performed targeted in-memory prompt probes. No files were modified or test suites run.
- Task notes report that live fixture validation remains unperformed. The local execution-protocol reference is absent; the plan assigns its creation to Task 7.

## Questions for the implementer

None.