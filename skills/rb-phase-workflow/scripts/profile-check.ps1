# Deterministic profile check for one task's commit range. Replaces the mechanical half of the
# code-quality review: what a script can decide, no model reads.
#
#   profile-check.ps1 -Base <sha before the task> [-Head HEAD] [-Frozen <pathspec>,<pathspec>]
#                     [-Config <path to rb-phase-workflow.json>] [-Exclude <pathspec>,<pathspec>]
#                     [-PythonRoot <dir>] [-PythonAllow <mod>,<mod>] [-Python <exe>]
#                     [-Out <reviews_dir>/<plan>/task-NN-profile.md]
#
# -Exclude, -PythonRoot, -PythonAllow and -Python take the config's exclude, python_root,
# python_allow and python when they are not given on the command line. [-Root <repository>] (1.0.6)
# names the repository to check; without it the git root of the current directory, as before. With
# it, a relative -Config resolves against that root.
#
# Checks (FAIL stops the task, WARN is reported for the reviewer):
#   frozen      no file under a -Frozen pathspec changed (the plan's untouched paths: the simulation,
#               the digest pins, the version files)
#   eol         every changed text file is LF in the index (git ls-files --eol)
#   secrets     no added line or commit message carries a key, a token or a password; no .env file changed
#   randomness  under checks.randomness.src_root only the files in checks.randomness.allowed name the
#               engine's random functions; under the Python root nothing imports random (secrets only)
#   imports     added imports in changed .py files under the Python root are stdlib, the allowlist,
#               or local modules
#   sim-types   WARN: under one of checks.sim_types.roots an added line names a Node type or iterates
#               .keys()/.values() (the reviewer judges it)
#
# The config's checks block is optional. A check whose block is absent writes a row with the status
# SKIP and the reason "no checks.<name> in the config" and decides nothing. Without
# checks.secret_env_prefix the secrets check still runs, with OPENAI_API_KEY and the generic patterns
# and no project-prefixed variable names.
#
# Exit codes: 0 every check passed (warnings allowed), 1 at least one FAIL, 2 usage or config error.
param(
    [Parameter(Mandatory = $true)] [string] $Base,
    [string] $Head = "HEAD",
    [string[]] $Frozen = @(),
    # The repository (1.0.6). Empty means the git root of the current directory.
    [string] $Root = "",
    # The project config. Empty means <git root>\.claude\rb-phase-workflow.json.
    [string] $Config = "",
    [string[]] $Exclude = @(),
    [string] $PythonRoot = "",
    [string[]] $PythonAllow = @(),
    [string] $Python = "",
    [string] $Out = ""
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$RootArg = $Root
if ($RootArg -ne "") { $Root = git -C $RootArg rev-parse --show-toplevel } else { $Root = git rev-parse --show-toplevel }
if ($LASTEXITCODE -ne 0 -or -not $Root) { Write-Error ("not inside a git repository: " + $(if ($RootArg -ne "") { $RootArg } else { (Get-Location).Path })) -ErrorAction Continue; exit 2 }
$Root = ([string] $Root).Trim()

# The project config. A missing file or a missing required key is an error that names it.
if ($Config -eq "") { $Config = Join-Path $Root ".claude\rb-phase-workflow.json" }
elseif ($RootArg -ne "" -and -not [IO.Path]::IsPathRooted($Config)) { $Config = Join-Path $Root $Config }
if (-not (Test-Path -LiteralPath $Config)) { Write-Error "no config at $Config (pass -Config <path to rb-phase-workflow.json>)" -ErrorAction Continue; exit 2 }
try { $Cfg = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json } catch { Write-Error ("config is not JSON: {0} ({1})" -f $Config, $_.Exception.Message) -ErrorAction Continue; exit 2 }
function Get-ConfigValue([string] $Key) {
    $node = $Cfg
    foreach ($part in $Key.Split(".")) {
        if ($null -eq $node -or -not ($node.PSObject.Properties.Name -contains $part)) { Write-Error "config $Config has no key $Key" -ErrorAction Continue; exit 2 }
        $node = $node.$part
    }
    return $node
}
function Test-ConfigKey([string] $Key) {
    $node = $Cfg
    foreach ($part in $Key.Split(".")) {
        if ($null -eq $node -or -not ($node.PSObject.Properties.Name -contains $part)) { return $false }
        $node = $node.$part
    }
    return $true
}
if ($Exclude.Count -eq 0) { $Exclude = @(Get-ConfigValue "exclude") }
if ($PythonRoot -eq "") { $PythonRoot = [string] (Get-ConfigValue "python_root") }
if ($PythonAllow.Count -eq 0) { $PythonAllow = @(Get-ConfigValue "python_allow") }
if ($Python -eq "") { $Python = [string] (Get-ConfigValue "python") }

function Split-List([string[]] $List) { return @($List | ForEach-Object { $_ -split "," } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }) }
$Frozen = Split-List $Frozen
$Exclude = Split-List $Exclude
$PythonAllow = Split-List $PythonAllow
$PythonRoot = $PythonRoot.TrimEnd("/", "\").Replace("\", "/")

$BaseSha = (git -C $Root rev-parse $Base).Trim()
if ($LASTEXITCODE -ne 0) { Write-Error "cannot resolve -Base $Base"; exit 2 }
$HeadSha = (git -C $Root rev-parse $Head).Trim()
if ($LASTEXITCODE -ne 0) { Write-Error "cannot resolve -Head $Head"; exit 2 }
$Range = "$BaseSha..$HeadSha"
$ExcludeSpec = @()
if ($Exclude.Count -gt 0) { $ExcludeSpec = @("--", ".") + @($Exclude | ForEach-Object { ":(exclude)$_" }) }

$Results = New-Object System.Collections.Generic.List[object]
function Add-Result([string] $Check, [string] $Status, [string] $Detail) {
    $Results.Add([pscustomobject]@{ Check = $Check; Status = $Status; Detail = $Detail })
}
function Join-Detail([string[]] $Items, [int] $Max = 8) {
    if ($Items.Count -eq 0) { return "" }
    $shown = @($Items | Select-Object -First $Max)
    $text = $shown -join "; "
    if ($Items.Count -gt $Max) { $text += "; and $($Items.Count - $Max) more" }
    return $text
}

# Changed files and the added lines per file, with their line numbers in the head.
$ChangedAll = @(git -C $Root -c core.quotepath=off diff $Range --name-only --no-color)
$Changed = @(git -C $Root -c core.quotepath=off diff $Range --name-only --no-color @ExcludeSpec)
$DiffLines = @(git -C $Root -c core.quotepath=off diff $Range --no-color -U0 @ExcludeSpec)
$Added = New-Object System.Collections.Generic.List[object]   # File, Line, Text
$file = ""
$line = 0
foreach ($raw in $DiffLines) {
    if ($raw.StartsWith("+++ ")) { $file = $raw.Substring(4); if ($file.StartsWith("b/")) { $file = $file.Substring(2) }; continue }
    if ($raw.StartsWith("--- ")) { continue }
    if ($raw.StartsWith("@@")) {
        if ($raw -match '\+(\d+)') { $line = [int] $Matches[1] } else { $line = 0 }
        continue
    }
    if ($raw.StartsWith("+")) { $Added.Add([pscustomobject]@{ File = $file; Line = $line; Text = $raw.Substring(1) }); $line++; continue }
    if ($raw.StartsWith(" ")) { $line++ }
}
function Where-File([string] $Pattern) { return @($Added | Where-Object { $_.File -match $Pattern }) }

# frozen
if ($Frozen.Count -gt 0) {
    $hits = @()
    foreach ($f in $ChangedAll) {
        foreach ($p in $Frozen) {
            $pp = $p.TrimEnd("/").Replace("\", "/")
            if ($f -eq $pp -or $f.StartsWith("$pp/")) { $hits += $f }
        }
    }
    $hits = @($hits | Sort-Object -Unique)
    if ($hits.Count -gt 0) { Add-Result "frozen" "FAIL" ("changed under a frozen path: " + (Join-Detail $hits)) }
    else { Add-Result "frozen" "PASS" ("nothing changed under " + ($Frozen -join ", ")) }
} else {
    Add-Result "frozen" "SKIP" "no -Frozen paths given"
}

# eol: the index form of every changed file that still exists at the head.
$eolHits = @()
if ($Changed.Count -gt 0) {
    $present = @(git -C $Root -c core.quotepath=off diff $Range --name-only --no-color --diff-filter=d @ExcludeSpec)
    if ($present.Count -gt 0) {
        $eol = @(git -C $Root -c core.quotepath=off ls-files --eol -- @present)
        foreach ($row in $eol) {
            if ($row -match '^i/(crlf|mixed)\s') { $eolHits += ($row -replace '^.*\t', '') + " (" + $Matches[1] + ")" }
        }
    }
}
if ($eolHits.Count -gt 0) { Add-Result "eol" "FAIL" ("not LF in the index: " + (Join-Detail $eolHits)) }
else { Add-Result "eol" "PASS" "$($Changed.Count) changed files LF" }

# secrets: added lines and the commit messages of the range. The project's own env-variable prefix
# comes from checks.secret_env_prefix; without it OPENAI_API_KEY and the generic patterns still run,
# so the check is never silently switched off.
$EnvNames = "OPENAI_API_KEY"
if (Test-ConfigKey "checks.secret_env_prefix") {
    $P = [regex]::Escape([string] (Get-ConfigValue "checks.secret_env_prefix"))
    $EnvNames = "OPENAI_API_KEY|${P}_[A-Z0-9_]*(KEY|SECRET|TOKEN|PASSWORD)|${P}_DATABASE_URL|${P}_TEST_DATABASE_URL|${P}_SUPABASE_URL"
}
$SecretPatterns = @(
    'sk-[A-Za-z0-9_-]{20,}',
    'eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{10,}',
    ('(?i)\b(' + $EnvNames + ')\s*[=:]\s*["'']?[A-Za-z0-9][A-Za-z0-9+/_.:@-]{11,}'),
    '(?i)postgres(ql)?://[^:\s/]+:[^@\s]+@',
    '(?i)\bBearer\s+[A-Za-z0-9._-]{24,}',
    '(?i)\b(api[_-]?key|secret|password|passwd)\s*[=:]\s*["''][^"'']{8,}["'']'
)
$LocalHosts = @("localhost", "127.0.0.1", "[::1]", "postgres", "db", "host.docker.internal")
function Test-Secret([string] $Text) {
    foreach ($p in $SecretPatterns) {
        if ($Text -notmatch $p) { continue }
        # A connection string to a local or CI-service host carries no secret worth protecting.
        if ($Text -match '(?i)postgres(ql)?://[^:\s/]+:[^@\s]+@([^:/\s]+)' -and $LocalHosts -contains $Matches[2].ToLower()) { continue }
        return $true
    }
    return $false
}
$secretHits = @()
foreach ($a in $Added) {
    if ($a.File -match '(^|/)tests?(/|$)' -and $a.Text -match '(?i)(fake|dummy|example|placeholder|test)') { continue }
    if (Test-Secret $a.Text) { $secretHits += "$($a.File):$($a.Line)" }
}
foreach ($f in $ChangedAll) { if ($f -match '(^|/)\.env(\.|$)' -and $f -notmatch '\.example$') { $secretHits += "$f (an env file changed)" } }
$messages = @(git -C $Root log --format=%B "$Range")
$mi = 0
foreach ($m in $messages) { $mi++; if (Test-Secret $m) { $secretHits += "commit message line $mi" } }
if ($secretHits.Count -gt 0) { Add-Result "secrets" "FAIL" ("possible secret at " + (Join-Detail $secretHits)) }
else { Add-Result "secrets" "PASS" "no key, token, password or env file in the range" }

# randomness
if (Test-ConfigKey "checks.randomness") {
    $RandRoot = ([string] (Get-ConfigValue "checks.randomness.src_root")).TrimEnd("/", "\").Replace("\", "/")
    $RandAllowed = @(Get-ConfigValue "checks.randomness.allowed" | ForEach-Object { ([string] $_).Replace("\", "/") })
    $randHits = @()
    foreach ($a in (Where-File ("^" + [regex]::Escape($RandRoot) + "/"))) {
        if ($RandAllowed -contains $a.File) { continue }
        if ($a.Text -match '\b(randi|randf|randi_range|randf_range|randomize|rand_from_seed)\s*\(|\bRandomNumberGenerator\b|\.pick_random\s*\(|\.shuffle\s*\(') { $randHits += "$($a.File):$($a.Line)" }
    }
    foreach ($a in (Where-File ("^" + [regex]::Escape($PythonRoot) + "/.*\.py$"))) {
        if ($a.Text -match '^\s*(import\s+random\b|from\s+random\s+import)|\brandom\.(random|randint|randrange|choice|choices|shuffle|uniform|sample)\s*\(') { $randHits += "$($a.File):$($a.Line)" }
    }
    if ($randHits.Count -gt 0) { Add-Result "randomness" "FAIL" ("engine or library randomness at " + (Join-Detail $randHits)) }
    else { Add-Result "randomness" "PASS" "randomness only from Rng streams and secrets" }
} else {
    Add-Result "randomness" "SKIP" "no checks.randomness in the config"
}

# imports: added import lines in changed .py files under the Python root.
$pyFiles = @($Changed | Where-Object { $_ -match ("^" + [regex]::Escape($PythonRoot) + "/.*\.py$") })
if ($pyFiles.Count -gt 0) {
    $stdlib = @()
    $pyExe = Join-Path $Root $Python
    if (Test-Path $pyExe) { $stdlib = @(& $pyExe -c "import sys; print('\n'.join(sorted(sys.stdlib_module_names)))") }
    if ($stdlib.Count -eq 0) {
        Add-Result "imports" "WARN" "no Python at $Python to list the standard library; imports not checked"
    } else {
        $local = @()
        $rootDir = Join-Path $Root $PythonRoot
        foreach ($e in (Get-ChildItem $rootDir -Force)) {
            if ($e.PSIsContainer) { $local += $e.Name; foreach ($c in (Get-ChildItem $e.FullName -Filter *.py -ErrorAction SilentlyContinue)) { $local += [IO.Path]::GetFileNameWithoutExtension($c.Name) } }
            elseif ($e.Extension -eq ".py") { $local += [IO.Path]::GetFileNameWithoutExtension($e.Name) }
        }
        $importHits = @()
        foreach ($a in ($Added | Where-Object { $pyFiles -contains $_.File })) {
            $names = @()
            if ($a.Text -match '^\s*import\s+(.+)$') { $names = @($Matches[1] -split "," | ForEach-Object { ($_.Trim() -split '\s+')[0] }) }
            elseif ($a.Text -match '^\s*from\s+([A-Za-z_][\w.]*)\s+import\b') { $names = @($Matches[1]) }
            foreach ($n in $names) {
                if ($n -eq "" -or $n.StartsWith(".")) { continue }
                $top = ($n -split '\.')[0]
                if ($stdlib -contains $top -or $PythonAllow -contains $top -or $local -contains $top) { continue }
                $importHits += "$($a.File):$($a.Line) imports $top"
            }
        }
        if ($importHits.Count -gt 0) { Add-Result "imports" "FAIL" (Join-Detail $importHits) }
        else { Add-Result "imports" "PASS" "$($pyFiles.Count) changed .py files import only stdlib, $($PythonAllow -join '/'), or local modules" }
    }
} else {
    Add-Result "imports" "SKIP" "no .py changed under $PythonRoot"
}

# sim-types (warn only)
if (Test-ConfigKey "checks.sim_types") {
    $SimRoots = @(Get-ConfigValue "checks.sim_types.roots" | ForEach-Object { ([string] $_).TrimEnd("/", "\").Replace("\", "/") })
    $SimPattern = "^(" + (($SimRoots | ForEach-Object { [regex]::Escape($_) }) -join "|") + ")/"
    $simHits = @()
    foreach ($a in (Where-File $SimPattern)) {
        if ($a.Text -match '^\s*#') { continue }
        if ($a.Text -match ':\s*Node\b|\bextends\s+Node\b|\bas\s+Node\b') { $simHits += "$($a.File):$($a.Line) Node type" }
        elseif ($a.Text -match '\bfor\s+\w+\s+in\s+[\w.]+\.(keys|values)\s*\(\)') { $simHits += "$($a.File):$($a.Line) dictionary iteration" }
    }
    if ($simHits.Count -gt 0) { Add-Result "sim-types" "WARN" (Join-Detail $simHits) }
    else { Add-Result "sim-types" "PASS" ("no Node type or dictionary iteration added under " + ($SimRoots -join " or ")) }
} else {
    Add-Result "sim-types" "SKIP" "no checks.sim_types in the config"
}

# Report
$failed = @($Results | Where-Object { $_.Status -eq "FAIL" }).Count
$warned = @($Results | Where-Object { $_.Status -eq "WARN" }).Count
$verdict = if ($failed -gt 0) { "FAIL" } else { "PASS" }
$sb = New-Object System.Text.StringBuilder
[void] $sb.AppendLine("# Profile check $($BaseSha.Substring(0,7))..$($HeadSha.Substring(0,7))")
[void] $sb.AppendLine("")
[void] $sb.AppendLine("Verdict: $verdict ($failed failed, $warned warnings, $($ChangedAll.Count) files changed, $($Changed.Count) checked)")
[void] $sb.AppendLine("")
[void] $sb.AppendLine("| Check | Status | Detail |")
[void] $sb.AppendLine("|---|---|---|")
foreach ($r in $Results) { [void] $sb.AppendLine("| $($r.Check) | $($r.Status) | $($r.Detail.Replace('|', '\|')) |") }
$Report = $sb.ToString()
Write-Host $Report
if ($Out -ne "") {
    $OutPath = if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $Root $Out }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $OutPath) | Out-Null
    [IO.File]::WriteAllText($OutPath, $Report.Replace("`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))
}
if ($failed -gt 0) { exit 1 } else { exit 0 }
