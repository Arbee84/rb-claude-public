# Windows PowerShell 5.1. The consult script of /rb-codex-consult, against a fake codex first on PATH in a
# throwaway git repository in TEMP: a dry run exits 0, names the subject, model and effort, calls no
# codex and writes nothing; a missing brief exits 1; a live run assembles a record from the brief and
# the answer (AGREE exits 0, PARTLY and DISAGREE exit 3); a failed, silent or verdictless codex exits 4
# and records nothing; a recorded round is refused before codex; round 2 carries round 1's answer and
# Claude's response and refuses to run before round 1; -Context is embedded; -OutDir is created; outside
# a git repository the current directory serves as the working directory. The real Codex CLI is never
# called and nothing outside TEMP is written.
$ErrorActionPreference = 'Stop'
# A fake codex stands in: codex-cli.ps1's proxy check (1.0.17) must not ask the real endpoint.
$env:RB_CODEX_PROXY_CHECK_URL = 'off'
$utf8 = New-Object Text.UTF8Encoding($false)
$target = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\codex-consult.ps1'))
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
function Status { return ((& git -C $repo status --porcelain --untracked-files=all) -join [char]10) }
function Run([string[]] $ScriptArgs, [switch] $Live, [string] $In = '') {
    $ErrorActionPreference = 'Continue'
    $extra = @('-DryRun')
    if ($Live) { $extra = @() }
    if ($In -eq '') { $In = $repo }
    Push-Location -LiteralPath $In
    try { $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $target @ScriptArgs @extra 2>&1) }
    finally { Pop-Location }
    $script:code = $LASTEXITCODE
    $script:lastOutput = (($output | ForEach-Object { [string] $_ }) -join [char]10) -replace '\n', ''
}
function Get-ExecCount([string] $Mode) {
    if (-not (Test-Path -LiteralPath $calls)) { return 0 }
    return @(Get-Content -LiteralPath $calls | Where-Object { $_ -like ($Mode + ': exec *') }).Count
}
function Reset-Output { if (Test-Path -LiteralPath $outDir) { Remove-Item -LiteralPath $outDir -Recurse -Force } }
function Read-Prompt { return [IO.File]::ReadAllText((Join-Path $bin 'last-prompt.txt')) }

