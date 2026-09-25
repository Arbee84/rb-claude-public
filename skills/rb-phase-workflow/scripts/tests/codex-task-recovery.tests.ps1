# Windows PowerShell 5.1. Run the real runner with mocked Git and Codex in TEMP.
# No repository, real Git index, Codex session or user config is modified.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$source = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$count = 0
$priorFixture = $env:RB_TASK0_FIXTURE
$priorTemp = $env:TEMP
function Write-Fixture([string] $Path, [string] $Text) {
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8)
}
function Assert($Ok, [string] $Message) {
    if (-not $Ok) { throw $Message }
    $script:count++
}
function Run([string[]] $Extra = @()) {
    $output = @(& powershell @invocation @Extra 2>&1)
    $script:code = $LASTEXITCODE
    $script:lastOutput = $output -join [char]10
    if ($code -notin @(0, 1, 3)) { throw "Unexpected exit ${code}: $lastOutput" }
}
function Read-State { return ([IO.File]::ReadAllText((Join-Path $fixture 'git-state.json')) | ConvertFrom-Json) }
function Read-Calls { return @(Get-Content -LiteralPath (Join-Path $fixture 'calls.jsonl') | ForEach-Object { $_ | ConvertFrom-Json }) }
try {
    foreach ($scenario in @('implementation', 'invalid', 'fix', 'unscoped')) {
        $fixture = Join-Path $priorTemp ('rb-config-recovery-' + [guid]::NewGuid().ToString('N'))
        $root = Join-Path $fixture 'repo'
        [IO.Directory]::CreateDirectory((Join-Path $root '.claude')) | Out-Null
        [IO.Directory]::CreateDirectory((Join-Path $root 'reviews/plan')) | Out-Null
        $env:RB_TASK0_FIXTURE = $fixture
        $env:TEMP = $fixture
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'fixtures/recovery-git.ps1') -Destination (Join-Path $fixture 'mock-git.ps1')
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'fixtures/recovery-codex.ps1') -Destination (Join-Path $fixture 'mock-codex.ps1')
        Copy-Item -LiteralPath (Join-Path $source 'codex-result.schema.json') -Destination $fixture
        $runner = [IO.File]::ReadAllText((Join-Path $source 'codex-task.ps1'))
        $runner = $runner.Replace('$ErrorActionPreference = ''Stop''', '. (Join-Path $env:RB_TASK0_FIXTURE ''mock-git.ps1'')' + [char]10 + '$ErrorActionPreference = ''Stop''')
        $runner = [regex]::Replace($runner, '(?m)^    \$Codex = @\(Get-ChildItem .*$', '    $Codex = Join-Path $env:RB_TASK0_FIXTURE ''mock-codex.ps1''')
        $runner = $runner.Replace('"$env:USERPROFILE/.codex/sessions"', '(Join-Path $env:RB_TASK0_FIXTURE ''sessions'')')
        Write-Fixture (Join-Path $fixture 'runner.ps1') $runner
        Write-Fixture (Join-Path $fixture 'scenario.txt') $scenario
        $cfg = [ordered]@{
            reviews_dir = 'reviews'; verification_commands = @('exit 0'); suite_shape = 'Exit 0'
            text_rules = @('LF endings')
            codex = @{ model = 'gpt-6-astra'; effort = @{ implement = 'high' }; windows_sandbox = 'unelevated' }
        }
        $configPath = Join-Path $root '.claude/rb-phase-workflow.json'
        $originalConfig = ($cfg | ConvertTo-Json -Depth 20).Replace("`r`n", "`n")
        Write-Fixture $configPath $originalConfig
        Write-Fixture (Join-Path $fixture 'original-config.json') $originalConfig
        $plan = @'
## Shared interfaces
Use the project config.
## Global Constraints
Only edit task files.
### Task 1: Update config
**Files:**
- Modify: `.claude/rb-phase-workflow.json`

**Interfaces:**
None.
'@
        if ($scenario -eq 'unscoped') { $plan = $plan.Replace('.claude/rb-phase-workflow.json', 'other.txt') }
        Write-Fixture (Join-Path $root 'plan.md') $plan
        $review = @'
