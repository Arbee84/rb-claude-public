| Id | Disposition | Detail |
|---|---|---|
| F2.1 | fixed c3f6b5b | Verified (every case appended -DryRun, and a copy with the nonzero-exit guard, stale cleanup and verdict guard removed still printed PASS 24); diff mode now also runs live against a fake codex, where a failing codex that wrote APPROVE, a silent codex over a seeded stale APPROVE and a verdictless review each exit 4 with no new .sha, and APPROVE and REVISE controls exit 0 and 3 recording the head, each case failing against a copy with its guard removed (PASS 41). |
