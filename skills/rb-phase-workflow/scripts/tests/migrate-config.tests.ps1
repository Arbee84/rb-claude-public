# Windows PowerShell 5.1. migrate-config.ps1 (1.0.7), asserted through `powershell -File` the way the
# entry step runs it. Copies of the None Will Rise fixture (1.0.5) and the legacy 1.0.3 fixture in a
# throwaway folder migrate to VERSION: each default change lands, a value the owner changed is kept,
# the text keeps its key order and formatting, check-config.ps1 passes on the result, a second run
# changes nothing, -DryRun writes nothing, and a newer skill_version or an unreadable config exits 1.
# templates/migrations.json holds one step for every version from 1.0.0 to VERSION, so a release that
# forgets its entry fails here, and a 1.0.0 config migrated to VERSION holds every default of
# templates/config.json and nothing else, so a default changed, added or dropped without a migration
# fails too. Nothing outside TEMP is written.
#     powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-phase-workflow/scripts/tests/migrate-config.tests.ps1
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$skill = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..'))
$migrate = Join-Path $skill 'scripts\migrate-config.ps1'
$checker = Join-Path $skill 'tests\check-config.ps1'
$nwr = Join-Path $skill 'tests\nwr.config.json'
$legacy = Join-Path $skill 'tests\legacy-1.0.3.config.json'
$migrations = Join-Path $skill 'templates\migrations.json'
$version = ([IO.File]::ReadAllText((Join-Path $skill 'VERSION'))).Trim()
$count = 0
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Run([string] $Script, [string[]] $Arguments, [string] $Where = '') {
    # Continue: a script's Write-Error reaches this process as stderr, which is data here.
    $ErrorActionPreference = 'Continue'
    if ($Where -ne '') { Push-Location -LiteralPath $Where }
    try { $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $Script @Arguments 2>&1) }
    finally { if ($Where -ne '') { Pop-Location } }
    $script:code = $LASTEXITCODE
    $script:lastOutput = ($output | ForEach-Object { [string] $_ }) -join [char]10
}
function Write-Text([string] $Path, [string] $Text) {
    [IO.Directory]::CreateDirectory((Split-Path -Parent $Path)) | Out-Null
    [IO.File]::WriteAllText($Path, $Text, $utf8)
}
function Read-Text([string] $Path) { [IO.File]::ReadAllText($Path) }
function Bytes([string] $Path) { [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) }
function Has([string] $Line) { $lastOutput.Split([char]10) -contains $Line }

