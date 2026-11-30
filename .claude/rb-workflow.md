# rb-workflow in this repository

## Situation

- One owner uses these skills, on his own Windows machine, in one Claude Code session at a time per repository. Nobody else runs them and no stranger can reach them.
- The files a skill reads are files the skill or the session wrote itself, moments or days before. Codex is reached through `codex exec` with the owner's ChatGPT login.
- These do not happen: a record edited by hand, a strange file or task name, two writers on one file at once, input written to break the skill. A Codex that is down or out of usage, a session that is cut off, and an agent that gives no answer or a wrong one do happen.

## Checks

- `powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-codex-review/scripts/tests/codex-review-adhoc.tests.ps1`
- `powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-codex-consult/scripts/tests/codex-consult.tests.ps1`

## Rules

- Plain everyday words in every instruction file and in everything the owner reads.
- A skill's rules fit any project: never word them by one project's subjects.
- LF line endings in every committed file.
- rb-workflow stays small: its instruction file under 200 lines, its workflow under 150, no new script and no new check.
