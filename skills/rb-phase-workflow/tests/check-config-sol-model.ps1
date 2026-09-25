# Windows PowerShell 5.1. check-config.ps1 and the optional codex.sol_model (1.0.6): a config without it
# and one naming a model pass; an empty or blank string and a value that is not a string fail with exit
# 1 and the diagnostic. Each config is the None Will Rise fixture with sol_model set, written to TEMP;
# nothing else is written.
#     powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-phase-workflow/tests/check-config-sol-model.ps1
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$checker = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'check-config.ps1'))
$fixture = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot 'nwr.config.json'))
$diagnostic = 'invalid codex.sol_model: must be a model name, for example gpt-6-sol'
$count = 0
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function Check([string] $Path) {
    # Continue: the checker's findings are data here.
    $ErrorActionPreference = 'Continue'
    $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $checker -Config $Path 2>&1)
    $script:code = $LASTEXITCODE
    $script:lastOutput = ($output | ForEach-Object { [string] $_ }) -join [char]10
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('rb-check-config-sol-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($work) | Out-Null
try {
    Check $fixture
    Assert ($code -eq 0 -and $lastOutput.Contains('complete: ') -and -not $lastOutput.Contains('sol_model')) "a config without codex.sol_model must pass: $code $lastOutput"
    $cases = @(
        @{ Name = 'model'; Value = 'gpt-6-sol'; Pass = $true },
        @{ Name = 'empty'; Value = ''; Pass = $false },
        @{ Name = 'blank'; Value = '   '; Pass = $false },
        @{ Name = 'number'; Value = 5; Pass = $false },
        @{ Name = 'list'; Value = @('gpt-6-sol', 'gpt-6-astra'); Pass = $false }
    )
    foreach ($case in $cases) {
        $cfg = [IO.File]::ReadAllText($fixture) | ConvertFrom-Json
        $cfg.codex | Add-Member -NotePropertyName sol_model -NotePropertyValue $case.Value -Force
        $path = Join-Path $work ($case.Name + '.json')
        [IO.File]::WriteAllText($path, ($cfg | ConvertTo-Json -Depth 10), $utf8)
        Check $path
        if ($case.Pass) { Assert ($code -eq 0 -and $lastOutput.Contains('complete: ') -and -not $lastOutput.Contains($diagnostic)) "sol_model $($case.Name) must pass: $code $lastOutput" }
        else { Assert ($code -eq 1 -and $lastOutput.Contains($diagnostic)) "sol_model $($case.Name) must fail with the diagnostic: $code $lastOutput" }
    }
    Write-Output 'PASS codex.sol_model absent or a model name passes; empty, blank or not a string fails'
    Write-Output "PASS $count sol_model checker assertions"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
