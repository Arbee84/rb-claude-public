# Windows PowerShell 5.1. trail.ps1 (1.0.7), run through `powershell -File` from a folder outside any
# repository with -Root, the way the entry step runs it. A throwaway repository in TEMP holds a config,
# a spec with a status line, one plan with a committed progress.md, a handoff and a spec review record.
# The report names each of them, a repository without a config reports first-time setup, and every
# report ends with the NEXT line. Nothing outside TEMP is written.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$script = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\trail.ps1'))
$count = 0
function Write-Fixture([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8)
}
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Run([string] $Where, [string[]] $Arguments) {
    $ErrorActionPreference = 'Continue'
    Push-Location -LiteralPath $Where
    try { $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $script @Arguments 2>&1) }
    finally { Pop-Location }
    $script:code = $LASTEXITCODE
    $script:out = ($output | ForEach-Object { [string] $_ }) -join [char]10
}
function Invoke-RepoGit([string] $Repo, [string[]] $Arguments) {
    $ErrorActionPreference = 'Continue'
    & git -C $Repo @Arguments 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') failed in $Repo" }
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('rb-trail-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $work 'repo'
$bare = Join-Path $work 'bare'
$outside = Join-Path $work 'outside'
[IO.Directory]::CreateDirectory($outside) | Out-Null
try {
    Write-Fixture (Join-Path $repo '.claude/rb-phase-workflow.json') (([ordered]@{
        skill_version = '1.0.7'; product = 'demo'; spec = 'docs/specs/demo-design.md'
        plans_dir = 'docs/plans'; reviews_dir = 'docs/reviews/impl'; spec_reviews_dir = 'docs/reviews/spec'
        handoffs_dir = 'docs/handoffs'
    }) | ConvertTo-Json -Depth 3)
    Write-Fixture (Join-Path $repo 'docs/specs/demo-design.md') "# Demo: design`n`nStatus: revision 2, approved in round 3.`n"
    Write-Fixture (Join-Path $repo 'docs/plans/2026-01-01-phase-1.md') "# Phase 1`n"
    Write-Fixture (Join-Path $repo 'docs/plans/2026-02-01-phase-2.md') "# Phase 2`n"
    Write-Fixture (Join-Path $repo 'docs/reviews/impl/2026-02-01-phase-2/progress.md') "| Task | Subject |`n|---|---|`n| 1 | First task |`n"
    Write-Fixture (Join-Path $repo 'docs/handoffs/2026-01-15-phase-1-owner-handoff.md') "# Handoff`n"
    Write-Fixture (Join-Path $repo 'docs/reviews/spec/demo-design-round-3.md') "# Review`n"
    Invoke-RepoGit $repo @('init', '-q', '-b', 'main')
    Invoke-RepoGit $repo @('-c', 'user.name=t', '-c', 'user.email=t@example.invalid', 'add', '-A')
    Invoke-RepoGit $repo @('-c', 'user.name=t', '-c', 'user.email=t@example.invalid', 'commit', '-q', '-m', 'The trail')

    Run $outside @('-Root', $repo)
    Assert ($code -eq 0) "trail.ps1 exited $code`n$out"
    Assert ($out -match '== skill_version 1\.0\.7') "no skill_version line`n$out"
    Assert ($out -match '(?m)^2026-02-01-phase-2\.md$') "the plans listing misses the newest plan`n$out"
    Assert ($out -match "== newest plan's reviews \(docs/reviews/impl/2026-02-01-phase-2\)") "the newest plan's review folder is wrong`n$out"
    Assert ($out -match '(?m)^\| 1 \| First task \|$') "the committed progress row is missing`n$out"
    Assert ($out -match '(?m)^2026-01-15-phase-1-owner-handoff\.md$') "the handoffs listing is missing`n$out"
    Assert ($out -match '(?m)^Status: revision 2, approved in round 3\.$') "the spec status line is missing`n$out"
    Assert ($out -match '(?m)^demo-design-round-3\.md$') "the spec reviews listing is missing`n$out"
    Assert ($out -match 'The trail') "the last commits are missing`n$out"
    Assert (($out -split "`n")[-1] -match "^NEXT: .*'Next step:'") "the report does not end with the NEXT line`n$out"
    Assert (-not (Test-Path (Join-Path $outside '*'))) "trail.ps1 wrote into the caller's folder"

    # An uncommitted progress.md is not the trail: only HEAD counts.
    Write-Fixture (Join-Path $repo 'docs/reviews/impl/2026-02-01-phase-2/progress.md') "| Task | Subject |`n|---|---|`n| 1 | First task |`n| 2 | Pending row |`n"
    Run $outside @('-Root', $repo)
    Assert ($out -notmatch 'Pending row') "an uncommitted progress row was reported`n$out"

    # A newer plan that has not run yet: no committed progress.md, and the report still completes.
    Write-Fixture (Join-Path $repo 'docs/plans/2026-03-01-phase-3.md') "# Phase 3`n"
    Invoke-RepoGit $repo @('-c', 'user.name=t', '-c', 'user.email=t@example.invalid', 'add', 'docs/plans/2026-03-01-phase-3.md')
    Invoke-RepoGit $repo @('-c', 'user.name=t', '-c', 'user.email=t@example.invalid', 'commit', '-q', '-m', 'Plan phase 3')
    Run $outside @('-Root', $repo)
    Assert ($code -eq 0) "trail.ps1 exited $code on a plan without a committed progress.md`n$out"
    Assert ($out -match "== committed progress\.md \(docs/reviews/impl/2026-03-01-phase-3/progress\.md\)`n\(not committed\)") "a plan without a committed progress.md is not reported as not committed`n$out"
    Assert (($out -split "`n")[-1] -match "^NEXT: .*'Next step:'") "the report stops before the NEXT line on a plan without a committed progress.md`n$out"

    # No config: first-time setup, and still the NEXT line.
    [IO.Directory]::CreateDirectory($bare) | Out-Null
    Invoke-RepoGit $bare @('init', '-q', '-b', 'main')
    Run $outside @('-Root', $bare)
    Assert ($code -eq 0) "trail.ps1 exited $code without a config`n$out"
    Assert ($out -match 'first-time setup') "a repository without a config does not report first-time setup`n$out"
    Assert (($out -split "`n")[-1] -match "^NEXT: .*'Next step:'") "the no-config report does not end with the NEXT line`n$out"
}
finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Output "PASS $count trail assertions"
