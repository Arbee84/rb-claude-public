# Response: 2026-09-22-rb-phase-workflow plan round 12

| Id | Disposition | Detail |
|---|---|---|
| F11.1 | fixed | Running Task 9, Step 5: the Previous findings mapping and the Repeats column now match by the finding itself, never by Location identity. The agent takes the id a disposition line names, otherwise compares the finding's text with round 1's ids file and response and follows each round 1 Location through the intervening changes (NWR `git diff <round 1 head> HEAD`, the head from `diff-<nwr base7>-round-1.sha`, plus rb-claude fix commits); a shared Location is supporting evidence only, so a finding reasserted at a moved line still repeats its round 1 id, and unclear matches get a one-sentence reason. Repeats may name several ids. The open-id rules now apply a repeating row's disposition first, whatever word the Previous findings line gives, so a round 1 id reasserted and then fixed is closed. |
