# Windows PowerShell 5.1. codex-account.ps1 against a throwaway Codex home in TEMP (-CodexDir): -List
# names each stored login by the email in its id_token and marks the live one, and prints no token;
# -Use saves the live auth.json over its own backup first, so refreshed tokens survive, then makes the
# other login live; a name that is not stored, or a live login with no backup, changes nothing. The id
# tokens are unsigned test JWTs; the real %USERPROFILE%\.codex is never read or written.
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding($false)
$target = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\codex-account.ps1'))
$count = 0
function Assert($Ok, [string] $Message) { if (-not $Ok) { throw $Message }; $script:count++ }
function B64Url([string] $Text) { return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text)).TrimEnd('=').Replace('+', '-').Replace('/', '_') }
function Auth([string] $Email, [string] $Refresh) {
    $claims = '{"email":"' + $Email + '","https://api.openai.com/auth":{"chatgpt_plan_type":"plus"}}'
    $jwt = (B64Url '{"alg":"none","typ":"JWT"}') + '.' + (B64Url $claims) + '.'
    return '{"tokens":{"id_token":"' + $jwt + '","refresh_token":"' + $Refresh + '"}}'
}
function Put([string] $Name, [string] $Text) { [IO.File]::WriteAllText((Join-Path $dir $Name), $Text, $utf8) }
function Text([string] $Name) { return [IO.File]::ReadAllText((Join-Path $dir $Name)) }
function Run([string[]] $ScriptArgs) {
    $ErrorActionPreference = 'Continue'
    $output = @(& powershell -NoProfile -ExecutionPolicy Bypass -File $target @ScriptArgs -CodexDir $dir 2>&1)
    $script:code = $LASTEXITCODE
    $script:out = ($output | ForEach-Object { [string] $_ }) -join [char]10
}

$dir = Join-Path $env:TEMP ('rb-codex-account-' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($dir) | Out-Null
try {
    Put 'auth.alpha.backup.json' (Auth 'alpha@example.com' 'tok-alpha-stale')
    Put 'auth.beta.backup.json' (Auth 'beta@example.com' 'tok-beta')
    Put 'auth.json' (Auth 'alpha@example.com' 'tok-alpha-refreshed')

    Run @('-List')
    Assert ($code -eq 0) "-List must exit 0: $code $out"
    Assert ($out -match '(?m)^alpha\s+alpha@example\.com\s+plus\s+\* live\s*$') "-List must mark alpha live: $out"
    Assert ($out -match '(?m)^beta\s+beta@example\.com\s+plus\s*$') "-List must list beta unmarked: $out"
    Assert (-not ($out -match 'tok-|eyJ')) "-List must print no token: $out"
    Write-Output 'PASS -List marks the live login and prints no token'

    Run @('-Use', 'beta')
    Assert ($code -eq 0) "-Use beta must exit 0: $code $out"
    Assert ((Text 'auth.alpha.backup.json').Contains('tok-alpha-refreshed')) 'the live login must be saved over its own backup before the switch'
    Assert ((Text 'auth.json') -eq (Text 'auth.beta.backup.json')) 'the live auth.json must be the beta login'
    Run @('-List')
    Assert ($out -match '(?m)^beta\s+beta@example\.com\s+plus\s+\* live\s*$') "after -Use beta, -List must mark beta live: $out"
    Write-Output 'PASS -Use saves the live login first, then switches'

    $before = Text 'auth.json'
    Run @('-Use', 'beta')
    Assert ($code -eq 0 -and $out.Contains('already the live login')) "-Use of the live login must change nothing: $code $out"
    Run @('-Use', 'gamma')
    Assert ($code -ne 0 -and $out.Contains("No stored login named 'gamma'")) "-Use of an unknown name must fail: $code $out"
    Assert ((Text 'auth.json') -eq $before) 'a failed -Use must leave auth.json unchanged'
    Put 'auth.json' (Auth 'gamma@example.com' 'tok-gamma')
    Run @('-Use', 'alpha')
    Assert ($code -ne 0 -and $out.Contains('has no stored backup')) "a live login with no backup must block -Use: $code $out"
    Assert ((Text 'auth.json').Contains('tok-gamma')) 'a blocked -Use must leave the live login in place'
    Write-Output 'PASS -Use refuses an unknown name and a live login with no backup'

    # 1.0.8: -Other is the harness's switch on a usage limit. From beta (live, stored) it makes alpha
    # live and saves beta's refreshed tokens first; with one stored login it exits 3 and changes nothing.
    Put 'auth.json' (Auth 'beta@example.com' 'tok-beta-refreshed')
    Run @('-Other')
    Assert ($code -eq 0 -and $out.Contains("Live login: 'alpha'")) "-Other from beta must switch to alpha: $code $out"
    Assert ((Text 'auth.beta.backup.json').Contains('tok-beta-refreshed')) '-Other must save the live login over its own backup first'
    Assert ((Text 'auth.json') -eq (Text 'auth.alpha.backup.json')) 'after -Other the live auth.json must be the alpha login'
    Remove-Item -LiteralPath (Join-Path $dir 'auth.beta.backup.json') -Force
    $before = Text 'auth.json'
    Run @('-Other')
    Assert ($code -eq 3 -and $out.Contains('No other stored login')) "-Other with one stored login must exit 3: $code $out"
    Assert ((Text 'auth.json') -eq $before) '-Other with no other login must change nothing'
    Assert (-not ($out -match 'tok-|eyJ')) "-Other must print no token: $out"
    Write-Output 'PASS -Other switches to the other stored login and exits 3 without one'
    Write-Output "PASS $count codex-account assertions"
} finally {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
}
