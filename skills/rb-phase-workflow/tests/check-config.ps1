# Lists the required keys a rb-phase-workflow config lacks or leaves empty.
# Exit 0 complete, 1 keys missing, empty or invalid, 2 unreadable.
#     powershell -NoProfile -ExecutionPolicy Bypass -File tests/check-config.ps1 -Config <path> [-Template]
param(
    [Parameter(Mandatory = $true)] [string] $Config,
    # The skeleton templates/config.json is filled in by first-time setup, so only presence is checked.
    [switch] $Template
)
$ErrorActionPreference = "Stop"
if (-not (Test-Path -LiteralPath $Config)) { Write-Error "no such file: $Config" -ErrorAction Continue; exit 2 }
try { $cfg = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json } catch { Write-Error "not JSON: $Config ($($_.Exception.Message))" -ErrorAction Continue; exit 2 }
$required = @(
    "skill_version", "product", "description", "owner_notes", "spec", "plans_dir", "reviews_dir",
    "spec_reviews_dir", "consults_dir", "handoffs_dir", "results", "phase_pattern",
    "verification_commands", "suite_shape", "python_root", "python_allow", "python", "exclude",
    "text_rules", "commit.staging", "codex.model", "codex.effort.spec",
    "codex.effort.spec_recheck", "codex.effort.plan", "codex.effort.task", "codex.effort.branch",
    "codex.effort.implement", "codex.windows_sandbox", "codex.auth_accounts"
)
# Required to be present, allowed to be empty: a project with no Python tree and nothing to exclude.
$mayBeEmpty = @("python_root", "python_allow", "python", "exclude")
# DESIGN.md section 15: the one command a project with no suite of its own can already run.
$bootstrap = 'powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-Content .claude/rb-phase-workflow.json -Raw | ConvertFrom-Json | Out-Null"'
$faults = @()
foreach ($key in $required) {
    $node = $cfg
    $found = $true
    foreach ($part in $key.Split(".")) {
        if ($null -eq $node -or -not ($node.PSObject.Properties.Name -contains $part)) { $found = $false; break }
        $node = $node.$part
    }
    if (-not $found) { $faults += ("missing " + $key); continue }
    if ($Template) { continue }
    if ($mayBeEmpty -contains $key) { continue }
    $empty = $false
    if ($null -eq $node) { $empty = $true }
    elseif ($node -is [string] -and $node.Trim() -eq "") { $empty = $true }
    elseif ($node -is [array] -and @($node).Count -eq 0) { $empty = $true }
    if ($empty) { $faults += ("empty " + $key) }
}
if ($null -ne $cfg.commit -and ($cfg.commit.PSObject.Properties.Name -contains "push") -and -not ($cfg.commit.push -is [bool])) {
    $faults += "invalid commit.push: must be true or false"
}
# The optional sol tier (1.0.6): the Codex model that implements; codex.model when absent.
if ($null -ne $cfg.codex -and ($cfg.codex.PSObject.Properties.Name -contains "sol_model") -and (-not ($cfg.codex.sol_model -is [string]) -or $cfg.codex.sol_model.Trim() -eq "")) {
    $faults += "invalid codex.sol_model: must be a model name, for example gpt-6-sol"
}
# gpt-6-astra takes low to max and ultra; ultra delegates on its own, so the loop never uses it.
$efforts = @("low", "medium", "high", "xhigh", "max")
if ($null -ne $cfg.codex -and $null -ne $cfg.codex.effort) {
    foreach ($p in $cfg.codex.effort.PSObject.Properties) {
        $v = [string] $p.Value
        if ($v -eq "") { continue }
        if ($v -ceq "ultra") { $faults += ("invalid codex.effort." + $p.Name + ": ultra delegates on its own, which makes reviews nondeterministic; use max at most") }
        elseif ($efforts -cnotcontains $v) { $faults += ("invalid codex.effort." + $p.Name + ": must be low, medium, high, xhigh or max") }
    }
}
# The optional models block names the model each Claude tier runs on; absent means the alias.
if ($null -ne $cfg.models) {
    foreach ($p in $cfg.models.PSObject.Properties) {
        if (@("opus", "sonnet") -cnotcontains $p.Name) { $faults += ("unknown models." + $p.Name + ": only opus and sonnet") }
        elseif (-not ($p.Value -is [string]) -or $p.Value.Trim() -eq "") { $faults += ("invalid models." + $p.Name + ": must be a model name, for example opus or claude-opus-5-5") }
    }
}
if ($faults.Count -gt 0) { $faults | ForEach-Object { Write-Output $_ }; exit 1 }
$vc = @($cfg.verification_commands)
if ($vc.Count -eq 1 -and $vc[0] -eq $bootstrap) {
    Write-Output "bootstrap: verification_commands is the config parse check; phase 1's plan replaces it"
}
Write-Output ("complete: " + $Config)
exit 0
