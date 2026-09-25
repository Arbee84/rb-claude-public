# Windows PowerShell 5.1. The three scripts' -Root (1.0.6), asserted through `powershell -File` the way
# the workflows launch them. Run from a folder outside any repository, each script works on the
# repository -Root names and resolves a relative -Config, -Out or -Plan against it; without -Root it
# still takes the git root of the current directory, as before. A relative plan or spec that exists only
# in the caller's folder is never read from there: under -Root it is missing, and the harness says so;
# an absolute one is used as given. A throwaway repository in TEMP holds
# the config, the spec and a one-task plan; a stand-in codex.exe in a throwaway VS Code extension folder
# lets the runner's -DryRun find Codex, which no step calls. Nothing outside TEMP is written.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$scripts = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$count = 0
$priorProfile = $env:USERPROFILE
function Write-Fixture([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8)
}
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Run([string] $Where, [string] $Script, [string[]] $Arguments) {
    # Continue: a script's Write-Error reaches this process as stderr, which is data here.
    $ErrorActionPreference = 'Continue'
    Push-Location -LiteralPath $Where
    try { $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scripts $Script) @Arguments 2>&1) }
    finally { Pop-Location }
    $script:code = $LASTEXITCODE
    $script:lastOutput = ($output | ForEach-Object { [string] $_ }) -join [char]10
}

