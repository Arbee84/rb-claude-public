# Windows PowerShell 5.1. The ad-hoc review script of /rb-codex-review works in a repository that is not
# on the phase loop: in a throwaway git repository in TEMP with no config file of any kind, each
# mode (a range, a commit, uncommitted changes, a document, a plan task) runs with -DryRun, exits 0,
# names its mode and its default model and effort, calls no codex (a fake first on PATH logs any call)
# and writes nothing into the repository. Then diff mode runs for real against the fake, whose behavior
# an environment variable picks: a codex that fails after writing APPROVE exits 4, a silent codex exits 4
# without reusing a stale APPROVE from an earlier run, a review with no verdict line exits 4, and none of
# them records a new .sha; an APPROVE exits 0 and a REVISE exits 3, both recording the reviewed head.
# A second live run of a recorded round exits 1 before codex, and its dry run still builds (1.0.6).
# Nothing outside TEMP is written, and the real Codex CLI is never called.
$ErrorActionPreference = 'Stop'
# A fake codex stands in: codex-cli.ps1's proxy check (1.0.17) must not ask the real endpoint.
$env:RB_CODEX_PROXY_CHECK_URL = 'off'
$utf8 = New-Object Text.UTF8Encoding($false)
$target = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\codex-review.ps1'))
$count = 0
$priorPath = $env:PATH
$priorMode = $env:RB_FAKE_CODEX_MODE
function Write-Fixture([string] $Path, [string] $Text) { [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8) }
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Invoke-TestGit([string[]] $GitArgs) {
    $ErrorActionPreference = 'Continue'
    & git -C $repo -c user.name=Test -c user.email=test@example.com @GitArgs 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { throw ('git ' + ($GitArgs -join ' ') + ' failed') }
}
function Get-TestSha([string] $Ref, [switch] $Short) {
    $ErrorActionPreference = 'Continue'
    if ($Short) { $sha = & git -C $repo rev-parse --short $Ref 2>$null } else { $sha = & git -C $repo rev-parse $Ref 2>$null }
    if ($LASTEXITCODE -ne 0 -or -not $sha) { throw "cannot resolve $Ref" }
    return ([string] $sha).Trim()
}
function Status { return ((& git -C $repo status --porcelain --untracked-files=all) -join [char]10) }
function Run([string[]] $ScriptArgs, [switch] $Live) {
    # Continue: the script's Write-Error reaches this process as stderr, which is data here.
    $ErrorActionPreference = 'Continue'
    $extra = @('-DryRun')
    if ($Live) { $extra = @() }
    Push-Location -LiteralPath $repo
    try { $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $target @ScriptArgs @extra 2>&1) }
    finally { Pop-Location }
    $script:code = $LASTEXITCODE
    $script:lastOutput = ($output | ForEach-Object { [string] $_ }) -join [char]10
    # The child's error record wraps at its console width, and a long checkout path (a git worktree)
    # moves the break into the message itself: the Write-Error checks read the text with every run of
    # whitespace made one space.
    $script:flatOutput = $script:lastOutput -replace '\s+', ' '
}
function Get-ExecCount([string] $Mode) {
    if (-not (Test-Path -LiteralPath $calls)) { return 0 }
    return @(Get-Content -LiteralPath $calls | Where-Object { $_ -like ($Mode + ': exec *') }).Count
}
function Read-Sha {
    if (-not (Test-Path -LiteralPath $sha)) { return '' }
    return ([IO.File]::ReadAllText($sha)).Trim()
}
function Reset-Output { if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force } }

