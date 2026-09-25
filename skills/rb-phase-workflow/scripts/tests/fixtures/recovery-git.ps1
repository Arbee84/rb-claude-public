function git {
    $a = @($args)
    [IO.File]::AppendAllText((Join-Path $env:RB_TASK0_FIXTURE 'git-calls.jsonl'), (ConvertTo-Json -InputObject $a -Compress) + [char]10)
    $statePath = Join-Path $env:RB_TASK0_FIXTURE 'git-state.json'
    $s = [IO.File]::ReadAllText($statePath) | ConvertFrom-Json
    $root = $s.root
    $global:LASTEXITCODE = 0
    if ($a -contains 'rev-parse') {
        if ($a -contains '--show-toplevel') { return $root }
        if ($a -contains '--short') { return $s.head.Substring(0, 7) }
        if ($a -contains 'HEAD^') { return $s.parent }
        if ($a[-1] -ne 'HEAD' -and $a[-1] -ne 'HEAD^{commit}') { return $a[-1].Replace('^{commit}', '') }
        return $s.head
    }
    if ($a -contains 'status') {
        $rows = @()
        $filter = @()
        if ($a -contains '--') { $filter = @($a | Select-Object -Skip ([array]::IndexOf($a, '--') + 1)) }
        $paths = @($s.tracked.PSObject.Properties.Name)
        $paths += @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1).Replace('\','/') })
        foreach ($p in @($paths | Select-Object -Unique)) {
            if ($filter.Count -and $p -notin $filter) { continue }
            $file = Join-Path $root $p
            $exists = Test-Path -LiteralPath $file
            $tracked = $p -in $s.tracked.PSObject.Properties.Name
            if ($exists) { $content = [IO.File]::ReadAllText($file) } else { $content = $null }
            if ($tracked -and $content -ceq $s.tracked.$p) { continue }
            $code = if (-not $tracked) {'??'} elseif (-not $exists) {' D'} else {' M'}
            $rows += $code + ' ' + $p
        }
        if ($a -contains '-z') { return ($rows -join [char]0) + [char]0 }
        return $rows
    }
    if ($a -contains 'ls-files') {
        $paths = @($s.tracked.PSObject.Properties.Name)
        if ($a -contains '--others') { $paths += @(Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $root -Recurse -File | ForEach-Object { $_.FullName.Substring($root.Length + 1).Replace('\','/') }) }
        if ($a -contains '--') {
            $pattern = $a[-1]
            return @($paths | Select-Object -Unique | Where-Object { $_ -like $pattern -or $_.StartsWith($pattern + '/') })
        }
        return $paths
    }
    if ($a -contains 'diff') {
        $p = $a[-1]
        $file = Join-Path $root $p
        if (Test-Path -LiteralPath $file) { return @([IO.File]::ReadAllLines($file) | ForEach-Object { '+' + $_ }) }
        return
    }
    if ($a -contains 'show') {
        if ($a[-1].StartsWith('HEAD:')) {
            $p = $a[-1].Substring(5)
            if ($p -in $s.tracked.PSObject.Properties.Name) { return $s.tracked.$p -split '\n' }
            $global:LASTEXITCODE = 128; return
        }
        return $s.message -split '\n'
    }
    if ($a -contains 'merge-base') { if ($a[-2] -notin $s.commits.sha) { $global:LASTEXITCODE = 1 }; return }
    if ($a -contains 'diff-tree') { return $s.commits[-1].paths }
    if ($a -contains 'restore') { [IO.File]::WriteAllText((Join-Path $root $a[-1]), $s.tracked.($a[-1])); return }
    if ($a -contains 'add') { if (Test-Path (Join-Path $env:RB_TASK0_FIXTURE 'fail-add')) { $global:LASTEXITCODE = 1 }; return }
    if ($a -contains 'commit') {
        if (Test-Path (Join-Path $env:RB_TASK0_FIXTURE 'fail-commit')) { $global:LASTEXITCODE = 1; return }
        $paths = @($a | Select-Object -Skip ([array]::IndexOf($a, '--') + 1))
        if ($a -notcontains '--') { $paths = @($a | Select-Object -Skip ([array]::IndexOf($a, '-F') + 2)) }
        $message = [IO.File]::ReadAllText($a[[array]::IndexOf($a, '-F') + 1])
        $changes = @()
        foreach ($p in $paths) {
            $before = $s.tracked.$p
            $after = [IO.File]::ReadAllText((Join-Path $root $p))
            $changes += [pscustomobject]@{path=$p;before=$before;after=$after}
            $s.tracked | Add-Member -NotePropertyName $p -NotePropertyValue $after -Force
        }
        $s.parent = $s.head
        $s.head = ('{0:x40}' -f ($s.commits.Count + 2))
        $s.message = $message
        $s.commits = @($s.commits) + @([pscustomobject]@{sha=$s.head;paths=$paths;message=$message;changes=$changes})
        [IO.File]::WriteAllText($statePath, ($s | ConvertTo-Json -Depth 30))
        Write-Output ('[mock commit ' + $s.head + ']')
        return
    }
    throw ('Unhandled mock git: ' + ($a -join ' '))
}