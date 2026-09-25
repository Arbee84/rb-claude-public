# Task 18 session acceptance: the pinned root holds when the session is elsewhere

Run 2026-09-23 by the launching session (Opus 5.5), after `rb-phase-execution` returned for Tasks 18
and 19 (rb-claude head 57e3af7), with the 1.0.6 workflows launched from their files.

## Step 1: fixture and decoy

`make-fixture.ps1` printed `fixture at C:\Users\you\AppData\Local\Temp\rb-fixture, head 2629d18`.
Decoy `C:\Users\you\AppData\Local\Temp\rb-decoy`: `git init`, `decoy.txt` committed (head f38bf0c),
an empty folder `sub`; status clean. rb-claude head 57e3af7, status clean. PASS.

## Step 2: execution dry run launched from the decoy

The session's Bash directory changed to the decoy, then `workflows/rb-phase-execution.js` with
`{"plan": "docs/plans/2026-09-22-fixture-two-notes.md", "phase": "fixture", "dryRun": true, "tasks": [1], "root": "C:/Users/you/AppData/Local/Temp/rb-fixture"}`
(run wf_3c559d01-95b).

- Log line: `the launching session is in C:/Users/you/AppData/Local/Temp/rb-decoy, not in C:/Users/you/AppData/Local/Temp/rb-fixture; every agent works in C:/Users/you/AppData/Local/Temp/rb-fixture`. PASS.
- Labels: `scout:config · sonnet low`, `scout:plan · sonnet low`, then `dispatch · sonnet low` in Task 1's group. PASS.
- `stoppedAt` null, one `ran` row (task 1, base 2629d18, head 50e558a, `r1 DRYRUN`). PASS.
- Fixture log gained `b7e8924 Fixture task 1: the first note` and `50e558a Record the Codex reviews of fixture task 1`. PASS.
- Decoy head f38bf0c and status unchanged (nothing printed); rb-claude head 57e3af7 and status unchanged. PASS.

Observation, not an expected-result clause: the record agent (sonnet, low) staged only `progress.md`
and left `task-01-notes.md` and `task-01-profile.md` untracked in the fixture, although its prompt
lists both to stage when they exist. The prompt is unchanged from 1.0.5, and the real records of
Tasks 18 and 19 (40c39e2, 57e3af7) carry their notes and profiles, so this is a one-off agent slip.

Result: PASS.

## Step 3: spec review dry run launched from the decoy

`workflows/rb-review-loop.js` with `{"kind": "spec", "dryRun": true, "root": "C:/Users/you/AppData/Local/Temp/rb-fixture"}`
(run wf_ac390b8f-63d), the session still in the decoy.

- Log line: `the launching session is outside any git repository, not in C:/Users/you/AppData/Local/Temp/rb-fixture; every agent works in C:/Users/you/AppData/Local/Temp/rb-fixture`.
  FAIL against the expected line: the config scout's own `git rev-parse --show-toplevel` printed
  `C:/Users/you/AppData/Local/Temp/rb-decoy`, but the scout returned `cwdRoot` as an empty string.
  The pinning itself held (every agent worked in the fixture); only the diagnostic misreports the
  session's directory. Fixed by the session's own commit before the whole-branch review (both config
  scouts' step 0 now spell out that `cwdRoot` is that output whatever it names).
- Labels: `scout:config · sonnet low`, `scout:rounds · sonnet low`, `gate:r1 · gpt-6-astra xhigh`.
  PASS (`scout:rounds` is the round-counting scout plan review round 13 added to Task 18; this step's
  expected list predates it).
- `final` APPROVE with one DRYRUN row. PASS.
- No file written anywhere: fixture head 50e558a with only Step 2's two leftover files, decoy head
  f38bf0c clean, rb-claude head 57e3af7 clean. PASS.

Result: FAIL (the log line clause only), fixed as above.

## Step 4: a root that is not a repository's top level

`workflows/rb-phase-execution.js`, Step 2's arguments with `"root": "C:/Users/you/AppData/Local/Temp/rb-decoy/sub"`
(run wf_882d2366-746). Only `scout:config` ran; `stoppedAt`
`{ task: "scout", reason: "args.root C:/Users/you/AppData/Local/Temp/rb-decoy/sub is not the top level of a git repository (git -C names C:/Users/you/AppData/Local/Temp/rb-decoy)" }`.
PASS.

## Step 5

The session's directory changed back to `C:/Users/you/Dev/rb-claude`. PASS.

Result of the first run: FAIL (Step 3's log line).

## Rerun after the fixes (whole-branch review round 1, F1.2)

Commit 71e9816 only reworded the scouts' `cwdRoot` instruction, and the whole-branch review's Codex round
1 (F1.2) asked for evidence that the failed check now passes. A first rerun on bb8e192 (fixture b6e5ff2,
decoy c15c438) showed the real cause: the execution config scout ran `cd "<root>" && git rev-parse
--show-toplevel`, so it measured the pinned root, returned `cwdRoot` equal to the root, and the workflow
logged nothing (run wf_9e2e6c9d-33f), while the review-loop scout on the same text happened to report the
decoy (run wf_560ec597-a15). Commit b14ddd2 makes the probe the scouts' first tool call, a bare
`git rev-parse --show-toplevel` before any cd. Then, on b14ddd2, with a rebuilt fixture (c978884) and
the session's Bash directory in the decoy (c15c438):

- Step 2 again (run wf_5119aaed-a9f): log line `the launching session is in C:/Users/you/AppData/Local/Temp/rb-decoy, not in C:/Users/you/AppData/Local/Temp/rb-fixture; every agent works in C:/Users/you/AppData/Local/Temp/rb-fixture`;
  labels `scout:config`, `scout:plan`, then `dispatch`; `stoppedAt` null, one row (c978884..af6692e,
  `r1 DRYRUN`); the fixture gained `ccf40f2 Fixture task 1: the first note` and `af6692e Record the
  Codex reviews of fixture task 1`; decoy c15c438 clean; rb-claude b14ddd2 clean. PASS. (The record
  agent again left `task-01-profile.md` untracked in the fixture, the observation of Step 2 above; noted
  in `docs/notes.md` as a follow-up.)
- Step 3 again (run wf_e0aa4154-299): the same log line naming the decoy; labels `scout:config ·
  sonnet low`, `scout:rounds · sonnet low`, `gate:r1 · gpt-6-astra xhigh`; `final` APPROVE with one
  DRYRUN row; nothing written (fixture head af6692e and its status as Step 2 left it, decoy c15c438
  clean, rb-claude b14ddd2 clean). PASS.

- Step 4 again (run wf_3a0c109c-8f5), since b14ddd2 reordered the config scout's step 0 that holds the
  root check: only `scout:config` ran; `stoppedAt` `{ task: "scout", reason: "args.root C:/Users/you/AppData/Local/Temp/rb-decoy/sub is not the top level of a git repository (git -C names C:/Users/you/AppData/Local/Temp/rb-decoy)" }`. PASS.
- Step 5 again: the session's directory changed back to `C:/Users/you/Dev/rb-claude`. PASS.

Result: PASS.
