# Migrates a project's rb-phase-workflow config to this skill's VERSION (1.0.7). The entry step runs it
# when the config's skill_version is behind VERSION; no owner step.
#
#   migrate-config.ps1 [-Root <repository>] [-Config .claude/rb-phase-workflow.json] [-DryRun]
#                      [-Migrations <path to migrations.json>]
#
# For each step of templates/migrations.json from the config's skill_version up to VERSION: a key whose
# value is still the old template default (from) takes the new one (to); a key the owner set to anything
# else is kept and reported as the owner's choice; an added key that is absent is written (after the
# key its step names, when present), and one already present is kept; a key a release dropped is
# removed, and one already absent is fine. Within a step: changes, then adds, then removals. Then
# skill_version := VERSION.
#
# The config is edited in place as text: only the values that change and the keys that are added are
# written, so the key order, the indentation and any inline block stay as they were. The file is written
# UTF-8 without a BOM, with LF endings. One line per change is printed; -DryRun prints them and writes
# nothing. A second run changes nothing.
#
# -Root names the repository, as for the other scripts: a relative -Config resolves under its git root,
# and without -Root under the git root of the current directory. An absolute -Config is used as given.
#
# Exit codes: 0 migrated, already current, or a dry run; 1 an unreadable config, a skill_version newer
# than VERSION, or a step missing from the migrations file (nothing is written then).
param(
    [string] $Root = "",
    [string] $Config = ".claude/rb-phase-workflow.json",
    [switch] $DryRun,
    [string] $Migrations = ""
)
$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
$Utf8NoBom = New-Object Text.UTF8Encoding($false)

function Fail([string] $Message) { Write-Error $Message -ErrorAction Continue; exit 1 }

