---
name: rb-commit
description: Bump version, commit tracked changes, push to origin. Global shortcut for "version + commit + push" in one approval.
---

Bump the version, then stage all modified tracked files, generate a commit message from the diff, commit, and push to origin.

## Steps

1. Run these read-only commands in parallel to gather context:
   - `git status`
   - `git diff HEAD`
   - `git log --oneline -5`

2. Find the version file for this project. Check these locations in order:
   - `web/src/version.ts` (export const APP_VERSION = 'X.Y.Z')
   - `package.json` (root `.version`)
   - `pyproject.toml` (`[project] version = "X.Y.Z"` or `[tool.poetry] version`)
   - `Cargo.toml` (`[package] version = "X.Y.Z"`)
   - `VERSION` / `version.txt` (plain text)

   If no version file exists, skip to step 4.

3. Decide bump level from the diff and the user's phrasing in this conversation:
   - User said "minor bump" -> minor (+0.1.0)
   - User said "small bump" / "patch" -> patch (+0.0.1)
   - User said "major bump" / breaking -> major (+1.0.0)
   - No explicit phrasing: infer from the diff. Bug fixes / small tweaks / doc updates -> patch. New features / user-facing additions -> minor. Breaking API / schema changes -> major.

   Edit the version file to the new version. State the bump type and the old->new version in one short line before committing.

4. Draft a concise conventional commit message from the diff. Subject under 72 chars. If a version was bumped, prefix with `vX.Y.Z:` to match this repo's existing convention (check recent `git log` output).

5. Run a single chained Bash command so the user approves once:
   ```
   git add -u && git commit -m "$(cat <<'EOF'
   <message>
   EOF
   )" && git push
   ```
   Use `git add -u` (tracked only, never `-A` or `.`). The commit carries no attribution trailer.

6. Report the commit hash and push confirmation.

## Rules

- Do NOT ask for confirmation before running step 5. The user invoked `/commit`, that IS the authorization.
- Do NOT split add/commit/push into separate Bash calls.
- If `git status` shows nothing to commit, say so and stop. Don't bump the version.
