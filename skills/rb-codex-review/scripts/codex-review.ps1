# Independent review by OpenAI Codex (the user's ChatGPT login) through `codex exec`, with explicit
# model and reasoning effort, a read-only sandbox, and a markdown review ending in APPROVE or REVISE.
# The one review script of /rb-codex-review and of rb-workflow: it needs no config and no plan, so it works
# in any git repository.
#
# Modes:
#   diff        -Base <ref> [-Head <ref>]            review the commits in Base..Head
#   commit      -Commit <sha>                         review one commit
#   uncommitted                                       review staged, unstaged, and untracked changes
#   plan        -Plan <file> [-Spec <file>]           review a plan or design document against a spec
#   task        -Plan <file> -Task <n> -Base <ref>    review one plan task's diff against the task text
# Common: [-Round <r>] [-Model <id>] [-Effort low|medium|high|xhigh] [-OutDir <dir>] [-Context <file>...]
#         [-WindowsSandbox unelevated|elevated] [-DryRun]
# -DryRun builds the prompt, prints the review line (mode, subject, model, effort, prompt size) and
# exits 0 without calling Codex or writing anything; it needs no Codex on the machine.
# A round whose .sha exists is recorded: a live run of it exits 1 before Codex reviews (1.0.6).
#
# Effort defaults: plan mode xhigh; round 1 of any code review high; round 2 and later medium.
# Exit codes: 0 APPROVE (or dry run), 3 REVISE, 1 usage error, 2 no Codex CLI here runs the model
# (none found, or none lists it), 4 the review did not complete (Codex failed, wrote nothing, or wrote
# no verdict line).
param(
    [ValidateSet("diff", "commit", "uncommitted", "plan", "task")] [string] $Mode = "diff",
    [string] $Plan = "",
    [int] $Task = -1,
    [string] $Base = "",
    [string] $Head = "HEAD",
    [string] $Commit = "",
    [string] $Spec = "",
    [string[]] $Context = @(),
    [int] $Round = 1,
    [string] $Model = "gpt-6.2-astra",
    [ValidateSet("", "low", "medium", "high", "xhigh", "max")] [string] $Effort = "",
    [string] $OutDir = "",
    # Since Codex CLI 0.152 the read-only sandbox on Windows rejects every command unless a Windows
    # sandbox mode is named; passed explicitly so a review can read the repository.
    [ValidateSet("unelevated", "elevated")] [string] $WindowsSandbox = "unelevated",
    # A later round of a code review that only checks the fixes of the round before (rb-workflow, 2026-11-22).
    # It needs that round's response file and has no effect in round 1 or in plan mode.
    [switch] $FixesOnly,
    [switch] $DryRun
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

# Every Write-Error before an explicit exit carries -ErrorAction Continue: under "Stop" it would end the
# script with exit code 1 before the documented code is reached.
$ErrorActionPreference = "Continue"
$Root = (git rev-parse --show-toplevel 2>$null)
$ErrorActionPreference = "Stop"
if (-not $Root) { Write-Error "not inside a git repository" -ErrorAction Continue; exit 1 }
$Root = ([string] $Root).Trim()

if ($Mode -eq "diff" -and [string]::IsNullOrWhiteSpace($Base)) { Write-Error "diff mode needs -Base <ref>" -ErrorAction Continue; exit 1 }
if ($Mode -eq "commit" -and [string]::IsNullOrWhiteSpace($Commit)) { Write-Error "commit mode needs -Commit <sha>" -ErrorAction Continue; exit 1 }
if (($Mode -eq "plan" -or $Mode -eq "task") -and [string]::IsNullOrWhiteSpace($Plan)) { Write-Error "$Mode mode needs -Plan <file>" -ErrorAction Continue; exit 1 }
if ($Mode -eq "task" -and ($Task -lt 0 -or [string]::IsNullOrWhiteSpace($Base))) { Write-Error "task mode needs -Task <n> and -Base <ref>" -ErrorAction Continue; exit 1 }

if ($Effort -eq "") {
    if ($Mode -eq "plan") { $Effort = "xhigh" }
    elseif ($Round -ge 2) { $Effort = "medium" }
    else { $Effort = "high" }
}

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
# Inside the Codex sandbox `codex --version` warns on stderr about stale arg0 temp folders; not a failure.
# A dry run calls nothing, not even `codex --version`.
$CodexVersion = "dry-run"
if (-not $DryRun) {
    $ErrorActionPreference = "Continue"
    $CodexVersion = [string] (& $Codex --version 2>$null | Select-Object -First 1)
    $ErrorActionPreference = "Stop"
}

# Resolves a ref to a short sha, or exits 1 naming the ref.
function Get-ShortSha([string] $Ref) {
    $ErrorActionPreference = "Continue"
    $Sha = git -C $Root rev-parse --short "$Ref^{commit}" 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $Sha) { Write-Error "cannot resolve $Ref to a commit" -ErrorAction Continue; exit 1 }
    return ([string] $Sha).Trim()
}

