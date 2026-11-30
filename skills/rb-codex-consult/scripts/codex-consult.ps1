# A second opinion from OpenAI Codex (the user's ChatGPT login) on a question Claude has already
# formed a position on: `codex exec` with explicit model and reasoning effort, a read-only sandbox on
# the repository, and a markdown answer that ends in AGREE, PARTLY or DISAGREE. The entry of
# /rb-codex-consult: no plan, no spec, no config, no diff. Claude writes a brief (the question, its own
# position, what to read), this script sends it, and the record lands as one markdown file holding
# the brief and the answer verbatim.
#
#   codex-consult.ps1 -Brief <file> [-Context <file>[,<file>...]] [-Round <r>] [-Model <id>] [-Effort low|medium|high|xhigh]
#                     [-OutDir <dir>] [-Stem <name>] [-MaxWords <n>] [-Root <repository>]
#                     [-WindowsSandbox unelevated|elevated] [-DryRun]
#
# The brief is a markdown file Claude writes before the call; the skill says what goes in it. -Stem
# names the record (default: the brief's file name without extension); the record is
# <OutDir>\<stem>-round-<r>.md and holds the exact prompt sent and the answer verbatim, so it stands
# alone. -OutDir defaults to docs\consults under the repository. -Context takes one comma-separated
# list (`powershell -File` binds a repeated parameter as an error and a bare array as one string).
# Round 2 and later re-send the brief and add the previous answer and Claude's
# <stem>-round-<r-1>-response.md beside it, so Codex can settle, keep or withdraw each point. Codex has
# no memory between calls. A round whose record exists is never run again: exit 1 before Codex; run
# the next round, or delete the record to repeat it. -DryRun builds the prompt, prints the consult
# line (subject, round, model, effort, prompt size) and exits 0 without calling Codex or writing anything.
# -Root names the repository Codex reads (default: the git root of the current directory, else the
# current directory itself for a question that has no repository; then codex runs with
# --skip-git-repo-check). Every file is read as UTF-8 (Windows PowerShell 5.1 would otherwise decode
# a BOM-less file as ANSI and the record would hold mojibake).
#
# Exit codes: 0 AGREE (or dry run), 3 PARTLY or DISAGREE, 1 usage error, 2 no Codex CLI here runs the
# model (none found, or none lists it), 4 the consult did not complete (Codex failed, wrote nothing, or
# wrote no verdict line; nothing is recorded).
param(
    [string] $Brief = "",
    [string[]] $Context = @(),
    [int] $Round = 1,
    [string] $Model = "gpt-6.2-astra",
    [ValidateSet("low", "medium", "high", "xhigh", "max")] [string] $Effort = "high",
    [string] $OutDir = "",
    [string] $Stem = "",
    [int] $MaxWords = 1200,
    [string] $Root = "",
    # Since Codex CLI 0.152 the read-only sandbox on Windows rejects every command unless a Windows
    # sandbox mode is named; passed explicitly so the consult can read the repository.
    [ValidateSet("unelevated", "elevated")] [string] $WindowsSandbox = "unelevated",
    [switch] $DryRun
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
# What this script pipes into codex: UTF-8 without a BOM, or the prompt Codex reads starts with one.
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)

# Every Write-Error before an explicit exit carries -ErrorAction Continue: under "Stop" it would end the
# script with exit code 1 before the documented code is reached.
if ([string]::IsNullOrWhiteSpace($Brief)) { Write-Error "a consult needs -Brief <file>" -ErrorAction Continue; exit 1 }
if ($Round -lt 1) { Write-Error "-Round must be 1 or more" -ErrorAction Continue; exit 1 }

