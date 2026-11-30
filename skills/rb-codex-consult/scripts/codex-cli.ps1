# Windows PowerShell 5.1. Which Codex CLI runs a given model (1.0.13). A model released after a CLI
# build is missing from that build's catalog, and the build fails the call with a 400 that reads like
# an account problem ("not supported when using Codex with a ChatGPT account"). So no version number
# is written down anywhere: each CLI on the machine is asked for its own catalog (`codex debug
# models`), in the order PATH, then the newest of the Codex app's and the ChatGPT VS Code extension's,
# and the first that lists the model, and the effort when one is given, is the one to run.
#
# It prints one line: the path to run, exit 0, or why no CLI can run the model, exit 2, so a caller
# passes that line on as its error. A warning goes to stderr. -Bash prints a path Git Bash can run
# (an npm shim's extensionless sibling, forward slashes). Callers run it with & or -File, never
# dot-source it: its parameters would overwrite the caller's $Model and $Effort.
# Only a CLI proven unable to run the model is passed over: one whose catalog reads and lacks the model
# or the effort. A CLI whose catalog cannot be read (a build without `debug models`, a stand-in in a
# test) is taken in its turn, with a warning, so the order stays PATH first.
#
# A corporate proxy can answer Codex's endpoint with a caution page of its own, which a browser
# accepts with one click and a CLI cannot: every call then dies after its reconnects with "workspace
# routing discovery failed" (1.0.17). So the endpoint is asked once with curl, before any catalog is
# read (2.0.8): behind the page a CLI cannot refresh its catalog and falls back to a built-in list
# without the newest models, so checking the model first reported a page as "No Codex CLI ... knows
# model" and stopped a gate that should have waited for the owner.
# An answer from the service itself (a 401 to a request without a token, say) changes nothing.
# A redirect to another site or an HTML 403 is the proxy. Then, unless RB_CODEX_PROXY_OPEN is 1, it
# exits 2 at once with one line beginning "Codex is behind a proxy page at", opening nothing, so the
# session asks the owner first (AskUserQuestion) and runs again with RB_CODEX_PROXY_OPEN=1 on a yes.
# The line itself never names that variable (1.0.18): agents inside a workflow, which cannot ask the
# owner, read "run again with RB_CODEX_PROXY_OPEN=1" as an instruction and opened the browser unasked.
# With it, the URL opens in the browser, stderr says to accept the page, and the endpoint is asked
# every 3 seconds until the page has been accepted, when the path is printed at once, because such
# an acceptance can lapse within minutes. Not accepted in time: exit 2 with one line beginning "Codex
# is blocked by a proxy page at". No answer at all (no curl, no network) changes nothing,
# Codex reports its own error. An API-key sign-in (auth_mode apikey in CODEX_HOME's auth.json) does
# not use that endpoint and skips the check. RB_CODEX_PROXY_CHECK_URL sets the URL, or "off" skips
# the check; RB_CODEX_PROXY_WAIT sets the seconds to wait, 100 by default, under a 2-minute shell
# timeout.
# RB_CODEX_PROXY_PATIENCE=<seconds> (1.0.20, set only by a workflow's gate command) is the owner's standing
# yes for gate runs: the page opens once and the endpoint is polled for that long, so the run is not ended
# and keeps its progress view; accepted in time, the path is printed; not, the "blocked" line.
# This file has identical copies in rb-codex-review and rb-codex-consult; codex-cli.tests.ps1 checks.
param(
    [string] $Model,
    [string] $Effort,
    [switch] $Bash,
    # For tests: the CLIs to consider, in order, instead of the ones found on this machine.
    [string[]] $Candidates,
    # For tests: a command run with the URL in place of curl, printing curl's code|type|redirect line,
    # and one run with the URL in place of the browser.
    [string] $Probe,
    [string] $Opener
)

function Get-CodexCandidates {
    $found = @()
    $onPath = Get-Command codex -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($onPath) { $found += $onPath.Source }
    $bundled = @(Get-ChildItem "$env:LOCALAPPDATA\OpenAI\Codex\bin\*\codex.exe", "$env:USERPROFILE\.vscode\extensions\openai.chatgpt-*\bin\windows-x86_64\codex.exe" -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | ForEach-Object { $_.FullName })
    return @($found + $bundled | Select-Object -Unique)
}

# The CLI's model catalog as { slug, efforts }, or $null when it cannot be read. Every call gets an
# empty, closed stdin: a CLI or a stand-in that reads stdin would otherwise wait on the console.
function Get-CodexCatalog([string] $Cli) {
    $ErrorActionPreference = 'Continue'
    try {
        $raw = (@() | & $Cli debug models 2>$null) -join "`n"
        if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($raw)) { return $null }
        $parsed = $raw | ConvertFrom-Json
        if ($null -eq $parsed.models) { return $null }
        return @($parsed.models | Where-Object { $_.slug } | ForEach-Object {
            [pscustomobject] @{ Slug = [string] $_.slug; Efforts = @($_.supported_reasoning_levels | Where-Object { $_.effort } | ForEach-Object { [string] $_.effort }) }
        })
    } catch { return $null }
}