$work = Join-Path $env:TEMP ('rb-codex-consult-' + [guid]::NewGuid().ToString('N'))
$repo = Join-Path $work 'repo'
$plain = Join-Path $work 'plain'
$bin = Join-Path $work 'bin'
$calls = Join-Path $bin 'calls.txt'
foreach ($dir in @($repo, $plain, $bin, (Join-Path $repo 'docs'))) { [IO.Directory]::CreateDirectory($dir) | Out-Null }
# The fake CLI: every call is logged; the mode decides what `exec` does. The arguments travel in an
# environment variable: `powershell -File` would bind the script's closing `-` as a parameter name.
Write-Fixture (Join-Path $bin 'codex.cmd') "@echo off`nset `"RB_FAKE_CODEX_ARGS=%*`"`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0fake-codex.ps1`"`nexit /b %ERRORLEVEL%`n"
Write-Fixture (Join-Path $bin 'fake-codex.ps1') @'
$mode = [string] $env:RB_FAKE_CODEX_MODE
$line = [string] $env:RB_FAKE_CODEX_ARGS
Add-Content -LiteralPath (Join-Path $PSScriptRoot 'calls.txt') -Value ($mode + ': ' + $line)
if ($mode -eq 'any-call-fails' -or $mode -eq '') { exit 9 }
if ($line.Trim() -eq '--version') { Write-Output 'codex-cli 0.0.0-fake'; exit 0 }
# A build without `debug models`: codex-cli.ps1 runs it unchecked.
if ($line.Trim() -eq 'debug models') { exit 2 }
# Codex reads its stdin as UTF-8 bytes, whatever the console's codepage; so does this stand-in.
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'last-prompt.txt'), (New-Object IO.StreamReader([Console]::OpenStandardInput(), (New-Object Text.UTF8Encoding($false)))).ReadToEnd())
$out = ''
if ($line -match '--output-last-message\s+"([^"]+)"') { $out = $Matches[1] }
elseif ($line -match '--output-last-message\s+(\S+)') { $out = $Matches[1] }
switch ($mode) {
    'fail-agree' { [IO.File]::WriteAllText($out, "# Consult`n`n## Verdict`nAGREE`n"); exit 1 }
    'silent' { exit 0 }
    'no-verdict' { [IO.File]::WriteAllText($out, "# Consult`n`nAn answer without a verdict line.`n"); exit 0 }
    'agree' { [IO.File]::WriteAllText($out, "# Consult`n`n## Your answer`nSame conclusion: caf$([char]0xE9) $([char]0x2014) na$([char]0xEF)ve.`nA record looks like this:`n``````n<!-- codex-consult:answer -->`n## Answer`n``````n`n## Verdict`nAGREE`n`n## Where we differ`nNone.`n"); exit 0 }
    'two-words' { [IO.File]::WriteAllText($out, "# Consult`n`n## Verdict`nAGREE`nDISAGREE`n`n## Where we differ`nNone.`n"); exit 0 }
    'partly' { [IO.File]::WriteAllText($out, "# Consult`n`n## Verdict`nPARTLY`n`n## Where we differ`n- The timeout.`n"); exit 0 }
    'disagree' { [IO.File]::WriteAllText($out, "# Consult`n`n## Verdict`nDISAGREE`n`n## Where we differ`n- Fetch only.`n"); exit 0 }
    'agree-in-prose' { [IO.File]::WriteAllText($out, "# Consult`n`n## Your answer`nAn example verdict line would be:`nAGREE`nbut I do not.`n`n## Verdict`nDISAGREE`n"); exit 0 }
    'bare-verdict' { [IO.File]::WriteAllText($out, "# Consult`n`n## Your answer`nNo heading.`n`nAGREE`n"); exit 0 }
    'two-verdicts' { [IO.File]::WriteAllText($out, "# Consult`n`n## Verdict`nAGREE`n`n## Verdict`nDISAGREE`n"); exit 0 }
    default { exit 9 }
}
'@

