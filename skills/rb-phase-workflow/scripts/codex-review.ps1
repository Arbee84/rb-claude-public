# External review gate for the rb-phase-workflow loop.
# Asks Codex (the owner's ChatGPT login) to review one plan task's diff (task mode), a whole plan
# against the approved spec (plan mode), or the spec itself as a design document (spec mode). The
# project's paths, product name, description, Codex model and per-mode reasoning effort come from the
# config, `.claude/rb-phase-workflow.json` under the git root unless -Config names another file;
# -Model, -Effort, -Spec and -WindowsSandbox override the config for one call.
#
# Task mode:  codex-review.ps1 -Plan <plan.md> -Task <n> -Base <sha before the task> [-Round <r>]
# Plan mode:  codex-review.ps1 -Plan <plan.md> [-Round <r>]
# Spec mode:  codex-review.ps1 -SpecReview [-Spec <spec.md>] [-Round <r>]
# Diff mode:  codex-review.ps1 -Plan <plan.md> -Base <sha before the branch> [-Head <ref>] [-Round <r>]   (the whole branch as one body of work, no task text)
# Every mode takes [-Config <path to rb-phase-workflow.json>] and [-Root <repository>]. -Root (1.0.6) names
# the repository to review; without it the harness takes the git root of the current directory, as
# before. With it, a relative -Config, -Plan, -Spec or -PromptOnly resolves against that root only (a
# plan or spec missing there is an error, exit 1, never read from the current directory), and an
# absolute path is used as given.
# -DryRun builds the prompt, prints its size and the fallbacks applied, and exits 0 without calling Codex.
# -PromptOnly <file> writes that same prompt to the file and exits 0: no Codex call, no review, no .sha, no usage row.
# A round whose <stem>.sha exists is recorded: a live run of it exits 1 before Codex reviews (1.0.6).
#
# Exit codes: 0 APPROVE, 3 REVISE, 1 usage error, 2 codex not found or the config file or a key it
# needs is missing, 4 the review did not complete (Codex failed, wrote nothing, or wrote no verdict;
# nothing is recorded in that case), 5 Codex's usage limit is reached on every stored login (1.0.8: the
# harness switched to the other stored login with codex-account.ps1 -Other and retried once before
# saying so; nothing is recorded, and the caller stops the run until a usage window resets).
param(
    [string] $Plan = "",
    [int] $Task = -1,
    [string] $Base = "",
    [int] $Round = 1,
    [string] $Head = "HEAD",
    [string] $Model = "",
    [string] $Effort = "",
    [string] $Spec = "",
    # The repository (1.0.6). Empty means the git root of the current directory; the workflows pass the
    # root the launching session pinned, so the directory an agent happens to be in never decides.
    [string] $Root = "",
    # The project config. Empty means <git root>\.claude\rb-phase-workflow.json.
    [string] $Config = "",
    [string] $Focus = "",
    # Paths left out of the reviewed diff, as git pathspecs: vendored addons, or another plan's files
    # committed in the same range by a parallel session. Every exclusion is named in the prompt and the
    # unfiltered changed-file list is still shown, so nothing is silently omitted.
    [string[]] $Exclude = @(),
    # Plan mode, round 2 and later: embed the whole plan again instead of naming it by path.
    [switch] $EmbedPlan,
    # Review the spec as a design document instead of a plan.
    [switch] $SpecReview,
    # Build and measure the prompt only.
    [switch] $DryRun,
    # Write the prompt Codex would have received to this file and exit 0 without calling Codex and
    # without writing a review, a .sha or a usage.csv row. The flipped assignment's Claude gate reads
    # that file and performs the review itself (references/execution-protocol.md).
    [string] $PromptOnly = "",
    # Codex's native Windows sandbox mode ("unelevated" or "elevated"). Since Codex CLI 0.152 the
    # read-only sandbox on Windows rejects every command ("blocked by policy") unless one is named,
    # in ~/.codex/config.toml as [windows] sandbox = "..." or on the command line as here, and a
    # review that cannot read the repository is a partial review (phase 3 plan round 1, 2026-09-15).
    # Passed explicitly so the gate does not depend on the machine's own Codex config.
    [ValidateSet("", "unelevated", "elevated")] [string] $WindowsSandbox = ""
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

$RootArg = $Root
if ($RootArg -ne "") { $Root = git -C $RootArg rev-parse --show-toplevel } else { $Root = git rev-parse --show-toplevel }
if ($LASTEXITCODE -ne 0 -or -not $Root) { Write-Error ("not inside a git repository: " + $(if ($RootArg -ne "") { $RootArg } else { (Get-Location).Path })) -ErrorAction Continue; exit 1 }
$Root = ([string] $Root).Trim()

# The project config. Every project-specific value below comes from it; a missing file or a missing
# key is an error that names what is missing, never a silent default.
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
$Product = [string] (Get-ConfigValue "product")
$Description = [string] (Get-ConfigValue "description")
$ReviewsDir = ([string] (Get-ConfigValue "reviews_dir")).Replace("/", "\").TrimEnd("\")
$SpecReviewsDir = ([string] (Get-ConfigValue "spec_reviews_dir")).Replace("/", "\").TrimEnd("\")
if ($Spec -eq "") { $Spec = ([string] (Get-ConfigValue "spec")).Replace("/", "\") }
if ($Model -eq "") { $Model = [string] (Get-ConfigValue "codex.model") }
if ($WindowsSandbox -eq "") { $WindowsSandbox = [string] (Get-ConfigValue "codex.windows_sandbox") }

# The skill's version, printed in the first console line so a review record says which harness wrote it.
$VersionFile = Join-Path $PSScriptRoot "..\VERSION"
if (-not (Test-Path -LiteralPath $VersionFile)) { Write-Error "no VERSION at $VersionFile" -ErrorAction Continue; exit 2 }
$SkillVersion = (Get-Content -LiteralPath $VersionFile -Raw).Trim()
# powershell -File passes "a,b" as one string; split so each entry becomes its own pathspec.
$Exclude = @($Exclude | ForEach-Object { $_ -split "," } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" })
$ExcludeSpec = @()
if ($Exclude.Count -gt 0) { $ExcludeSpec = @("--", ".") + @($Exclude | ForEach-Object { ":(exclude)$_" }) }

$Mode = if ($SpecReview) { "spec" } elseif ($Task -ge 0) { "task" } elseif (-not [string]::IsNullOrWhiteSpace($Base)) { "diff" } else { "plan" }
if ($Mode -ne "spec" -and [string]::IsNullOrWhiteSpace($Plan)) { Write-Error "plan and task modes need -Plan <plan.md>" -ErrorAction Continue; exit 1 }
if ($Mode -eq "task" -and [string]::IsNullOrWhiteSpace($Base)) { Write-Error "task mode needs -Base <git ref before the task's commits>" -ErrorAction Continue; exit 1 }
if ($Effort -eq "") {
    switch ($Mode) {
        "plan" { $Effort = [string] (Get-ConfigValue "codex.effort.plan") }
        "diff" { $Effort = [string] (Get-ConfigValue "codex.effort.branch") }
        "spec" { $Effort = if ($Round -ge 2) { [string] (Get-ConfigValue "codex.effort.spec_recheck") } else { [string] (Get-ConfigValue "codex.effort.spec") } }
        default { $Effort = [string] (Get-ConfigValue "codex.effort.task") }
    }
}

# gpt-6-astra takes low, medium, high, xhigh, max and ultra. ultra delegates to further agents on its own,
# so one review could take a different path on each run; the loop never uses it.
if ($Effort -ceq "ultra") { Write-Error "effort ultra is not allowed: it delegates on its own, which makes a review nondeterministic; use max at most" -ErrorAction Continue; exit 2 }
if (@("low", "medium", "high", "xhigh", "max") -cnotcontains $Effort) { Write-Error "effort must be low, medium, high, xhigh or max, not '$Effort'" -ErrorAction Continue; exit 2 }

# Locate codex: PATH first, then the newest binary shipped with the Codex VS Code extension.
$Codex = $null
$OnPath = Get-Command codex -ErrorAction SilentlyContinue
if ($OnPath) { $Codex = $OnPath.Source }
if (-not $Codex) {
    $Candidates = Get-ChildItem "$env:USERPROFILE\.vscode\extensions\openai.chatgpt-*\bin\windows-x86_64\codex.exe" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending
    if ($Candidates) { $Codex = $Candidates[0].FullName }
}
# The prompt-building modes (-DryRun, -PromptOnly) never invoke Codex, not even `codex --version`,
# so they need no Codex on the machine.
$BuildOnly = $DryRun -or $PromptOnly -ne ""
if (-not $Codex -and -not $BuildOnly) {
    Write-Error "codex.exe not found on PATH or in the Codex VS Code extension. Install Codex CLI (npm install -g @openai/codex) and run 'codex login'." -ErrorAction Continue
    exit 2
}
# Windows PowerShell 5.1 turns redirected native stderr into an ErrorRecord, and "Stop" makes it fatal.
# Inside the Codex sandbox `codex --version` warns on stderr about stale arg0 temp folders; not a failure.
$CodexVersion = "dry-run"
if ($Codex -and -not $BuildOnly) {
    $ErrorActionPreference = "Continue"
    $CodexVersion = [string] (& $Codex --version 2>$null | Select-Object -First 1)
    $ErrorActionPreference = "Stop"
}

# Immutable refs: the review is bound to the commit it saw, never to a moving HEAD.
$HeadSha = (git -C $Root rev-parse $Head).Trim()
if ($LASTEXITCODE -ne 0) { Write-Error "cannot resolve -Head $Head" -ErrorAction Continue; exit 1 }
$BaseSha = ""
if ($Mode -eq "task" -or $Mode -eq "diff") {
    $BaseSha = (git -C $Root rev-parse $Base).Trim()
    if ($LASTEXITCODE -ne 0) { Write-Error "cannot resolve -Base $Base" -ErrorAction Continue; exit 1 }
}

# Output location and stems.
# A document path: absolute as given, relative under the root. Without -Root a relative path missing
# there falls back to the current directory, as before; with -Root (1.0.6) it is read under the root
# and nowhere else, and a missing one is an error (plan review round 13, F1.1).
function Resolve-Document([string] $Path, [string] $What) {
    if ([IO.Path]::IsPathRooted($Path)) { $Full = $Path } else { $Full = Join-Path $Root $Path }
    if ($RootArg -eq "") {
        if (-not (Test-Path $Full)) { $Full = $Path }
        return $Full
    }
    if (-not (Test-Path -LiteralPath $Full)) { Write-Error "no $What at $Full (a relative path is read under -Root $RootArg only)" -ErrorAction Continue; exit 1 }
    return $Full
}
$SpecPath = Resolve-Document $Spec "spec"
if ($Mode -eq "spec") {
    $Subject = "spec " + [IO.Path]::GetFileNameWithoutExtension($SpecPath)
    $OutDir = Join-Path $Root $SpecReviewsDir
    $Stem = "{0}-round-{1}" -f [IO.Path]::GetFileNameWithoutExtension($SpecPath), $Round
    $PrevStem = "{0}-round-{1}" -f [IO.Path]::GetFileNameWithoutExtension($SpecPath), ($Round - 1)
    $ReviewedFile = $SpecPath
} else {
    $PlanPath = Resolve-Document $Plan "plan"
    $PlanSlug = [IO.Path]::GetFileNameWithoutExtension($PlanPath)
    $Subject = switch ($Mode) { "plan" { "$PlanSlug plan" } "diff" { "$PlanSlug diff {0}..{1}" -f $BaseSha.Substring(0, 7), $HeadSha.Substring(0, 7) } default { "$PlanSlug task $Task" } }
    $OutDir = Join-Path $Root "$ReviewsDir\$PlanSlug"
    if ($Mode -eq "plan") {
        $Stem = "plan-round-$Round"
        $PrevStem = "plan-round-$($Round - 1)"
    } elseif ($Mode -eq "diff") {
        # Base-only stem: the head moves between rounds and round 2 must find round 1's records; the
        # .sha file records the head each round reviewed.
        $Stem = "diff-{0}-round-{1}" -f $BaseSha.Substring(0, 7), $Round
        $PrevStem = "diff-{0}-round-{1}" -f $BaseSha.Substring(0, 7), ($Round - 1)
    } else {
        $Stem = "task-{0:D2}-round-{1}" -f $Task, $Round
        $PrevStem = "task-{0:D2}-round-{1}" -f $Task, ($Round - 1)
    }
    $ReviewedFile = $PlanPath
}
$OutFile = Join-Path $OutDir "$Stem.md"
# A recorded round is never run again (1.0.6): its .sha is the record the next round diffs from, and a
# second run would overwrite the review it names (the Task 18 plan review's round 1 did, 2026-09-23).
# -DryRun and -PromptOnly write no record, so they still build a recorded round's prompt; every
# workflow gate reads a recorded round instead of running it.
$ShaFile = Join-Path $OutDir "$Stem.sha"
if (-not $BuildOnly -and (Test-Path -LiteralPath $ShaFile)) { Write-Error "round $Round is already recorded: $ShaFile exists. Run the next round, or delete that round's review and .sha to run it again." -ErrorAction Continue; exit 1 }

# Markdown-aware section extraction: a "## " or "### Task" line inside a fenced code block is code
# (GDScript doc comments start with "## " at column 0), never a section boundary.
function Get-Section([string[]] $Text, [string] $StartPattern, [string[]] $StopPatterns) {
    $start = -1
    $inFence = $false
    for ($i = 0; $i -lt $Text.Count; $i++) {
        if ($Text[$i] -match '^\s*```') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        if ($start -lt 0) {
            if ($Text[$i] -match $StartPattern) { $start = $i }
            continue
        }
        foreach ($p in $StopPatterns) {
            if ($Text[$i] -match $p) { return @{ Start = $start; End = $i; Text = (($Text[$start..($i - 1)]) -join "`n") } }
        }
    }
    if ($start -lt 0) { return $null }
    return @{ Start = $start; End = $Text.Count; Text = (($Text[$start..($Text.Count - 1)]) -join "`n") }
}

$Constraints = ""
$TaskText = ""
$TaskStartLine = 0
if ($Mode -ne "spec") {
    $Lines = @(Get-Content $PlanPath)
    $ConstraintsSection = Get-Section $Lines '^## Global Constraints' @('^## ')
    if ($ConstraintsSection) { $Constraints = $ConstraintsSection.Text }
    if ($Mode -eq "task") {
        $TaskSection = Get-Section $Lines ("^### Task {0}:" -f $Task) @('^### Task \d+:', '^## ')
        if (-not $TaskSection) { Write-Error "Task $Task not found in $PlanPath" -ErrorAction Continue; exit 1 }
        $TaskText = $TaskSection.Text
        $TaskStartLine = $TaskSection.Start + 1
    }
}

# Previous round material and the delta since it.
$Previous = ""
$DeltaSection = ""
$DeltaFallback = ""
$Since = ""
if ($Round -gt 1) {
    $PrevReview = Join-Path $OutDir "$PrevStem.md"
    $PrevResponse = Join-Path $OutDir "$PrevStem-response.md"
    $PrevSha = Join-Path $OutDir "$PrevStem.sha"
    if (-not (Test-Path $PrevReview)) { Write-Error "round $Round needs the previous review at $PrevReview" -ErrorAction Continue; exit 1 }
    if (-not (Test-Path $PrevResponse)) { Write-Error "round $Round needs the implementer's response at $PrevResponse (one line per finding id: fixed with the commit, declined with the reason, or a question)" -ErrorAction Continue; exit 1 }
    $Previous += "`n## Your previous review ($PrevStem.md)`n`n" + (Get-Content $PrevReview -Raw)
    $Previous += "`n## The implementer's response to your previous review ($PrevStem-response.md)`n`n" + (Get-Content $PrevResponse -Raw)
    if (Test-Path $PrevSha) {
        $Since = (Get-Content $PrevSha -Raw).Trim()
        $Scope = if ($Mode -eq "task" -or $Mode -eq "diff") { $ExcludeSpec } else { @("--", $ReviewedFile) }
        $Delta = (git -C $Root diff "$Since..$HeadSha" --no-color @Scope) -join "`n"
        if ($Delta.Length -gt 400000) { $Delta = $Delta.Substring(0, 400000) + "`n[delta truncated at 400000 characters; run git diff for the remainder, file by file]" }
        $DeltaScope = if ($Mode -eq "task" -or $Mode -eq "diff") { "" } else { "-- " + ($ReviewedFile.Replace($Root + "\", "").Replace("\", "/")) }
        $DeltaFallback = "The diff since your previous review is too large to embed. Run ``git diff $Since..$HeadSha $DeltaScope`` in the repository (you have read-only access), file by file if needed, to see where the implementer changed things."
        if ($Delta.Trim() -ne "") { $DeltaSection = "`n## Changes since your previous review (commit $Since to $HeadSha)`n`n$Delta" }
    }
}

$DispositionSection = ""
if ($Round -gt 1) {
    $DispositionSection = "`n## Disposition of previous findings`nOne line per finding id from your previous review, in order: ``<id> resolved`` (you checked the correction), ``<id> unresolved`` (say what is still wrong), or ``<id> withdrawn`` (say why the finding was mistaken). Take the implementer's responses seriously; withdraw a finding when their reasoning is correct. Carry every unresolved id forward as a finding in the table above with the same id."
}

$Kind = switch ($Mode) { "plan" { "plan" } "task" { "task $Task" } "diff" { "diff" } "spec" { "spec" } }
$Common = @"
You are Codex, acting as an independent reviewer for the $Product project ($Description). The implementer is Claude. The owner is not in this loop; write for the implementer. Do not modify files. You have read-only access to the repository at the working directory, checked out at commit $HeadSha, and you may run read-only commands such as git diff and git show; do not run the test suites (they write files), but you may parse and reason about code in memory.

Distinguish blocking defects from optional improvements. Severity P1 is incorrect behavior or a violated constraint or requirement; P2 is a likely defect, or a stated behavior with no test that would catch its absence; P3 is optional. A finding names the requirement, the reachable trigger, the actual and expected behavior, and the exact location. "No findings" is an acceptable and welcome answer when the work is sound; do not invent findings to fill the table. If something you needed to read was unavailable, say so under Evidence checked instead of guessing.

Output exactly this markdown, nothing before the first heading:

# Review: $Subject round $Round

## Verdict
One word on its own line: APPROVE or REVISE. REVISE only when at least one P1 or P2 finding exists.

## Findings
A markdown table with columns Id, Severity, Location, Finding, Evidence, Suggested fix. Ids are F$Round.1, F$Round.2, ... for new findings; an unresolved finding from an earlier round keeps its original id. Cite file paths and line numbers. If there are none write: No findings.

## Evidence checked
Bullets naming what you read and what you reasoned about, and anything you could not read.

## Questions for the implementer
Bullets, or: None.
$DispositionSection

Do not propose redesigns of the approved architecture. Be concrete.
"@

# Codex refuses prompts above 1,048,576 characters. Round 1 embeds the reviewed document (a first
# review has to read all of it). From round 2 the prompt carries the previous review, the response
# and the delta, and names the document and the spec by path, so Codex reads the changed parts and
# their context instead of the whole document again (-EmbedPlan forces the round 1 shape). When a
# prompt is still too long, the delta is dropped to a git command, then the spec to a path; if it is
# still too long the harness stops rather than truncating.
$MaxPromptChars = 1000000
$Fallbacks = @()
$SpecText = Get-Content $SpecPath -Raw
$SpecRel = $Spec.Replace("\", "/")
$SpecInline = "# Approved spec ($SpecRel)`n`n$SpecText"
$SpecByPath = "# Approved spec ($SpecRel)`n`nRead the spec from ``$SpecRel`` in the repository; the plan cites its sections by number."
$DeltaByCommand = if ($DeltaSection -ne "") { "`n## Changes since your previous review`n`n$DeltaFallback" } else { "" }

if ($Mode -eq "plan") {
    $PlanText = Get-Content $PlanPath -Raw
    $PlanRel = $Plan.Replace("\", "/")
    $Job = @"
# Your job in this review

Review the implementation plan against the approved design spec. Report concrete bugs in the plan's code and scripts (they will be executed as written), spec requirements inside the plan's stated scope that the plan does not implement (respect the plan's own coverage table and handoff notes: deferred items are not missing items), contradictions between tasks (a later task deleting or renaming what an earlier one defined, tests that a later task's content changes would break, names differing between neighbouring tasks), and ineffective tests (tests that would pass against a wrong implementation). Reference plan line numbers. Prefer the smallest correction that makes the plan right.
"@
    if ($Focus -ne "") { $Job += "`n`n$Focus" }
    $PlanInline = "# Plan ($PlanRel)`n`n$PlanText"
    $PlanByPath = "# Plan ($PlanRel)`n`nThe plan is the file ``$PlanRel`` in the repository. Read the parts the delta touches in full, with enough of their surroundings to judge them, and every task that produces or consumes what the changed parts touch; a regression elsewhere must still be caught, so read what the changes depend on."
    function New-Prompt([string] $SpecBlock, [string] $DocBlock, [string] $DeltaBlock) { return "$Common`n`n$Job`n`n$SpecBlock`n`n$DocBlock`n$Previous`n$DeltaBlock" }
    if ($Round -le 1 -or $EmbedPlan) {
        $Prompt = New-Prompt $SpecInline $PlanInline $DeltaSection
        if ($Prompt.Length -gt $MaxPromptChars -and $DeltaSection -ne "") { $Fallbacks += "delta by git command"; $Prompt = New-Prompt $SpecInline $PlanInline $DeltaByCommand }
        if ($Prompt.Length -gt $MaxPromptChars) { $Fallbacks += "spec by path"; $Prompt = New-Prompt $SpecByPath $PlanInline $DeltaByCommand }
    } else {
        $Prompt = New-Prompt $SpecByPath $PlanByPath $DeltaSection
        if ($Prompt.Length -gt $MaxPromptChars) { $Fallbacks += "delta by git command"; $Prompt = New-Prompt $SpecByPath $PlanByPath $DeltaByCommand }
    }
} elseif ($Mode -eq "spec") {
    $Job = @"
# Your job in this review

This is a design specification, not code. Review it as a design document: internal consistency (does any section contradict another, especially after the newest decisions in the decisions section), rules that cannot both hold, terms used with two meanings, fixed decisions that a later section quietly breaks, phase dependencies in the build order that the rest of the document makes impossible, and acceptance criteria that cannot be measured. Keep approved owner preferences distinct from accidental contradictions: a decision recorded in the decisions section is the owner's call and is not a finding unless another section breaks it. Line numbers count the title as line 1.
"@
    $SpecByPathForSpec = "# The spec ($SpecRel)`n`nThe spec is the file ``$SpecRel`` in the repository. Read every section the delta touches in full and every section it cites; a contradiction elsewhere must still be caught."
    function New-Prompt([string] $DocBlock, [string] $DeltaBlock) { return "$Common`n`n$Job`n`n$DocBlock`n$Previous`n$DeltaBlock" }
    if ($Round -le 1 -or $EmbedPlan) {
        $Prompt = New-Prompt ("# The spec ($SpecRel)`n`n$SpecText") $DeltaSection
        if ($Prompt.Length -gt $MaxPromptChars -and $DeltaSection -ne "") { $Fallbacks += "delta by git command"; $Prompt = New-Prompt ("# The spec ($SpecRel)`n`n$SpecText") $DeltaByCommand }
    } else {
        $Prompt = New-Prompt $SpecByPathForSpec $DeltaSection
        if ($Prompt.Length -gt $MaxPromptChars) { $Fallbacks += "delta by git command"; $Prompt = New-Prompt $SpecByPathForSpec $DeltaByCommand }
    }
} else {
    $StatAll = (git -C $Root diff "$BaseSha..$HeadSha" --stat --no-color) -join "`n"
    $Stat = (git -C $Root diff "$BaseSha..$HeadSha" --stat --no-color @ExcludeSpec) -join "`n"
    $Diff = (git -C $Root diff "$BaseSha..$HeadSha" --no-color @ExcludeSpec) -join "`n"
    if ($Exclude.Count -gt 0) {
        $Stat = "Excluded from the embedded diff by the harness (still readable in the repository; review them when behavior depends on them): " + ($Exclude -join ", ") + "`n`nAll changed files, before exclusions:`n`n$StatAll`n`nReviewed files:`n`n$Stat"
    }
    $MaxDiffChars = 400000
    if ($Diff.Length -gt $MaxDiffChars) {
        $Fallbacks += "diff by git command"
        $Diff = "The diff is $($Diff.Length) characters, above the $MaxDiffChars the harness embeds. Review it file by file with ``git diff $BaseSha..$HeadSha -- <file>`` for every file in the changed-file list above; do not skip a file because it is large."
    }
    $PlanRel = $Plan.Replace("\", "/")
    $TaskBlock = "# Task text`n`n$TaskText`n`n"
    $Job = @"
# Your job in this review

Review exactly one implementation task: the diff for that task against the task text and the plan's global constraints. Judge, in this order: correctness against the task text; violations of the global constraints; test adequacy (do the tests prove the behavior, or only that code runs, and could they pass against a wrong implementation); determinism rules for anything under src/sim (no Node types, no dependence on Dictionary iteration order, no engine randomness, fixed step order); anything that will break a later phase. Verify claims against the diff. Read files in the repository whenever you need context. The task text below starts at line $TaskStartLine of ``$PlanRel``.
"@
    if ($Mode -eq "diff") {
        $TaskBlock = ""
        $Job = @"
# Your job in this review

Review the whole branch: every change from the base commit to the head, as one body of work, against the plan's global constraints and its Shared interfaces section (read that section from ``$PlanRel`` in the repository). The tasks were reviewed one at a time already; look for what a per-task review cannot see. Judge, in this order: contradictions between tasks (a later task quietly changing what an earlier one defined, names that drifted between files, an interface amended in one place and not in its consumers); violations of the global constraints anywhere in the diff; behavior that is stated in code comments, documentation or the results file and not proved by a test that would fail without it; determinism rules for anything under src/sim and src/items (no Node types, no dependence on Dictionary iteration order, no engine randomness, fixed step order); documentation that no longer matches the code (docs/architecture.md against src/sim, the README against the flow); anything that will break a later phase. Verify claims against the diff. Read files in the repository whenever you need context.
"@
    }
    # -Focus reaches task and diff mode too: the execution workflow tells the normal task gate that
    # session acceptance is not a finding, and names its evidence to the whole-branch gate, this way.
    if ($Focus -ne "") { $Job += "`n`n$Focus" }
    $Prompt = "$Common`n`n$Job`n`n# Global constraints of the plan`n`n$Constraints`n`n$TaskBlock# Changed files`n`n$Stat`n`n# Diff ($BaseSha..$HeadSha)`n`n$Diff`n$Previous`n$DeltaSection"
    if ($Prompt.Length -gt $MaxPromptChars -and $DeltaSection -ne "") { $Fallbacks += "delta by git command"; $Prompt = "$Common`n`n$Job`n`n# Global constraints of the plan`n`n$Constraints`n`n$TaskBlock# Changed files`n`n$Stat`n`n# Diff ($BaseSha..$HeadSha)`n`n$Diff`n$Previous`n$DeltaByCommand" }
}
if ($Prompt.Length -gt $MaxPromptChars) { Write-Error ("prompt is {0} characters after every fallback; the limit is {1}" -f $Prompt.Length, $MaxPromptChars) -ErrorAction Continue; exit 1 }

$FallbackText = if ($Fallbacks.Count -gt 0) { $Fallbacks -join ", " } else { "none" }
Write-Host ("Codex review: {0} round {1}, model {2}, effort {3}, codex {4}, skill {5}, head {6}, prompt {7} characters, fallbacks: {8}" -f $Subject, $Round, $Model, $Effort, $CodexVersion, $SkillVersion, $HeadSha.Substring(0, 7), $Prompt.Length, $FallbackText)
if ($DryRun) { exit 0 }
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# -PromptOnly: the flipped assignment's gate. The prompt that would have gone to Codex is written to
# the file and nothing else happens: no Codex call, no review file, no .sha, no usage.csv row. The
# Claude gate agent reads the file, performs that review itself, and writes those three records the
# way this script does. -DryRun keeps priority, so the two switches are never passed together; the
# workflow passes -PromptOnly alone, because a gate that reviews from the prompt has no Codex call to
# skip.
if ($PromptOnly -ne "") {
    if (-not [IO.Path]::IsPathRooted($PromptOnly)) { $PromptOnly = Join-Path $(if ($RootArg -ne "") { $Root } else { (Get-Location).Path }) $PromptOnly }
    $PromptDir = Split-Path -Parent $PromptOnly
    if ($PromptDir -ne "" -and -not (Test-Path -LiteralPath $PromptDir)) { New-Item -ItemType Directory -Force -Path $PromptDir | Out-Null }
    [IO.File]::WriteAllText($PromptOnly, ($Prompt -replace "`r`n", "`n"), (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("Prompt written to {0}, {1} characters; Codex was not called." -f $PromptOnly, $Prompt.Length)
    exit 0
}

# Run. The previous output for this stem is removed first so a failed run can never surface a stale
# verdict; the sha and the usage row are written only after a verdict was parsed.
if (Test-Path $OutFile) { Remove-Item $OutFile -Force }
$EventsFile = Join-Path ([IO.Path]::GetTempPath()) ("codex-review-{0}-{1}.jsonl" -f $Stem, [Guid]::NewGuid().ToString("N").Substring(0, 8))
$Started = Get-Date
$CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE ".codex" }
$AccountScript = Join-Path $PSScriptRoot "codex-account.ps1"

function Invoke-CodexReview {
    if (Test-Path $OutFile) { Remove-Item $OutFile -Force }
    $script:Attempt++
    $script:AttemptStarted = Get-Date
    $Prompt | & $Codex exec --model $Model -c "model_reasoning_effort=`"$Effort`"" -c "windows.sandbox=`"$WindowsSandbox`"" --sandbox read-only --cd $Root --json --color never --output-last-message $OutFile - | Set-Content -Path $EventsFile -Encoding UTF8
    $script:CodexExit = $LASTEXITCODE
}

# A usage limit (1.0.8): Codex reports it in the JSON event stream and in its session log, and exits
# non-zero with no review. The attempt is judged from what this run wrote: the events file, then the
# newest session log under the Codex home written since the attempt started. Never the whole session
# folder, so an older limit or a prompt that merely mentions the words cannot trip it.
function Test-UsageLimit {
    if ($script:CodexExit -eq 0 -and (Test-Path $OutFile)) { return $false }
    $marker = 'usage_limit_exceeded|usage_limit_reached|usage limit'
    if ((Test-Path $EventsFile) -and (Select-String -Path $EventsFile -Pattern $marker -Quiet)) { return $true }
    $sessions = Join-Path $CodexHome "sessions"
    if (-not (Test-Path -LiteralPath $sessions)) { return $false }
    $newest = Get-ChildItem -LiteralPath $sessions -Recurse -File -Filter "*.jsonl" -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $script:AttemptStarted.AddSeconds(-5) } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $newest) { return $false }
    # The session log echoes the prompt as input_text; those lines are skipped so a prompt that talks
    # about usage limits (a review of this harness, say) is never mistaken for one.
    foreach ($line in [IO.File]::ReadLines($newest.FullName)) {
        if ($line -match '"input_text"') { continue }
        if ($line -match $marker) { return $true }
    }
    return $false
}

# On a usage limit the harness switches to the other stored login itself (codex-account.ps1 -Other,
# which saves the live login's refreshed tokens first) and runs the review once more. A limit on that
# login too, or no other stored login, is exit 5: nothing recorded, and every caller stops the run
# rather than trying again, since no login on this machine can review until a window resets.
$script:Attempt = 0
$Switched = ""
Invoke-CodexReview
if (Test-UsageLimit) {
    # The account script's stderr is left on the console: redirecting native stderr under "Stop" is
    # fatal in Windows PowerShell 5.1 (the note above `codex --version`). Its stdout is what is parsed.
    $liveBefore = [string] (& powershell -NoProfile -ExecutionPolicy Bypass -File $AccountScript -List -CodexDir $CodexHome | Where-Object { "$_" -match '\* live' } | ForEach-Object { ("$_" -split '\s+')[0] } | Select-Object -First 1)
    if ($liveBefore -eq "") { $liveBefore = "(unstored)" }
    $switchOut = & powershell -NoProfile -ExecutionPolicy Bypass -File $AccountScript -Other -CodexDir $CodexHome
    $switchExit = $LASTEXITCODE
    if ($switchExit -eq 3) {
        Write-Error ("Codex usage limit on the live login '{0}' and no other stored login; nothing recorded. Exit 5: stop the run and relaunch after the usage window resets." -f $liveBefore) -ErrorAction Continue
        exit 5
    }
    if ($switchExit -ne 0) {
        Write-Error ("Codex usage limit on the live login '{0}' and the switch failed ({1}); nothing recorded. Exit 5: stop the run." -f $liveBefore, (($switchOut | ForEach-Object { "$_" }) -join " ")) -ErrorAction Continue
        exit 5
    }
    $Switched = (($switchOut | ForEach-Object { "$_" }) -join " ")
    if ($Switched -match "Live login: '([^']+)'") { $Switched = $Matches[1] } else { $Switched = "other" }
    Write-Host ("Codex usage limit on the live login '{0}'; switched the login to '{1}' and retrying." -f $liveBefore, $Switched)
    Invoke-CodexReview
    if (Test-UsageLimit) {
        Write-Error ("Codex usage limit on every stored login ('{0}' and '{1}'); nothing recorded. Exit 5: stop the run and relaunch after the usage window resets." -f $liveBefore, $Switched) -ErrorAction Continue
        exit 5
    }
}
$Elapsed = [int]((Get-Date) - $Started).TotalSeconds

# Token usage from the last turn.completed event; unknown when absent.
$Usage = @{ input = "unknown"; cached = "unknown"; output = "unknown"; reasoning = "unknown" }
if (Test-Path $EventsFile) {
    foreach ($line in Get-Content $EventsFile) {
        if ($line -notmatch '"type":"turn.completed"') { continue }
        try {
            $ev = $line | ConvertFrom-Json
            if ($ev.usage) {
                $Usage.input = $ev.usage.input_tokens
                $Usage.cached = $ev.usage.cached_input_tokens
                $Usage.output = $ev.usage.output_tokens
                $Usage.reasoning = $ev.usage.reasoning_output_tokens
            }
        } catch { }
    }
    Remove-Item $EventsFile -Force -ErrorAction SilentlyContinue
}

if ($CodexExit -ne 0) { Write-Error ("codex exited with {0} after {1} s{2}; no review recorded" -f $CodexExit, $Elapsed, $(if ($Switched -ne "") { " (after switching the login to '$Switched')" } else { "" })) -ErrorAction Continue; exit 4 }
if (-not (Test-Path $OutFile)) { Write-Error "no review written to $OutFile" -ErrorAction Continue; exit 4 }
$Verdict = Select-String -Path $OutFile -Pattern '^(APPROVE|REVISE)\s*$' | Select-Object -First 1
if (-not $Verdict) { Write-Error "verdict line not found in $OutFile; review kept for inspection, nothing recorded" -ErrorAction Continue; exit 4 }
$Word = $Verdict.Matches[0].Value.Trim()

# Records: the sha this round reviewed (the next round diffs from it) and the usage row.
$HeadSha | Set-Content -Path (Join-Path $OutDir "$Stem.sha") -Encoding ASCII
$UsageFile = Join-Path $OutDir "usage.csv"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
if (-not (Test-Path $UsageFile)) { [IO.File]::WriteAllText($UsageFile, "timestamp,review,round,model,effort,codex_version,head,prompt_chars,fallbacks,elapsed_s,input_tokens,cached_input_tokens,output_tokens,reasoning_output_tokens,verdict`n", $Utf8NoBom) }
# The stamp is built first: inside @( ), the comma binds tighter than +, so an inline concatenation
# would swallow the rest of the array into one space-joined string.
$Stamp = (Get-Date).ToUniversalTime().ToString("s") + "Z"
$Fields = @($Stamp, $Subject.Replace(",", " "), $Round, $Model, $Effort, $CodexVersion, $HeadSha.Substring(0, 7), $Prompt.Length, $FallbackText.Replace(",", ";"), $Elapsed, $Usage.input, $Usage.cached, $Usage.output, $Usage.reasoning, $Word)
$Row = $Fields -join ","
[IO.File]::AppendAllText($UsageFile, $Row + "`n", $Utf8NoBom)

Write-Host ("Verdict: {0} after {1} s, tokens in {2} (cached {3}) out {4} (reasoning {5}), written to {6}" -f $Word, $Elapsed, $Usage.input, $Usage.cached, $Usage.output, $Usage.reasoning, $OutFile)
if ($Word -eq "APPROVE") { exit 0 } else { exit 3 }
