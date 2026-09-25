# Proves the skill's brainstorming reference still equals this repository's verbatim copy.
#     powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-phase-workflow/tests/check-brainstorming-copy.ps1
# Exit 0 identical, 1 any difference, 2 either folder missing.
param(
    [string] $Source = "docs/references/brainstorming",
    [string] $Copy = "skills/rb-phase-workflow/references/brainstorming"
)
$ErrorActionPreference = "Stop"
foreach ($dir in @($Source, $Copy)) {
    if (-not (Test-Path -LiteralPath $dir)) { Write-Error "no such folder: $dir" -ErrorAction Continue; exit 2 }
}
function Get-Relative {
    param([string] $Root, [System.IO.FileInfo] $File)
    $full = (Resolve-Path -LiteralPath $Root).Path
    return $File.FullName.Substring($full.Length).TrimStart("\", "/").Replace("\", "/")
}
$srcFiles = @(Get-ChildItem -LiteralPath $Source -Recurse -File | ForEach-Object { Get-Relative -Root $Source -File $_ } | Sort-Object)
$copyFiles = @(Get-ChildItem -LiteralPath $Copy -Recurse -File | ForEach-Object { Get-Relative -Root $Copy -File $_ } | Sort-Object)
$problems = @()
foreach ($name in $srcFiles) { if ($copyFiles -notcontains $name) { $problems += ("missing from the copy: " + $name) } }
foreach ($name in $copyFiles) { if ($srcFiles -notcontains $name) { $problems += ("not in the source: " + $name) } }
foreach ($name in $srcFiles) {
    if ($copyFiles -notcontains $name) { continue }
    $a = (Get-FileHash -LiteralPath (Join-Path $Source $name) -Algorithm SHA256).Hash
    $b = (Get-FileHash -LiteralPath (Join-Path $Copy $name) -Algorithm SHA256).Hash
    if ($a -ne $b) { $problems += ("differs: " + $name) }
}
if ($problems.Count -gt 0) { $problems | ForEach-Object { Write-Output $_ }; exit 1 }
Write-Output ("identical: " + $srcFiles.Count + " files")
exit 0