try {
    $ErrorActionPreference = 'Continue'
    & git -C $repo init -q 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Write-Fixture (Join-Path $repo 'install.ps1') "git pull --ff-only`n"
    # The brief carries non-ASCII text (a BOM-less UTF-8 file, which Windows PowerShell 5.1 would decode as
    # ANSI by default) and a "## Answer" heading of its own, which must not be mistaken for the record's.
    $accented = "caf$([char]0xE9) $([char]0x2014) na$([char]0xEF)ve"
    Write-Fixture (Join-Path $repo 'docs\hook-pull.md') "# Question`n`nShould the hook fetch instead of pull? ($accented)`n`n# My position`n`nKeep pull --ff-only.`n`n## Answer options`n`n- fetch`n- pull`n`n# What to read`n`n- install.ps1`n"
    Write-Fixture (Join-Path $repo 'docs\notes.md') "Context notes: the hook swallows errors.`n"
    Write-Fixture (Join-Path $repo 'docs\more.md') "More context: the timeout is 20 s.`n"
    Invoke-TestGit @('add', '.')
    Invoke-TestGit @('commit', '-q', '-m', 'Start')
    Write-Fixture (Join-Path $plain 'ask.md') "# Question`n`nA question with no repository.`n`n# My position`n`nNone yet.`n"
    $env:PATH = $bin + ';' + $priorPath
    Assert ((Get-Command codex).Source -eq (Join-Path $bin 'codex.cmd')) 'the fake codex must come first on PATH'
    $before = Status
    $outDir = Join-Path $repo 'docs\consults'
    $record = Join-Path $outDir 'hook-pull-round-1.md'

    $env:RB_FAKE_CODEX_MODE = 'any-call-fails'
    Run @('-Brief', 'docs/hook-pull.md')
    Assert ($code -eq 0) "a dry run must exit 0: $code $lastOutput"
    Assert ($lastOutput.Contains('Codex consult: hook-pull round 1, model gpt-6.2-astra, effort high,')) "a dry run must name the subject, model and effort: $lastOutput"
    Assert (-not (Test-Path -LiteralPath $calls)) 'a dry run must not call codex'
    Assert ((Status) -eq $before) ('a dry run must write nothing into the repository: ' + (Status))
    Write-Output 'PASS a dry run names the subject, model and effort, calls no codex and writes nothing'

    Run @('-Brief', 'docs/hook-pull.md', '-Model', 'gpt-6-sol', '-Effort', 'low', '-Stem', 'other')
    Assert ($code -eq 0 -and $lastOutput.Contains('Codex consult: other round 1, model gpt-6-sol, effort low,')) "-Model, -Effort and -Stem must show in the consult line: $lastOutput"
    Write-Output 'PASS -Model, -Effort and -Stem override the defaults'

    Run @()
    Assert ($code -eq 1 -and $lastOutput.Contains('-Brief')) "no brief must exit 1 naming -Brief: $code $lastOutput"
    Run @('-Brief', 'docs/missing.md')
    Assert ($code -eq 1 -and $lastOutput.Contains('file not found')) "a missing brief must exit 1: $code $lastOutput"
    Run @('-Brief', 'docs/hook-pull.md', '-Round', '2')
    Assert ($code -eq 1 -and $lastOutput.Contains('round 1 is not recorded')) "round 2 before round 1 must exit 1: $code $lastOutput"
    Write-Output 'PASS a missing brief, no brief, and round 2 before round 1 exit 1'

    $briefArgs = @('-Brief', 'docs/hook-pull.md')
    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'fail-agree'
    Run $briefArgs -Live
    Assert ((Get-ExecCount 'fail-agree') -eq 1) ('the failing exec must reach the fake: ' + $lastOutput)
    Assert ($code -eq 4 -and $lastOutput.Contains('codex exited with 1')) "a failed codex must exit 4 even after writing AGREE: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $record)) 'a failed codex must record nothing'
    Write-Output 'PASS a failed codex exits 4 and records nothing despite its AGREE'

    $env:RB_FAKE_CODEX_MODE = 'silent'
    Run $briefArgs -Live
    Assert ($code -eq 4 -and $lastOutput.Contains('no answer written')) "a silent codex must exit 4: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $record)) 'a silent codex must record nothing'
    $env:RB_FAKE_CODEX_MODE = 'no-verdict'
    Run $briefArgs -Live
    Assert ($code -eq 4 -and $lastOutput.Contains("expected one '## Verdict' heading in the answer, found 0")) "an answer without a verdict must exit 4: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $record)) 'an answer without a verdict must record nothing'
    Write-Output 'PASS a silent codex and an answer without a verdict exit 4 and record nothing'

    $env:RB_FAKE_CODEX_MODE = 'agree'
    Run $briefArgs -Live
    Assert ($code -eq 0 -and $lastOutput.Contains('Verdict: AGREE')) "an AGREE must exit 0: $code $lastOutput"
    Assert ((Test-Path -LiteralPath $record)) 'an AGREE must write the record'
    $text = [IO.File]::ReadAllText($record)
    Assert ($text.StartsWith('# Consult: hook-pull round 1')) 'the record must start with the consult heading'
    $prompt = Read-Prompt
    Assert ($text.Contains("`n## Prompt`n`n" + $prompt.TrimEnd() + "`n")) 'the record must hold the exact prompt sent'
    $nonce = [regex]::Match($text, '(?m)^Answer marker: ([0-9a-f]{32})$').Groups[1].Value
    Assert ($nonce -ne '' -and $text.Contains("`n<!-- codex-consult:answer $nonce -->`n## Answer`n") -and $text.Contains('Same conclusion: ' + $accented)) 'the record must name its nonce and hold the answer after that marker line, decoded as UTF-8'
    Assert ($text.Contains("Should the hook fetch instead of pull? ($accented)")) 'the record must hold the brief decoded as UTF-8'
    Assert (-not $text.Contains([char]0xC3)) 'the record must hold no mojibake'
    Assert ($text.Contains('gpt-6.2-astra, effort high')) 'the record must name the model and effort'
    Assert ($prompt.Contains('# Consult: hook-pull round 1') -and $prompt.Contains('AGREE, PARTLY or DISAGREE')) 'the prompt must carry the output shape and the verdict words'
    Assert ($prompt.Contains('# The brief from Claude (docs/hook-pull.md)') -and $prompt.Contains('Should the hook fetch instead of pull?')) 'the prompt must embed the brief'
    Assert (-not $prompt.Contains('Disposition of your previous points')) 'round 1 must ask for no disposition'
    Assert ($prompt.Contains('the repository at the working directory')) 'inside a repository the prompt must say so'
    $callLine = @(Get-Content -LiteralPath $calls | Where-Object { $_ -like 'agree: exec *' })[0]
    Assert ($callLine.Contains('--model gpt-6.2-astra') -and $callLine.Contains('model_reasoning_effort=') -and $callLine.Contains('--sandbox read-only') -and $callLine.Contains('--cd ')) "the exec call must pass model, effort, sandbox and cd: $callLine"
    Assert (-not $callLine.Contains('--skip-git-repo-check')) "inside a repository the exec call must not skip the git check: $callLine"
    Write-Output 'PASS an AGREE exits 0 and records the prompt and the answer as UTF-8'

    # The verdict is the word under the one "## Verdict" heading, never a bare word elsewhere.
    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'agree-in-prose'
    Run $briefArgs -Live
    Assert ($code -eq 3 -and $lastOutput.Contains('Verdict: DISAGREE')) "a standalone AGREE in the prose must not beat the DISAGREE under the heading: $code $lastOutput"
    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'bare-verdict'
    Run $briefArgs -Live
    Assert ($code -eq 4 -and $lastOutput.Contains("expected one '## Verdict' heading")) "a verdict word without the heading must exit 4: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $record)) 'a verdict word without the heading must record nothing'
    $env:RB_FAKE_CODEX_MODE = 'two-verdicts'
    Run $briefArgs -Live
    Assert ($code -eq 4 -and $lastOutput.Contains('found 2')) "two verdict headings must exit 4: $code $lastOutput"
    $env:RB_FAKE_CODEX_MODE = 'two-words'
    Run $briefArgs -Live
    Assert ($code -eq 4 -and $lastOutput.Contains('must be exactly AGREE, PARTLY or DISAGREE')) "two words under one heading must exit 4: $code $lastOutput"
    Assert (-not (Test-Path -LiteralPath $record)) 'two words under one heading must record nothing'
    Write-Output 'PASS the verdict is the one word of the one ## Verdict section, nothing else'

    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'agree'
    Run $briefArgs -Live
    Assert ($code -eq 0) "the AGREE run before the refusal test must succeed: $code $lastOutput"
    $text = [IO.File]::ReadAllText($record)

    $execsBefore = Get-ExecCount 'agree'
    Run $briefArgs -Live
    Assert ($code -eq 1 -and $lastOutput.Contains('round 1 is already recorded')) "a recorded round must be refused: $code $lastOutput"
    Assert ((Get-ExecCount 'agree') -eq $execsBefore) 'a refused round must not reach codex exec'
    Assert ([IO.File]::ReadAllText($record) -ceq $text) 'a refused round must leave the record as it was'
    Run $briefArgs
    Assert ($code -eq 0) "the dry run of a recorded round must still build its prompt: $code $lastOutput"
    Write-Output 'PASS a recorded round is refused before codex; its dry run still builds'

    Write-Fixture (Join-Path $outDir 'hook-pull-round-1-response.md') "- Same conclusion: agreed, nothing to settle.`n"
    $env:RB_FAKE_CODEX_MODE = 'partly'
    Run ($briefArgs + @('-Round', '2')) -Live
    Assert ($code -eq 3 -and $lastOutput.Contains('Verdict: PARTLY')) "a PARTLY must exit 3: $code $lastOutput"
    Assert ((Test-Path -LiteralPath (Join-Path $outDir 'hook-pull-round-2.md'))) 'round 2 must write its record'
    $prompt = Read-Prompt
    $previousAt = $prompt.IndexOf('# Your previous answer (round 1)')
    Assert ($previousAt -ge 0 -and $prompt.Substring($previousAt).StartsWith("# Your previous answer (round 1)`n`n# Consult`n`n## Your answer`nSame conclusion: $accented")) 'round 2 must carry exactly the answer of round 1, not the prompt or the brief before it'
    Assert (-not $prompt.Substring($previousAt).Contains('## Prompt') -and -not $prompt.Substring($previousAt).Contains('## Answer options')) "the brief's own ## Answer heading must not delimit the recorded answer"
    # The fake's answer quotes a literal marker line inside a fenced example; the quoted marker must not cut the answer.
    Assert ($prompt.Substring($previousAt).Contains("A record looks like this:`n``````n<!-- codex-consult:answer -->`n## Answer`n``````n") -and $prompt.Substring($previousAt).Contains('## Where we differ')) 'a marker quoted inside the answer must not truncate the recorded answer'
    Assert ($prompt.Contains("# Claude's response to your previous answer") -and $prompt.Contains('nothing to settle')) "round 2 must carry Claude's response"
    Assert ($prompt.Contains('## Disposition of your previous points')) 'round 2 must ask for a disposition'
    Assert ($prompt.Contains('Should the hook fetch instead of pull?')) 'round 2 must re-send the brief'
    Write-Output 'PASS round 2 carries the previous answer and the response, and a PARTLY exits 3'

    Reset-Output
    $env:RB_FAKE_CODEX_MODE = 'disagree'
    # -Context is one comma-separated list: through `powershell -File` a repeated parameter is an error.
    Run ($briefArgs + @('-Context', 'docs/notes.md,docs/more.md', '-OutDir', 'docs/consults/fresh')) -Live
    Assert ($code -eq 3 -and $lastOutput.Contains('Verdict: DISAGREE')) "a DISAGREE must exit 3: $code $lastOutput"
    $freshRecord = Join-Path $repo 'docs\consults\fresh\hook-pull-round-1.md'
    Assert ((Test-Path -LiteralPath $freshRecord)) 'a live run must create a new -OutDir'
    $prompt = Read-Prompt
    Assert ($prompt.Contains('# Context: docs/notes.md') -and $prompt.Contains('the hook swallows errors') -and $prompt.Contains('# Context: docs/more.md') -and $prompt.Contains('the timeout is 20 s')) 'the prompt must embed every -Context file of the list'
    Assert ([IO.File]::ReadAllText($freshRecord).Contains('the timeout is 20 s')) 'the record must hold the context that shaped the answer'
    Write-Output 'PASS a DISAGREE exits 3, a -Context list is embedded and recorded, and -OutDir is created'

    $env:RB_FAKE_CODEX_MODE = 'agree'
    Run @('-Brief', 'ask.md', '-OutDir', $plain) -Live -In $plain
    Assert ($code -eq 0 -and (Test-Path -LiteralPath (Join-Path $plain 'ask-round-1.md'))) "outside a repository the current directory must serve: $code $lastOutput"
    Assert ((Read-Prompt).Contains('not a git repository')) 'outside a repository the prompt must say so'
    $callLine = @(Get-Content -LiteralPath $calls | Where-Object { $_ -like 'agree: exec *' })[-1]
    Assert ($callLine.Contains('--skip-git-repo-check')) "outside a repository the exec call must skip the git check: $callLine"
    Write-Output 'PASS outside a git repository the current directory serves and the git check is skipped'
    Write-Output "PASS $count consult assertions"
} finally {
    $env:PATH = $priorPath
    $env:RB_FAKE_CODEX_MODE = $priorMode
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
