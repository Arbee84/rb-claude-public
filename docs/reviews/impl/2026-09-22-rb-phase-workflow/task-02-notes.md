# Task 02 notes

Ported the 340-line source using only the specified edits and added the supplied README.
The source diff contains only steps 2 through 9. Windows PowerShell 5.1 parses the result.

Validation: plan, task, diff and spec dry-run console lines match after removing the skill
version field; all eight harness runs exit 0. The description matches the source exactly.
None Will Rise's status, including all untracked files, is unchanged. Missing config and
missing codex.model produce the expected errors and exit 2. The required config checker
exits 0 and prints complete. Task files have LF endings and no em dashes.

Deviations:
- The supplied description regex is greedy and includes text through the later parenthesis
  in "(they write files)". Acceptance used a bounded capture ending before "The implementer
  is Claude." instead.
- The unwrapped source harness exits 1 because the installed CLI's version command emits
  an access-denied stale-directory cleanup warning, fatal under PowerShell's error policy.
  Both comparison runs used a temporary PATH wrapper that permits only --version, invokes
  the installed executable, and suppresses stderr. No harness code was changed for this.
- Error assertions allow whitespace where PowerShell wraps the missing-key message.
- Runner rules prohibit staging, commits, pushes and index writes. Working-file LF checks
  replace the requested staged-index check; the trusted runner must verify index LF.

Outside the task Files list: only this required notes file. Existing task-02 session and
stage files were left untouched. Temporary validation artifacts are under TEMP.

Next: Task 3 implements profile-check.ps1 against the existing config contract and README.
The trusted runner owns staging, final index verification and commits.