# The repository Codex reads. Outside any repository the current directory serves; the prompt says so.
$ErrorActionPreference = "Continue"
if ($Root -ne "") { $GitRoot = git -C $Root rev-parse --show-toplevel 2>$null } else { $GitRoot = git rev-parse --show-toplevel 2>$null }
$GitOk = ($LASTEXITCODE -eq 0 -and $GitRoot)
$ErrorActionPreference = "Stop"
if ($GitOk) { $Root = ([string] $GitRoot).Trim(); $HeadSha = ([string] (git -C $Root rev-parse --short HEAD 2>$null)).Trim() }
elseif ($Root -ne "") { if (-not (Test-Path -LiteralPath $Root -PathType Container)) { Write-Error "not a directory: $Root" -ErrorAction Continue; exit 1 }; $Root = (Resolve-Path -LiteralPath $Root).Path; $HeadSha = "" }
else { $Root = (Get-Location).Path; $HeadSha = "" }

function Resolve-InRoot([string] $Path) {
    if (Test-Path -LiteralPath $Path) { return (Resolve-Path -LiteralPath $Path).Path }
    $Joined = Join-Path $Root $Path
    if (Test-Path -LiteralPath $Joined) { return (Resolve-Path -LiteralPath $Joined).Path }
    Write-Error "file not found: $Path" -ErrorAction Continue; exit 1
}

# UTF-8 in, with or without a BOM; never the 5.1 default of ANSI for a BOM-less file.
function Read-Utf8([string] $Path) { return [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) }

$BriefPath = Resolve-InRoot $Brief
$BriefText = Read-Utf8 $BriefPath
if ([string]::IsNullOrWhiteSpace($BriefText)) { Write-Error "the brief is empty: $BriefPath" -ErrorAction Continue; exit 1 }
if ($Stem -eq "") { $Stem = [IO.Path]::GetFileNameWithoutExtension($BriefPath) }
$Subject = $Stem

# Locate codex (the resolver codex-cli.ps1 beside this script): the first CLI, PATH
# first, whose own model catalog lists this model and effort. codex-cli.ps1 prints the path, or why
# none can run it, which is exit 2. A dry run calls nothing.
$Codex = $null
if (-not $DryRun) {
    $CodexCli = [string] (& (Join-Path $PSScriptRoot "codex-cli.ps1") -Model $Model -Effort $Effort)
    if ($LASTEXITCODE -ne 0) { Write-Error $CodexCli -ErrorAction Continue; exit 2 }
    $Codex = $CodexCli
}
# Windows PowerShell 5.1 turns redirected native stderr into an ErrorRecord, and "Stop" makes it fatal.
# A dry run calls nothing, not even `codex --version`.
$CodexVersion = "dry-run"
if (-not $DryRun) {
    $ErrorActionPreference = "Continue"
    $CodexVersion = [string] (& $Codex --version 2>$null | Select-Object -First 1)
    $ErrorActionPreference = "Stop"
}

# -OutDir may name a folder that does not exist yet: the live run creates it (the dry run writes nothing).
if ($OutDir -eq "") { $OutDir = Join-Path $Root "docs\consults" }
elseif (-not [IO.Path]::IsPathRooted($OutDir)) { $OutDir = Join-Path $Root $OutDir }
$OutFile = Join-Path $OutDir "$Stem-round-$Round.md"
if (-not $DryRun -and (Test-Path -LiteralPath $OutFile)) { Write-Error "round $Round is already recorded: $OutFile exists. Run the next round, or delete that record to run it again." -ErrorAction Continue; exit 1 }

