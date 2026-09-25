# Windows PowerShell 5.1. The runner's 1.0.1 behaviors with mocked Git and Codex in TEMP: the Files
# shorthand, a comma-separated -Context, the commit body, declined fixes, -Note and -Restart.
# No repository, real Git index, Codex session or user config is modified.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$source = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$count = 0
$priorFixture = $env:RB_TASK0_FIXTURE
$priorTemp = $env:TEMP
function Write-Fixture([string] $Path, [string] $Text) { [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $utf8) }
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Run([string[]] $Extra = @()) {
    $output = @(& powershell @invocation @Extra 2>&1)
    $script:code = $LASTEXITCODE
    $script:lastOutput = $output -join [char]10
}
function Read-State { return ([IO.File]::ReadAllText((Join-Path $fixture 'git-state.json')) | ConvertFrom-Json) }
function Read-Calls {
    $path = Join-Path $fixture 'calls.jsonl'
    if (-not (Test-Path -LiteralPath $path)) { return @() }
    return @(Get-Content -LiteralPath $path | ForEach-Object { $_ | ConvertFrom-Json })
}
function New-Fixture([string] $Name, $Steps) {
    $script:fixture = Join-Path $priorTemp ('rb-task-behavior-' + $Name + '-' + [guid]::NewGuid().ToString('N'))
    $script:root = Join-Path $fixture 'repo'
    foreach ($dir in @('.claude', 'reviews/plan', 'skills/demo/templates', 'docs')) { [IO.Directory]::CreateDirectory((Join-Path $root $dir)) | Out-Null }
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
    Write-Fixture (Join-Path $fixture 'scenario.txt') 'behavior'
    Write-Fixture (Join-Path $fixture 'behavior.json') (ConvertTo-Json -InputObject @($Steps) -Depth 20)
    Write-Fixture (Join-Path $fixture 'note.md') 'Evidence from the session: the launch printed OK.'
    $cfg = [ordered]@{
        reviews_dir = 'reviews'; verification_commands = @('exit 0'); suite_shape = 'Exit 0'
        # commit.codex_co_author is a key from before 1.0.4: the runner must ignore it.
        text_rules = @('LF endings'); commit = @{ codex_co_author = 'Codex Test <codex@example.com>' }
        codex = @{ model = 'gpt-6-astra'; effort = @{ implement = 'high' }; windows_sandbox = 'unelevated' }
    }
    Write-Fixture (Join-Path $root '.claude/rb-phase-workflow.json') ($cfg | ConvertTo-Json -Depth 20)
    # Built line by line: this file's text sits in a plan, where a heading at the start of a line would
    # end the task for the plan scout.
    Write-Fixture (Join-Path $root 'plan.md') (@(
        '## Shared interfaces', 'None.', '## Global Constraints', 'Only edit task files.',
        '### Task 1: Write the templates', '**Files:**',
        '- Create: `skills/demo/templates/first.md`, `second.md`, `templates/third.md` (from `fourth.md`)',
        '', '**Interfaces:**', 'None.',
        '- [ ] **Step 1: Commit**', ('Suggested subject: `' + $named + '`.')
    ) -join "`n")
    Write-Fixture (Join-Path $root 'docs/one.md') 'Context one.'
    Write-Fixture (Join-Path $root 'docs/two.md') 'Context two.'
    Write-Fixture (Join-Path $root 'reviews/plan/task-01-round-1.md') (@(
        '## Findings',
        '| Id | Severity | Location | Finding | Evidence | Suggested fix |',
        '|---|---|---|---|---|---|',
        '| F1.1 | P3 | plan | Record the deviation | The notes lack it | Say it in the notes |'
    ) -join "`n")
    $tracked = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File -Force) { $tracked[$file.FullName.Substring($root.Length + 1).Replace('\', '/')] = [IO.File]::ReadAllText($file.FullName) }
    $base = '1'.PadLeft(40, '0')
    Write-Fixture (Join-Path $fixture 'git-state.json') ([ordered]@{ root = $root; head = $base; parent = ''; message = ''; tracked = $tracked; commits = @() } | ConvertTo-Json -Depth 20)
    $script:invocation = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $fixture 'runner.ps1'), '-Plan', 'plan.md', '-Task', '1', '-Base', $base)
}
$notes = 'reviews/plan/task-01-notes.md'
$templates = @('skills/demo/templates/first.md', 'skills/demo/templates/second.md', 'skills/demo/templates/third.md')
# The plan's commit step names $named (83 characters): kept whole. $own is Codex's own: cut to 70.
$named = 'Write the three demo templates first.md, second.md and third.md from one Files line'
$own = 'Write the three demo templates again after the rejected attempt, this time without the stray file'
function Write-Step([string[]] $Paths, [string] $Status = 'ready', [string] $Summary = $named) {
    $writes = @($Paths | ForEach-Object { @{ path = $_; text = 'Template.' } }) + @(@{ path = $notes; text = "# Task 1 notes`n`nWrote the templates.`n`nSession acceptance: none`n" })
    return @{ status = $Status; write = $writes; changed = @($Paths) + @($notes); commits = @(); blockers = @(); summary = $Summary; dispositions = @() }
}
function Fix-Step([string] $Disposition) {
    $commits = @(); if ($Disposition -eq 'fixed') { $commits = @(@{ subject = 'F1.1 Record the deviation'; paths = @($notes) }) }
    return @{ status = 'ready'; write = @(@{ path = $notes; text = "Deviation recorded.`n" }); changed = @($notes); commits = $commits; blockers = @(); summary = 'Record the deviation'; dispositions = @(@{ id = 'F1.1'; disposition = $Disposition; detail = 'Notes-only: the deviation is recorded in the notes.' }) }
}
try {
    # Follow-ups 2, 6 and 7: the Files shorthand, comma lists, the packet's rules, the commit body.
    New-Fixture 'files' @((Write-Step $templates))
    Run @('-Note', (Join-Path $fixture 'note.md'))
    Assert ($code -eq 1 -and $lastOutput.Contains('-Note needs -Resume or -Restart') -and -not @(Read-Calls).Count) '-Note on a new job must fail before Codex'
    Run @('-Context', 'docs/one.md,docs/two.md', '-Frozen', 'docs/one.md, docs/two.md')
    Assert ($code -eq 0) "shorthand Files paths must validate: $lastOutput"
    $packet = @(Read-Calls)[0].packet
    Assert ($packet.Contains('## Context: docs/one.md') -and $packet.Contains('## Context: docs/two.md')) 'a comma-separated -Context must add both files'
    Assert ($packet.Contains('Never edit any frozen pathspec: docs/one.md, docs/two.md')) 'a comma-separated -Frozen must name both pathspecs'
    Assert ($packet.Contains('The runner writes every commit. An implementation commit takes its subject') -and $packet.Contains('Session acceptance:')) 'packet must state who commits and the session acceptance rule'
    Assert (-not $packet.Contains('Co-Authored-By') -and -not $packet.Contains('Codex Test')) 'packet must name no trailer and no co-author'
    $commit = @((Read-State).commits)[0]
    Assert (@(Compare-Object @($commit.paths | Sort-Object) @($templates | Sort-Object)).Count -eq 0) 'the commit must carry the three template paths'
    Assert ($commit.message.StartsWith($named + "`n`n") -and $commit.message.Contains('Wrote the templates.') -and -not $commit.message.Contains('# Task 1 notes')) 'the named subject must stay whole and the body must skip the notes heading'
    Assert ($commit.message -ceq ($named + "`n`nWrote the templates.`n")) "the commit message must be the subject and the body, with no trailer: $($commit.message)"
    Write-Output 'PASS files, context and commit body'

    # Follow-ups 1, 3 and 8: a notes-only fixed is rejected with the hint; -Resume -Note carries the
    # failure and the note to the same session; declined is accepted with no commit.
    New-Fixture 'declined' @((Fix-Step 'fixed'), (Fix-Step 'declined'))
    Run @('-Fix', 'reviews/plan/task-01-round-1.md')
    Assert ($code -eq 1 -and $lastOutput.Contains('a notes-only or no-change resolution is declined with the detail')) "notes-only fixed must be rejected: $lastOutput"
    Assert (@(Read-Calls)[0].packet.Contains('is declined, never blocked')) 'fix packet must say declined, never blocked'
    Run @('-Fix', 'reviews/plan/task-01-round-1.md', '-Resume', '-Note', (Join-Path $fixture 'note.md'))
    Assert ($code -eq 0) "declined resume must pass: $lastOutput"
    $calls = @(Read-Calls)
    Assert ($calls.Count -eq 2 -and $calls[1].resume -and $calls[1].session -eq $calls[0].session) 'the resume must continue the same session'
    Assert ($calls[1].packet.Contains('ended with: fixed finding needs one commit') -and $calls[1].packet.Contains('the launch printed OK')) 'the resume must carry the failure and the note'
    Assert (@((Read-State).commits).Count -eq 0) 'a declined finding makes no commit'
    Assert ([IO.File]::ReadAllText((Join-Path $root 'reviews/plan/task-01-round-1-response.md')).Contains('| F1.1 | declined | Notes-only')) 'the response carries the declined row'
    Write-Output 'PASS declined and resume note'

    # Follow-up 4: a rejected draft is preserved, the tree put back, and a fresh session restarts.
    # The note is written inside the repository after the rejected attempt: the caller's, not draft.
    $stray = Write-Step @('skills/demo/templates/first.md', 'stray.txt')
    New-Fixture 'restart' @($stray, (Write-Step $templates 'ready' $own))
    Run
    Assert ($code -eq 1 -and $lastOutput.Contains('path outside Files list needs a reason: stray.txt')) "the stray path must be rejected: $lastOutput"
    Write-Fixture (Join-Path $root 'restart-note.md') 'Evidence from the session: the launch printed OK.'
    Run @('-Restart', '-Note', 'restart-note.md')
    Assert ($code -eq 0) "restart must pass: $lastOutput"
    $calls = @(Read-Calls)
    Assert ($calls.Count -eq 2 -and -not $calls[1].resume -and $calls[1].session -ne $calls[0].session) 'the restart must use a fresh session'
    Assert ($calls[1].packet.Contains('## Draft of the rejected attempt') -and $calls[1].packet.Contains('### stray.txt') -and $calls[1].packet.Contains('rejected with: path outside Files list') -and $calls[1].packet.Contains('the launch printed OK')) 'the restart packet must carry the draft, the failure and the note'
    Assert (-not (Test-Path -LiteralPath (Join-Path $root 'stray.txt'))) 'the restart must remove the rejected new file'
    Assert (@(@((Read-State).commits)[0].paths) -notcontains 'stray.txt') 'the restarted commit must not carry the rejected path'
    Assert ((Test-Path -LiteralPath (Join-Path $root 'restart-note.md')) -and -not $calls[1].packet.Contains('### restart-note.md') -and @(@((Read-State).commits)[0].paths) -notcontains 'restart-note.md') 'a note inside the repository must survive the restart and stay out of the draft and the commit'
    Assert ((@((Read-State).commits)[0].message -split "`n")[0] -ceq $own.Substring(0, 70)) 'a subject of Codex''s own must be cut to 70 characters'
    Write-Output 'PASS restart'

    # F1.1: a -Note that is a clean tracked file named in Files stays the caller's. Codex editing it is
    # rejected before any staging, and the protection outlasts a later resume without -Note.
    $caller = 'skills/demo/templates/third.md'
    New-Fixture 'tracked-note' @((Write-Step @('skills/demo/templates/first.md') 'blocked'), (Write-Step $templates), (Write-Step $templates))
    Write-Fixture (Join-Path $root $caller) 'Evidence from the session: the launch printed OK.'
    $state = Read-State
    $state.tracked | Add-Member -NotePropertyName $caller -NotePropertyValue 'Evidence from the session: the launch printed OK.'
    Write-Fixture (Join-Path $fixture 'git-state.json') ($state | ConvertTo-Json -Depth 20)
    Run
    Assert ($code -eq 3) "the blocked attempt must stop the job: $lastOutput"
    Run @('-Resume', '-Note', $caller)
    Assert ($code -eq 1 -and $lastOutput.Contains("Codex changed the -Note file: $caller")) "an edit to a clean tracked note must be rejected: $lastOutput"
    Assert (@(Read-Calls)[1].packet.Contains('the launch printed OK')) 'the resume must carry the tracked note'
    Run @('-Resume')
    Assert ($code -eq 1 -and $lastOutput.Contains("Codex changed the -Note file: $caller")) "the note must stay protected on a later resume: $lastOutput"
    $adds = @(Get-Content -LiteralPath (Join-Path $fixture 'git-calls.jsonl') | Where-Object { $_.Contains('"add"') -or $_.Contains('"commit"') })
    Assert (-not $adds.Count -and -not @((Read-State).commits).Count) 'a rejected note edit must stage and commit nothing'
    Write-Output 'PASS tracked note'

    # F2.1: a -Restart without -Note still honors the guard of a clean tracked note. The note changed
    # after the failed attempt is rejected before cleanup: not restored, deleted or quoted as draft.
    New-Fixture 'tracked-note-restart' @((Write-Step @('skills/demo/templates/first.md') 'blocked'), (Write-Step $templates))
    Write-Fixture (Join-Path $root $caller) 'Evidence from the session: the launch printed OK.'
    $state = Read-State
    $state.tracked | Add-Member -NotePropertyName $caller -NotePropertyValue 'Evidence from the session: the launch printed OK.'
    Write-Fixture (Join-Path $fixture 'git-state.json') ($state | ConvertTo-Json -Depth 20)
    Run
    Assert ($code -eq 3) "the blocked attempt must stop the job: $lastOutput"
    Run @('-Resume', '-Note', $caller)
    Assert ($code -eq 1 -and $lastOutput.Contains("Codex changed the -Note file: $caller")) "the resume must reject the note edit: $lastOutput"
    $revised = 'Revised evidence from the session: the relaunch printed OK.'
    Write-Fixture (Join-Path $root $caller) $revised
    Run @('-Restart')
    Assert ($code -eq 1 -and $lastOutput.Contains("-Note file changed since it was given: $caller")) "a restart must reject a changed guarded note: $lastOutput"
    Assert ([IO.File]::ReadAllText((Join-Path $root $caller)) -ceq $revised) 'the restart must leave the changed note untouched'
    $restores = @(Get-Content -LiteralPath (Join-Path $fixture 'git-calls.jsonl') | Where-Object { $_.Contains('"restore"') })
    Assert (-not $restores.Count) 'a rejected restart must restore nothing'
    Assert (@(Read-Calls).Count -eq 2 -and -not @(Get-ChildItem -LiteralPath $fixture -Recurse -Filter '*-draft.md').Count) 'a rejected restart must quote no draft and start no session'
    Write-Output 'PASS tracked note restart'
    Write-Output "PASS $count runner behavior assertions"
} finally {
    $env:RB_TASK0_FIXTURE = $priorFixture
    $env:TEMP = $priorTemp
}
