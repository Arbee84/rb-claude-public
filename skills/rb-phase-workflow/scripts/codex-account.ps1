# Switch between the owner's Codex (ChatGPT) logins without logging in again.
#
#   codex-account.ps1 -List              every stored login, its email and plan, and which one is live
#   codex-account.ps1 -Add <name>        log in to another account (browser) and store it; the live login is untouched
#   codex-account.ps1 -Use <name>        make <name> the live login
#   codex-account.ps1 -Other             make the one stored login that is not live the live login (1.0.8);
#                                        exit 3, changing nothing, when no other login is stored
#   -CodexDir <folder>                   the Codex home to work on; $env:CODEX_HOME, else %USERPROFILE%\.codex,
#                                        when omitted (the tests pass a throwaway folder)
#
# Logins are stored as %USERPROFILE%\.codex\auth.<name>.backup.json (auth.work, auth.you84). The
# review harness (codex-review.ps1) switches through -Other on its own when Codex reports a usage
# limit; nothing copies an auth file by hand. -Use and -Other first save the live auth.json back over
# its own backup (matched by email), so the tokens Codex refreshed while it was live are never lost.
# Only the email and plan claims are ever printed; tokens never are.
# The live login is shared with the Codex desktop app and the VS Code extension.
param(
    [switch] $List,
    [string] $Add = "",
    [string] $Use = "",
    [switch] $Other,
    [string] $CodexDir = ""
)
$ErrorActionPreference = "Stop"
if ($CodexDir -eq "") { $CodexDir = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE ".codex" } }
$Live = Join-Path $CodexDir "auth.json"

function Get-Identity([string] $Path) {
    $j = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    $email = "(unknown)"; $plan = ""
    if ($j.tokens -and $j.tokens.id_token) {
        $part = $j.tokens.id_token.Split('.')[1].Replace('-', '+').Replace('_', '/')
        while ($part.Length % 4) { $part += '=' }
        $claims = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($part)) | ConvertFrom-Json
        if ($claims.email) { $email = $claims.email }
        $auth = $claims.'https://api.openai.com/auth'
        if ($auth -and $auth.chatgpt_plan_type) { $plan = $auth.chatgpt_plan_type }
    }
    return [pscustomobject] @{ Email = $email; Plan = $plan }
}

function Get-Stored {
    Get-ChildItem -LiteralPath $CodexDir -Filter "auth.*.backup.json" | ForEach-Object {
        $name = $_.Name.Substring(5, $_.Name.Length - 5 - ".backup.json".Length)
        $id = Get-Identity $_.FullName
        [pscustomobject] @{ Name = $name; Email = $id.Email; Plan = $id.Plan; Path = $_.FullName }
    }
}

function Find-Codex {
    $onPath = Get-Command codex -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }
    $candidates = @(Get-ChildItem "$env:LOCALAPPDATA\OpenAI\Codex\bin\*\codex.exe" -ErrorAction SilentlyContinue) +
        @(Get-ChildItem "$env:USERPROFILE\.vscode\extensions\openai.chatgpt-*\bin\windows-x86_64\codex.exe" -ErrorAction SilentlyContinue)
    $newest = $candidates | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($newest) { return $newest.FullName }
    throw "codex.exe not found on PATH, under %LOCALAPPDATA%\OpenAI\Codex\bin or in the VS Code extension."
}

if ($Add -ne "") {
    if ($Add -notmatch '^[A-Za-z0-9_-]+$') { throw "Name '$Add' may use letters, digits, _ and - only." }
    $target = Join-Path $CodexDir "auth.$Add.backup.json"
    if (Test-Path -LiteralPath $target) { throw "A login named '$Add' is already stored ($target). Use -Use $Add, or delete that file first." }
    # Log in under a throwaway CODEX_HOME so the live auth.json is never overwritten.
    $tmp = Join-Path $env:TEMP ("codex-login-" + [guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $saved = $env:CODEX_HOME
    try {
        $env:CODEX_HOME = $tmp
        # Device-code login: no browser opens by itself, so a browser already signed in to the other
        # account cannot complete the login silently. Open the printed URL in a private window.
        Write-Host "Open the URL below in a PRIVATE browser window, sign in with the account to store as '$Add', and enter the code."
        & (Find-Codex) login --device-auth
        if ($LASTEXITCODE -ne 0) { throw "codex login exited $LASTEXITCODE; nothing stored." }
        $newAuth = Join-Path $tmp "auth.json"
        if (-not (Test-Path -LiteralPath $newAuth)) { throw "codex login wrote no auth.json; nothing stored." }
        $id = Get-Identity $newAuth
        $clash = Get-Stored | Where-Object { $_.Email -eq $id.Email }
        if ($clash) { throw "That login is $($id.Email), already stored as '$($clash[0].Name)'. Nothing stored; sign in with the other account." }
        Copy-Item -LiteralPath $newAuth -Destination $target
        Write-Host "Stored '$Add': $($id.Email) ($($id.Plan)). The live login is unchanged; switch with -Use $Add."
    }
    finally {
        $env:CODEX_HOME = $saved
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
    exit 0
}

# -Other: the harness's switch on a usage limit. It resolves to the -Use of the one stored login whose
# email is not the live one (the first by name when several are stored) and changes nothing when there
# is none: exit 3, so the harness can tell "no other login" from a switch that failed.
if ($Other) {
    $stored = @(Get-Stored)
    $liveId = Get-Identity $Live
    $others = @($stored | Where-Object { $_.Email -ne $liveId.Email } | Sort-Object Name)
    if ($others.Count -eq 0) { Write-Host "No other stored login: the live login is $($liveId.Email) and the stored ones are $(($stored | ForEach-Object { $_.Name }) -join ', ')."; exit 3 }
    $Use = $others[0].Name
}

if ($Use -ne "") {
    $stored = @(Get-Stored)
    $want = $stored | Where-Object { $_.Name -eq $Use }
    if (-not $want) { throw "No stored login named '$Use'. Stored: $(($stored | ForEach-Object { $_.Name }) -join ', ')" }
    $liveId = Get-Identity $Live
    if ($liveId.Email -eq $want.Email) { Write-Host "'$Use' ($($want.Email)) is already the live login."; exit 0 }
    $mine = $stored | Where-Object { $_.Email -eq $liveId.Email }
    if (-not $mine) { throw "The live login ($($liveId.Email)) has no stored backup; store it first (copy auth.json to auth.<name>.backup.json) so switching cannot lose it." }
    Copy-Item -LiteralPath $Live -Destination $mine[0].Path -Force
    Copy-Item -LiteralPath $want.Path -Destination $Live -Force
    Write-Host "Live login: '$Use' ($($want.Email), $($want.Plan)). Saved the previous one back to '$($mine[0].Name)'. Restart the Codex desktop app if it is open."
    exit 0
}

# Default and -List.
$liveId = Get-Identity $Live
Get-Stored | ForEach-Object {
    $mark = if ($_.Email -eq $liveId.Email) { "* live" } else { "" }
    "{0,-12} {1,-32} {2,-10} {3}" -f $_.Name, $_.Email, $_.Plan, $mark
}
if (-not (Get-Stored | Where-Object { $_.Email -eq $liveId.Email })) { "live login $($liveId.Email) has no stored backup" }