# ---- A JSON reader that keeps where every value sits in the text ----
# A node is Kind (object, array, string, number, literal), Start and End (End exclusive) in the text,
# Value (the decoded string, or the raw number or literal), Members (object: Key, KeyStart, Node) and
# Items (array).
$script:J = ""
$script:K = 0
function Skip-Space { while ($script:K -lt $script:J.Length -and " `t`r`n".IndexOf($script:J[$script:K]) -ge 0) { $script:K++ } }
function Expect-Char([char] $C) {
    Skip-Space
    if ($script:K -ge $script:J.Length -or $script:J[$script:K] -ne $C) { throw ("'{0}' expected at offset {1}" -f $C, $script:K) }
    $script:K++
}
function Read-JsonString {
    $script:K++
    $sb = New-Object System.Text.StringBuilder
    while ($true) {
        if ($script:K -ge $script:J.Length) { throw "unterminated string" }
        $c = $script:J[$script:K]
        if ($c -eq [char] 34) { $script:K++; break }
        if ($c -eq [char] 92) {
            if ($script:K + 1 -ge $script:J.Length) { throw "unterminated string" }
            $e = [string] $script:J[$script:K + 1]
            if ($e -ceq '"') { [void] $sb.Append([char] 34) }
            elseif ($e -ceq '\') { [void] $sb.Append([char] 92) }
            elseif ($e -ceq '/') { [void] $sb.Append([char] 47) }
            elseif ($e -ceq 'b') { [void] $sb.Append([char] 8) }
            elseif ($e -ceq 'f') { [void] $sb.Append([char] 12) }
            elseif ($e -ceq 'n') { [void] $sb.Append([char] 10) }
            elseif ($e -ceq 'r') { [void] $sb.Append([char] 13) }
            elseif ($e -ceq 't') { [void] $sb.Append([char] 9) }
            elseif ($e -ceq 'u' -and $script:K + 6 -le $script:J.Length -and $script:J.Substring($script:K + 2, 4) -match '^[0-9A-Fa-f]{4}$') {
                [void] $sb.Append([char] [Convert]::ToInt32($script:J.Substring($script:K + 2, 4), 16))
                $script:K += 4
            }
            else { throw ("bad escape at offset {0}" -f $script:K) }
            $script:K += 2
            continue
        }
        if ([int] $c -lt 32) { throw ("control character in a string at offset {0}" -f $script:K) }
        [void] $sb.Append($c)
        $script:K++
    }
    return $sb.ToString()
}
$NumberPattern = [regex] '\G-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?'
function Read-JsonValue {
    Skip-Space
    if ($script:K -ge $script:J.Length) { throw "unexpected end of text" }
    $start = $script:K
    $c = $script:J[$script:K]
    if ($c -eq [char] 123) {
        $script:K++
        $members = New-Object System.Collections.ArrayList
        Skip-Space
        if ($script:K -lt $script:J.Length -and $script:J[$script:K] -eq [char] 125) { $script:K++ }
        else {
            while ($true) {
                Skip-Space
                if ($script:K -ge $script:J.Length -or $script:J[$script:K] -ne [char] 34) { throw ("a key expected at offset {0}" -f $script:K) }
                $keyStart = $script:K
                $key = Read-JsonString
                Expect-Char ':'
                $value = Read-JsonValue
                [void] $members.Add([pscustomobject] @{ Key = $key; KeyStart = $keyStart; Node = $value })
                Skip-Space
                if ($script:K -lt $script:J.Length -and $script:J[$script:K] -eq [char] 44) { $script:K++; continue }
                Expect-Char '}'
                break
            }
        }
        return [pscustomobject] @{ Kind = 'object'; Start = $start; End = $script:K; Value = $null; Members = $members; Items = $null }
    }
    if ($c -eq [char] 91) {
        $script:K++
        $items = New-Object System.Collections.ArrayList
        Skip-Space
        if ($script:K -lt $script:J.Length -and $script:J[$script:K] -eq [char] 93) { $script:K++ }
        else {
            while ($true) {
                [void] $items.Add((Read-JsonValue))
                Skip-Space
                if ($script:K -lt $script:J.Length -and $script:J[$script:K] -eq [char] 44) { $script:K++; continue }
                Expect-Char ']'
                break
            }
        }
        return [pscustomobject] @{ Kind = 'array'; Start = $start; End = $script:K; Value = $null; Members = $null; Items = $items }
    }
    if ($c -eq [char] 34) {
        $text = Read-JsonString
        return [pscustomobject] @{ Kind = 'string'; Start = $start; End = $script:K; Value = $text; Members = $null; Items = $null }
    }
    foreach ($literal in @('true', 'false', 'null')) {
        if ([string]::CompareOrdinal($script:J, $script:K, $literal, 0, $literal.Length) -eq 0) {
            $script:K += $literal.Length
            return [pscustomobject] @{ Kind = 'literal'; Start = $start; End = $script:K; Value = $literal; Members = $null; Items = $null }
        }
    }
    $m = $NumberPattern.Match($script:J, $script:K)
    if ($m.Success -and $m.Length -gt 0) {
        $script:K += $m.Length
        return [pscustomobject] @{ Kind = 'number'; Start = $start; End = $script:K; Value = $m.Value; Members = $null; Items = $null }
    }
    throw ("unexpected character at offset {0}" -f $start)
}
function Read-Json([string] $Text) {
    $script:J = $Text
    $script:K = 0
    $node = Read-JsonValue
    Skip-Space
    if ($script:K -lt $script:J.Length) { throw ("unexpected text at offset {0}" -f $script:K) }
    return $node
}
function Find-JsonMember($Object, [string] $Key) {
    $found = $null
    foreach ($m in $Object.Members) { if ($m.Key -ceq $Key) { $found = $m } }
    return $found
}
function Get-JsonNode($Node, [string] $Path) {
    foreach ($part in $Path.Split('.')) {
        if ($null -eq $Node -or $Node.Kind -ne 'object') { return $null }
        $m = Find-JsonMember $Node $part
        if ($null -eq $m) { return $null }
        $Node = $m.Node
    }
    return $Node
}
function Format-JsonString([string] $S) {
    $sb = New-Object System.Text.StringBuilder
    [void] $sb.Append('"')
    foreach ($ch in $S.ToCharArray()) {
        $n = [int] $ch
        if ($n -eq 34) { [void] $sb.Append('\"') }
        elseif ($n -eq 92) { [void] $sb.Append('\\') }
        elseif ($n -eq 10) { [void] $sb.Append('\n') }
        elseif ($n -eq 13) { [void] $sb.Append('\r') }
        elseif ($n -eq 9) { [void] $sb.Append('\t') }
        elseif ($n -lt 32) { [void] $sb.Append(('\u{0:x4}' -f $n)) }
        else { [void] $sb.Append($ch) }
    }
    [void] $sb.Append('"')
    return $sb.ToString()
}
# One line of JSON, the configs' inline style: { "a": 1, "b": [2, 3] }. It is also the form two values
# are compared in, so formatting never makes an old default look like the owner's choice.
function Format-JsonNode($Node) {
    switch ($Node.Kind) {
        'string' { return (Format-JsonString $Node.Value) }
        'object' {
            if ($Node.Members.Count -eq 0) { return '{}' }
            return '{ ' + ((@($Node.Members) | ForEach-Object { (Format-JsonString $_.Key) + ': ' + (Format-JsonNode $_.Node) }) -join ', ') + ' }'
        }
        'array' {
            if ($Node.Items.Count -eq 0) { return '[]' }
            return '[' + ((@($Node.Items) | ForEach-Object { Format-JsonNode $_ }) -join ', ') + ']'
        }
        default { return [string] $Node.Value }
    }
}
function Set-Span([string] $Text, [int] $Start, [int] $End, [string] $New) { return $Text.Substring(0, $Start) + $New + $Text.Substring($End) }
function Get-LineIndent([string] $Text, [int] $At) {
    $lineStart = 0
    if ($At -gt 0) { $lineStart = $Text.LastIndexOf([char] 10, $At - 1) + 1 }
    $prefix = $Text.Substring($lineStart, $At - $lineStart)
    return [pscustomobject] @{ Prefix = $prefix; Blank = ($prefix -match '^[ \t]*$'); Indent = ([regex]::Match($prefix, '^[ \t]*')).Value }
}
# Adds "Key": ValueText to an object: after the member named After when it has one, else last. A block
# written over several lines gets the new member on its own line at its members' indentation; an inline
# block gets ", " and the member; an empty block opens over three lines, like the template's.
function Add-JsonMember([string] $Text, $Object, [string] $Key, [string] $ValueText, [string] $After) {
    $member = (Format-JsonString $Key) + ': ' + $ValueText
    $outer = (Get-LineIndent $Text $Object.Start).Indent
    if ($Object.Members.Count -eq 0) {
        return Set-Span $Text $Object.Start $Object.End ('{' + [char] 10 + $outer + '  ' + $member + [char] 10 + $outer + '}')
    }
    $anchor = $null
    if ($After) { $anchor = Find-JsonMember $Object $After }
    if ($null -eq $anchor) { $anchor = $Object.Members[$Object.Members.Count - 1] }
    if ($Text.Substring($Object.Start, $Object.End - $Object.Start).Contains([string] [char] 10)) {
        $line = Get-LineIndent $Text $anchor.KeyStart
        $indent = if ($line.Blank) { $line.Prefix } else { $outer + '  ' }
        $insert = ',' + [char] 10 + $indent + $member
    } else {
        $insert = ', ' + $member
    }
    return Set-Span $Text $anchor.Node.End $anchor.Node.End $insert
}

# Removes the member Key from an object with its separator: a member on lines of its own takes those
# lines, one on a shared line takes itself and the ", " after it, and a last member takes the comma
# before it. An object left empty is written {}.
function Remove-JsonMember([string] $Text, $Object, [string] $Key) {
    $members = @($Object.Members)
    $index = -1
    for ($n = 0; $n -lt $members.Count; $n++) { if ($members[$n].Key -ceq $Key) { $index = $n } }
    if ($index -lt 0) { return $Text }
    if ($members.Count -eq 1) { return Set-Span $Text $Object.Start $Object.End '{}' }
    $member = $members[$index]
    if ($index -eq $members.Count - 1) { return Set-Span $Text $members[$index - 1].Node.End $member.Node.End '' }
    $next = $members[$index + 1]
    $here = Get-LineIndent $Text $member.KeyStart
    $there = Get-LineIndent $Text $next.KeyStart
    if ($here.Blank -and $there.Blank -and $Text.IndexOf([char] 10, $member.KeyStart) -lt $next.KeyStart) {
        return Set-Span $Text ($member.KeyStart - $here.Prefix.Length) ($next.KeyStart - $there.Prefix.Length) ''
    }
    return Set-Span $Text $member.KeyStart $next.KeyStart ''
}

# ---- The config, VERSION and the migrations ----
if (-not [IO.Path]::IsPathRooted($Config)) {
    $ErrorActionPreference = "Continue"
    if ($Root -ne "") { $top = git -C $Root rev-parse --show-toplevel } else { $top = git rev-parse --show-toplevel }
    $gitExit = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($gitExit -ne 0 -or -not $top) { Fail ("not inside a git repository: " + $(if ($Root -ne "") { $Root } else { (Get-Location).Path })) }
    $Config = Join-Path ([string] $top).Trim() $Config
}
$Config = $Config.Replace('/', '\')
if (-not (Test-Path -LiteralPath $Config -PathType Leaf)) { Fail "no config at $Config" }
try { $text = [IO.File]::ReadAllText($Config).Replace("`r`n", "`n") } catch { Fail ("cannot read {0} ({1})" -f $Config, $_.Exception.Message) }
try { $doc = Read-Json $text } catch { Fail ("config is not JSON: {0} ({1})" -f $Config, $_.Exception.Message) }
if ($doc.Kind -ne 'object') { Fail "config is not a JSON object: $Config" }
$target = ([IO.File]::ReadAllText((Join-Path $PSScriptRoot "..\VERSION"))).Trim()
$targetVersion = [version] $target
$sv = Get-JsonNode $doc 'skill_version'
if ($null -eq $sv -or $sv.Kind -ne 'string') { Fail "no skill_version string in $Config" }
$current = $sv.Value
$currentVersion = $null
if (-not [version]::TryParse($current, [ref] $currentVersion)) { Fail "unreadable skill_version `"$current`" in $Config" }
if ($currentVersion -gt $targetVersion) { Fail ("{0} has skill_version {1}, newer than this skill's VERSION {2}: update the skill (git pull in the rb-claude clone), never the config" -f $Config, $current, $target) }
if ($currentVersion -eq $targetVersion) { Write-Output ('skill_version "{0}" is current: nothing to migrate' -f $current); exit 0 }

if ($Migrations -eq "") { $Migrations = Join-Path $PSScriptRoot "..\templates\migrations.json" }
try { $mig = Read-Json ([IO.File]::ReadAllText($Migrations)) } catch { Fail ("migrations file is not readable JSON: {0} ({1})" -f $Migrations, $_.Exception.Message) }
$stepsNode = Get-JsonNode $mig 'steps'
if ($null -eq $stepsNode -or $stepsNode.Kind -ne 'array') { Fail "no steps list in $Migrations" }
$steps = @($stepsNode.Items)

# ---- The steps ----
$lines = New-Object System.Collections.Generic.List[string]
$at = $current
while (([version] $at) -lt $targetVersion) {
    $step = $null
    foreach ($s in $steps) { $f = Get-JsonNode $s 'from'; if ($null -ne $f -and $f.Value -eq $at) { $step = $s; break } }
    if ($null -eq $step) { Fail ("{0} has no step from {1} (the skill is {2}); nothing was written" -f $Migrations, $at, $target) }
    $to = (Get-JsonNode $step 'to').Value
    $toVersion = $null
    if (-not [version]::TryParse([string] $to, [ref] $toVersion) -or $toVersion -le ([version] $at) -or $toVersion -gt $targetVersion) { Fail ("{0}: the step from {1} goes to {2}, not to a later version up to {3}; nothing was written" -f $Migrations, $at, $to, $target) }
    $changes = Get-JsonNode $step 'changes'
    foreach ($c in @($(if ($null -ne $changes) { $changes.Items }))) {
        if ($null -eq $c) { continue }
        $path = (Get-JsonNode $c 'path').Value
        $old = Format-JsonNode (Get-JsonNode $c 'from')
        $newNode = Get-JsonNode $c 'to'
        $new = Format-JsonNode $newNode
        $node = Get-JsonNode $doc $path
        if ($null -eq $node) { continue }
        $have = Format-JsonNode $node
        if ($have -ceq $new) { continue }
        if ($have -ceq $old) {
            $text = Set-Span $text $node.Start $node.End $new
            $doc = Read-Json $text
            $lines.Add(("changed {0}: {1} -> {2} (the {3} default)" -f $path, $old, $new, $to))
        } else {
            $lines.Add(("kept {0} = {1}, the owner's choice (the {2} default is {3})" -f $path, $have, $to, $new))
        }
    }
    $added = Get-JsonNode $step 'added'
    foreach ($a in @($(if ($null -ne $added) { $added.Items }))) {
        if ($null -eq $a) { continue }
        $path = (Get-JsonNode $a 'path').Value
        $value = Format-JsonNode (Get-JsonNode $a 'value')
        $afterNode = Get-JsonNode $a 'after'
        $node = Get-JsonNode $doc $path
        if ($null -ne $node) {
            $have = Format-JsonNode $node
            if ($have -cne $value) { $lines.Add(("kept {0} = {1}, the owner's choice (the {2} default is {3})" -f $path, $have, $to, $value)) }
            continue
        }
        # The deepest object on the path; the keys below it are written as one inline value.
        $parts = $path.Split('.')
        $parent = $doc
        $i = 0
        $blocked = $null
        while ($i -lt $parts.Length - 1) {
            $m = Find-JsonMember $parent $parts[$i]
            if ($null -eq $m) { break }
            if ($m.Node.Kind -ne 'object') { $blocked = ($parts[0..$i] -join '.'); break }
            $parent = $m.Node
            $i++
        }
        if ($blocked) {
            $lines.Add(("kept {0} = {1}, the owner's choice ({2} is not added under it)" -f $blocked, (Format-JsonNode (Get-JsonNode $doc $blocked)), $path))
            continue
        }
        $valueText = $value
        for ($j = $parts.Length - 1; $j -gt $i; $j--) { $valueText = '{ ' + (Format-JsonString $parts[$j]) + ': ' + $valueText + ' }' }
        $afterKey = if ($null -ne $afterNode -and $i -eq $parts.Length - 1) { [string] $afterNode.Value } else { "" }
        $text = Add-JsonMember $text $parent $parts[$i] $valueText $afterKey
        $doc = Read-Json $text
        $lines.Add(("added {0} = {1} ({2})" -f $path, $value, $to))
    }
    $removed = Get-JsonNode $step 'removed'
    foreach ($r in @($(if ($null -ne $removed) { $removed.Items }))) {
        if ($null -eq $r) { continue }
        $path = (Get-JsonNode $r 'path').Value
        if ($null -eq (Get-JsonNode $doc $path)) { continue }
        $parts = $path.Split('.')
        $parent = if ($parts.Length -eq 1) { $doc } else { Get-JsonNode $doc (($parts[0..($parts.Length - 2)]) -join '.') }
        $text = Remove-JsonMember $text $parent $parts[$parts.Length - 1]
        $doc = Read-Json $text
        $lines.Add(("removed {0} (dropped in {1})" -f $path, $to))
    }
    $at = $to
}
$sv = Get-JsonNode $doc 'skill_version'
$text = Set-Span $text $sv.Start $sv.End (Format-JsonString $target)
try { $null = Read-Json $text } catch { Fail ("the migrated config would not be JSON ({0}); nothing was written" -f $_.Exception.Message) }
$lines.Add(('skill_version: "{0}" -> "{1}"' -f $current, $target))
foreach ($line in $lines) { Write-Output $line }
if ($DryRun) { Write-Output "dry run: nothing written to $Config"; exit 0 }
try { [IO.File]::WriteAllText($Config, $text, $Utf8NoBom) } catch { Fail ("cannot write {0} ({1})" -f $Config, $_.Exception.Message) }
exit 0
