# Response: 2026-09-22-rb-phase-workflow plan round 11

| Id | Disposition | Detail |
|---|---|---|
| F11.1 | fixed | "Running Task 9" Step 5: round 2's ids file gains a Repeats column mapping each `R2.k` row to the unresolved round 1 id it reasserts (by Location, ids-file order on a tie) or `-`. The open ids are computed only after round 2's verifier and fixer write `diff-<nwr base7>-round-2-response.md`, each finding by its latest disposition: a repeated round 1 id is closed when round 2's response marks its repeating row fixed, open otherwise under the round 1 id; unrepeated declined-and-unresolved round 1 ids and unfixed new `R2.k` ids stay open. `open-disagreements.md` uses the same ids. |
