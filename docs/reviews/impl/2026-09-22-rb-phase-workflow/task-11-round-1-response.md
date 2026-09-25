| Id | Disposition | Detail |
|---|---|---|
| F1.1 | fixed | f68700a: profile-check-em-dash.tests.ps1 gains Case 3, an isolated range where a file under the allowed folder carries an em dash and a synthetic secret; asserts em-dash PASS, secrets FAIL naming vendor/copy/keyed.md:2, exit 1. A mutation dropping allowed files from the shared collection fails it. Plan count updated to 13 passed. |
