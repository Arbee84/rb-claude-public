# Response: task-13 round-1

| Id | Disposition | Detail |
|---|---|---|
| F1.1 | fixed | 2ab5b13: Read-Note records every repository-local note's path and hash in the job journal (note_files), independent of the dirty-file snapshot; Assert-Paths rejects any change to it ("Codex changed the -Note file") before validation and staging, on that run and every later recovery, and never counts it as implementation work. New tracked-note fixture in codex-task-behavior.tests.ps1 (failing first): a clean tracked note in Files edited by Codex is rejected on -Resume -Note and again on a later -Resume, with no add or commit. README, CHANGELOG and the config suite_shape (27 assertions) updated. |
