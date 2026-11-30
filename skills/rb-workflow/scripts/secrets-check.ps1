# The key and password check of rb-workflow: one step at the end of a branch, before the merge and the push.
# It reads every commit of Base..Head on its own (the lines it adds, the paths it changes, its message),
# so a key that one commit adds and a later commit removes is still found: a push publishes both.
#
#   secrets-check.ps1 -Base <ref the branch grew from> [-Head HEAD] [-Root <repository>] [-EnvPrefix REFABLE]
#
# -EnvPrefix adds the project's own variable names (<PREFIX>_..._KEY, _SECRET, _TOKEN, _PASSWORD and its
# database URLs). Without it OPENAI_API_KEY and the generic patterns still run.
# Prints one line per hit, with the commit and the place and never the text itself.
# Exit codes: 0 nothing found, 1 at least one hit, 2 usage or git error.
param(
    [Parameter(Mandatory = $true)] [string] $Base,
    [string] $Head = "HEAD",
    [string] $Root = "",
    [string] $EnvPrefix = ""
)
$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

if ($Root -eq "") { $Root = git rev-parse --show-toplevel 2>$null }
if (-not $Root -or -not (Test-Path -LiteralPath $Root)) { Write-Host "not inside a git repository"; exit 2 }
$Root = ([string] $Root).Trim()
$Commits = @(git -C $Root rev-list --reverse "$Base..$Head" 2>$null)
if ($LASTEXITCODE -ne 0) { Write-Host "cannot read the commits of $Base..$Head"; exit 2 }

$EnvNames = "OPENAI_API_KEY"
if ($EnvPrefix -ne "") {
    $P = [regex]::Escape($EnvPrefix)
    $EnvNames = "OPENAI_API_KEY|${P}_[A-Z0-9_]*(KEY|SECRET|TOKEN|PASSWORD)|${P}_DATABASE_URL|${P}_TEST_DATABASE_URL|${P}_SUPABASE_URL"
}
# A key starts a word: "sk-" inside one (task-01-...) is no key.
$Patterns = @(
    '\bsk-[A-Za-z0-9_-]{20,}',
    'eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}',
    ('(?i)\b(' + $EnvNames + ')\s*[=:]\s*["'']?[A-Za-z0-9][A-Za-z0-9+/_.:@-]{11,}'),
    '(?i)postgres(ql)?://[^:\s/]+:[^@\s]+@',
    '(?i)\bBearer\s+[A-Za-z0-9._-]{24,}',
    '(?i)\b(api[_-]?key|secret|password|passwd)\s*[=:]\s*["''][^"'']{8,}["'']'
)
# A connection string to a local or CI-service host carries no secret worth protecting. It is taken out
# of the line before the patterns run, so a key beside it on the same line is still found. The match
# ends with the address itself (port, path, query), so a second assignment after a semicolon stays.
$LocalUrl = '(?i)postgres(ql)?://[^:\s/]+:[^@\s]+@(localhost|127\.0\.0\.1|\[::1\]|postgres|db|host\.docker\.internal)(?![\w.-])(:\d+)?(/[\w%.-]*)?(\?[\w=&%.-]*)?'
function Test-Secret([string] $Text) {
    $Rest = $Text -replace $LocalUrl, ''
    foreach ($p in $Patterns) { if ($Rest -match $p) { return $true } }
    return $false
}

$Hits = New-Object System.Collections.Generic.List[string]
foreach ($sha in $Commits) {
    $short = $sha.Substring(0, 7)
    $file = ""
    $line = 0
    $Shown = @(git -C $Root -c core.quotepath=off show $sha --format= --no-color -U0)
    if ($LASTEXITCODE -ne 0) { Write-Host "cannot read commit $short; the check is not complete"; exit 2 }
    foreach ($raw in $Shown) {
        if ($raw.StartsWith("+++ ")) { $file = $raw.Substring(4); if ($file.StartsWith("b/")) { $file = $file.Substring(2) }; continue }
        if ($raw.StartsWith("--- ")) { continue }
        if ($raw.StartsWith("@@")) { if ($raw -match '\+(\d+)') { $line = [int] $Matches[1] } else { $line = 0 }; continue }
        if (-not $raw.StartsWith("+")) { continue }
        $text = $raw.Substring(1)
        $inTest = $file -match '(^|/)tests?(/|$)' -and $text -match '(?i)(fake|dummy|example|placeholder|test)'
        if (-not $inTest -and (Test-Secret $text)) { $Hits.Add("possible secret: commit $short, ${file}:$line") }
        $line++
    }
    $Names = @(git -C $Root -c core.quotepath=off show $sha --format= --name-only --no-color)
    $NamesExit = $LASTEXITCODE
    $Message = @(git -C $Root log -1 --format=%B $sha)
    if ($NamesExit -ne 0 -or $LASTEXITCODE -ne 0) { Write-Host "cannot read commit $short; the check is not complete"; exit 2 }
    foreach ($f in $Names) {
        if ($f -match '(^|/)\.env(\.|$)' -and $f -notmatch '\.example$') { $Hits.Add("env file changed: commit $short, $f") }
    }
    $n = 0
    foreach ($m in $Message) { $n++; if (Test-Secret $m) { $Hits.Add("possible secret: commit $short, message line $n") } }
}

if ($Hits.Count -eq 0) { Write-Host ("no key, token, password or env file in the {0} commits of {1}..{2}" -f $Commits.Count, $Base, $Head); exit 0 }
$Hits | ForEach-Object { Write-Host $_ }
Write-Host ("{0} hit(s). Do not merge or push. A real key must be taken out of the history and replaced at its provider." -f $Hits.Count)
exit 1
