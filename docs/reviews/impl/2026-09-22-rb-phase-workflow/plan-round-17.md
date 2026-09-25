# Review: 2026-09-22-rb-phase-workflow plan round 17

## Verdict
REVISE

## Findings

| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F16.2 | P1 | `docs/plans/2026-09-22-rb-phase-workflow.md:15229`, `:15234` | **The content check still accepts forbidden edits.** Task 19 permits the mapper to change only its two map files. If it converts an existing unrelated untracked `scratch.txt` from LF to CRLF, the runner accepts it: status remains `?? scratch.txt`, its index entry remains empty, and `git hash-object` normalizes the line endings before hashing. Expected: return a blocker for the changed file. | `.gitattributes:1` sets `text=auto eol=lf`. A read-only stdin check with `git hash-object --stdin --path=scratch.txt` produced identical hashes for different LF/CRLF contents; `--no-filters` distinguished them. The assertion at plan line 15079 currently requires the filtering command. | Use `git hash-object --no-filters -- <path>` for both snapshots and comparisons, and update the prompt assertion to require it. |

## Evidence checked

- Confirmed HEAD `7ff6cd2e35c97965c621df06797622eaf3c9f4d8`; reviewed Task 19 in full and the round-16 delta and response.
- Read `DESIGN.md`, the owner’s 1.0.6 decisions, shared interfaces, Task 18 dependencies, and session-acceptance handoff instructions.
- Traced reviewer/verifier schemas, parallel reviews, blockers, STOP checkpoints, resume behavior, seam counts, branch skipping, and record consumers.
- Applied 56 scoped Task 18/19 workflow and test edits in memory without anchor/count mismatches; parsed both resulting JavaScript files without executing them.
- Inspected the fixture, ignore/attribute rules, execution protocol, and existing snapshot helper; checked Git’s content normalization through stdin without writing objects.
- No files modified, test suites run, or workflows launched. The existing README modification remains unchanged.

## Questions for the implementer
None.

## Disposition of previous findings
F16.1 resolved  
F16.2 unresolved — the new hashes normalize content and can still miss forbidden changes.  
F16.3 resolved