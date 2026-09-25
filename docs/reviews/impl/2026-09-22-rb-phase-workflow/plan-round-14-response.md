# Response: 2026-09-22-rb-phase-workflow plan round 14

| Id | Disposition | Detail |
|---|---|---|
| F14.1 | fixed | Task 18's `DOC_NAME` in `workflows/rb-review-loop.js` now drops the file name's last extension in any case (`.replace(/\.[^.]*$/, '')`), as the harness's `GetFileNameWithoutExtension` does, with a comment saying so; the args and models mock adds `docs/Plan.MD` (folder `reviews/Plan`, stem `plan`) and `docs/Design.MD` (spec stem `Design`) inside the same counted block, so the count stays 25; the requirement 7(a) prose names the rule and the `docs/Design.MD` example. |
