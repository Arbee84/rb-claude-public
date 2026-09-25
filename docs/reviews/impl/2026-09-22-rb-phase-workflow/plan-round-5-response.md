# Response: 2026-09-22-rb-phase-workflow plan round 5

| Id | Disposition | Detail |
|---|---|---|
| F5.1 | fixed | Task 15: the seam mapper now writes `branch-seams.md.part` and publishes it by one rename once all five sections are in it and it reads back complete; on a relaunch a leftover `.part` is deleted, an existing map is reused only after a completeness check (title, five headings in order, each with a bullet or "None."), and an incomplete one is rewritten. `SEAMS` gains a required `complete` boolean and the workflow stops at the seam map unless `complete` is true, so zero counts from a partial map can no longer skip the review. The Produces line, mock replies, the first seam-map test (asserts the `.part`, rename and guard wording) and execution-protocol step 2 follow; the missing-counts `fails` test becomes the recovery regression "an interrupted or incomplete seam map stops, never skips" (missing count and `complete: false` with zero counts), keeping the mock count at 436. |