function Resolve-InRepo([string] $Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
    $Joined = Join-Path $Root $Path
    if (Test-Path $Joined) { return $Joined }
    if (Test-Path $Path) { return (Resolve-Path $Path).Path }
    Write-Error "file not found: $Path" -ErrorAction Continue; exit 1
}

# -OutDir may name a folder that does not exist yet: the live run creates it (the dry run writes nothing).
if ($OutDir -eq "") { $OutDir = Join-Path $Root "docs\reviews\codex" }
elseif (-not [IO.Path]::IsPathRooted($OutDir)) { $OutDir = Join-Path $Root $OutDir }

$PlanPath = if ($Plan) { Resolve-InRepo $Plan } else { "" }
$PlanSlug = if ($PlanPath) { [IO.Path]::GetFileNameWithoutExtension($PlanPath) } else { "" }
switch ($Mode) {
    "plan"        { $Stem = "$PlanSlug-plan"; $Subject = "plan $PlanSlug" }
    "task"        { $Stem = "$PlanSlug-task-{0:D2}" -f $Task; $Subject = "$PlanSlug task $Task" }
    # Every stem stays the same across rounds, so -Round N finds round N-1 beside it: a range by its base,
    # a commit by the reviewed commit, uncommitted changes by the commit they sit on.
    "commit"      { $Short = Get-ShortSha $Commit; $Stem = "commit-$Short"; $Subject = "commit $Short" }
    "uncommitted" { $HeadShort = Get-ShortSha "HEAD"; $Stem = "uncommitted-$HeadShort"; $Subject = "uncommitted changes on $HeadShort" }
    default       { $BaseShort = Get-ShortSha $Base; $HeadShort = Get-ShortSha $Head; $Stem = "diff-$BaseShort"; $Subject = "diff $BaseShort..$HeadShort" }
}
$OutFile = Join-Path $OutDir "$Stem-round-$Round.md"
# A recorded round is never run again (1.0.6): its .sha is the record the next round diffs from, and a
# second run would overwrite the review it names. -DryRun writes nothing and still builds its prompt.
$ShaFile = Join-Path $OutDir "$Stem-round-$Round.sha"
if (-not $DryRun -and (Test-Path -LiteralPath $ShaFile)) { Write-Error "round $Round is already recorded: $ShaFile exists. Run the next round, or delete that round's review and .sha to run it again." -ErrorAction Continue; exit 1 }
$PrevReview = Join-Path $OutDir "$Stem-round-$($Round - 1).md"
$PrevResponse = Join-Path $OutDir "$Stem-round-$($Round - 1)-response.md"

