# Windows PowerShell 5.1. Codex edits; this process owns validation, commits and recovery.
[CmdletBinding(DefaultParameterSetName = 'Run')]
param(
    [Parameter(Mandatory = $true)] [string] $Plan,
    [Parameter(Mandatory = $true, ParameterSetName = 'Run')] [int] $Task,
    [Parameter(Mandatory = $true, ParameterSetName = 'Run')] [string] $Base,
    [Parameter(ParameterSetName = 'Run')] [string] $Fix,
    [Parameter(ParameterSetName = 'Run')] [string[]] $Context = @(),
    [Parameter(ParameterSetName = 'Run')] [string[]] $Frozen = @(),
    [string] $Out,
    [string] $Config,
    # The repository (1.0.6). Empty means the git root of the current directory; relative paths
    # (-Plan, -Config, -Fix, -Context, -Out) resolve against the root either way.
    [string] $Root,
    [Parameter(ParameterSetName = 'Run')] [string] $Model,
    [Parameter(ParameterSetName = 'Run')] [string] $Effort,
    [Parameter(ParameterSetName = 'Run')] [switch] $Resume,
    [Parameter(ParameterSetName = 'Run')] [switch] $Restart,
    [Parameter(ParameterSetName = 'Run')] [string] $Note,
    [Parameter(ParameterSetName = 'Run')] [switch] $DryRun,
    [Parameter(Mandatory = $true, ParameterSetName = 'Status')] [switch] $Status
)
# powershell -File binds "a.md,b.md" as one string: accept a comma-separated list as well as an array.
$Context = @($Context | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$Frozen = @($Frozen | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$ErrorActionPreference = 'Stop'
$Utf8 = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $Utf8
$OutputEncoding = $Utf8
$env:GIT_OPTIONAL_LOCKS = '0'
$NL = [string][char]10
$ExitCode = 1

function Read-Text([string] $Path) { return [IO.File]::ReadAllText($Path) }
function Write-Text([string] $Path, [string] $Text) {
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n"), $Utf8)
}
function Write-Atomic([string] $Path, [string] $Text) {
    $part = $Path + '.part'
    Write-Text $part $Text
    if (Test-Path -LiteralPath $Path) { [IO.File]::Replace($part, $Path, [NullString]::Value, $true) }
    else { [IO.File]::Move($part, $Path) }
}
function Hash-Text([string] $Text) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Utf8.GetBytes($Text)))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}
function Hash-File([string] $Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '<absent>' }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}
function Invoke-Git([string[]] $Arguments) {
    $value = @(& git -C $Root @Arguments)
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments -join ' ') exited $LASTEXITCODE" }
    return $value
}
function Full-Path([string] $Path) {
    if ([IO.Path]::IsPathRooted($Path)) { return [IO.Path]::GetFullPath($Path) }
    return [IO.Path]::GetFullPath((Join-Path $Root $Path))
}
function Relative-Path([string] $Path) {
    $full = Full-Path $Path
    if (-not $full.StartsWith($Root + '\', [StringComparison]::OrdinalIgnoreCase)) { throw "path outside repository: $Path" }
    $rel = $full.Substring($Root.Length + 1).Replace('\', '/')
    if ($rel -match '(^|/)\.git(/|$)') { throw "protected Git path: $Path" }
    # Do not stage through a junction/symlink to an unrelated tree.
    $cursor = $full
    while ($cursor.Length -gt $Root.Length) {
        if (Test-Path -LiteralPath $cursor) {
            if ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "reparse point: $Path" }
        }
        $cursor = [IO.Path]::GetDirectoryName($cursor)
    }
    return $rel
}
function Get-Head { return @(Invoke-Git @('rev-parse', 'HEAD'))[0] }

# Fence delimiter and length are tracked, including tilde fences and nested shorter runs.
function Get-Headings([string] $Text) {
    $lines = $Text.Replace("`r`n", "`n").Split([char]10)
    $fence = ''; $length = 0
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($fence) {
            if ($line -match ('^ {0,3}' + [regex]::Escape($fence) + '{' + $length + ',}\s*$')) { $fence = '' }
            continue
        }
        if ($line -match '^ {0,3}(`{3,}|~{3,})') { $fence = $Matches[1].Substring(0, 1); $length = $Matches[1].Length; continue }
        if ($line -match '^#{1,6} ') { [pscustomobject]@{ Line = $i; Text = $line } }
    }
}
function Get-Section([string] $Text, [string] $Start, [string] $Stop) {
    $lines = $Text.Replace("`r`n", "`n").Split([char]10)
    $begin = -1; $end = $lines.Count
    foreach ($heading in @(Get-Headings $Text)) {
        if ($begin -lt 0) { if ($heading.Text -match $Start) { $begin = $heading.Line }; continue }
        if ($heading.Text -match $Stop) { $end = $heading.Line; break }
    }
    if ($begin -lt 0) { throw "section not found: $Start" }
    return ($lines[$begin..($end - 1)] -join $NL).TrimEnd()
}
function Table-Cells([string] $Line) {
    return @([regex]::Split($Line.Trim().Trim('|'), '(?<!\\)\|') | ForEach-Object { $_.Trim().Replace('\|', '|') })
}
function Get-Findings([string] $Text) {
    $section = Get-Section $Text '^## Findings\s*$' '^## '
    if ($section -match '(?m)^No findings\.\s*$') {
        if ($section -match '(?m)^\s*\|') { throw 'ambiguous Findings: No findings and a table' }
        return
    }
    $rows = @($section.Split([char]10) | Where-Object { $_ -match '^\s*\|' })
    if ($rows.Count -lt 2) { throw 'missing findings table' }
    $headers = @(Table-Cells $rows[0]); $ids = @{}
    $separator = @(Table-Cells $rows[1])
    if ($separator.Count -ne $headers.Count -or @($separator | Where-Object { $_ -notmatch '^:?-{3,}:?$' }).Count) { throw 'malformed findings table separator' }
    foreach ($name in @('Id', 'Severity', 'Location', 'Finding', 'Evidence', 'Suggested fix')) {
        if (@($headers | Where-Object { $_ -eq $name }).Count -ne 1) { throw "missing or duplicate findings column: $name" }
    }
    foreach ($line in @($rows | Select-Object -Skip 2)) {
        $cells = @(Table-Cells $line)
        if ($cells.Count -ne $headers.Count) { throw "malformed findings row: $line" }
        $row = @{}
        for ($i = 0; $i -lt $headers.Count; $i++) { $row[$headers[$i]] = $cells[$i] }
        $id = $row.Id
        if ([string]::IsNullOrWhiteSpace($id) -or $id -notmatch '^[A-Za-z0-9][A-Za-z0-9_.-]*$') { throw 'missing or invalid finding id' }
        if ($ids.ContainsKey($id)) { throw "duplicate finding id: $id" }
        $ids[$id] = $true
        if (-not $row.Finding -or -not $row.Evidence) { throw "finding $id lacks complete evidence" }
        [pscustomobject]@{ id = $id; evidence = ($rows[0], $rows[1], $line) -join $NL }
    }
}

# The schema uses only these JSON Schema keywords. Validate it as well as each result;
# unsupported schema changes fail closed rather than silently weakening validation.
function Assert-Schema($Schema) {
    foreach ($key in $Schema.PSObject.Properties.Name) {
        if ($key -notin @('type', 'additionalProperties', 'required', 'properties', 'items', 'enum')) { throw "unsupported schema keyword $key" }
    }
    switch ($Schema.type) {
        'object' {
            if ($Schema.additionalProperties -ne $false) { throw 'schema object is not closed' }
            $names = @($Schema.properties.PSObject.Properties.Name)
            if (@(Compare-Object @($names | Sort-Object) @($Schema.required | Sort-Object)).Count) { throw 'schema must require every property' }
            foreach ($p in $Schema.properties.PSObject.Properties) { Assert-Schema $p.Value }
        }
        'array' { Assert-Schema $Schema.items }
        'string' { }
        'integer' { }
        default { throw "unsupported schema type $($Schema.type)" }
    }
}
function Assert-Result($Value, $Schema, [string] $At = 'result') {
    if ($null -eq $Value) { throw "$At is null" }
    switch ($Schema.type) {
        'object' {
            if ($Value -isnot [pscustomobject]) { throw "$At is not an object" }
            foreach ($key in $Schema.required) { if ($key -notin $Value.PSObject.Properties.Name) { throw "$At lacks $key" } }
            foreach ($p in $Value.PSObject.Properties) {
                if ($p.Name -notin $Schema.properties.PSObject.Properties.Name) { throw "$At has extra property $($p.Name)" }
                Assert-Result $p.Value $Schema.properties.($p.Name) "$At.$($p.Name)"
            }
        }
        'array' {
            if ($Value -isnot [array]) { throw "$At is not an array" }
            foreach ($item in $Value) { Assert-Result $item $Schema.items "$At[]" }
        }
        'string' { if ($Value -isnot [string]) { throw "$At is not a string" } }
        'integer' { if ($Value -isnot [int] -and $Value -isnot [long]) { throw "$At is not an integer" } }
    }
    if ($Schema.enum -and $Value -cnotin $Schema.enum) { throw "$At is not an allowed value" }
}

function Get-Snapshot {
    # -z avoids Git's quoting of non-ASCII paths, tabs, spaces and renames.
    $raw = (Invoke-Git @('-c', 'core.quotepath=false', 'status', '--porcelain', '--untracked-files=all', '-z')) -join $NL
    $parts = $raw.Split([char]0); $result = @()
    for ($i = 0; $i -lt $parts.Count; $i++) {
        if (-not $parts[$i]) { continue }
        $line = $parts[$i]; $path = Relative-Path $line.Substring(3)
        $result += [pscustomobject]@{ path = $path; status = $line; hash = Hash-File (Full-Path $path) }
        if ($line.Substring(0, 2) -match '[RC]') {
            $i++; $old = Relative-Path $parts[$i]
            $result += [pscustomobject]@{ path = $old; status = $line; hash = Hash-File (Full-Path $old) }
        }
    }
    return $result
}
function Get-GuardSnapshot {
    # Porcelain omits ignored secrets. Check those and frozen ignored files explicitly.
    $specs = @('.env', ':(glob)**/.env', ':(glob)**/*.pem', ':(glob)**/*.key') + @($Frozen)
    $visible = (Invoke-Git (@('ls-files', '-z', '--cached', '--others', '--exclude-standard', '--') + $specs)) -join $NL
    $ignored = (Invoke-Git (@('ls-files', '-z', '--others', '--ignored', '--exclude-standard', '--') + $specs)) -join $NL
    foreach ($p in @(($visible + [char]0 + $ignored).Split([char]0) | Where-Object { $_ } | Select-Object -Unique)) {
        $rel = Relative-Path $p
        [pscustomobject]@{ path = $rel; hash = Hash-File (Full-Path $rel) }
    }
}
function Same-Entry($A, $B) { return ($null -ne $A -and $null -ne $B -and $A.status -ceq $B.status -and $A.hash -ceq $B.hash) }
function Find-Entry($Entries, [string] $Path) { return @($Entries | Where-Object { $_.path -eq $Path } | Select-Object -First 1)[0] }
function Is-Trail([string] $Path) { return ($Path -eq $OutRel -or $Path.StartsWith($OutRel + '/', [StringComparison]::OrdinalIgnoreCase)) }
function Get-Allowed([string] $Text) {
    $block = [regex]::Match($Text, '(?ms)^\*\*Files:\*\*\s*\n(.*?)(?=^\*\*|^- \[|\z)').Groups[1].Value
    if (-not $block) { throw 'task has no Files block' }
    foreach ($line in $block.Split([char]10)) {
        if ($line -notmatch '^\s*- (Create|Modify|Delete|Remove|Update|Move|Rename):') { continue }
        # Every backticked path stands as written. A later path before the line's first "(" is also
        # read under the first path's folder: `b.md` beside it, `sub/c.md` from the first path's
        # ancestor named sub. plan-shape.md asks for full paths; this reads the short form too.
        $first = ''; $annotation = $false
        foreach ($match in [regex]::Matches($line, '`([^`]+)`|\(')) {
            if ($match.Value -eq '(') { $annotation = $true; continue }
            $path = $match.Groups[1].Value.Replace('\', '/')
            $path
            if ($annotation) { continue }
            if (-not $first) { $first = $path; continue }
            $cut = $first.LastIndexOf('/')
            if ($cut -lt 1) { continue }
            $parts = $first.Substring(0, $cut).Split('/')
            if ($path.IndexOf('/') -lt 0) { ($parts -join '/') + '/' + $path; continue }
            $at = [array]::LastIndexOf($parts, $path.Split('/')[0])
            if ($at -gt 0) { ($parts[0..($at - 1)] -join '/') + '/' + $path }
        }
    }
}
function Is-Allowed([string] $Path) {
    foreach ($entry in $Allowed) {
        if ($Path -eq $entry -or ($entry.EndsWith('/') -and $Path.StartsWith($entry, [StringComparison]::OrdinalIgnoreCase))) { return $true }
    }
    return $false
}
function Get-NoteGuards($Job) {
    if ($Job.PSObject.Properties.Name -notcontains 'note_files') { return }
    @($Job.note_files | Where-Object { $_ })
}
function Assert-Paths($Result, $Job) {
    if ((Get-Head) -ne $Job.start_head) { throw 'HEAD changed during Codex execution' }
    # A -Note inside the repository is the caller's file, tracked or not: never Codex's work.
    $notePaths = @()
    foreach ($guard in @(Get-NoteGuards $Job)) {
        if ((Hash-File (Full-Path $guard.path)) -ne $guard.hash) { throw "Codex changed the -Note file: $($guard.path)" }
        $notePaths += $guard.path
    }
    $now = @(Get-Snapshot)
    $reported = @($Result.changed_paths | ForEach-Object { Relative-Path $_ })
    if (@($reported | Select-Object -Unique).Count -ne $reported.Count) { throw 'duplicate changed_paths' }
    $unexpected = @{}
    foreach ($item in $Result.unexpected_paths) {
        $p = Relative-Path $item.path
        if ([string]::IsNullOrWhiteSpace($item.reason)) { throw "unexpected path has no reason: $p" }
        if ($unexpected.ContainsKey($p)) { throw "duplicate unexpected path: $p" }
        $unexpected[$p] = $item.reason
    }
    $actual = @()
    foreach ($p in @(@($now.path) + @($Job.snapshot.path) | Where-Object { $_ } | Select-Object -Unique)) {
        $current = Find-Entry $now $p; $before = Find-Entry $Job.snapshot $p
        if (Is-Trail $p) {
            # Stage/session files are runner-owned and are compared to their hashes at launch.
            if ($p -ne $NotesRel -and -not (Same-Entry $current $before)) {
                if (-not ($p -in @($StageRel, $SessionRel) -and (Hash-File (Full-Path $p)) -eq $script:OwnedHashes[$p])) { throw "Codex modified workflow trail: $p" }
            }
            continue
        }
        if ((Same-Entry $current $before) -or $p -in $notePaths) { continue }
        if ($p -notin $reported -and -not $unexpected.ContainsKey($p)) { throw "unreported path: $p" }
        # Existing dirt belongs to the caller. An interrupted job uses its original snapshot.
        if ($before) { throw "implementation overlaps pre-existing changes: $p" }
        $actual += $p
    }
    foreach ($p in $reported) {
        if (-not (Is-Trail $p) -and $p -notin $actual) { throw "reported implementation path has no new change: $p" }
    }
    foreach ($p in $actual) {
        if (-not (Is-Allowed $p) -and -not $unexpected.ContainsKey($p)) { throw "path outside Files list needs a reason: $p" }
    }
    foreach ($pattern in $Frozen) {
        $matches = @(Invoke-Git @('ls-files', '--cached', '--others', '--exclude-standard', '--', $pattern))
        foreach ($p in $actual) {
            $literal = $pattern.Replace('\', '/').TrimEnd('/')
            if ($p -in $matches -or $p -eq $literal -or $p.StartsWith($literal + '/', [StringComparison]::OrdinalIgnoreCase)) { throw "frozen path: $p" }
        }
    }
    foreach ($p in $actual) { if ($p -match '(^|/)\.env$|\.(pem|key)$') { throw "secret path: $p" } }
    return $actual
}
function Assert-Guards($Job) {
    $now = @(Get-GuardSnapshot)
    foreach ($p in @(@($now.path) + @($Job.guard_snapshot.path) | Where-Object { $_ } | Select-Object -Unique)) {
        $before = Find-Entry $Job.guard_snapshot $p; $current = Find-Entry $now $p
        if ($before.hash -eq $current.hash) { continue }
        if ($p -in @($StageRel, $SessionRel) -and (Hash-File (Full-Path $p)) -eq $script:OwnedHashes[$p]) { continue }
        if ($p -match '(^|/)\.env$|\.(pem|key)$') { throw "secret path: $p" }
        throw "frozen path: $p"
    }
}
function Get-Provenance([string] $Events, [string] $AskedModel, [string] $AskedEffort) {
    $thread = ''
    $reader = [IO.File]::OpenText($Events)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            try { $event = $line | ConvertFrom-Json } catch { continue }
            if ($event.type -eq 'thread.started' -and $event.thread_id) { $thread = [string]$event.thread_id; break }
        }
    } finally { $reader.Dispose() }
    if (-not $thread) { throw 'thread.started thread_id missing' }
    if ($thread -notmatch '^[a-zA-Z0-9-]+$') { throw 'invalid thread_id' }
    $ThreadId = $thread
    $rollouts = @(Get-ChildItem -LiteralPath "$env:USERPROFILE/.codex/sessions" -Recurse -File -Filter "rollout-*-$ThreadId.jsonl" -ErrorAction SilentlyContinue)
    if (-not $rollouts.Count) { throw "rollout not found for session $thread" }
    $turn = $null
    $reader = [IO.File]::OpenText($rollouts[0].FullName)
    try {
        while ($null -ne ($line = $reader.ReadLine())) {
            $event = $line | ConvertFrom-Json
            if ($event.type -eq 'turn_context') { $turn = $event.payload; break }
        }
    } finally { $reader.Dispose() }
    if ($null -eq $turn -or $turn.model -cne $AskedModel) { throw "model mismatch: asked $AskedModel, ran $($turn.model)" }
    if ($turn.effort -cne $AskedEffort) { throw "effort mismatch: asked $AskedEffort, ran $($turn.effort)" }
    return [pscustomobject]@{ session = $thread; model = $turn.model; effort = $turn.effort }
}
function Save-Log { Write-Atomic $LogPath (($Log | ConvertTo-Json -Depth 40) + $NL) }
function Assert-SavedConfig($Saved) {
    # Inputs remain immutable. Only the working copy of an implementation input may
    # change: use committed/validated hashes, or the pending session's original scope.
    $entry = @($Saved.inputs.inputs | Where-Object { $_.path -eq $Config })
    if (-not $entry.Count -or @($entry.hash | Select-Object -Unique).Count -ne 1) { throw 'saved config input is missing or ambiguous' }
    $expected = $entry[0].hash
    $pending = $null
    foreach ($job in $Saved.jobs) {
        if ($job.state -in @('completed', 'validated', 'committing')) {
            $change = @($job.commit_hashes | Where-Object { (Full-Path $_.path) -eq $Config })
            if ($change.Count) {
                if ($job.state -eq 'completed') { Invoke-Git @('merge-base', '--is-ancestor', $job.sha, 'HEAD') | Out-Null }
                $expected = $change[-1].hash
            }
        }
        if ($job.state -eq 'running') { $pending = $job }
    }
    if ((Hash-File $Config) -eq $expected) { return }
    if ($pending) {
        $path = Relative-Path $Config
        # A running session may have stopped halfway through writing even invalid
        # JSON. Do not parse it or adopt its new defaults before resuming that session.
        if ((Is-Allowed $path) -and -not (Find-Entry $pending.snapshot $path) -and
            (Get-Head) -eq $pending.start_head -and $pending.session -and
            (Test-Path -LiteralPath $SessionPath -PathType Leaf) -and
            (Read-Text $SessionPath).Trim() -eq $pending.session) { return }
    }
    throw 'saved job inputs differ: config change is not recoverable from this job'
}
function Assert-SavedInputs($Saved) {
    $candidate = $identity | ConvertTo-Json -Depth 20 | ConvertFrom-Json
    if ($Saved.PSObject.Properties.Name -contains 'resolved_config') {
        Assert-SavedConfig $Saved
        # Compare all invocation options and other input hashes exactly as before.
        foreach ($entry in $candidate.inputs) {
            if ($entry.path -eq $Config) {
                $entry.hash = @($Saved.inputs.inputs | Where-Object { $_.path -eq $Config })[0].hash
            }
        }
    }
    if ((Hash-Text ($candidate | ConvertTo-Json -Depth 20 -Compress)) -ne $Saved.fingerprint) {
        throw 'saved job inputs differ; preserve the log and recover the original job'
    }
}
function Write-Stage([string] $Name, [string] $SessionId) {
    $stage = [ordered]@{ task = $Task; stage = $Name; base = $BaseSha; head = @(Invoke-Git @('rev-parse', '--short', 'HEAD'))[0]; model = $Model; effort = $Effort; roles = 'flipped'; session = $SessionId; written = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') }
    if ($Name -eq 'dispatched' -and (Test-Path -LiteralPath $StagePath)) {
        $stage = Read-Text $StagePath | ConvertFrom-Json
        if ($stage.task -ne $Task -or $stage.base -ne $BaseSha) { throw 'stage task/base mismatch' }
        $stage.session = $SessionId
    }
    Write-Atomic $StagePath (($stage | ConvertTo-Json -Depth 10) + $NL)
    $script:OwnedHashes[$StageRel] = Hash-File $StagePath
}
function Save-Session([string] $Id, $Job) {
    if ($Job.session -and $Job.session -ne $Id) { throw 'resumed thread id differs from saved session' }
    $Job.session = $Id
    Write-Text $SessionPath ($Id + $NL)
    $script:OwnedHashes[$SessionRel] = Hash-File $SessionPath
    Save-Log
    Write-Stage 'dispatched' $Id
}
function Clear-Session {
    if (Test-Path -LiteralPath $SessionPath) { Remove-Item -LiteralPath $SessionPath -Force }
    $script:OwnedHashes[$SessionRel] = '<absent>'
}
function New-Packet($Finding) {
    $parts = @($TaskText, $Shared, $Constraints)
    foreach ($file in $Context) { $parts += ('## Context: ' + $file + $NL + $NL + (Read-Text (Full-Path $file))) }
    $rules = @(
        '## Runner rules (these override any task instructions to commit or push)',
        "Work only in the repository at the working directory: $Root.",
        'Run every verification command below before finishing, and again after your last edit. Report actual exits and counts; use 0 for a count a check does not report.',
        ($Cfg.verification_commands -join $NL),
        ('Suite shape: ' + $Cfg.suite_shape),
        'Never commit, push, amend or touch .git. The trusted runner owns commits.',
        ('Never edit any frozen pathspec: ' + $(if ($Frozen.Count) { $Frozen -join ', ' } else { '(none)' })),
        "Write $NotesRel, at most 300 words: deviations, files outside the task Files list with the reason, and what the next task needs.",
        'Among workflow trail files, write only that notes file. Do not write responses, stages, sessions, progress, packets, events, results or the runner job log.',
        ('The runner writes every commit. An implementation commit takes its subject from the first line of summary: the subject the task''s commit step names, verbatim, when it names one, otherwise at most 70 characters of your own. Its body is the first paragraph of the notes file that is not a heading.'),
        ('Acceptance that only a Claude Code session can perform (a workflow launch, a slash command such as /rb-phase-workflow, a fresh Claude Code session) is not yours: do not attempt it and do not report blocked for it. Finish everything else, report ready, and end the notes file with a line "Session acceptance:" and one bullet per such step with its exact launch line and its expected result, or the line "Session acceptance: none". The orchestrating session runs them and gives the gate its evidence in ' + $Stem + '-acceptance.md beside the reviews.'),
        ($Cfg.text_rules -join $NL),
        "Base sha: $BaseSha"
    )
    if ($Finding) {
        $rules += @('## Current finding (the only concern to address)', $Finding.evidence,
            "Address only $($Finding.id); the task text and Files list above provide its scope. Return exactly its one disposition. For fixed, propose exactly one commit, prefix its subject with '$($Finding.id)', and list exactly the implementation paths. For declined or question, return no commits and make no implementation edits; supply the reason or question in detail.",
            'A concern you cannot resolve inside these rules (it needs work outside this repository, a commit, an amend or a push, a workflow launch, or another step only a Claude Code session can take) is declined, never blocked: report status ready and disposition declined, with the reason in detail. Status blocked is only for a job you could not finish. A resolution that changes no implementation file (a notes-only answer, or no change at all) is declined too, with the note or the reason in detail: fixed always means one commit of implementation paths.')
    } else { $rules += 'Return commits: [] and dispositions: [].' }
    $parts += $rules -join ($NL + $NL)
    $parts += '## Result contract' + $NL + $NL + 'Print as your last message one JSON object matching this schema, with nothing after it:' + $NL + $NL + $SchemaText
    return ($parts -join ($NL + $NL)) + $NL
}
function Codex-Arguments([string] $ResultPath, [string] $Id) {
    if ($Id) { $arguments = @('exec', '--sandbox', 'workspace-write', '--cd', $Root, '--color', 'never', 'resume', $Id) }
    else { $arguments = @('exec', '--sandbox', 'workspace-write', '--cd', $Root, '--color', 'never') }
    return $arguments + @('--model', $Model, '-c', ('model_reasoning_effort="' + $Effort + '"'), '-c', ('windows.sandbox="' + $Cfg.codex.windows_sandbox + '"'), '-c', 'approval_policy="never"', '--json', '--output-schema', $SchemaPath, '--output-last-message', $ResultPath, '-')
}
function Quote-PS([string] $Value) { return "'" + $Value.Replace("'", "''") + "'" }
function Show-Command([string] $PacketPath, [string[]] $Arguments, [string] $EventsPath) {
    Write-Output ('Get-Content -LiteralPath ' + (Quote-PS $PacketPath) + ' -Raw -Encoding UTF8 | & ' + (Quote-PS $Codex) + ' ' + (($Arguments | ForEach-Object { Quote-PS $_ }) -join ' ') + ' | Tee-Object -FilePath ' + (Quote-PS $EventsPath))
}
function Read-Note($Job) {
    # Read the note once, before a restart cleans the tree, and keep its text. A note inside the
    # repository is the caller's file: it joins the running job's start snapshot, so the restart
    # neither quotes it as draft nor deletes it, and the validation never takes it for Codex's work.
    if (-not $Note) { return '' }
    if ($null -ne $script:NoteText) { return $script:NoteText }
    $full = Full-Path $Note
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { throw "-Note file not found: $Note" }
    $text = (Read-Text $full).TrimEnd()
    if ($Job -and $full.StartsWith($Root + '\', [StringComparison]::OrdinalIgnoreCase)) {
        $rel = Relative-Path $full
        if ($rel -in @($NotesRel, $StageRel, $SessionRel)) { throw "-Note cannot be a runner-owned file: $rel" }
        $entry = Find-Entry @(Get-Snapshot) $rel; $before = Find-Entry $Job.snapshot $rel
        if ($entry -and -not (Same-Entry $entry $before)) {
            if ($before -or $entry.status.Substring(0, 2) -ne '??') { throw "-Note inside the repository must be a new untracked file or one unchanged since the job started: $rel" }
            $Job.snapshot = @($Job.snapshot) + @($entry); Save-Log
        }
        # A clean tracked note is absent from the dirty-file snapshot, so keep every local note's
        # path and hash in the journal: Assert-Paths rejects any change to it, on this run and on
        # every later recovery of this job, before anything is staged.
        if (-not @(Get-NoteGuards $Job | Where-Object { $_.path -eq $rel }).Count) {
            $guards = @(Get-NoteGuards $Job) + @([pscustomobject]@{ path = $rel; hash = Hash-File $full })
            $Job | Add-Member -NotePropertyName note_files -NotePropertyValue $guards -Force; Save-Log
        }
    }
    $script:NoteText = $text
    return $text
}
function Resume-Text($Job) {
    # A resumed session already holds the packet: say why its last attempt stopped, and add the note.
    $parts = @()
    if ($Job.PSObject.Properties.Name -contains 'failure' -and $Job.failure) { $parts += 'The previous attempt of this job ended with: ' + $Job.failure }
    if ($Note) { $parts += (Read-Note $null) }
    if (-not $parts.Count) { return '' }
    return $NL + '## Resume note' + $NL + $NL + ($parts -join ($NL + $NL)) + $NL + $NL + 'The packet above still binds. Continue this job and print the result JSON again.' + $NL
}
function Restart-Job {
    # Start the rejected or interrupted job over in a fresh session from its start snapshot. Its
    # draft is kept in the journal folder and quoted in the new packet; nothing else is touched.
    $job = @($Log.jobs | Where-Object { $_.state -eq 'running' })[0]
    if (-not $job) { throw '-Restart needs a rejected or interrupted job' }
    if ((Get-Head) -ne $job.start_head) { throw 'HEAD changed since the job started' }
    # A clean tracked note is guarded only by its journal hash, not by the start snapshot: check
    # every guard before any cleanup, so a changed note is never restored, deleted or quoted as draft.
    $notePaths = @()
    foreach ($guard in @(Get-NoteGuards $job)) {
        if ((Hash-File (Full-Path $guard.path)) -ne $guard.hash) { throw "cannot restart: the -Note file changed since it was given: $($guard.path)" }
        $notePaths += $guard.path
    }
    $now = @(Get-Snapshot); $draft = @()
    foreach ($p in @(@($now.path) + @($job.snapshot.path) | Where-Object { $_ } | Select-Object -Unique)) {
        if ((Is-Trail $p) -or $p -in $notePaths) { continue }
        if (Same-Entry (Find-Entry $now $p) (Find-Entry $job.snapshot $p)) { continue }
        if (Find-Entry $job.snapshot $p) { throw "cannot restart over pre-existing changes: $p" }
        $draft += $p
    }
    $lines = @('## Draft of the rejected attempt', '', 'These files are what the previous attempt left. Reuse what is right and correct what the failure names.')
    foreach ($p in $draft) {
        $lines += @('', ('### ' + $p), '')
        if (Test-Path -LiteralPath (Full-Path $p) -PathType Leaf) {
            $text = Read-Text (Full-Path $p); $fence = '````'
            while ($text.Contains($fence)) { $fence += '`' }
            $lines += @($fence, $text.TrimEnd(), $fence)
        } else { $lines += '(deleted by the previous attempt)' }
    }
    $number = $job.attempts.Count
    $draftPath = Join-Path $LogDir ($job.id + '-attempt-' + $number + '-draft.md')
    Write-Text $draftPath (($lines -join $NL) + $NL)
    foreach ($p in $draft) {
        if (@(Invoke-Git @('--literal-pathspecs', 'ls-files', '--', $p)).Count) { Invoke-Git @('--literal-pathspecs', 'restore', '--source=HEAD', '--staged', '--worktree', '--', $p) | Out-Null }
        else { Remove-Item -LiteralPath (Full-Path $p) -Force }
    }
    $after = @(Get-Snapshot)
    foreach ($p in @(@($after.path) + @($job.snapshot.path) | Where-Object { $_ -and -not (Is-Trail $_) } | Select-Object -Unique)) {
        if (-not (Same-Entry (Find-Entry $after $p) (Find-Entry $job.snapshot $p))) { throw "restart left a changed path: $p" }
    }
    $sections = @((Read-Text (Join-Path $LogDir ($job.id + '-packet.md'))).TrimEnd(), '## Restart', 'This job starts over in a fresh session. The working tree is back where the job began. The rules and the result contract above still bind.')
    if ($job.PSObject.Properties.Name -contains 'failure' -and $job.failure) { $sections += 'The previous attempt was rejected with: ' + $job.failure }
    # The note was read before the cleanup above (Read-Note), so a note inside the repository survives.
    if ($Note) { $sections += (Read-Note $null) }
    $sections += (Read-Text $draftPath).TrimEnd()
    $packet = Join-Path $LogDir ($job.id + '-packet-restart-' + $number + '.md')
    Write-Text $packet (($sections -join ($NL + $NL)) + $NL)
    $job.packet = $packet; $job.packet_hash = Hash-File $packet; $job.session = ''; $job.state = 'new'
    Clear-Session
    Save-Log
    Write-Output ('codex-task: restarting ' + $job.id + ' with ' + $draft.Count + ' draft paths kept in ' + $draftPath)
}
function Invoke-Codex($Job, [string] $Id, [string] $InputPath) {
    $arguments = @(Codex-Arguments $Job.result $Id)
    Write-Output ("codex-task: task {0:D2}, model {1}, effort {2}, sandbox {3}, base {4}" -f $Task, $Model, $Effort, $Cfg.codex.windows_sandbox, $BaseSha)
    Show-Command $InputPath $arguments $Job.events
    # A new attempt has a unique result/event pair. Never read a previous attempt's result.
    $writer = New-Object IO.StreamWriter($Job.events, $false, $Utf8)
    try {
        Read-Text $InputPath | & $Codex @arguments | ForEach-Object {
            $line = [string]$_
            $writer.WriteLine($line); $writer.Flush()
            Write-Host $line
            $event = $null
            try { $event = $line | ConvertFrom-Json } catch { }
            if ($event.type -eq 'thread.started' -and $event.thread_id) { Save-Session ([string]$event.thread_id) $Job }
        }
        $script:CodexExit = $LASTEXITCODE
    } finally { $writer.Dispose() }
}
function Assert-Dispositions($Result, [string[]] $Paths, $Job) {
    if (-not $Fix) {
        if ($Result.commits.Count -or $Result.dispositions.Count) { throw 'implementation must return empty commits and dispositions' }
        return
    }
    if ($Result.dispositions.Count -ne 1 -or $Result.dispositions[0].id -cne $Job.id) { throw "expected exactly the disposition for $($Job.id)" }
    $row = $Result.dispositions[0]
    if ([string]::IsNullOrWhiteSpace($row.detail)) { throw 'disposition detail is empty' }
    if ($row.disposition -eq 'fixed') {
        if ($Result.commits.Count -ne 1 -or -not $Paths.Count) { throw 'fixed finding needs one commit and nonempty implementation paths; a notes-only or no-change resolution is declined with the detail' }
        $commit = $Result.commits[0]
        if ($commit.subject -notmatch ('^' + [regex]::Escape($Job.id) + '(?=\s|:|$)')) { throw 'commit subject must start with finding id' }
        $proposed = @($commit.paths | ForEach-Object { Relative-Path $_ })
        if ($proposed.Count -ne $Paths.Count -or @(Compare-Object @($proposed | Sort-Object) @($Paths | Sort-Object)).Count) { throw 'commit paths do not exactly cover implementation paths' }
    } elseif ($Result.commits.Count -or $Paths.Count) { throw 'declined/question must have no commits or implementation edits' }
}
function Complete-Job($Job, [string] $Sha) {
    $Job.sha = $Sha; $Job.state = 'completed'
    Save-Log
    Clear-Session
}
function Recover-Commit($Job) {
    $head = Get-Head
    if ($head -eq $Job.start_head) { return $false }
    $parent = @(Invoke-Git @('rev-parse', 'HEAD^'))[0]
    $message = (Invoke-Git @('show', '-s', '--format=%B', 'HEAD')) -join $NL
    $paths = @(Invoke-Git @('-c', 'core.quotepath=false', 'diff-tree', '--no-commit-id', '--name-only', '-r', 'HEAD'))
    if ($parent -ne $Job.start_head -or $message.TrimEnd() -cne $Job.message.TrimEnd() -or @(Compare-Object @($paths | Sort-Object) @($Job.paths | Sort-Object)).Count) { throw 'cannot reconcile interrupted commit with HEAD' }
    foreach ($entry in $Job.commit_hashes) {
        if ((Hash-File (Full-Path $entry.path)) -ne $entry.hash) { throw 'tree changed since interrupted commit' }
    }
    # Verify the commit paths are clean, not merely that their current bytes match the journal.
    $dirty = @(Invoke-Git (@('--literal-pathspecs', 'status', '--porcelain', '--untracked-files=all', '--') + @($Job.paths)))
    if ($dirty.Count) { throw 'interrupted commit left dirty implementation paths' }
    Complete-Job $Job $head
    return $true
}

try {
    if ($Note -and -not ($Resume -or $Restart)) { throw '-Note needs -Resume or -Restart; a new job takes new information through -Context' }
    if ($Restart -and ($Resume -or $DryRun)) { throw '-Restart runs alone, without -Resume or -DryRun' }
    if ($Root) { $Root = (& git -C $Root rev-parse --show-toplevel) } else { $Root = (& git rev-parse --show-toplevel) }
    if ($LASTEXITCODE -ne 0) { throw 'not in a git repository' }
    $Root = [IO.Path]::GetFullPath($Root).TrimEnd('\', '/')
    if (-not $Config) { $Config = Join-Path $Root '.claude/rb-phase-workflow.json' }
    $Config = Full-Path $Config
    $Plan = Full-Path $Plan; $PlanText = Read-Text $Plan
    $SavedLog = $null
    if (-not $Status) {
        $Stem = 'task-{0:D2}' -f $Task
        $Kind = 'implement'; $StageName = 'implemented'; $Findings = @($null)
        if ($Fix) {
            $Fix = Full-Path $Fix; $Findings = @(Get-Findings (Read-Text $Fix))
            $name = [IO.Path]::GetFileName($Fix)
            if ($name -match ('^' + $Stem + '-round-(\d+)\.md$')) { $Kind = 'round-' + $Matches[1]; $StageName = 'fixed-r' + $Matches[1] }
            elseif ($name -eq ($Stem + '-internal.md')) { $Kind = 'internal' }
            else { throw "fix filename must be $Stem-round-N.md or $Stem-internal.md" }
        }
        # Locate the journal before reading config: a job can change reviews_dir,
        # model, checks or even leave the config temporarily unparsable.
        $LogDir = Join-Path $env:TEMP ('rb-codex/' + (Hash-Text ($Root.ToLowerInvariant() + '|' + $Plan.ToLowerInvariant())).Substring(0, 20) + '/' + $Stem + '-' + $Kind)
        $LogPath = Join-Path $LogDir 'jobs.json'
        if (Test-Path -LiteralPath $LogPath) { $SavedLog = Read-Text $LogPath | ConvertFrom-Json }
    }
    if ($SavedLog -and $SavedLog.PSObject.Properties.Name -contains 'resolved_config') {
        $ConfigText = $SavedLog.config_text
        if ((Hash-Text $ConfigText) -ne $SavedLog.config_text_hash) { throw 'saved config snapshot changed' }
        $Cfg = $ConfigText | ConvertFrom-Json
        if (($Cfg | ConvertTo-Json -Depth 20 -Compress) -cne ($SavedLog.resolved_config | ConvertTo-Json -Depth 20 -Compress)) { throw 'saved resolved config differs from snapshot' }
    } else {
        # Older journals without a config snapshot retain strict hash matching.
        if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) { $ExitCode = 2; throw "config not found: $Config" }
        $ConfigText = Read-Text $Config; $Cfg = $ConfigText | ConvertFrom-Json
    }
    if (-not $Out) { $Out = Join-Path (Full-Path $Cfg.reviews_dir) ([IO.Path]::GetFileNameWithoutExtension($Plan)) }
    $Out = Full-Path $Out; $OutRel = Relative-Path $Out
    if ($Status) {
        # Windows PowerShell turns redirected native stderr into an ErrorRecord.
        $ErrorActionPreference = 'Continue'
        $progress = @(& git -C $Root show ('HEAD:' + $OutRel + '/progress.md') 2>$null)
        $progressExit = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        $recorded = @(); $column = -1
        if ($progressExit -eq 0) {
            foreach ($line in $progress) {
                if ($line -notmatch '^\s*\|') { continue }
                $cells = @(Table-Cells $line)
                if ($cells -contains 'Task') { $column = [array]::IndexOf($cells, 'Task'); continue }
                if ($column -ge 0 -and $column -lt $cells.Count -and $cells[$column] -match '^(?:Task\s+)?(\d+)$') { $recorded += [int]$Matches[1] }
            }
        }
        foreach ($heading in @(Get-Headings $PlanText)) {
            if ($heading.Text -notmatch '^### Task (\d+):') { continue }
            $number = [int]$Matches[1]; $prefix = 'task {0:D2}: ' -f $number
            $file = Join-Path $Out ('task-{0:D2}-stage.json' -f $number)
            if ($number -in $recorded) { Write-Output ($prefix + 'recorded') }
            elseif (Test-Path -LiteralPath $file) {
                try { $s = Read-Text $file | ConvertFrom-Json; Write-Output ($prefix + "$($s.stage) (head $($s.head), written $($s.written))") }
                catch { Write-Output ($prefix + 'invalid stage (pending)') }
            } else { Write-Output ($prefix + 'not started') }
        }
        exit 0
    }
    if ($Task -lt 0) { throw 'Task must be nonnegative' }
    $BaseSha = @(Invoke-Git @('rev-parse', '--verify', ($Base + '^{commit}')))[0]
    # Codex implements on the sol tier (1.0.6), codex.model when a config written before 1.0.6 lacks it.
    if (-not $Model) { $Model = $Cfg.codex.sol_model }; if (-not $Model) { $Model = $Cfg.codex.model }; if (-not $Effort) { $Effort = $Cfg.codex.effort.implement }
    if (-not $Model -or -not $Effort -or $Cfg.codex.windows_sandbox -notin @('unelevated', 'elevated')) { throw 'missing model/effort or invalid Windows sandbox config' }
    if ($Effort -ceq 'ultra') { throw 'effort ultra is not allowed: it delegates on its own, which makes a run nondeterministic; use max at most' }
    if (@('low', 'medium', 'high', 'xhigh', 'max') -cnotcontains $Effort) { throw "effort must be low, medium, high, xhigh or max, not '$Effort'" }
    if (-not $Cfg.verification_commands.Count) { throw 'config needs verification_commands' }
    $SchemaPath = Join-Path $PSScriptRoot 'codex-result.schema.json'
    $SchemaText = Read-Text $SchemaPath; $Schema = $SchemaText | ConvertFrom-Json; Assert-Schema $Schema
    $TaskText = Get-Section $PlanText ("^### Task ${Task}:") '^### Task \d+:'
    $Shared = Get-Section $PlanText '^## Shared interfaces\s*$' '^## |^### Task \d+:'
    $Constraints = Get-Section $PlanText '^## Global Constraints\s*$' '^## |^### Task \d+:'
    $Allowed = @(Get-Allowed $TaskText)
    $StagePath = Join-Path $Out ($Stem + '-stage.json'); $StageRel = Relative-Path $StagePath
    $SessionPath = Join-Path $Out ($Stem + '-session.txt'); $SessionRel = Relative-Path $SessionPath
    $NotesPath = Join-Path $Out ($Stem + '-notes.md'); $NotesRel = Relative-Path $NotesPath
    $script:OwnedHashes = @{}
    $Codex = @(Get-ChildItem "$env:USERPROFILE/.vscode/extensions/openai.chatgpt-*/bin/windows-x86_64/codex.exe" | Sort-Object LastWriteTime -Descending | Select-Object -First 1)[0].FullName
    if (-not $Codex) { throw 'Codex executable not found in VS Code extensions' }
    $inputFiles = @($Plan, $Config, $SchemaPath) + @($Context | ForEach-Object { Full-Path $_ })
    if ($Fix) { $inputFiles += $Fix }
    $inputs = @($inputFiles | ForEach-Object { [ordered]@{ path = $_; hash = Hash-File $_ } })
    $identity = [ordered]@{ root = $Root; task = $Task; kind = $Kind; base = $BaseSha; model = $Model; effort = $Effort; frozen = @($Frozen); out = $Out; inputs = $inputs }
    $fingerprint = Hash-Text ($identity | ConvertTo-Json -Depth 20 -Compress)
    if ($DryRun) {
        foreach ($finding in $Findings) {
            $id = if ($finding) { $finding.id } else { 'implementation' }
            $packetText = New-Packet $finding
            $attempt = 1
            $resumeId = ''
            if ($Resume) {
                if (-not (Test-Path -LiteralPath $LogPath)) { throw 'no saved job log to resume' }
                $saved = Read-Text $LogPath | ConvertFrom-Json
                Assert-SavedInputs $saved
                $job = @($saved.jobs | Where-Object { $_.id -eq $id })[0]
                if ($job -and $job.state -eq 'completed') { Write-Output ('completed job: ' + $id); continue }
                if ($job -and $job.state -ne 'new') {
                    if (-not $job.session -or -not (Test-Path -LiteralPath $SessionPath)) { throw 'interrupted job session id missing' }
                    $resumeId = $job.session
                    $packetText = (Read-Text $job.packet) + (Resume-Text $job)
                    $attempt = $job.attempts.Count + 1
                }
            }
            Write-Output $packetText
            Write-Output ("codex-task: task {0:D2}, model {1}, effort {2}, sandbox {3}, base {4}" -f $Task, $Model, $Effort, $Cfg.codex.windows_sandbox, $BaseSha)
            Show-Command (Join-Path $LogDir ($id + '-packet.md')) @(Codex-Arguments (Join-Path $LogDir ($id + '-attempt-' + $attempt + '-result.json')) $resumeId) (Join-Path $LogDir ($id + '-attempt-' + $attempt + '-events.jsonl'))
        }
        exit 0
    }
    [IO.Directory]::CreateDirectory($Out) | Out-Null
    [IO.Directory]::CreateDirectory($LogDir) | Out-Null
    # Only one task/round process can own this journal at a time.
    $Lock = [IO.File]::Open((Join-Path $LogDir 'runner.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
    if (Test-Path -LiteralPath $LogPath) {
        $Log = Read-Text $LogPath | ConvertFrom-Json
        Assert-SavedInputs $Log
    } else {
        if ($Resume -or $Restart) { throw 'no saved job log to resume or restart' }
        $jobs = @()
        foreach ($finding in $Findings) {
            $id = if ($finding) { $finding.id } else { 'implementation' }
            $packet = Join-Path $LogDir ($id + '-packet.md'); Write-Text $packet (New-Packet $finding)
            $jobs += [pscustomobject]@{ id = $id; state = 'new'; packet = $packet; packet_hash = Hash-File $packet; result = ''; events = ''; attempts = @(); session = ''; snapshot = @(); guard_snapshot = @(); start_head = ''; disposition = $null; sha = ''; paths = @(); message = ''; commit_hashes = @() }
        }
        $Log = [pscustomobject]@{ fingerprint = $fingerprint; inputs = $identity; config_text = $ConfigText; config_text_hash = (Hash-Text $ConfigText); resolved_config = $Cfg; current_job = ''; jobs = $jobs }
        Save-Log
    }
    $running = @($Log.jobs | Where-Object { $_.state -eq 'running' })[0]
    if ($Note -and -not $running) { throw '-Note needs a rejected or interrupted job to resume or restart' }
    # Validate and read the note, and adopt a repository-local one into the job's snapshot, before
    # Restart-Job restores the tree: otherwise a new note file would count as draft and be deleted.
    $script:NoteText = $null
    if ($Note) { Read-Note $running | Out-Null }
    if ($Restart) { Restart-Job }
    if (-not (Test-Path -LiteralPath $StagePath)) { Write-Stage 'dispatched' '' }
    $savedStage = Read-Text $StagePath | ConvertFrom-Json
    if ($savedStage.task -ne $Task -or $savedStage.base -ne $BaseSha) { throw 'stage task/base mismatch' }
    $script:OwnedHashes[$StageRel] = Hash-File $StagePath
    $script:OwnedHashes[$SessionRel] = Hash-File $SessionPath
    foreach ($Job in $Log.jobs) {
        $script:Attempted = $false
        if ($Job.state -eq 'completed') {
            if ($Job.sha) { Invoke-Git @('merge-base', '--is-ancestor', $Job.sha, 'HEAD') | Out-Null }
            if ((Test-Path -LiteralPath $SessionPath) -and (Read-Text $SessionPath).Trim() -eq $Job.session) { Clear-Session }
            continue
        }
        $Log.current_job = $Job.id
        if ((Hash-File $Job.packet) -ne $Job.packet_hash) { throw 'immutable packet changed' }
        if ($Job.state -eq 'committing' -and (Recover-Commit $Job)) { continue }
        if ($Job.state -in @('validated', 'committing')) {
            # The Codex call already succeeded. Retry only validation and commit, not the concern.
            if (-not $Job.session -or -not (Test-Path -LiteralPath $SessionPath)) { throw 'interrupted job session id missing' }
            $Result = Read-Text $Job.result | ConvertFrom-Json
        } else {
            $resumeId = ''
            if ($Job.state -eq 'running') {
                if (-not $Resume) { throw 'interrupted job exists; use -Resume' }
                if (-not $Job.session -or -not (Test-Path -LiteralPath $SessionPath)) { throw 'interrupted job session id missing' }
                if ((Read-Text $SessionPath).Trim() -ne $Job.session) { throw 'saved session file does not match job' }
                $resumeId = $Job.session
            } else {
                if (Test-Path -LiteralPath $SessionPath) { throw 'unowned session file exists; recover its job first' }
                $Job.snapshot = @(Get-Snapshot); $Job.guard_snapshot = @(Get-GuardSnapshot); $Job.start_head = Get-Head
            }
            $attempt = $Job.attempts.Count + 1
            $Job.result = Join-Path $LogDir ($Job.id + '-attempt-' + $attempt + '-result.json')
            $Job.events = Join-Path $LogDir ($Job.id + '-attempt-' + $attempt + '-events.jsonl')
            $Job.attempts = @($Job.attempts) + @([pscustomobject]@{ result = $Job.result; events = $Job.events })
            $Job.state = 'running'; Save-Log
            $script:OwnedHashes[$StageRel] = Hash-File $StagePath
            $script:OwnedHashes[$SessionRel] = Hash-File $SessionPath
            # The packet file never changes; a resumed attempt appends why it stopped and the note.
            $inputPath = Join-Path $LogDir ($Job.id + '-attempt-' + $attempt + '-input.md')
            Write-Text $inputPath ((Read-Text $Job.packet) + $(if ($resumeId) { Resume-Text $Job } else { '' }))
            Invoke-Codex $Job $resumeId $inputPath
            $script:Attempted = $true
        }
        $provenance = Get-Provenance $Job.events $Model $Effort
        if ($Job.session -ne $provenance.session) { throw 'session log disagrees with events' }
        $Result = Read-Text $Job.result | ConvertFrom-Json; Assert-Result $Result $Schema
        $Result.session_id = $provenance.session
        Write-Text $Job.result (($Result | ConvertTo-Json -Depth 20) + $NL)
        if ($Result.status -ne 'ready') {
            $ExitCode = 3
            throw ("$($Result.status): " + ($Result.blockers -join '; ') + '; session ' + $Job.session)
        }
        if ($Job.state -eq 'running' -and $script:CodexExit -ne 0) { throw "Codex exited $script:CodexExit; session $($Job.session)" }
        $Paths = @(Assert-Paths $Result $Job)
        Assert-Guards $Job
        foreach ($command in $Cfg.verification_commands) {
            Push-Location $Root
            try { & powershell -NoProfile -ExecutionPolicy Bypass -Command $command; $checkExit = $LASTEXITCODE }
            finally { Pop-Location }
            if ($checkExit -ne 0) { throw "verification exited ${checkExit}: $command" }
        }
        $afterChecks = @(Assert-Paths $Result $Job)
        Assert-Guards $Job
        if (($Paths -join [char]0) -cne ($afterChecks -join [char]0)) { throw 'verification changed implementation paths' }
        Assert-Dispositions $Result $Paths $Job
        if (-not (Test-Path -LiteralPath $NotesPath)) { throw 'notes file missing' }
        $notes = Read-Text $NotesPath
        if (@([regex]::Matches($notes, '\S+')).Count -gt 300) { throw 'notes exceed 300 words' }
        if ($Fix) { $Job.disposition = $Result.dispositions[0] }
        $Job.commit_hashes = @($Paths | ForEach-Object { [pscustomobject]@{ path = $_; hash = Hash-File (Full-Path $_) } })
        $Job.state = 'validated'; $Job.paths = @($Paths); Save-Log
        if ($Paths.Count) {
            $subject = if ($Fix) { $Result.commits[0].subject } else { $Result.summary }
            $subject = ($subject -split '\r?\n')[0].Trim()
            if (-not $subject) { throw 'empty commit summary' }
            # A subject the task names, in backticks or double quotes (its commit step's subject), is kept
            # whole whatever its length; only a subject of Codex's own, and every fix subject, is cut to 70.
            $named = -not $Fix -and ($TaskText.Contains('`' + $subject + '`') -or $TaskText.Contains('"' + $subject + '"'))
            if (-not $named -and $subject.Length -gt 70) { $subject = $subject.Substring(0, 70) }
            # The body is the first notes paragraph that is not only a heading.
            $paragraph = $subject
            foreach ($block in ($notes.Trim() -split '\r?\n\s*\r?\n')) {
                $kept = (@($block -split '\r?\n' | Where-Object { $_ -notmatch '^\s*#' }) -join $NL).Trim()
                if ($kept) { $paragraph = $kept; break }
            }
            $Job.message = $subject + $NL + $NL + $paragraph + $NL
            $Job.state = 'committing'; Save-Log
            $messagePath = Join-Path $LogDir ($Job.id + '-commit.txt'); Write-Text $messagePath $Job.message
            # Never include workflow trail paths, even if Codex reported them as changed.
            & git -C $Root --literal-pathspecs add -- @Paths
            if ($LASTEXITCODE -ne 0) { throw "git add exited $LASTEXITCODE" }
            & git -C $Root --literal-pathspecs commit -F $messagePath -- @Paths
            if ($LASTEXITCODE -ne 0) { throw "git commit exited $LASTEXITCODE" }
            Complete-Job $Job (Get-Head)
        } else { Complete-Job $Job '' }
    }
    if ($Fix) {
        $responseTitle = '# Response: ' + $Stem + ' ' + $Kind
        $rows = @($responseTitle, '', '| Id | Disposition | Detail |', '|---|---|---|')
        foreach ($job in $Log.jobs) {
            if ($job.state -ne 'completed' -or -not $job.disposition -or ($job.disposition.disposition -eq 'fixed' -and -not $job.sha)) { throw 'incomplete response jobs' }
            $detail = $job.disposition.detail
            if ($job.disposition.disposition -eq 'fixed') { $detail = $job.sha + ': ' + $detail }
            $detail = $detail.Replace('|', '\|').Replace("`r", '').Replace("`n", '<br>')
            $rows += '| ' + $job.id + ' | ' + $job.disposition.disposition + ' | ' + $detail + ' |'
        }
        Write-Atomic (Join-Path $Out ($Stem + '-' + $Kind + '-response.md')) (($rows -join $NL) + $NL)
    }
    Clear-Session
    Write-Stage $StageName ''
    $head = Get-Head; $commits = @($Log.jobs | Where-Object { $_.sha }).Count
    $lastSession = if ($Log.jobs.Count) { $Log.jobs[-1].session } else { '' }
    Write-Output ("OK task {0:D2} base {1} head {2} commits {3} session {4}" -f $Task, $BaseSha, $head, $commits, $lastSession)
    exit 0
} catch {
    $message = $_.Exception.Message
    # Keep why a Codex attempt failed, so -Resume and -Restart can tell the next attempt.
    if ($script:Attempted -and $Job -and $Job.state -eq 'running') {
        try { $Job | Add-Member -NotePropertyName failure -NotePropertyValue $message -Force; Save-Log } catch { }
    }
    Write-Output ('FAIL ' + $message)
    exit $ExitCode
} finally {
    if ($Lock) { $Lock.Dispose() }
}
