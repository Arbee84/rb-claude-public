# Windows PowerShell 5.1. The review harness's documented process exit codes, asserted through
# `powershell -File` the way both workflows launch it: 4 when Codex fails, writes nothing or writes no
# verdict, 2 when no codex exists, 0 for an APPROVE; and -DryRun and -PromptOnly exit 0 without invoking
# Codex at all, even when every invocation would fail or no codex exists. A fake `codex.cmd` first on PATH stands in for the
# CLI, and a throwaway git repository in TEMP holds the config and the spec. Nothing outside TEMP is
# written, and the real Codex CLI is never called.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$harness = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\codex-review.ps1'))
$count = 0
$priorPath = $env:PATH
$priorProfile = $env:USERPROFILE
$priorMode = $env:RB_FAKE_CODEX_MODE
$priorCodexHome = $env:CODEX_HOME
function Write-Fixture([string] $Path, [string] $Text) { [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8) }
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Run([string[]] $Extra = @()) {
    # Continue: the harness's Write-Error reaches this process as stderr, which is data here.
    $ErrorActionPreference = 'Continue'
    Push-Location -LiteralPath $repo
    try { $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $harness -SpecReview -Config $config @Extra 2>&1) }
    finally { Pop-Location }
    $script:code = $LASTEXITCODE
    $script:lastOutput = ($output | ForEach-Object { [string] $_ }) -join [char]10
}
function B64Url([string] $Text) { return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text)).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
function Auth([string] $Email) {
    # An unsigned test JWT, as codex-account.tests.ps1 builds them, plus a plain field the fake reads.
    $claims = '{"email":"' + $Email + '","https://api.openai.com/auth":{"chatgpt_plan_type":"plus"}}'
    $jwt = (B64Url '{"alg":"none","typ":"JWT"}') + '.' + (B64Url $claims) + '.'
    return '{"tokens":{"id_token":"' + $jwt + '","refresh_token":"tok-' + $Email + '"},"fake_email":"' + $Email + '"}'
}
# Write-Error wraps at the console width, so an assertion on a message reads it with one space per run of whitespace.
function Flat { return ($script:lastOutput -replace '\s+', ' ') }
function Exec-Calls { return @(Read-Calls | Where-Object { $_ -like '*: exec *' }).Count }
function Read-Calls {
    $path = Join-Path $bin 'calls.txt'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path)
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('rb-codex-review-exit-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $work 'repo'
$bin = Join-Path $work 'bin'
$config = Join-Path $work 'rb-phase-workflow.json'
$review = Join-Path $repo 'reviews\spec\design-round-1.md'
foreach ($dir in @($repo, $bin)) { [IO.Directory]::CreateDirectory($dir) | Out-Null }

# The fake CLI: every call is logged; the mode decides what `exec` does.
# The arguments travel in an environment variable: `powershell -File` would bind the harness's closing
# `-` (read the prompt from stdin) as a parameter name and fail before the fake ran.
Write-Fixture (Join-Path $bin 'codex.cmd') "@echo off`nset `"RB_FAKE_CODEX_ARGS=%*`"`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0fake-codex.ps1`"`nexit /b %ERRORLEVEL%`n"
Write-Fixture (Join-Path $bin 'fake-codex.ps1') @'
$mode = $env:RB_FAKE_CODEX_MODE
$line = [string] $env:RB_FAKE_CODEX_ARGS
Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls.txt') -Value ($mode + ': ' + $line)
if ($mode -eq 'any-call-fails') { exit 9 }
if ($line.Trim() -eq '--version') { Write-Output 'codex-cli 0.0.0-fake'; exit 0 }
$null = [Console]::In.ReadToEnd()
$out = ''
if ($line -match '--output-last-message\s+"?([^"\s]+)') { $out = $Matches[1] }
switch ($mode) {
    'fail' { exit 1 }
    'silent' { exit 0 }
    'no-verdict' { [IO.File]::WriteAllText($out, "# Review`n`nFindings without a verdict line.`n"); exit 0 }
    'approve' { [IO.File]::WriteAllText($out, "# Review`n`n## Verdict`nAPPROVE`n"); exit 0 }
    'usage-limit' {
        # The limit is on alpha: the beta login reviews. The live login is read the way Codex reads it.
        $codexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
        if ([IO.File]::ReadAllText((Join-Path $codexHome 'auth.json')) -match 'fake_email":"beta') { [IO.File]::WriteAllText($out, "# Review`n`n## Verdict`nAPPROVE`n"); exit 0 }
        Write-Output '{"type":"error","message":"usage_limit_exceeded"}'; exit 1
    }
    'usage-limit-always' { Write-Output '{"type":"error","message":"usage_limit_exceeded"}'; exit 1 }
    default { exit 9 }
}
'@
Write-Fixture $config (([ordered]@{
    product = 'demo'; description = 'a throwaway repository'; reviews_dir = 'reviews/impl'; spec_reviews_dir = 'reviews/spec'
    spec = 'design.md'; codex = [ordered]@{ model = 'gpt-6-astra'; windows_sandbox = 'unelevated'; effort = @{ spec = 'high'; spec_recheck = 'high' } }
}) | ConvertTo-Json -Depth 5)
Write-Fixture (Join-Path $repo 'design.md') "# Design`n`nOne component.`n"