# The record holds the prompt and the answer. The answer is what follows a marker line that carries a
# nonce unique to that record: a brief may hold a "## Answer" heading, round 2's prompt embeds round
# 1's answer, and an answer about this very script may quote a marker, so neither a heading nor a
# fixed marker can delimit it. The nonce is chosen after the answer arrives, from a value that
# appears nowhere in the prompt or the answer, and the record's header names it.
function Get-RecordedAnswer([string] $Path) {
    $Text = (Read-Utf8 $Path).Replace("`r`n", "`n")
    $Nonce = [regex]::Match($Text, '(?m)^Answer marker: ([0-9a-f]{32})$')
    if (-not $Nonce.Success) { Write-Error "no answer marker named in $Path; not a record this script wrote" -ErrorAction Continue; exit 1 }
    $Marker = "`n<!-- codex-consult:answer $($Nonce.Groups[1].Value) -->`n"
    $At = $Text.IndexOf($Marker)
    if ($At -lt 0 -or $Text.IndexOf($Marker, $At + 1) -ge 0) { Write-Error "the answer marker of $Path is missing or not unique" -ErrorAction Continue; exit 1 }
    $Rest = $Text.Substring($At + $Marker.Length)
    if ($Rest.StartsWith("## Answer`n")) { $Rest = $Rest.Substring("## Answer`n".Length) }
    return $Rest.TrimStart("`n")
}

$Previous = ""
$DispositionSection = ""
if ($Round -gt 1) {
    $PrevRecord = Join-Path $OutDir "$Stem-round-$($Round - 1).md"
    $PrevResponse = Join-Path $OutDir "$Stem-round-$($Round - 1)-response.md"
    if (-not (Test-Path -LiteralPath $PrevRecord)) { Write-Error "round $($Round - 1) is not recorded at $PrevRecord; run it first" -ErrorAction Continue; exit 1 }
    $Previous += "`n# Your previous answer (round $($Round - 1))`n`n" + (Get-RecordedAnswer $PrevRecord)
    if (Test-Path -LiteralPath $PrevResponse) { $Previous += "`n# Claude's response to your previous answer`n`n" + (Read-Utf8 $PrevResponse) }
    $DispositionSection = "`n## Disposition of your previous points`nFor each point under Where we differ in your previous answer: settled, still open, or withdrawn, with one line of reasoning. Take Claude's response seriously; withdraw a point when the response is right, and hold one when it is not."
}

$ContextText = ""
$ContextFiles = @($Context | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })
foreach ($c in $ContextFiles) { $ContextText += "`n# Context: $c`n`n" + (Read-Utf8 (Resolve-InRoot $c)) }

$MaxChars = 400000
function Limit([string] $Text) {
    if ($Text.Length -gt $MaxChars) { return $Text.Substring(0, $MaxChars) + "`n[truncated at $MaxChars characters; read the repository files for the remainder]" }
    return $Text
}

$Where = if ($GitOk) { "the repository at the working directory" } else { "the working directory (not a git repository)" }
$Common = @"
You are Codex, consulted by Claude for an independent second opinion on a question Claude has already formed a position on. The owner is not in this conversation; write for Claude. You have read-only access to ${Where}: read the files the brief names and anything else you need before answering. Do not modify files.

Form your own answer to the question before you weigh Claude's position, then say where the two differ. Agreement is not the goal and neither is disagreement: say what you would do and why. Where Claude is right, say so in a sentence. Where Claude is wrong, has missed something or is over-building, show the evidence: file paths with line numbers, commands, numbers. Prefer numbers to adjectives. At most $MaxWords words.

Output exactly this markdown, nothing before the first heading:

# Consult: $Subject round $Round

## Your answer
Your own answer to the question, with the reasoning that carries it.

## Verdict
One word on its own line: AGREE, PARTLY or DISAGREE. AGREE: you would do what Claude proposes, for reasons that hold. PARTLY: you agree with the conclusion but not with part of the reasoning or the details, or with only part of the proposal. DISAGREE: you would do something else.

## Where we differ
Bullets, one per point where you and Claude differ, each with its evidence. If there are none write: None.

## Evidence checked
Bullets naming what you read and what you reasoned about.

## Questions for Claude
Bullets, or: None.
$DispositionSection
"@

$Body = @"
# The brief from Claude ($Brief)

$(Limit $BriefText)
$ContextText
"@

