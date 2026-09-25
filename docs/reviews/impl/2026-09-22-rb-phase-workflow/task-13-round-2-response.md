| Id | Disposition | Detail |
|---|---|---|
| F2.1 | fixed | 5886242: Restart-Job now checks every persisted note guard (note_files) before any cleanup and rejects a changed guarded note with "cannot restart: the -Note file changed since it was given", leaving it untouched; a guarded note is never counted as draft. Failing-first regression "tracked note restart" in codex-task-behavior.tests.ps1: a clean tracked note given on a resume, changed after the failed attempt, then -Restart without -Note; asserts rejection, unchanged contents, no restore call, no draft and no new session. |
