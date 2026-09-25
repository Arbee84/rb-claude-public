| Id | Disposition | Detail |
|---|---|---|
| F1.1 | fixed | 3781aef: `-DryRun` and `-PromptOnly` skip both the `codex --version` probe and the codex-not-found exit 2, and `codex-review-exit.tests.ps1` proves neither mode invokes a fake codex that fails on any call nor needs codex on PATH. |
| F1.2 | fixed | d294486: every `Write-Error` before an explicit exit in `codex-review.ps1` runs with `-ErrorAction Continue`, and the new `codex-review-exit.tests.ps1` (added to `verification_commands`) asserts exit 4 for a failing, silent and verdict-less fake codex and exit 2 with no codex, through `powershell -File`. |
| F1.3 | fixed | 4310c8f: the normal task fixer forwards the verifier's question/answer pairs and the "## Answers to Codex questions" instruction, and the `check-execution.js` question-response case now runs for normal and flipped tasks in both rounds. |
| F1.4 | fixed | e46fa86: every `SKILL.md` launch example and the execution prompt's Arguments are strict JSON with concrete values, the rule says args go as an object or a strict-JSON string, the parser stays strict, and `check-review-loop-records.js` feeds each example unchanged to its workflow as a string. |
| F1.5 | fixed | 4da70d6: First-time setup opens with a fixed line announcing the skill and the missing config, and a passing check (Codex path, login, a found commit) is silent. |