function Get-CodexVersion([string] $Cli) {
    $ErrorActionPreference = 'Continue'
    try { $v = [string] (@() | & $Cli --version 2>$null | Select-Object -First 1); if ($v) { return $v.Trim() } } catch { }
    return 'version unknown'
}

function Resolve-CodexCli([string] $Model, [string] $Effort, [string[]] $Candidates) {
    if (-not $Candidates) { $Candidates = Get-CodexCandidates }
    if (-not $Candidates) {
        return [pscustomobject] @{ Path = $null; Warning = $null; Error = "codex.exe not found on PATH, under %LOCALAPPDATA%\OpenAI\Codex\bin or in the Codex VS Code extension. Install Codex CLI (npm install -g @openai/codex) and run 'codex login'." }
    }
    if (-not $Model) { return [pscustomobject] @{ Path = $Candidates[0]; Warning = $null; Error = $null } }
    $checked = @(); $effortsSeen = $null
    foreach ($cli in $Candidates) {
        $catalog = Get-CodexCatalog $cli
        if ($null -eq $catalog) {
            return [pscustomobject] @{ Path = $cli; Error = $null; Warning = ('cannot read the model catalog of {0} ({1}); running {2} on it unchecked' -f $cli, (Get-CodexVersion $cli), $Model) }
        }
        $entry = $catalog | Where-Object { $_.Slug -ceq $Model } | Select-Object -First 1
        if ($entry -and (-not $Effort -or -not $entry.Efforts.Count -or $entry.Efforts -ccontains $Effort)) {
            return [pscustomobject] @{ Path = $cli; Warning = $null; Error = $null }
        }
        if ($entry) { $effortsSeen = $entry.Efforts }
        $checked += ('{0} ({1}) lists {2}' -f $cli, (Get-CodexVersion $cli), $(if ($entry) { "$Model with efforts $($entry.Efforts -join ', ')" } else { ($catalog.Slug -join ', ') }))
    }
    if ($null -ne $effortsSeen) {
        return [pscustomobject] @{ Path = $null; Warning = $null; Error = ('Codex model {0} does not take effort {1}; it takes {2}. Checked: {3}.' -f $Model, $Effort, ($effortsSeen -join ', '), ($checked -join '; ')) }
    }
    return [pscustomobject] @{ Path = $null; Warning = $null; Error = ('No Codex CLI on this machine knows model {0}. Checked: {1}. A model released after the CLI needs a newer CLI: run npm install -g @openai/codex@latest and try again. If the newest CLI does not list {0} either, the model name is wrong or not available to this account.' -f $Model, ($checked -join '; ')) }
}

# Git Bash cannot run an npm .ps1 or .cmd shim; npm writes an extensionless shell shim beside them.
function ConvertTo-BashPath([string] $Path) {
    if ($Path -match '\.(ps1|cmd)$') {
        $sibling = $Path -replace '\.(ps1|cmd)$', ''
        if (Test-Path -LiteralPath $sibling -PathType Leaf) { $Path = $sibling }
    }
    return $Path.Replace('\', '/')
}

# How the endpoint answers one request: 'open', 'intercepted' by a proxy, or 'unknown' (no answer).
function Get-EndpointState([string] $Url, [string] $Probe) {
    $ErrorActionPreference = 'Continue'
    try {
        if ($Probe) { $raw = [string] (@() | & $Probe $Url 2>$null | Select-Object -First 1) }
        else {
            $curl = Get-Command curl.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $curl) { return 'unknown' }
            $raw = [string] (@() | & $curl.Source -s -o NUL -m 10 -w '%{http_code}|%{content_type}|%{redirect_url}' $Url 2>$null)
        }
    } catch { return 'unknown' }
    $parts = $raw.Trim().Split('|')
    if ($parts.Count -lt 3 -or $parts[0] -notmatch '^[1-5]\d\d$') { return 'unknown' }
    $status = [int] $parts[0]
    if ($status -ge 300 -and $status -lt 400) {
        $target = ''
        try { $target = ([Uri] $parts[2]).Host } catch { }
        if ($target -and $target -ne ([Uri] $Url).Host -and $target -notmatch '(^|\.)(openai\.com|chatgpt\.com)$') { return 'intercepted' }
        return 'open'
    }
    if ($status -eq 403 -and $parts[1] -match '^text/html') { return 'intercepted' }
    return 'open'
}