$Prompt = "$Common`n$Body`n$Previous"
Write-Host ("Codex consult: {0} round {1}, model {2}, effort {3}, codex {4}, prompt {5} characters" -f $Subject, $Round, $Model, $Effort, $CodexVersion, $Prompt.Length)
if ($DryRun) { exit 0 }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
# Codex writes its answer to a temporary file; the record is assembled only from a complete answer,
# so a failed run can never leave a record with a stale or missing verdict.
$AnswerFile = Join-Path ([IO.Path]::GetTempPath()) ("rb-codex-consult-" + [guid]::NewGuid().ToString("N") + ".md")
# Outside a git repository codex refuses to run unless told the directory is meant.
$GitCheck = @()
if (-not $GitOk) { $GitCheck = @("--skip-git-repo-check") }
$Started = Get-Date
try {
    $Prompt | & $Codex exec --model $Model -c "model_reasoning_effort=`"$Effort`"" -c "windows.sandbox=`"$WindowsSandbox`"" --sandbox read-only @GitCheck --cd $Root --output-last-message $AnswerFile -
    $CodexExit = $LASTEXITCODE
    $Elapsed = [int]((Get-Date) - $Started).TotalSeconds
    if ($CodexExit -ne 0) { Write-Error "codex exited with $CodexExit after $Elapsed s; no consult recorded" -ErrorAction Continue; exit 4 }
    if (-not (Test-Path -LiteralPath $AnswerFile)) { Write-Error "no answer written by codex after $Elapsed s; no consult recorded" -ErrorAction Continue; exit 4 }
    $Answer = (Read-Utf8 $AnswerFile).Replace("`r`n", "`n")
    # The verdict is the whole of the one "## Verdict" section (up to the next level-two heading or the
    # end), which must be exactly one of the three words: never a bare AGREE elsewhere in the prose,
    # and never two words under the heading.
    $Headings = [regex]::Matches($Answer, '(?m)^## Verdict\s*$')
    if ($Headings.Count -ne 1) { Write-Error "expected one '## Verdict' heading in the answer, found $($Headings.Count); no consult recorded" -ErrorAction Continue; exit 4 }
    $Section = $Answer.Substring($Headings[0].Index + $Headings[0].Length)
    $Next = [regex]::Match($Section, '(?m)^## ')
    if ($Next.Success) { $Section = $Section.Substring(0, $Next.Index) }
    $Word = $Section.Trim()
    if ($Word -notin @("AGREE", "PARTLY", "DISAGREE")) { Write-Error "the '## Verdict' section must be exactly AGREE, PARTLY or DISAGREE, found '$Word'; no consult recorded" -ErrorAction Continue; exit 4 }
    # A nonce that appears nowhere in the prompt or the answer makes the marker line unique in the record.
    do { $Nonce = [guid]::NewGuid().ToString("N") } while ($Prompt.Contains($Nonce) -or $Answer.Contains($Nonce))
    $AnswerMarker = "<!-- codex-consult:answer $Nonce -->"
    $At = if ($HeadSha) { " at $HeadSha" } else { "" }
    $Header = "# Consult: $Subject round $Round`n`nRun $(Get-Date -Format 'yyyy-MM-dd HH:mm') by codex-consult.ps1: codex exec, $Model, effort $Effort, read-only sandbox, working directory $Root$At, $Elapsed s, codex $CodexVersion. Prompt and answer verbatim (line endings normalized, trailing whitespace trimmed).`nAnswer marker: $Nonce"
    $Record = "$Header`n`n## Prompt`n`n$($Prompt.TrimEnd())`n`n$AnswerMarker`n## Answer`n`n$($Answer.TrimEnd())`n"
    [IO.File]::WriteAllText($OutFile, $Record.Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding($false)))
    Write-Host ("Verdict: {0} after {1} s, written to {2}" -f $Word, $Elapsed, $OutFile)
    if ($Word -eq "AGREE") { exit 0 } else { exit 3 }
} finally {
    Remove-Item -LiteralPath $AnswerFile -Force -ErrorAction SilentlyContinue
}