$work = Join-Path ([IO.Path]::GetTempPath()) ('rb-script-root-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $work 'repo'
$outside = Join-Path $work 'outside'
[IO.Directory]::CreateDirectory($outside) | Out-Null
Write-Fixture (Join-Path $repo '.claude/rb-phase-workflow.json') (([ordered]@{
    product = 'demo'; description = 'a throwaway repository'; spec = 'design.md'
    reviews_dir = 'reviews/impl'; spec_reviews_dir = 'reviews/spec'
    verification_commands = @('exit 0'); suite_shape = 'Exit 0'; text_rules = @('LF endings')
    python_root = 'tools'; python_allow = @(); python = 'python'; exclude = @()
    codex = [ordered]@{ model = 'gpt-6-astra'; sol_model = 'gpt-6-sol'; windows_sandbox = 'unelevated'; effort = [ordered]@{ spec = 'high'; spec_recheck = 'high'; task = 'high'; implement = 'medium' } }
}) | ConvertTo-Json -Depth 5)
Write-Fixture (Join-Path $repo 'design.md') "# Design`n`nOne component.`n"
# Built line by line: this file's text sits in a plan, where a heading at the start of a line would end
# the task for the plan scout.
Write-Fixture (Join-Path $repo 'plan.md') (@(
    '## Shared interfaces', 'None.', '## Global Constraints', 'Only edit task files.',
    '### Task 1: Write the note', '**Files:**', '- Create: `notes/one.md`',
    '', '**Interfaces:**', 'None.', '- [ ] **Step 1: Write it**', 'One line.'
) -join "`n")

try {
    $ErrorActionPreference = 'Continue'
    & git -C $repo init -q 2>&1 | Out-Null
    & git -C $repo add -A 2>&1 | Out-Null
    & git -C $repo -c user.name=Test -c user.email=test@example.com commit -q -m 'Add the fixture' 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Assert ($LASTEXITCODE -eq 0) 'the throwaway repository must take its first commit'
    $base = (& git -C $repo rev-parse HEAD).Trim()
    $top = [IO.Path]::GetFullPath((& git -C $repo rev-parse --show-toplevel).Trim())
    $ErrorActionPreference = 'Continue'
    & git -C $outside rev-parse --show-toplevel 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Assert ($LASTEXITCODE -ne 0) 'the outside folder must be in no git repository'
    $relConfig = '.claude/rb-phase-workflow.json'

    # The harness: -Root and a relative -Config from outside; without -Root, the current directory decides.
    Run $outside 'codex-review.ps1' @('-Root', $repo, '-Config', $relConfig, '-SpecReview', '-DryRun')
    Assert ($code -eq 0 -and $lastOutput.Contains('Codex review: spec design round 1, model gpt-6-astra, effort high')) "-Root must review the named repository from outside it: $code $lastOutput"
    Run $outside 'codex-review.ps1' @('-Root', $repo, '-Config', $relConfig, '-SpecReview', '-PromptOnly', 'prompt.md')
    Assert ($code -eq 0 -and (Test-Path -LiteralPath (Join-Path $repo 'prompt.md')) -and -not (Test-Path -LiteralPath (Join-Path $outside 'prompt.md'))) "a relative -PromptOnly must land under -Root: $code $lastOutput"
    Run $outside 'codex-review.ps1' @('-Config', (Join-Path $repo $relConfig), '-SpecReview', '-DryRun')
    Assert ($code -eq 1 -and $lastOutput.Contains('not inside a git repository')) "without -Root, outside any repository must exit 1: $code $lastOutput"
    Run $repo 'codex-review.ps1' @('-SpecReview', '-DryRun')
    Assert ($code -eq 0) "without -Root, inside the repository must work as before: $code $lastOutput"
    # A document only in the caller's folder (the decoy) is missing under -Root: never read from there.
    Write-Fixture (Join-Path $outside 'decoy.md') "# Decoy`n`nNot this repository's document.`n"
    Run $outside 'codex-review.ps1' @('-Root', $repo, '-Config', $relConfig, '-SpecReview', '-Spec', 'decoy.md', '-DryRun')
    Assert ($code -eq 1 -and $lastOutput.Contains('no spec at') -and $lastOutput.Contains('decoy.md')) "a relative spec must be read under -Root only: $code $lastOutput"
    Run $outside 'codex-review.ps1' @('-Root', $repo, '-Config', $relConfig, '-Plan', 'decoy.md', '-Task', '1', '-Base', $base, '-DryRun')
    Assert ($code -eq 1 -and $lastOutput.Contains('no plan at') -and $lastOutput.Contains('decoy.md')) "a relative plan must be read under -Root only: $code $lastOutput"
    Run $outside 'codex-review.ps1' @('-Root', $repo, '-Config', $relConfig, '-SpecReview', '-Spec', (Join-Path $outside 'decoy.md'), '-DryRun')
    Assert ($code -eq 0 -and $lastOutput.Contains('Codex review: spec decoy round 1')) "an absolute spec must be used as given: $code $lastOutput"
    Write-Output 'PASS codex-review.ps1 -Root'

    # The profile check: the report lands under -Root, the relative -Config read from it.
    Run $outside 'profile-check.ps1' @('-Root', $repo, '-Config', $relConfig, '-Base', $base, '-Out', 'reviews/impl/task-01-profile.md')
    Assert ($code -eq 0 -and (Test-Path -LiteralPath (Join-Path $repo 'reviews/impl/task-01-profile.md'))) "-Root must check the named repository and write -Out under it: $code $lastOutput"
    Run $outside 'profile-check.ps1' @('-Config', (Join-Path $repo $relConfig), '-Base', $base)
    Assert ($code -eq 2 -and $lastOutput.Contains('not inside a git repository')) "without -Root, outside any repository must exit 2: $code $lastOutput"
    Run $repo 'profile-check.ps1' @('-Base', $base)
    Assert ($code -eq 0) "without -Root, inside the repository must work as before: $code $lastOutput"
    Write-Output 'PASS profile-check.ps1 -Root'

    # The runner: -DryRun prints the packet and the codex command; Codex works in -Root, on the sol tier.
    $extension = Join-Path $work '.vscode/extensions/openai.chatgpt-0.0.0/bin/windows-x86_64'
    [IO.Directory]::CreateDirectory($extension) | Out-Null
    Write-Fixture (Join-Path $extension 'codex.exe') ''
    $env:USERPROFILE = $work
    Run $outside 'codex-task.ps1' @('-Root', $repo, '-Plan', 'plan.md', '-Task', '1', '-Base', $base, '-DryRun')
    Assert ($code -eq 0) "-Root must dry-run the named repository from outside it: $code $lastOutput"
    Assert ($lastOutput.Contains("Work only in the repository at the working directory: $top.") -and $lastOutput.Contains("'--cd' '$top'")) "the packet and the command must name -Root: $lastOutput"
    Assert ($lastOutput.Contains('codex-task: task 01, model gpt-6-sol, effort medium')) "the runner must implement on codex.sol_model: $lastOutput"
    Run $outside 'codex-task.ps1' @('-Plan', (Join-Path $repo 'plan.md'), '-Task', '1', '-Base', $base, '-DryRun')
    Assert ($code -eq 1 -and $lastOutput.Contains('not in a git repository')) "without -Root, outside any repository must fail: $code $lastOutput"
    Run $repo 'codex-task.ps1' @('-Plan', 'plan.md', '-Task', '1', '-Base', $base, '-DryRun')
    Assert ($code -eq 0 -and $lastOutput.Contains("'--cd' '$top'")) "without -Root, inside the repository must work as before: $code $lastOutput"
    Write-Output 'PASS codex-task.ps1 -Root'
    Write-Output "PASS $count script root assertions"
} finally {
    $env:USERPROFILE = $priorProfile
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