$CheckFixes = $FixesOnly -and $Round -gt 1 -and $Mode -ne "plan"
if ($CheckFixes -and -not (Test-Path $PrevResponse)) { Write-Error "-FixesOnly needs the response to round $($Round - 1): $PrevResponse" -ErrorAction Continue; exit 1 }
$Previous = ""
if ($Round -gt 1) {
    if (Test-Path $PrevReview) { $Previous += "`n## Your previous review`n`n" + (Get-Content $PrevReview -Raw) }
    if (Test-Path $PrevResponse) { $Previous += "`n## The implementer's response to your previous review`n`n" + (Get-Content $PrevResponse -Raw) }
    # Every round re-reads the full material, so regressions elsewhere are still caught; the delta
    # since the previous round shows Codex where the implementer actually changed things.
    $PrevSha = Join-Path $OutDir "$Stem-round-$($Round - 1).sha"
    if (Test-Path $PrevSha) {
        $Since = (Get-Content $PrevSha -Raw).Trim()
        $Scope = if ($Mode -eq "plan") { @("--", $PlanPath) } else { @() }
        $Delta = (git -C $Root diff "$Since..$Head" --no-color @Scope) -join "`n"
        if ($Delta.Length -gt 200000) { $Delta = $Delta.Substring(0, 200000) + "`n[delta truncated]" }
        if ($Delta.Trim() -ne "") { $Previous += "`n## Changes since your previous review (commit $Since to $Head)`n`n$Delta" }
    }
}
$DispositionSection = ""
if ($Round -gt 1) {
    $DispositionSection = "`n## Disposition of previous findings`nFor each finding from your previous review: resolved, unresolved, or withdrawn, with one line of reasoning. Take the implementer's responses seriously; withdraw a finding when their reasoning is correct."
    if ($CheckFixes) { $DispositionSection = "`n## Disposition of the fixed findings`nFor each finding of your previous review that the response marks as fixed: resolved (its reported failure no longer happens) or unresolved (that same failure still happens), with one line of reasoning. Other cases go in the findings table as new rows. Give no disposition for the other findings." }
}

# Optional context documents (spec, constraints, conventions) embedded verbatim.
$ContextText = ""
if ($Spec) { $ContextText += "`n# Approved spec ($Spec)`n`n" + (Get-Content (Resolve-InRepo $Spec) -Raw) }
foreach ($c in $Context) { $ContextText += "`n# Context: $c`n`n" + (Get-Content (Resolve-InRepo $c) -Raw) }

$MaxChars = 400000
function Limit([string] $Text) {
    if ($Text.Length -gt $MaxChars) { return $Text.Substring(0, $MaxChars) + "`n[truncated at $MaxChars characters; read the repository files for the remainder]" }
    return $Text
}

$Common = @"
You are Codex, acting as an independent reviewer. The implementer is Claude. The owner is not in this loop; write for the implementer. Do not modify files.

Distinguish blocking defects from optional improvements. Severity P1 is incorrect behavior or a violated constraint or requirement; P2 is a likely defect, or a stated behavior with no test that would catch its absence; P3 is optional. "No findings" is an acceptable and welcome answer when the work is sound; do not invent findings to fill the table.

Output exactly this markdown, nothing before the first heading:

# Review: $Subject round $Round

## Verdict
One word on its own line: APPROVE or REVISE. REVISE only when at least one P1 or P2 finding exists.

## Findings
A markdown table with columns Severity, Location, Finding, Evidence, Suggested fix. Cite file paths and line numbers. If there are none write: No findings.

## Evidence checked
Bullets naming what you read and what you reasoned about.

## Questions for the implementer
Bullets, or: None.
$DispositionSection

Do not propose redesigns of an approved architecture. Be concrete.
"@

