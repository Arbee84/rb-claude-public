# Response: 2026-09-22-rb-phase-workflow plan round 2

| Id | Disposition | Detail |
|---|---|---|
| F2.1 | fixed | Task 13 Step 10 (a) splits the note: `acceptanceNote()` (session acceptance, both assignments), `writerNote()` (the flipped commit trailer and subject, then `acceptanceNote()`) and `acceptanceFocus(nn)`. (d) gives the normal `reviewBase` `acceptanceNote()` and keeps the commit note flipped-only. New (q) passes `acceptanceFocus(NN)` as `-Focus` to the normal task gate. Step 13 asserts the exemption in the normal `review:spec:02`, `review:quality:02` and `codex:02:r1` prompts; Step 21 checks a task-mode `-PromptOnly` prompt carries the `-Focus`; Steps 17, 19 and 22 and Interfaces updated. |
