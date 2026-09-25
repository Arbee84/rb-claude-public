# Task 6 notes

F1.3: The task record prompt now commits only the existing review paths listed in step 2 with `git commit -F <msg> -- <paths>`, cites `cfg.staging`, and requires quoted repository-relative paths. Unrelated staged changes must remain staged and outside the record commit, matching the branch record rule.

Validation: Run all four runner-required checks after the final edit. Actual exits and counts are reported in the result table.

Deviations: None. The only file outside the task Files list is this notes file, required by the runner. No fixture launches, commits, pushes or Git metadata changes were performed; the supplied fixture acceptance evidence remains authoritative.

Next task: Preserve explicit-path commits in both task and branch record prompts, including when extending the workflow for Task 10.