# $null when the endpoint is not intercepted or the page was accepted in time, else the line to print.
function Wait-ProxyAcceptance([string] $Url, [int] $Seconds, [string] $Probe, [string] $Opener) {
    if ((Get-EndpointState $Url $Probe) -ne 'intercepted') { return $null }
    if ($env:RB_CODEX_PROXY_OPEN -ne '1') {
        # A workflow gate sets RB_CODEX_PROXY_PATIENCE (seconds), the owner's standing yes for gate runs
        # (2026-10-05, 1.0.20): it opens the page once, which is also the owner's notice that the run is
        # waiting, then polls so the run goes on, with its progress view, once the page is accepted.
        if ($env:RB_CODEX_PROXY_PATIENCE -match '^\d+$' -and [int] $env:RB_CODEX_PROXY_PATIENCE -gt 0) {
            $patience = [int] $env:RB_CODEX_PROXY_PATIENCE
            [Console]::Error.WriteLine(('Codex is waiting for you to accept the proxy page at {0}. Opening it in your browser now; waiting up to {1} seconds.' -f $Url, $patience))
            try {
                if ($Opener) { @() | & $Opener $Url 2>$null | Out-Null } else { Start-Process $Url }
            } catch { [Console]::Error.WriteLine('warning: could not open the browser: ' + $_.Exception.Message) }
            $until = (Get-Date).AddSeconds($patience)
            while ((Get-Date) -lt $until) {
                Start-Sleep -Seconds 3
                if ((Get-EndpointState $Url $Probe) -ne 'intercepted') {
                    [Console]::Error.WriteLine('The proxy page was accepted; Codex starts now.')
                    return $null
                }
            }
            return ('Codex is blocked by a proxy page at {0}, which was not accepted within {1} seconds. The page was opened once; ask the owner again before another try, or set RB_CODEX_PROXY_CHECK_URL=off to skip this check.' -f $Url, $patience)
        }
        return ('Codex is behind a proxy page at {0}, which a CLI cannot accept. Ask the owner first; nothing was opened. An agent or a workflow step stops here and reports this line verbatim: only the owner''s session opens the page, after the owner says yes, as its skill describes.' -f $Url)
    }
    [Console]::Error.WriteLine(('Codex''s endpoint {0} answers with a proxy page, which a CLI cannot accept. Opening it in your browser: accept the page there and Codex starts. Waiting up to {1} seconds.' -f $Url, $Seconds))
    try {
        if ($Opener) { @() | & $Opener $Url 2>$null | Out-Null } else { Start-Process $Url }
    } catch { [Console]::Error.WriteLine('warning: could not open the browser: ' + $_.Exception.Message) }
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 3
        if ((Get-EndpointState $Url $Probe) -ne 'intercepted') {
            [Console]::Error.WriteLine('The proxy page was accepted; Codex starts now. Such an acceptance can lapse within minutes, which can cut a long run short.')
            return $null
        }
    }
    return ('Codex is blocked by a proxy page at {0}, which was not accepted within {1} seconds. Nothing more opens: ask the owner again before another try, or set RB_CODEX_PROXY_CHECK_URL=off to skip this check.' -f $Url, $Seconds)
}

function Test-ApiKeySignIn {
    $codexHome = $env:CODEX_HOME
    if (-not $codexHome) { $codexHome = Join-Path $env:USERPROFILE '.codex' }
    try { return ([string] (Get-Content -Raw -LiteralPath (Join-Path $codexHome 'auth.json') -ErrorAction Stop | ConvertFrom-Json).auth_mode -eq 'apikey') } catch { return $false }
}

# powershell -File binds "a,b" as one string: accept a comma-separated list as well as an array.
$Candidates = @($Candidates | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$checkUrl = $env:RB_CODEX_PROXY_CHECK_URL
if (-not $checkUrl) { $checkUrl = 'https://chatgpt.com/backend-api/codex/models' }
if ($checkUrl -ne 'off' -and -not (Test-ApiKeySignIn)) {
    $wait = 100
    if ($env:RB_CODEX_PROXY_WAIT -match '^\d+$') { $wait = [int] $env:RB_CODEX_PROXY_WAIT }
    $blocked = Wait-ProxyAcceptance $checkUrl $wait $Probe $Opener
    if ($blocked) { Write-Output $blocked; exit 2 }
}
$result = Resolve-CodexCli $Model $Effort $Candidates
if ($result.Warning) { [Console]::Error.WriteLine('warning: ' + $result.Warning) }
if ($result.Error) { Write-Output $result.Error; exit 2 }
if ($Bash) { Write-Output (ConvertTo-BashPath $result.Path) } else { Write-Output $result.Path }
exit 0