try {
    $gitDir = Split-Path -Parent (Get-Command git).Source
    $ErrorActionPreference = 'Continue'
    & git -C $repo init -q 2>&1 | Out-Null
    & git -C $repo add design.md 2>&1 | Out-Null
    & git -C $repo -c user.name=Test -c user.email=test@example.com commit -q -m 'Add the design' 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Assert ($LASTEXITCODE -eq 0) 'the throwaway repository must take its first commit'
    $env:PATH = $bin + ';' + $priorPath
    Assert ((Get-Command codex).Source -eq (Join-Path $bin 'codex.cmd')) 'the fake codex must come first on PATH'

    # F1.2: every incomplete review exits 4, the code the workflows' account switch is keyed to.
    $env:RB_FAKE_CODEX_MODE = 'fail'
    Run
    Assert ($code -eq 4 -and $lastOutput.Contains('codex exited with 1')) "a failing codex must exit 4: $code $lastOutput"
    Assert (@(Read-Calls | Where-Object { $_ -like 'fail: exec *' }).Count -eq 1) 'the failing exec must have reached the fake'
    Assert (-not $lastOutput.Contains('fake-codex.ps1')) "the fake itself must not error: $lastOutput"
    $env:RB_FAKE_CODEX_MODE = 'silent'
    Run
    Assert ($code -eq 4 -and $lastOutput.Contains('no review written')) "a codex that writes nothing must exit 4: $code $lastOutput"
    $env:RB_FAKE_CODEX_MODE = 'no-verdict'
    Run
    Assert ($code -eq 4 -and $lastOutput.Contains('verdict line not found')) "a review without a verdict must exit 4: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath ($review -replace '\.md$', '.sha'))) 'an incomplete review must record no .sha'
    $env:RB_FAKE_CODEX_MODE = 'approve'
    Run
    Assert ($code -eq 0 -and (Test-Path -LiteralPath ($review -replace '\.md$', '.sha'))) "an APPROVE must exit 0 and record the .sha: $code $lastOutput"
    Write-Output 'PASS incomplete reviews exit 4'

    # 1.0.6: a recorded round is never run again. The .sha the APPROVE wrote refuses a second live run
    # before codex exec and leaves the review as it was; the prompt modes below still build it.
    $recorded = [IO.File]::ReadAllText($review)
    $execs = @(Read-Calls | Where-Object { $_ -like '*: exec *' }).Count
    Run
    Assert ($code -eq 1 -and $lastOutput.Contains('round 1 is already recorded') -and $lastOutput.Contains('design-round-1.sha')) "a recorded round must be refused: $code $lastOutput"
    Assert (@(Read-Calls | Where-Object { $_ -like '*: exec *' }).Count -eq $execs) 'a refused round must not reach codex exec'
    Assert ([IO.File]::ReadAllText($review) -ceq $recorded) 'a refused round must leave the recorded review as it was'
    Write-Output 'PASS a recorded round is refused before codex'

    # F1.1: the prompt-building modes invoke nothing, not even `codex --version`.
    $env:RB_FAKE_CODEX_MODE = 'any-call-fails'
    $before = @(Read-Calls).Count
    Run @('-DryRun')
    Assert ($code -eq 0 -and $lastOutput.Contains('codex dry-run')) "-DryRun must exit 0 without Codex: $code $lastOutput"
    $prompt = Join-Path $work 'prompt.md'
    Run @('-PromptOnly', $prompt)
    Assert ($code -eq 0 -and (Test-Path -LiteralPath $prompt)) "-PromptOnly must write the prompt and exit 0: $code $lastOutput"
    Assert (@(Read-Calls).Count -eq $before) ('the prompt-building modes must not invoke codex: ' + (@(Read-Calls) -join '; '))
    Write-Output 'PASS prompt modes invoke no codex'

    # 1.0.8: a usage limit switches the login through codex-account.ps1 -Other and retries once; a
    # limit on the other login too, or no other stored login, exits 5 and records nothing. The Codex
    # home is a throwaway folder named by CODEX_HOME, the way Codex itself resolves it.
    $codexHome = Join-Path $work '.codex'
    [IO.Directory]::CreateDirectory($codexHome) | Out-Null
    Write-Fixture (Join-Path $codexHome 'auth.alpha.backup.json') (Auth 'alpha@example.com')
    Write-Fixture (Join-Path $codexHome 'auth.beta.backup.json') (Auth 'beta@example.com')
    Write-Fixture (Join-Path $codexHome 'auth.json') (Auth 'alpha@example.com')
    $env:CODEX_HOME = $codexHome
    $sha = $review -replace '\.md$', '.sha'
    Remove-Item -LiteralPath $sha -Force
    $env:RB_FAKE_CODEX_MODE = 'usage-limit'
    $execs = Exec-Calls
    Run
    Assert ($code -eq 0 -and (Flat).Contains("switched the login to 'beta'")) "a usage limit must switch the login and retry: $code $lastOutput"
    Assert ((Exec-Calls) -eq $execs + 2) 'the switch must be followed by exactly one retry'
    Assert (([IO.File]::ReadAllText((Join-Path $codexHome 'auth.json'))) -match 'fake_email":"beta') 'the beta login must be live after the switch'
    Assert (Test-Path -LiteralPath $sha) 'the retried review must be recorded'
    Write-Output 'PASS a usage limit switches the login and retries'

    Remove-Item -LiteralPath $sha -Force
    $env:RB_FAKE_CODEX_MODE = 'usage-limit-always'
    $execs = Exec-Calls
    Run
    Assert ($code -eq 5 -and (Flat).Contains('usage limit on every stored login')) "a limit on every login must exit 5: $code $lastOutput"
    Assert ((Exec-Calls) -eq $execs + 2) 'a limit on every login must stop after one retry'
    Assert (-not (Test-Path -LiteralPath $sha)) 'exit 5 must record nothing'
    # The retry switched back to alpha; with beta's backup gone there is no other login to try.
    Assert (([IO.File]::ReadAllText((Join-Path $codexHome 'auth.json'))) -match 'fake_email":"alpha') 'the retry must have switched to the other login'
    Remove-Item -LiteralPath (Join-Path $codexHome 'auth.beta.backup.json') -Force
    $execs = Exec-Calls
    Run
    Assert ($code -eq 5 -and (Flat).Contains('no other stored login')) "a limit with one stored login must exit 5: $code $lastOutput"
    Assert ((Exec-Calls) -eq $execs + 1) 'with no other login there is no retry'
    Assert (-not (Test-Path -LiteralPath $sha)) 'exit 5 with one login must record nothing'
    Write-Output 'PASS a limit on every login exits 5 without a record'
    Remove-Item Env:CODEX_HOME

    # F1.2: no codex on PATH and none in the VS Code extension folder exits 2.
    $env:PATH = $gitDir + ';' + (Join-Path $env:SystemRoot 'System32') + ';' + (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0')
    $env:USERPROFILE = $work
    Assert (-not (Get-Command codex -ErrorAction SilentlyContinue)) 'the stripped PATH must hold no codex'
    Run
    Assert ($code -eq 2 -and $lastOutput.Contains('codex.exe not found')) "a missing codex must exit 2: $code $lastOutput"
    Write-Output 'PASS missing codex exits 2'
    Remove-Item -LiteralPath $prompt -Force
    Run @('-PromptOnly', $prompt)
    Assert ($code -eq 0 -and (Test-Path -LiteralPath $prompt)) "-PromptOnly must not need codex: $code $lastOutput"
    Run @('-DryRun')
    Assert ($code -eq 0) "-DryRun must not need codex: $code $lastOutput"
    Write-Output 'PASS prompt modes need no codex'
    Write-Output "PASS $count review harness exit assertions"
} finally {
    $env:PATH = $priorPath
    $env:USERPROFILE = $priorProfile
    $env:RB_FAKE_CODEX_MODE = $priorMode
    if ($null -eq $priorCodexHome) { Remove-Item Env:CODEX_HOME -ErrorAction SilentlyContinue } else { $env:CODEX_HOME = $priorCodexHome }
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