if ($Mode -eq "plan") {
    $Body = @"
# Your job in this review

Review the document below against the approved spec and context, if given. Report concrete bugs in any code or scripts it contains (they will be executed as written), requirements inside its stated scope that it does not cover (respect its own coverage and deferral notes), and ineffective tests (tests that would pass against a wrong implementation). Reference line numbers. Prefer the smallest correction that makes the document right.
$ContextText

# Document ($Plan)

$(Limit (Get-Content $PlanPath -Raw))
"@
} else {
    $TaskText = ""
    $Constraints = ""
    if ($Mode -eq "task") {
        $Lines = Get-Content $PlanPath
        $StartMatch = $Lines | Select-String -Pattern ("^### Task {0}:" -f $Task) | Select-Object -First 1
        if (-not $StartMatch) { Write-Error "Task $Task not found in $PlanPath" -ErrorAction Continue; exit 1 }
        $Start = $StartMatch.LineNumber - 1
        $End = $Lines.Count
        for ($i = $Start + 1; $i -lt $Lines.Count; $i++) { if ($Lines[$i] -match '^### Task \d+:' -or $Lines[$i] -match '^## ') { $End = $i; break } }
        $TaskText = "`n# Task text`n`n" + (($Lines[$Start..($End - 1)]) -join "`n")
        $ConstraintsMatch = $Lines | Select-String -Pattern '^## Global Constraints' | Select-Object -First 1
        if ($ConstraintsMatch) {
            $c = $ConstraintsMatch.LineNumber
            while ($c -lt $Lines.Count -and -not ($Lines[$c] -match '^## ')) { $Constraints += $Lines[$c] + "`n"; $c++ }
            $Constraints = "`n# Global constraints of the plan`n`n" + $Constraints
        }
    }
    switch ($Mode) {
        "commit"      { $Stat = (git -C $Root show --stat --no-color --format="%H %s" $Commit) -join "`n"; $Diff = (git -C $Root show --no-color --format="" $Commit) -join "`n" }
        "uncommitted" {
            $Stat = ((git -C $Root status --short) -join "`n")
            $Diff = ((git -C $Root diff HEAD --no-color) -join "`n")
            $Untracked = git -C $Root ls-files --others --exclude-standard
            foreach ($u in $Untracked) { $Diff += "`n`n# Untracked file: $u`n" + (Get-Content (Join-Path $Root $u) -Raw -ErrorAction SilentlyContinue) }
        }
        default       { $Stat = (git -C $Root diff "$Base..$Head" --stat --no-color) -join "`n"; $Diff = (git -C $Root diff "$Base..$Head" --no-color) -join "`n" }
    }
    $Job = "Review the change below. Judge, in this order: correctness against the task text or the change's evident intent; violations of stated constraints; test adequacy (do the tests prove the behavior, or only that code runs, and could they pass against a wrong implementation); anything that will break later. Verify claims against the diff. If the diff is truncated or you need context, read files in the repository; you have read-only access."
    if ($CheckFixes) { $Job = "This round checks fixes; it is not a new review. For each finding of your previous review that the response marks as fixed, inspect the change and report whether it fixes the reported failure, and whether the fix itself breaks something. A finding is resolved when its reported failure no longer happens, and unresolved only when that same failure still happens. A different case the fix leaves failing, or something the fix breaks, is a new row in the findings table that begins 'New, near finding N:' or 'New, caused by the fix of N:'; it is not an unresolved disposition. Limit your findings and your verdict to those checks: report nothing new about code the fixes did not touch, and leave alone every finding the response lists or refutes; those go to the owner with the implementer's reason. The whole change is below for context; the fixes are under 'Changes since your previous review'. You have read-only access to the repository." }
    $Body = @"
# Your job in this review

$Job
$Constraints
$TaskText
$ContextText

# Changed files

$Stat

# Diff

$(Limit $Diff)
"@
}

$Prompt = "$Common`n$Body`n$Previous"
Write-Host ("Codex review: {0} round {1}, mode {2}, model {3}, effort {4}, codex {5}, prompt {6} characters" -f $Subject, $Round, $Mode, $Model, $Effort, $CodexVersion, $Prompt.Length)
if ($DryRun) { exit 0 }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
# The previous output for this stem is removed first so a failed run can never surface a stale verdict.
if (Test-Path $OutFile) { Remove-Item $OutFile -Force }
$Started = Get-Date
$Prompt | & $Codex exec --model $Model -c "model_reasoning_effort=`"$Effort`"" -c "windows.sandbox=`"$WindowsSandbox`"" --sandbox read-only --cd $Root --output-last-message $OutFile -
$CodexExit = $LASTEXITCODE
$Elapsed = [int]((Get-Date) - $Started).TotalSeconds
if ($CodexExit -ne 0) { Write-Error "codex exited with $CodexExit after $Elapsed s; no review recorded" -ErrorAction Continue; exit 4 }
if (-not (Test-Path $OutFile)) { Write-Error "no review written to $OutFile" -ErrorAction Continue; exit 4 }
$Verdict = Select-String -Path $OutFile -Pattern '^(APPROVE|REVISE)\s*$' | Select-Object -First 1
if (-not $Verdict) { Write-Error "verdict line not found in $OutFile" -ErrorAction Continue; exit 4 }
# Remember what this round reviewed so the next round can show the delta.
(git -C $Root rev-parse $Head).Trim() | Set-Content -Path (Join-Path $OutDir "$Stem-round-$Round.sha") -Encoding ASCII
$Word = $Verdict.Matches[0].Value.Trim()
Write-Host ("Verdict: {0} after {1} s, written to {2}" -f $Word, $Elapsed, $OutFile)
if ($Word -eq "APPROVE") { exit 0 } else { exit 3 }
