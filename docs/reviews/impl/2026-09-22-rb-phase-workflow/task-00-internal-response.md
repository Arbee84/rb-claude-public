# Response: task-00 internal

| Id | Disposition | Detail |
|---|---|---|
| F1.1 | fixed | 27b2c31eed84d247fac8fcd02ff5a4859ce76b3b: The journal now preserves original config text and resolved settings and is located before parsing the working config. Recovery retains original defaults and immutable packets, accepts scoped interrupted config edits or validated/committed config hashes, and rejects unrelated input changes and post-commit drift. All 48 regression assertions pass, including valid and invalid config interruption, exact-session resume, failed response publication after a config-changing commit, and truncated-response recovery without duplicate calls or commits. The existing 30 integration assertions also pass. |
