# Links this repository's skills and workflows into ~/.claude so Claude Code finds them on this machine.
# Run after cloning, and again after a pull that adds a skill:
#     powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1
# -Check lists what is linked, missing or in the way and changes nothing.
#
# Each skill folder becomes a directory junction at ~/.claude/skills/<name>, and ~/.claude/workflows
# and ~/.claude/agents become junctions to this repository's workflows and agents folders. Junctions
# need no administrator rights.
# A real folder in the way is never replaced: move its contents into the repository first.
param([switch] $Check)
$ErrorActionPreference = "Stop"

$Repo = $PSScriptRoot
$Claude = Join-Path $env:USERPROFILE ".claude"

function Normalize([string] $Path) { return [IO.Path]::GetFullPath($Path).TrimEnd('\').ToLowerInvariant() }

function Link-Dir([string] $Link, [string] $Target) {
    if (Test-Path -LiteralPath $Link) {
        $item = Get-Item -LiteralPath $Link -Force
        if ($item.LinkType -eq "Junction") {
            $current = @($item.Target)[0]
            if ((Normalize $current) -eq (Normalize $Target)) { Write-Host ("ok       {0}" -f $Link); return }
            throw ("{0} is a junction to {1}, not to {2}; remove it first" -f $Link, $current, $Target)
        }
        throw ("{0} is a real folder; move its contents into {1} and delete it first" -f $Link, $Target)
    }
    if ($Check) { Write-Host ("missing  {0}" -f $Link); return }
    New-Item -ItemType Junction -Path $Link -Target $Target | Out-Null
    Write-Host ("linked   {0} -> {1}" -f $Link, $Target)
}

New-Item -ItemType Directory -Force -Path (Join-Path $Claude "skills") | Out-Null
Get-ChildItem -LiteralPath (Join-Path $Repo "skills") -Directory | ForEach-Object {
    Link-Dir (Join-Path $Claude ("skills\" + $_.Name)) $_.FullName
}
Link-Dir (Join-Path $Claude "workflows") (Join-Path $Repo "workflows")
Link-Dir (Join-Path $Claude "agents") (Join-Path $Repo "agents")

# Keep this machine on the latest skills: a SessionStart hook in ~/.claude/settings.json pulls this
# repository (fast-forward only, errors ignored) at the start of every Claude Code session. Merged
# with node so the rest of settings.json keeps its formatting; added once, never duplicated.
$Settings = Join-Path $Claude "settings.json"
$RepoPosix = $Repo.Replace('\', '/')
# Windows PowerShell drops double quotes inside native arguments, so node gets only the path and
# builds the command itself, with the quote character written as a char code.
$merge = @'
const fs = require('fs'); const [file, repo, check] = process.argv.slice(1)
const q = String.fromCharCode(34)
const command = 'git -C ' + q + repo + q + ' pull --ff-only --quiet >/dev/null 2>&1 || true'
const s = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : {}
const groups = ((s.hooks = s.hooks || {}).SessionStart = s.hooks.SessionStart || [])
if (groups.some(g => (g.hooks || []).some(h => h.command === command))) { console.log('ok       SessionStart pull hook'); process.exit(0) }
if (check === 'check') { console.log('missing  SessionStart pull hook'); process.exit(0) }
groups.push({ hooks: [{ type: 'command', command, timeout: 20, statusMessage: 'Updating rb-claude skills' }] })
fs.writeFileSync(file, JSON.stringify(s, null, 2) + '\n')
console.log('added    SessionStart pull hook')
'@
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw "node is required to add the SessionStart pull hook to $Settings" }
$mode = if ($Check) { 'check' } else { 'write' }
& node -e $merge $Settings $RepoPosix $mode
if ($LASTEXITCODE -ne 0) { throw "could not update $Settings" }