$work = Join-Path $env:TEMP ('rb-codex-review-adhoc-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $work 'repo'
$bin = Join-Path $work 'bin'
$calls = Join-Path $bin 'calls.txt'
foreach ($dir in @($repo, $bin, (Join-Path $repo 'docs'))) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
# The fake CLI: every call is logged; the mode decides what `exec` does, and any-call-fails fails every
# call, so a dry run that reached codex would show in the log. The arguments travel in an environment
# variable: `powershell -File` would bind the script's closing `-` (read the prompt from stdin) as a
# parameter name and fail before the fake ran.
Write-Fixture (Join-Path $bin 'codex.cmd') "@echo off`nset `"RB_FAKE_CODEX_ARGS=%*`"`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0fake-codex.ps1`"`nexit /b %ERRORLEVEL%`n"
Write-Fixture (Join-Path $bin 'fake-codex.ps1') @'
$mode = [string] $env:RB_FAKE_CODEX_MODE
$line = [string] $env:RB_FAKE_CODEX_ARGS
Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls.txt') -Value ($mode + ': ' + $line)
if ($mode -eq 'any-call-fails' -or $mode -eq '') { exit 9 }
if ($line.Trim() -eq '--version') { Write-Output 'codex-cli 0.0.0-fake'; exit 0 }
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'last-prompt.txt'), [Console]::In.ReadToEnd())
$out = ''
if ($line -match '--output-last-message\s+"([^"]+)"') { $out = $Matches[1] }
elseif ($line -match '--output-last-message\s+(\S+)') { $out = $Matches[1] }
switch ($mode) {
    'fail-approve' { [IO.File]::WriteAllText($out, "# Review`n`n## Verdict`nAPPROVE`n"); exit 1 }
    'silent' { exit 0 }
    'no-verdict' { [IO.File]::WriteAllText($out, "# Review`n`nFindings without a verdict line.`n"); exit 0 }
    'approve' { [IO.File]::WriteAllText($out, "# Review`n`n## Verdict`nAPPROVE`n"); exit 0 }
    'revise' { [IO.File]::WriteAllText($out, "# Review`n`n## Verdict`nREVISE`n"); exit 0 }
    default { exit 9 }
}
'@