$work = Join-Path ([IO.Path]::GetTempPath()) ('rb-migrate-config-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($work) | Out-Null
try {
    # None Will Rise (1.0.5): the three 1.0.6 effort defaults change, sol_model is added after model.
    $nwrText = Read-Text $nwr
    $nwrCopy = Join-Path $work 'nwr.json'
    Write-Text $nwrCopy $nwrText
    $before = Bytes $nwrCopy
    Run $migrate @('-Config', $nwrCopy, '-DryRun')
    Assert ($code -eq 0 -and (Has 'changed codex.effort.plan: "xhigh" -> "high" (the 1.0.6 default)') -and (Has "dry run: nothing written to $nwrCopy")) "-DryRun must print the changes: $code $lastOutput"
    Assert ((Bytes $nwrCopy) -eq $before) '-DryRun must write nothing'
    Run $migrate @('-Config', $nwrCopy)
    $expectedLines = @(
        'changed codex.effort.spec: "xhigh" -> "high" (the 1.0.6 default)',
        'changed codex.effort.plan: "xhigh" -> "high" (the 1.0.6 default)',
        'changed codex.effort.implement: "high" -> "medium" (the 1.0.6 default)',
        'added codex.sol_model = "gpt-6-sol" (1.0.6)',
        ('skill_version: "1.0.5" -> "' + $version + '"')
    )
    Assert ($code -eq 0 -and $lastOutput -eq ($expectedLines -join [char]10)) "the None Will Rise migration must print exactly its changes: $code $lastOutput"
    $expected = $nwrText.Replace('"skill_version": "1.0.5"', '"skill_version": "' + $version + '"').Replace(
        '"effort": { "spec": "xhigh", "spec_recheck": "high", "plan": "xhigh", "task": "high", "branch": "xhigh", "implement": "high" }',
        '"effort": { "spec": "high", "spec_recheck": "high", "plan": "high", "task": "high", "branch": "xhigh", "implement": "medium" }').Replace(
        ('"model": "gpt-6-astra",' + [char]10), ('"model": "gpt-6-astra",' + [char]10 + '    "sol_model": "gpt-6-sol",' + [char]10))
    Assert ((Read-Text $nwrCopy) -ceq $expected) "the migrated text must keep every other byte, the key order and the inline effort block: $(Read-Text $nwrCopy)"
    $bytes = [IO.File]::ReadAllBytes($nwrCopy)
    Assert (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB) -and -not ([Array]::IndexOf($bytes, [byte] 13) -ge 0)) 'the migrated config must be UTF-8 without a BOM, LF'
    $cfg = Read-Text $nwrCopy | ConvertFrom-Json
    Assert ($cfg.skill_version -eq $version -and $cfg.codex.sol_model -eq 'gpt-6-sol' -and $cfg.codex.effort.implement -eq 'medium' -and $cfg.codex.effort.spec -eq 'high' -and $cfg.codex.effort.plan -eq 'high' -and $cfg.codex.auth_accounts -eq 2) 'the migrated values'
    Run $checker @('-Config', $nwrCopy)
    Assert ($code -eq 0 -and $lastOutput.Contains('complete: ')) "check-config.ps1 must pass on the migrated None Will Rise config: $code $lastOutput"
    $after = Bytes $nwrCopy
    Run $migrate @('-Config', $nwrCopy)
    Assert ($code -eq 0 -and $lastOutput -eq ('skill_version "' + $version + '" is current: nothing to migrate') -and (Bytes $nwrCopy) -eq $after) "a second run must change nothing: $code $lastOutput"
    Write-Output 'PASS the None Will Rise fixture migrates to the new defaults, keeps its formatting, passes the checker, and a second run changes nothing'

    # The owner's choices are kept: an effort set away from the old default, a sol_model already set.
    $owned = Join-Path $work 'owned.json'
    Write-Text $owned ($nwrText.Replace('"plan": "xhigh"', '"plan": "max"').Replace(('"model": "gpt-6-astra",' + [char]10), ('"model": "gpt-6-astra",' + [char]10 + '    "sol_model": "gpt-6-astra",' + [char]10)))
    Run $migrate @('-Config', $owned)
    Assert ($code -eq 0 -and (Has "kept codex.effort.plan = `"max`", the owner's choice (the 1.0.6 default is `"high`")") -and (Has "kept codex.sol_model = `"gpt-6-astra`", the owner's choice (the 1.0.6 default is `"gpt-6-sol`")") -and (Has 'changed codex.effort.spec: "xhigh" -> "high" (the 1.0.6 default)')) "an owner-changed value must be kept and reported: $code $lastOutput"
    $cfg = Read-Text $owned | ConvertFrom-Json
    Assert ($cfg.codex.effort.plan -eq 'max' -and $cfg.codex.sol_model -eq 'gpt-6-astra' -and $cfg.codex.effort.implement -eq 'medium' -and $cfg.skill_version -eq $version) 'the owner values stay, the defaults move'
    Write-Output "PASS a value the owner changed is kept and reported as the owner's choice"

    # The legacy 1.0.3 fixture: the keys 1.0.4 dropped are removed, then the 1.0.6 defaults land.
    $legacyText = Read-Text $legacy
    $legacyCopy = Join-Path $work 'legacy.json'
    Write-Text $legacyCopy $legacyText
    Run $migrate @('-Config', $legacyCopy)
    $expectedLines = @(
        'removed commit.co_author (dropped in 1.0.4)',
        'removed commit.codex_co_author (dropped in 1.0.4)',
        'removed checks.em_dash (dropped in 1.0.4)',
        'changed codex.effort.spec: "xhigh" -> "high" (the 1.0.6 default)',
        'changed codex.effort.plan: "xhigh" -> "high" (the 1.0.6 default)',
        'changed codex.effort.implement: "high" -> "medium" (the 1.0.6 default)',
        'added codex.sol_model = "gpt-6-sol" (1.0.6)',
        ('skill_version: "1.0.3" -> "' + $version + '"')
    )
    Assert ($code -eq 0 -and $lastOutput -eq ($expectedLines -join [char]10)) "the legacy fixture must migrate, removing the dropped keys first: $code $lastOutput"
    $cfg = Read-Text $legacyCopy | ConvertFrom-Json
    Assert ($cfg.codex.effort.implement -eq 'medium' -and $cfg.codex.effort.plan -eq 'high' -and $cfg.codex.effort.spec -eq 'high' -and $cfg.commit.staging -ne $null) 'the legacy values'
    Assert (-not ($cfg.commit.PSObject.Properties.Name -contains 'co_author') -and -not ($cfg.commit.PSObject.Properties.Name -contains 'codex_co_author') -and -not ($cfg.checks.PSObject.Properties.Name -contains 'em_dash')) 'the keys 1.0.4 dropped are gone'
    $expected = $legacyText.Replace('"skill_version": "1.0.3"', '"skill_version": "' + $version + '"').Replace(
        ('"checks": {' + [char]10 + '    "em_dash": { "allowed": ["docs/references"] }' + [char]10 + '  },'), '"checks": {},').Replace(
        ('"commit": {' + [char]10 + '    "co_author": "Claude Opus 5.5 <noreply@anthropic.com>",' + [char]10 + '    "codex_co_author": "Codex gpt-6-astra <noreply@openai.com>",' + [char]10), ('"commit": {' + [char]10)).Replace(
        '"effort": { "spec": "xhigh", "spec_recheck": "high", "plan": "xhigh", "task": "high", "branch": "xhigh", "implement": "high" }',
        '"effort": { "spec": "high", "spec_recheck": "high", "plan": "high", "task": "high", "branch": "xhigh", "implement": "medium" }').Replace(
        ('"model": "gpt-6-astra",' + [char]10), ('"model": "gpt-6-astra",' + [char]10 + '    "sol_model": "gpt-6-sol",' + [char]10))
    Assert ((Read-Text $legacyCopy) -ceq $expected) "a removed key takes its line and its comma, and nothing else: $(Read-Text $legacyCopy)"
    Run $checker @('-Config', $legacyCopy)
    Assert ($code -eq 0) "check-config.ps1 must pass on the migrated legacy config: $code $lastOutput"
    $after = Bytes $legacyCopy
    Run $migrate @('-Config', $legacyCopy)
    Assert ($code -eq 0 -and (Bytes $legacyCopy) -eq $after) "a second legacy run must change nothing: $code $lastOutput"
    # Removals in an inline block and of a last member; a key already absent is fine.
    $inline = Join-Path $work 'inline.json'
    Write-Text $inline $legacyText.Replace(
        ('"commit": {' + [char]10 + '    "co_author": "Claude Opus 5.5 <noreply@anthropic.com>",' + [char]10 + '    "codex_co_author": "Codex gpt-6-astra <noreply@openai.com>",' + [char]10 + '    "staging": "git add <paths> && git commit -F <msg> -- <paths>"' + [char]10 + '  },'),
        ('"commit": { "staging": "git add <paths> && git commit -F <msg> -- <paths>", "codex_co_author": "Codex gpt-6-astra <noreply@openai.com>" },')).Replace(
        '"em_dash": { "allowed": ["docs/references"] }', ('"sim_types": { "roots": ["src/sim"] },' + [char]10 + '    "em_dash": { "allowed": ["docs/references"] }'))
    Run $migrate @('-Config', $inline)
    $text = Read-Text $inline
    Assert ($code -eq 0 -and -not (Has 'removed commit.co_author (dropped in 1.0.4)') -and (Has 'removed commit.codex_co_author (dropped in 1.0.4)') -and (Has 'removed checks.em_dash (dropped in 1.0.4)')) "an absent key is not reported, present ones are removed: $code $lastOutput"
    Assert ($text.Contains('"commit": { "staging": "git add <paths> && git commit -F <msg> -- <paths>" },') -and $text.Contains(('"checks": {' + [char]10 + '    "sim_types": { "roots": ["src/sim"] }' + [char]10 + '  },'))) "a last member leaves with the comma before it: $text"
    Run $checker @('-Config', $inline)
    Assert ($code -eq 0) "check-config.ps1 must pass after inline removals: $code $lastOutput"
    Write-Output 'PASS the legacy 1.0.3 fixture migrates without the keys 1.0.4 dropped, and a second run changes nothing'

    # A 1.0.0 config (CRLF, with a BOM): the 1.0.1 co-author default and models block, then the 1.0.6 defaults.
    $old = Join-Path $work 'old.json'
    $oldText = $nwrText.Replace('"skill_version": "1.0.5"', '"skill_version": "1.0.0"').Replace(
        '"staging": "git add <paths> && git commit -F <msg> -- <paths>"',
        ('"co_author": "Claude Fable 5.1 <noreply@anthropic.com>",' + [char]10 + '    "staging": "git add <paths> && git commit -F <msg> -- <paths>"'))
    [IO.File]::WriteAllText($old, $oldText.Replace([string][char]10, [string][char]13 + [char]10), (New-Object Text.UTF8Encoding($true)))
    Run $migrate @('-Config', $old)
    Assert ($code -eq 0 -and (Has 'changed commit.co_author: "Claude Fable 5.1 <noreply@anthropic.com>" -> "Claude Opus 5.5 <noreply@anthropic.com>" (the 1.0.1 default)') -and (Has 'added models.opus = "opus" (1.0.1)') -and (Has 'added models.sonnet = "sonnet" (1.0.1)')) "a 1.0.0 config must take the 1.0.1 defaults: $code $lastOutput"
    $text = Read-Text $old
    $bytes = [IO.File]::ReadAllBytes($old)
    Assert (-not ($bytes[0] -eq 0xEF) -and -not $text.Contains([string][char]13) -and $text.Contains(('"models": {' + [char]10 + '    "opus": "opus",' + [char]10 + '    "sonnet": "sonnet"' + [char]10 + '  }'))) "a CRLF config with a BOM is written LF without one, and an empty block opens like the template's: $text"
    Assert ((Has 'removed commit.co_author (dropped in 1.0.4)') -and -not $text.Contains('co_author')) "the co-author key 1.0.1 changed is removed in 1.0.4: $lastOutput"
    Run $checker @('-Config', $old)
    Assert ($code -eq 0) "check-config.ps1 must pass on the migrated 1.0.0 config: $code $lastOutput"
    Write-Output 'PASS a 1.0.0 config takes every step, and is written LF without a BOM'

    # Refusals: a newer skill_version, a missing file, a file that is not JSON, a missing migrations step.
    $newer = Join-Path $work 'newer.json'
    Write-Text $newer $nwrText.Replace('"skill_version": "1.0.5"', '"skill_version": "9.9.9"')
    $before = Bytes $newer
    Run $migrate @('-Config', $newer)
    Assert ($code -eq 1 -and $lastOutput.Contains('newer than this skill') -and (Bytes $newer) -eq $before) "a newer skill_version must exit 1 and write nothing: $code $lastOutput"
    Run $migrate @('-Config', (Join-Path $work 'absent.json'))
    Assert ($code -eq 1 -and $lastOutput.Contains('no config at')) "a missing config must exit 1: $code $lastOutput"
    $broken = Join-Path $work 'broken.json'
    Write-Text $broken '{ "skill_version": "1.0.5", '
    Run $migrate @('-Config', $broken)
    Assert ($code -eq 1 -and $lastOutput.Contains('not JSON')) "a config that is not JSON must exit 1: $code $lastOutput"
    $short = Join-Path $work 'short-migrations.json'
    Write-Text $short '{ "steps": [ { "from": "1.0.5", "to": "1.0.6", "changes": [], "added": [] } ] }'
    $gap = Join-Path $work 'gap.json'
    Write-Text $gap $nwrText
    Run $migrate @('-Config', $gap, '-Migrations', $short)
    Assert ($code -eq 1 -and $lastOutput.Contains('no step from 1.0.6') -and (Read-Text $gap) -ceq $nwrText) "a missing migrations step must exit 1 and write nothing: $code $lastOutput"
    Write-Output 'PASS a newer skill_version, an unreadable config and a missing step exit 1 and write nothing'

    # -Root: run from outside any repository, the default -Config resolves under the named root.
    $repo = Join-Path $work 'repo'
    $outside = Join-Path $work 'outside'
    [IO.Directory]::CreateDirectory($outside) | Out-Null
    Write-Text (Join-Path $repo '.claude\rb-phase-workflow.json') $nwrText
    $ErrorActionPreference = 'Continue'
    & git -C $repo init -q 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Run $migrate @('-Root', $repo) $outside
    $cfg = Read-Text (Join-Path $repo '.claude\rb-phase-workflow.json') | ConvertFrom-Json
    Assert ($code -eq 0 -and $cfg.skill_version -eq $version) "-Root must migrate the named repository's config: $code $lastOutput"
    Write-Output 'PASS -Root migrates the config of the repository it names'

    # Every version from 1.0.0 to VERSION has its step, in order, and the migrated 1.0.0 baseline agrees
    # with the template, so a release that forgets its entry, or changes a default without one, fails here.
    $m = Read-Text $migrations | ConvertFrom-Json
    $steps = @($m.steps)
    $at = '1.0.0'
    foreach ($step in $steps) {
        Assert ($step.from -eq $at -and ([version] $step.to) -gt ([version] $step.from)) "migrations.json must step from $at, not from $($step.from) to $($step.to)"
        $at = $step.to
    }
    Assert ($at -eq $version) "migrations.json must reach VERSION $version; its last step ends at $at"
    $templatePath = Join-Path $skill 'templates\config.json'
    $template = Read-Text $templatePath | ConvertFrom-Json
    Assert ($template.skill_version -eq $version) "templates/config.json must carry skill_version $version"
    # The template's complete default set is what a 1.0.0 config migrated to VERSION holds: the 1.0.0
    # config built above (the None Will Rise text at 1.0.0 with the Fable co-author) is migrated again,
    # and every leaf key and value of it and of the template must agree both ways, except these keys,
    # which a project fills in at setup and whose template value is only a placeholder:
    $setupKeys = [ordered] @{
        'product' = 'the product name, asked at setup'
        'description' = "the project's stack in one line, written at setup"
        'owner_notes' = "the owner's notes file, found or created at setup"
        'spec' = "the design spec's path, set at setup"
        'plans_dir' = "the project's plan folder, set at setup"
        'reviews_dir' = "the project's review folder, set at setup"
        'spec_reviews_dir' = "the project's spec review folder, set at setup"
        'consults_dir' = "the project's consult folder, set at setup"
        'handoffs_dir' = "the project's handoff folder, set at setup"
        'results' = "the project's results file pattern, set at setup"
        'phase_pattern' = "the project's phase branch pattern, set at setup"
        'verification_commands' = "the project's suite, the bootstrap value until phase 1"
        'suite_shape' = "what the project's passing suite prints"
        'python_root' = "the project's Python tree, empty without one"
        'python_allow' = "the project's Python import allowlist"
        'python' = "the project's Python interpreter"
        'exclude' = "the project's pathspecs left out of every reviewed diff"
        'checks' = "the project's optional profile checks and their roots"
        'text_rules' = "the project's own text rules"
        'commit.push' = 'false when the project has no origin remote, absent (true) otherwise'
        'codex.auth_accounts' = "the number of Codex logins on the owner's machine"
    }
    function Test-SetupKey([string] $Path) { foreach ($k in $setupKeys.Keys) { if ($Path -eq $k -or $Path.StartsWith($k + '.')) { return $true } }; return $false }
    # Every leaf as path -> compact JSON; an empty object is a leaf of its own, "{}".
    function Get-Leaves($Node, [string] $Prefix, [hashtable] $Into) {
        if ($Node -is [Management.Automation.PSCustomObject]) {
            $names = @($Node.PSObject.Properties | ForEach-Object { $_.Name })
            if ($names.Count -eq 0 -and $Prefix -ne '') { $Into[$Prefix] = '{}' }
            foreach ($n in $names) { Get-Leaves $Node.$n $(if ($Prefix -eq '') { $n } else { "$Prefix.$n" }) $Into }
        } else { $Into[$Prefix] = ConvertTo-Json -InputObject $Node -Compress }
    }
    function Get-Leaf($Leaves, [string] $Path) {
        # A path is present as a leaf, or as the parent of leaves.
        if ($Leaves.ContainsKey($Path)) { return $Leaves[$Path] }
        foreach ($k in $Leaves.Keys) { if ($k.StartsWith($Path + '.')) { return '(an object)' } }
        return $null
    }
    function Test-TemplateDefaults([string] $TemplatePath, [string] $MigrationsPath) {
        $failures = @()
        $template = @{}
        Get-Leaves (Read-Text $TemplatePath | ConvertFrom-Json) '' $template
        $baseline = Join-Path $work ('baseline-' + [guid]::NewGuid().ToString('N') + '.json')
        Write-Text $baseline $oldText
        Run $migrate @('-Config', $baseline, '-Migrations', $MigrationsPath)
        if ($code -ne 0) { return ,@("the 1.0.0 baseline must migrate: $code $lastOutput") }
        $migrated = @{}
        Get-Leaves (Read-Text $baseline | ConvertFrom-Json) '' $migrated
        foreach ($path in $migrated.Keys) {
            if (Test-SetupKey $path) { continue }
            if (-not $template.ContainsKey($path)) { $failures += "templates/config.json lacks $path, which the migrated 1.0.0 baseline holds as $($migrated[$path])" }
            elseif ($template[$path] -cne $migrated[$path]) { $failures += "templates/config.json $path is $($template[$path]), but the migrated 1.0.0 baseline holds $($migrated[$path])" }
        }
        foreach ($path in $template.Keys) {
            if (Test-SetupKey $path) { continue }
            if (-not $migrated.ContainsKey($path)) { $failures += "templates/config.json carries $path = $($template[$path]), which no migration gives the 1.0.0 baseline" }
        }
        # Every path a migration step names ends where its last step leaves it: a changed or added path
        # is in the template with that value, a removed one is not, setup keys included.
        $final = [ordered] @{}
        foreach ($step in @((Read-Text $MigrationsPath | ConvertFrom-Json).steps)) {
            foreach ($c in @($step.changes)) { if ($null -ne $c) { $final[$c.path] = ConvertTo-Json -InputObject $c.to -Compress } }
            foreach ($a in @($step.added)) { if ($null -ne $a) { $final[$a.path] = ConvertTo-Json -InputObject $a.value -Compress } }
            foreach ($r in @($step.removed)) { if ($null -ne $r) { $final[$r.path] = $null } }
        }
        foreach ($path in $final.Keys) {
            $has = Get-Leaf $template $path
            if ($null -eq $final[$path]) { if ($null -ne $has) { $failures += "templates/config.json still carries $path, which a migration removes" } }
            elseif ($null -eq $has) { $failures += "templates/config.json lacks $path, which a migration sets to $($final[$path])" }
            elseif ($has -cne $final[$path]) { $failures += "templates/config.json $path is $has, but the last migration of it says $($final[$path])" }
        }
        return ,$failures
    }
    $failures = Test-TemplateDefaults $templatePath $migrations
    Assert ($failures.Count -eq 0) "templates/config.json must hold exactly the migrated defaults: $($failures -join '; ')"
    # The check itself, on copies of the template: a default changed without a migration, and a default
    # dropped without one, must each fail it (Codex review of efca5fe..2dc85c5, P2).
    $templateText = Read-Text $templatePath
    foreach ($mutation in @(
        @('codex.model changed without a migration', 'codex.model', '"model": "gpt-6-astra",', '"model": "gpt-7-astra",'),
        @('models.sonnet removed without a migration', 'models.sonnet', ('"opus": "opus",' + [char]10 + '    "sonnet": "sonnet"'), '"opus": "opus"')
    )) {
        $mutated = $templateText.Replace($mutation[2], $mutation[3])
        Assert ($mutated -cne $templateText) "the mutation '$($mutation[0])' must change the template copy"
        $copy = Join-Path $work ('template-' + $mutation[1] + '.json')
        Write-Text $copy $mutated
        $failures = Test-TemplateDefaults $copy $migrations
        Assert (@($failures | Where-Object { $_.Contains($mutation[1]) }).Count -gt 0) "the template check must fail on $($mutation[0]); it reported: $($failures -join '; ')"
    }
    Assert ((Read-Text $templatePath) -ceq $templateText) 'the mutation cases must leave the real template untouched'
    foreach ($fixture in @($nwr, $legacy)) {
        $v = (Read-Text $fixture | ConvertFrom-Json).skill_version
        Assert (([version] $v) -ge [version] '1.0.0' -and ([version] $v) -lt ([version] $version)) "fixture $fixture must stay behind VERSION as a migration input, at $v"
    }
    Write-Output "PASS migrations.json steps from 1.0.0 to $version with no gap, and agrees with the template"
    Write-Output "PASS $count migrate-config assertions"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
