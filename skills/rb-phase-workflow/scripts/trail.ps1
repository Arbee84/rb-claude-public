# Prints the paper trail the entry step routes on, small facts only, and ends with the instruction to
# announce the next step before anything else (1.0.7).
#   powershell -NoProfile -ExecutionPolicy Bypass -File trail.ps1 [-Root <repository>] [-Config <path>]
# -Root defaults to the git root of the current directory; a relative -Config resolves against it.
# It reads: the config's plans_dir, the newest plan's review folder and its committed progress.md,
# handoffs_dir, the spec's status line, spec_reviews_dir and the last commits. It writes nothing.
param(
    [string] $Root,
    [string] $Config = ".claude/rb-phase-workflow.json"
)
$ErrorActionPreference = "Stop"

if (-not $Root) { $Root = (git rev-parse --show-toplevel).Trim() }
$Root = $Root.Replace('\', '/')
if (-not [IO.Path]::IsPathRooted($Config)) { $Config = Join-Path $Root $Config }
if (-not (Test-Path -LiteralPath $Config)) {
    Write-Output "no config at ${Config}: first-time setup"
    Write-Output "NEXT: write one line starting 'Next step:' naming first-time setup, as a message of its own, before any other tool call."
    exit 0
}
$cfg = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json

function Listing([string] $Label, [string] $Rel) {
    Write-Output "== $Label ($Rel)"
    if (-not $Rel) { Write-Output "(not set)"; return }
    $dir = Join-Path $Root $Rel
    if (-not (Test-Path -LiteralPath $dir)) { Write-Output "(absent)"; return }
    $names = @(Get-ChildItem -LiteralPath $dir -Force | Sort-Object Name | ForEach-Object { if ($_.PSIsContainer) { $_.Name + '/' } else { $_.Name } })
    if ($names.Count -eq 0) { Write-Output "(empty)" } else { $names | ForEach-Object { Write-Output $_ } }
}

Write-Output "== root $Root"
Write-Output ("== skill_version {0}" -f $cfg.skill_version)
Listing "plans" $cfg.plans_dir

$newest = $null
if ($cfg.plans_dir -and (Test-Path -LiteralPath (Join-Path $Root $cfg.plans_dir))) {
    $newest = Get-ChildItem -LiteralPath (Join-Path $Root $cfg.plans_dir) -Filter *.md -File | Sort-Object Name | Select-Object -Last 1
}
if ($newest) {
    $slug = [IO.Path]::GetFileNameWithoutExtension($newest.Name)
    $reviewRel = "{0}/{1}" -f $cfg.reviews_dir.TrimEnd('/'), $slug
    Listing "newest plan's reviews" $reviewRel
    Write-Output "== committed progress.md ($reviewRel/progress.md)"
    # A plan that has not run yet has no committed progress.md. Windows PowerShell turns git's stderr
    # into a terminating error under "Stop", so this one call runs under "Continue".
    $ErrorActionPreference = "Continue"
    $progress = & git -C $Root show ("HEAD:{0}/progress.md" -f $reviewRel) 2>$null
    $shown = $LASTEXITCODE -eq 0
    $ErrorActionPreference = "Stop"
    if ($shown) { $progress | ForEach-Object { Write-Output $_ } } else { Write-Output "(not committed)" }
} else {
    Write-Output "== newest plan's reviews"
    Write-Output "(no plan)"
}

Listing "handoffs" $cfg.handoffs_dir

Write-Output ("== spec ({0})" -f $cfg.spec)
$specPath = if ($cfg.spec) { Join-Path $Root $cfg.spec } else { $null }
if ($specPath -and (Test-Path -LiteralPath $specPath)) {
    $status = @(Get-Content -LiteralPath $specPath -TotalCount 40 | Where-Object { $_ -match '^Status:' } | Select-Object -First 1)
    if ($status.Count) { Write-Output $status[0] } else { Write-Output "(no status line)" }
} else {
    Write-Output "(absent)"
}
Listing "spec reviews" $cfg.spec_reviews_dir

Write-Output "== last commits"
& git -C $Root log --oneline -10 | ForEach-Object { Write-Output $_ }

Write-Output ""
Write-Output "NEXT: decide the step from the routing table, then write one line starting 'Next step:' naming the phase, the step and the reason, as a message of its own, before any other tool call."