## Findings
| Id | Severity | Location | Finding | Evidence | Suggested fix |
|---|---|---|---|---|---|
| F1.1 | P1 | config | Update defaults | Old defaults | Change config |
'@
        Write-Fixture (Join-Path $root 'reviews/plan/task-01-round-1.md') $review
        $tracked = @{}
        foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
            $tracked[$file.FullName.Substring($root.Length + 1).Replace('\', '/')] = [IO.File]::ReadAllText($file.FullName)
        }
        $base = '1'.PadLeft(40, '0')
        $state = [ordered]@{ root = $root; head = $base; parent = ''; message = ''; tracked = $tracked; commits = @() }
        Write-Fixture (Join-Path $fixture 'git-state.json') ($state | ConvertTo-Json -Depth 20)
        $invocation = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $fixture 'runner.ps1'), '-Plan', 'plan.md', '-Task', '1', '-Base', $base)
        if ($scenario -eq 'implementation') { $invocation += @('-Context', '.claude/rb-phase-workflow.json') }
        $response = Join-Path $root 'reviews/plan/task-01-round-1-response.md'
        if ($scenario -eq 'fix') {
            $invocation += @('-Fix', 'reviews/plan/task-01-round-1.md')
            # Force publication to fail after the config-changing commit succeeds.
            [IO.Directory]::CreateDirectory($response) | Out-Null
        }
        Run
        $journal = @(Get-ChildItem -LiteralPath (Join-Path $fixture 'rb-codex') -Recurse -Filter jobs.json)[0].FullName
        $saved = [IO.File]::ReadAllText($journal) | ConvertFrom-Json
        Assert ($saved.resolved_config.codex.model -eq 'gpt-6-astra' -and $saved.config_text -ceq $originalConfig) 'journal must preserve original config and resolved defaults'
        $packetHash = (Get-FileHash -LiteralPath $saved.jobs[0].packet).Hash
        if ($scenario -eq 'unscoped') {
            Assert ($code -eq 3) 'unscoped fixture must interrupt'
            [IO.File]::AppendAllText($configPath, [char]10)
            Run @('-Resume')
            Assert ($code -eq 1 -and $lastOutput.Contains('config change is not recoverable')) 'unrelated config edit must be rejected'
            Assert (@(Read-Calls).Count -eq 1) 'unrelated config edit must not launch Codex'
            continue
        }
        if ($scenario -eq 'fix') {
            Assert ($code -eq 1 -and $saved.jobs[0].state -eq 'completed') 'response failure must retain completed config-changing job'
            Assert (@((Read-State).commits).Count -eq 1) 'config fix must already be committed'
            $sha = $saved.jobs[0].sha
            [IO.Directory]::Delete($response)
            # A subsequent unrelated edit cannot hide behind the authorized commit.
            $committedConfig = [IO.File]::ReadAllText($configPath)
            [IO.File]::AppendAllText($configPath, [char]10)
            Run @('-Resume')
            Assert ($code -eq 1 -and $lastOutput.Contains('config change is not recoverable')) 'post-commit config drift must fail'
            Write-Fixture $configPath $committedConfig
            Run @('-Resume')
            Assert ($code -eq 0) "response recovery must use original defaults: $lastOutput"
            Assert (@(Read-Calls).Count -eq 1 -and @((Read-State).commits).Count -eq 1) 'response recovery must reuse job and commit'
            Assert ([IO.File]::ReadAllText($response).Contains($sha)) 'response must attach saved commit sha'
            Assert (-not (Test-Path -LiteralPath ($response + '.part'))) 'response must be published atomically'
            Write-Fixture $response '# Truncated response'
            Run @('-Resume')
            Assert ($code -eq 0 -and [IO.File]::ReadAllText($response).Contains('| F1.1 | fixed |')) 'completed journal must republish missing disposition'
            Assert (@(Read-Calls).Count -eq 1 -and @((Read-State).commits).Count -eq 1) 'truncated response recovery must reuse completed job'
        } else {
            Assert ($code -eq 3) "config-editing implementation must interrupt: $lastOutput"
            $session = $saved.jobs[0].session
            # An authorized config edit does not permit changing other inputs/options.
            [IO.File]::AppendAllText((Join-Path $root 'plan.md'), [char]10)
            Run @('-Resume')
            Assert ($code -eq 1 -and $lastOutput.Contains('saved job inputs differ')) 'changed plan must still fail'
            Write-Fixture (Join-Path $root 'plan.md') $plan
            Run @('-Resume', '-Model', 'other-model')
            Assert ($code -eq 1 -and $lastOutput.Contains('saved job inputs differ')) 'changed explicit model must still fail'
            $beforeDryRun = [IO.File]::ReadAllText($journal)
            Run @('-Resume', '-DryRun')
            Assert ($code -eq 0 -and $lastOutput.Contains("'resume' '$session'")) 'dry resume must select exact saved session'
            Assert ([IO.File]::ReadAllText($journal) -ceq $beforeDryRun -and @(Read-Calls).Count -eq 1) 'dry resume must neither write journal nor call Codex'
            Run @('-Resume')
            Assert ($code -eq 0) "config-editing implementation must resume: $lastOutput"
            $calls = @(Read-Calls)
            Assert ($calls.Count -eq 2 -and $calls[1].resume -and $calls[1].session -eq $session) 'resume must use only interrupted session'
            Assert ($calls[1].packet.StartsWith($calls[0].packet.TrimEnd()) -and $calls[1].packet.Contains('## Resume note') -and $calls[1].packet.Contains('The previous attempt of this job ended with: interrupted')) 'resume must send the original packet and why the attempt stopped'
            Assert ($calls[1].args -contains 'gpt-6-astra' -and $calls[1].args -contains 'model_reasoning_effort="high"' -and $calls[1].args -contains 'windows.sandbox="unelevated"') 'resume must retain original model, effort and sandbox'
            Assert (@((Read-State).commits).Count -eq 1) 'resumed implementation must commit once'
        }
        $state = Read-State
        Assert (-not $state.commits[0].message.Contains('Co-Authored-By')) 'commit must carry no trailer'
        Assert ((Get-FileHash -LiteralPath $saved.jobs[0].packet).Hash -eq $packetHash) 'saved packet must stay immutable'
        Assert (-not (Test-Path -LiteralPath (Join-Path $root 'moved-reviews'))) 'recovery must keep original output path'
        $stage = [IO.File]::ReadAllText((Join-Path $root 'reviews/plan/task-01-stage.json')) | ConvertFrom-Json
        Assert ($stage.base -eq $base -and $stage.model -eq 'gpt-6-astra' -and $stage.session -eq '') 'recovered stage must keep original inputs and clear session'
        Write-Output "PASS $scenario"
    }
    Write-Output "PASS $count config recovery assertions"
} finally {
    $env:RB_TASK0_FIXTURE = $priorFixture
    $env:TEMP = $priorTemp
}
