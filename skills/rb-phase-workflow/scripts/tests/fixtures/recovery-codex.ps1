# Test double: never invokes Codex or Git.
$cli = @($args)
$packet = ($input | Out-String)
$root = $cli[[array]::IndexOf($cli, '--cd') + 1]
$resultPath = $cli[[array]::IndexOf($cli, '--output-last-message') + 1]
$resumed = $cli -contains 'resume'
$session = if ($resumed) { $cli[[array]::IndexOf($cli, 'resume') + 1] } else { [guid]::NewGuid().ToString() }
$id = [regex]::Match($packet, 'Address only ([A-Za-z0-9.-]+);').Groups[1].Value
$call = [ordered]@{ session = $session; resume = $resumed; args = $cli; packet = $packet }
[IO.File]::AppendAllText((Join-Path $env:RB_TASK0_FIXTURE 'calls.jsonl'), ($call | ConvertTo-Json -Compress) + [char]10)
Write-Output (@{ type = 'thread.started'; thread_id = $session } | ConvertTo-Json -Compress)
$rollouts = Join-Path $env:RB_TASK0_FIXTURE 'sessions'
[IO.Directory]::CreateDirectory($rollouts) | Out-Null
[IO.File]::WriteAllText((Join-Path $rollouts ('rollout-test-' + $session + '.jsonl')), '{"type":"turn_context","payload":{"model":"gpt-6-astra","effort":"high"}}')
$behaviorPath = Join-Path $env:RB_TASK0_FIXTURE 'behavior.json'
if (Test-Path -LiteralPath $behaviorPath) {
    # codex-task-behavior.tests.ps1: one scripted step per call, in call order.
    $steps = @([IO.File]::ReadAllText($behaviorPath) | ConvertFrom-Json | ForEach-Object { $_ })
    $step = $steps[@(Get-Content -LiteralPath (Join-Path $env:RB_TASK0_FIXTURE 'calls.jsonl')).Count - 1]
    foreach ($w in @($step.write | Where-Object { $_ })) {
        $file = Join-Path $root $w.path
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file)) | Out-Null
        [IO.File]::WriteAllText($file, $w.text)
    }
    # ConvertFrom-Json gives $null for an empty array in Windows PowerShell 5.1; drop it.
    $list = { param($Value) , @($Value | Where-Object { $null -ne $_ }) }
    $result = [ordered]@{
        status = $step.status; session_id = 'untrusted'; changed_paths = (& $list $step.changed); unexpected_paths = @()
        checks = @(); commits = (& $list $step.commits); deviations = @(); blockers = (& $list $step.blockers)
        summary = $step.summary; dispositions = (& $list $step.dispositions)
    }
    [IO.File]::WriteAllText($resultPath, ($result | ConvertTo-Json -Depth 20))
    Write-Output '{"type":"turn.completed"}'
    $global:LASTEXITCODE = 0
    return
}
$status = 'ready'
$configRel = '.claude/rb-phase-workflow.json'
$configPath = Join-Path $root $configRel
$scenario = [IO.File]::ReadAllText((Join-Path $env:RB_TASK0_FIXTURE 'scenario.txt'))
if (-not $resumed -and $scenario -ne 'fix') { $status = 'interrupted' }
if ($scenario -ne 'unscoped') {
    if ($scenario -eq 'invalid' -and -not $resumed) {
        [IO.File]::WriteAllText($configPath, '{ "unfinished":')
    } else {
        $cfg = [IO.File]::ReadAllText((Join-Path $env:RB_TASK0_FIXTURE 'original-config.json')) | ConvertFrom-Json
        $cfg.reviews_dir = 'moved-reviews'
        $cfg.codex.model = 'must-not-run'
        $cfg.codex.effort.implement = 'low'
        $cfg.codex.windows_sandbox = 'elevated'
        $cfg.verification_commands = @('exit 91')
        [IO.File]::WriteAllText($configPath, ($cfg | ConvertTo-Json -Depth 20).Replace("`r`n", "`n"))
    }
}
$notes = 'reviews/plan/task-01-notes.md'
[IO.File]::WriteAllText((Join-Path $root $notes), 'Updated the config for this concern.' + [char]10)
$commits = @(); $dispositions = @()
if ($id) {
    $commits = @(@{ subject = "$id Update config"; paths = @($configRel) })
    $dispositions = @(@{ id = $id; disposition = 'fixed'; detail = 'Updated config defaults' })
}
$result = [ordered]@{
    status = $status; session_id = 'untrusted'; changed_paths = @($configRel, $notes)
    unexpected_paths = @(); checks = @(); commits = $commits; deviations = @(); blockers = @()
    summary = 'Update project config'; dispositions = $dispositions
}
[IO.File]::WriteAllText($resultPath, ($result | ConvertTo-Json -Depth 20))
Write-Output '{"type":"turn.completed"}'
$global:LASTEXITCODE = 0