try {
    $ErrorActionPreference = 'Continue'
    & git -C $repo init -q 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Write-Fixture (Join-Path $repo 'app.txt') "one`n"
    Write-Fixture (Join-Path $repo 'docs\plan.md') "# Plan`n`n## Global Constraints`n`n- Keep it small.`n`n### Task 1: Add a line`n`nAppend two to app.txt.`n"
    Invoke-TestGit @('add', '.')
    Invoke-TestGit @('commit', '-q', '-m', 'Start')
    Write-Fixture (Join-Path $repo 'app.txt') "one`ntwo`n"
    Invoke-TestGit @('commit', '-q', '-am', 'Add a line')
    Write-Fixture (Join-Path $repo 'app.txt') "one`ntwo`nthree`n"
    Write-Fixture (Join-Path $repo 'new.txt') "untracked`n"
    Assert (-not (Test-Path -LiteralPath (Join-Path $repo '.claude'))) 'the throwaway repository must have no .claude config'
    $env:PATH = $bin + ';' + $priorPath
    Assert ((Get-Command codex).Source -eq (Join-Path $bin 'codex.cmd')) 'the fake codex must come first on PATH'
    $before = Status

    $env:RB_FAKE_CODEX_MODE = 'any-call-fails'
    $cases = @(
        @{ Mode = 'diff'; Args = @('-Mode', 'diff', '-Base', 'HEAD~1'); Subject = 'diff '; Effort = 'high' },
        @{ Mode = 'commit'; Args = @('-Mode', 'commit', '-Commit', 'HEAD'); Subject = 'commit '; Effort = 'high' },
        @{ Mode = 'uncommitted'; Args = @('-Mode', 'uncommitted'); Subject = 'uncommitted changes'; Effort = 'high' },
        @{ Mode = 'plan'; Args = @('-Mode', 'plan', '-Plan', 'docs/plan.md'); Subject = 'plan plan'; Effort = 'xhigh' },
        @{ Mode = 'task'; Args = @('-Mode', 'task', '-Plan', 'docs/plan.md', '-Task', '1', '-Base', 'HEAD~1'); Subject = 'plan task 1'; Effort = 'high' }
    )
    foreach ($case in $cases) {
        Run $case.Args
        Assert ($code -eq 0) ("{0} mode must exit 0 without a config: {1} {2}" -f $case.Mode, $code, $lastOutput)
        Assert ($lastOutput.Contains(('mode {0},' -f $case.Mode))) ("{0} mode must name its mode: {1}" -f $case.Mode, $lastOutput)
        Assert ($lastOutput.Contains($case.Subject)) ("{0} mode must name its subject '{1}': {2}" -f $case.Mode, $case.Subject, $lastOutput)
        Assert ($lastOutput.Contains(('model gpt-6.2-astra, effort {0},' -f $case.Effort))) ("{0} mode must default to gpt-6.2-astra at {1}: {2}" -f $case.Mode, $case.Effort, $lastOutput)
        Write-Output ('PASS {0} mode dry run without a config' -f $case.Mode)
    }
    Assert (-not (Test-Path -LiteralPath $calls)) ('a dry run must not call codex: ' + ((Get-Content -LiteralPath $calls -ErrorAction SilentlyContinue) -join '; '))
    Assert ((Status) -eq $before) ('a dry run must write nothing into the repository: ' + (Status))

    # F2.1: a live diff review publishes a .sha only for a complete review, and a failed, silent or
    # verdictless codex exits 4 whatever the output file holds.
    $diffArgs = @('-Mode', 'diff', '-Base', 'HEAD~1')
    $outDir = Join-Path $repo 'docs\reviews\codex'
    $stem = 'diff-{0}-round-1' -f (Get-TestSha 'HEAD~1^{commit}' -Short)
    $review = Join-Path $outDir "$stem.md"
    $sha = Join-Path $outDir "$stem.sha"
    $baseSha = Get-TestSha 'HEAD~1'
    $headSha = Get-TestSha 'HEAD'

    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'fail-approve'
    Run $diffArgs -Live
    Assert ((Get-ExecCount 'fail-approve') -eq 1) ('the failing exec must reach the fake: ' + $lastOutput)
    Assert (-not $lastOutput.Contains('fake-codex.ps1')) "the fake itself must not error: $lastOutput"
    Assert ($code -eq 4 -and $flatOutput.Contains('codex exited with 1')) "a failed codex must exit 4 even after writing APPROVE: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $sha)) 'a failed codex must record no .sha even after writing APPROVE'
    Write-Output 'PASS a failed codex exits 4 and records no .sha despite its APPROVE'

    Reset-Output
    [IO.Directory]::CreateDirectory($outDir) | Out-Null
    Write-Fixture $review "# Review: an earlier run`n`n## Verdict`nAPPROVE`n"
    # An earlier failed run leaves a review and no .sha; a recorded round is refused instead (below).
    $env:RB_FAKE_CODEX_MODE = 'silent'
    Run $diffArgs -Live
    Assert ((Get-ExecCount 'silent') -eq 1) ('the silent exec must reach the fake: ' + $lastOutput)
    Assert ($code -eq 4 -and $flatOutput.Contains('no review written')) "a silent codex must exit 4 despite a stale APPROVE: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $review)) 'the stale APPROVE must be removed before codex runs'
    Assert (-not (Test-Path -LiteralPath $sha)) 'a silent codex must publish no .sha'
    Write-Output 'PASS a silent codex exits 4 without reusing a stale APPROVE'

    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'no-verdict'
    Run $diffArgs -Live
    Assert ((Get-ExecCount 'no-verdict') -eq 1) ('the verdictless exec must reach the fake: ' + $lastOutput)
    Assert ($code -eq 4 -and $flatOutput.Contains('verdict line not found')) "a review without a verdict must exit 4: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $sha)) 'a review without a verdict must record no .sha'
    Write-Output 'PASS a review without a verdict exits 4 and records no .sha'

    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'approve'
    Run $diffArgs -Live
    Assert ((Get-ExecCount 'approve') -eq 1) ('the approving exec must reach the fake: ' + $lastOutput)
    Assert ($code -eq 0 -and $lastOutput.Contains('Verdict: APPROVE')) "an APPROVE must exit 0: $code $lastOutput"
    Assert ((Read-Sha) -eq $headSha) ('an APPROVE must record the reviewed head in the .sha: ' + (Read-Sha))
    Write-Output 'PASS an APPROVE exits 0 and records the .sha'

    # 1.0.6: a recorded round is never run again. A second live run of round 1 is refused before codex
    # exec and leaves the review and its .sha as they were; its dry run still builds the prompt.
    $recorded = [IO.File]::ReadAllText($review)
    Run $diffArgs -Live
    # The child's error record wraps at its console width, which can split the long .sha path: unwrap it.
    $unwrapped = $lastOutput -replace '\n', ''
    Assert ($code -eq 1 -and $unwrapped.Contains('round 1 is already recorded') -and $unwrapped.Contains("$stem.sha")) "a recorded round must be refused: $code $lastOutput"
    Assert ((Get-ExecCount 'approve') -eq 1) ('a refused round must not reach codex exec: ' + $lastOutput)
    Assert ([IO.File]::ReadAllText($review) -ceq $recorded -and (Read-Sha) -eq $headSha) 'a refused round must leave its review and .sha as they were'
    Run $diffArgs
    Assert ($code -eq 0) "the dry run of a recorded round must still build its prompt: $code $lastOutput"
    Write-Output 'PASS a recorded round is refused before codex; its dry run still builds'

    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'revise'
    Run $diffArgs -Live
    Assert ((Get-ExecCount 'revise') -eq 1) ('the revising exec must reach the fake: ' + $lastOutput)
    Assert ($code -eq 3 -and $lastOutput.Contains('Verdict: REVISE')) "a REVISE must exit 3: $code $lastOutput"
    Assert ((Read-Sha) -eq $headSha) ('a REVISE must record the reviewed head in the .sha: ' + (Read-Sha))
    Write-Output 'PASS a REVISE exits 3 and records the .sha'

    # O2.1: round 2 finds round 1 in diff, commit and uncommitted mode, after a fix commit moved HEAD
    # (the uncommitted fixes stay uncommitted, so that round runs first).
    $prompt = Join-Path $bin 'last-prompt.txt'
    $modes = @(
        @{ Name = 'uncommitted'; Args = @('-Mode', 'uncommitted'); Stem = 'uncommitted-' + (Get-TestSha 'HEAD' -Short) },
        @{ Name = 'diff'; Args = @('-Mode', 'diff', '-Base', $baseSha); Stem = 'diff-' + (Get-TestSha $baseSha -Short) },
        @{ Name = 'commit'; Args = @('-Mode', 'commit', '-Commit', $headSha); Stem = 'commit-' + (Get-TestSha $headSha -Short) }
    )
    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'revise'
    foreach ($m in $modes) {
        Run $m.Args -Live
        Assert ($code -eq 3 -and (Test-Path -LiteralPath (Join-Path $outDir ($m.Stem + '-round-1.md')))) ("{0} round 1 must write {1}-round-1.md: {2} {3}" -f $m.Name, $m.Stem, $code, $lastOutput)
        Write-Fixture (Join-Path $outDir ($m.Stem + '-round-1-response.md')) ("| Id | Disposition | Detail |`n|---|---|---|`n| F1 | fixed | response for {0} |`n" -f $m.Name)
    }
    $env:RB_FAKE_CODEX_MODE = 'approve'
    foreach ($m in $modes) {
        if ($m.Name -eq 'diff') {
            Write-Fixture (Join-Path $repo 'fix.txt') "fixed`n"
            Invoke-TestGit @('add', '--', 'fix.txt')
            Invoke-TestGit @('commit', '-q', '-m', 'Fix', '--', 'fix.txt')
        }
        Run ($m.Args + @('-Round', '2')) -Live
        $text = [IO.File]::ReadAllText($prompt)
        Assert ($code -eq 0 -and (Test-Path -LiteralPath (Join-Path $outDir ($m.Stem + '-round-2.md')))) ("{0} round 2 must write {1}-round-2.md: {2} {3}" -f $m.Name, $m.Stem, $code, $lastOutput)
        Assert ($text.Contains('## Your previous review') -and $text.Contains(('response for {0} |' -f $m.Name))) ("{0} round 2 must carry round 1's review and its response" -f $m.Name)
        if ($m.Name -ne 'uncommitted') { Assert ($text.Contains('## Changes since your previous review') -and $text.Contains('+fixed')) ("{0} round 2 must carry the fix commit as the delta" -f $m.Name) }
    }
    Write-Output 'PASS round 2 finds round 1 in diff, commit and uncommitted mode'

    # O2.2: -OutDir may name a folder that does not exist yet.
    $newDir = Join-Path $repo 'docs\reviews\fresh'
    Assert (-not (Test-Path -LiteralPath $newDir)) 'the -OutDir folder must not exist before the run'
    Run @('-Mode', 'diff', '-Base', $baseSha, '-OutDir', 'docs/reviews/fresh')
    Assert ($code -eq 0 -and -not (Test-Path -LiteralPath $newDir)) "a dry run with a new -OutDir must exit 0 and create nothing: $code $lastOutput"
    Run @('-Mode', 'diff', '-Base', $baseSha, '-OutDir', 'docs/reviews/fresh') -Live
    Assert ($code -eq 0 -and (Test-Path -LiteralPath (Join-Path $newDir ('diff-{0}-round-1.md' -f (Get-TestSha $baseSha -Short))))) "a live run must create a new -OutDir: $code $lastOutput"
    Write-Output 'PASS -OutDir creates a folder that does not exist yet'
    Write-Output "PASS $count ad-hoc review assertions"
} finally {
    $env:PATH = $priorPath
    $env:RB_FAKE_CODEX_MODE = $priorMode
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
