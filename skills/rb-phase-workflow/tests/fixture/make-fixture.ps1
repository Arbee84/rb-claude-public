# Builds the throwaway fixture repository the rb-phase-execution dry run is tested against.
#     powershell -NoProfile -ExecutionPolicy Bypass -File skills/rb-phase-workflow/tests/fixture/make-fixture.ps1
# It writes $env:TEMP\rb-fixture (deleting any earlier copy), makes one commit, and prints the path
# and the head sha. The generated repository is never committed to rb-claude; this script is.
param([string] $Path = "")
$ErrorActionPreference = "Stop"
if ($Path -eq "") { $Path = Join-Path $env:TEMP "rb-fixture" }
if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Path | Out-Null

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
function Write-Lf([string] $Relative, [string[]] $Lines) {
    $full = Join-Path $Path $Relative
    $dir = Split-Path -Parent $full
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $text = ($Lines -join "`n") + "`n"
    [IO.File]::WriteAllText($full, $text, $Utf8NoBom)
}

Write-Lf ".gitattributes" @('* text=auto eol=lf')
Write-Lf "ideas.md" @('# Ideas', '', '- Nothing yet.')
Write-Lf "docs/spec.md" @(
    '# Fixture spec',
    '',
    '## 1. Scope',
    'The fixture repository holds two text files under notes/ and nothing else.',
    'A file is correct when it exists and carries its own word.'
)
Write-Lf "docs/reviews/impl/.gitkeep" @('')
Write-Lf "docs/reviews/spec/.gitkeep" @('')
Write-Lf "docs/handoffs/.gitkeep" @('')
Write-Lf "tools/none/.gitkeep" @('')

Write-Lf ".claude/rb-phase-workflow.json" @(
    '{',
    '  "skill_version": "1.0.0",',
    '  "product": "Fixture",',
    '  "description": "a throwaway repository of two text files under notes/, with no build and no test framework",',
    '  "owner_notes": "ideas.md",',
    '  "spec": "docs/spec.md",',
    '  "plans_dir": "docs/plans",',
    '  "reviews_dir": "docs/reviews/impl",',
    '  "spec_reviews_dir": "docs/reviews/spec",',
    '  "consults_dir": "docs/reviews",',
    '  "handoffs_dir": "docs/handoffs",',
    '  "results": "docs/phase-{N}-results.md",',
    '  "phase_pattern": "phase-{N}",',
    '  "verification_commands": ["powershell -NoProfile -ExecutionPolicy Bypass -Command \"exit 0\""],',
    '  "suite_shape": "The verification command prints nothing and exits 0; there are no test counts, so every count is 0 and forgeHalf is not-run.",',
    '  "python_root": "tools/none",',
    '  "python_allow": [],',
    '  "python": "python",',
    '  "exclude": [],',
    '  "text_rules": [',
    '    "LF line endings in every committed file."',
    '  ],',
    '  "commit": {',
    '    "staging": "git add <paths> && git commit -F <msg> -- <paths>"',
    '  },',
    '  "codex": {',
    '    "model": "gpt-6-astra",',
    '    "effort": { "spec": "xhigh", "spec_recheck": "high", "plan": "xhigh", "task": "high", "branch": "xhigh", "implement": "high" },',
    '    "windows_sandbox": "unelevated",',
    '    "auth_accounts": 1',
    '  },',
    '  "models": {}',
    '}'
)

Write-Lf "docs/plans/2026-09-22-fixture-two-notes.md" @(
    '# Fixture Implementation Plan',
    '',
    '**Goal:** Write the two note files the spec names, one per task.',
    '',
    '**Architecture:** Two plain text files under notes/, each written by its own task and checked by one PowerShell command.',
    '',
    '**Tech Stack:** Windows PowerShell 5.1, git.',
    '',
    '**Spec:** `docs/spec.md`.',
    '',
    '## Global Constraints',
    '',
    '- Repository: the fixture repository, branch `main`.',
    '- LF endings in every committed file.',
    '- Each task writes exactly one file under `notes/` and nothing else.',
    '',
    '## Shared interfaces',
    '',
    '- `notes/one.txt`: one line, the word `one`, written by Task 1.',
    '- `notes/two.txt`: one line, the word `two`, written by Task 2.',
    '',
    '### Task 1: Write the first note',
    '',
    '**Files:**',
    '- Create: `notes/one.txt`',
    '- Test: the Select-String command of Step 2 exits 0.',
    '',
    '**Interfaces:**',
    '- Consumes: nothing.',
    '- Produces: `notes/one.txt`.',
    '',
    '- [ ] **Step 1: Create `notes/one.txt` with the single line `one` and an LF ending.**',
    '- [ ] **Step 2: Run the check. Expected: exit 0 and no output.**',
    '',
    '```',
    'powershell -NoProfile -Command "exit ([int](-not (Select-String -Path notes/one.txt -Pattern one -Quiet)))"',
    '```',
    '',
    '- [ ] **Step 3: Commit `notes/one.txt` with the subject `Fixture task 1: the first note`.**',
    '',
    '### Task 2: Write the second note',
    '',
    '**Files:**',
    '- Create: `notes/two.txt`',
    '- Test: the Select-String command of Step 2 exits 0.',
    '',
    '**Interfaces:**',
    '- Consumes: `notes/one.txt` (Task 1), unchanged.',
    '- Produces: `notes/two.txt`.',
    '',
    '- [ ] **Step 1: Create `notes/two.txt` with the single line `two` and an LF ending.**',
    '- [ ] **Step 2: Run the check. Expected: exit 0 and no output.**',
    '',
    '```',
    'powershell -NoProfile -Command "exit ([int](-not (Select-String -Path notes/two.txt -Pattern two -Quiet)))"',
    '```',
    '',
    '- [ ] **Step 3: Commit `notes/two.txt` with the subject `Fixture task 2: the second note`.**',
    '',
    '## Suggested model and effort per task',
    '',
    '| Task | Title | Model | Effort |',
    '|---|---|---|---|',
    '| 1 | Write the first note | sonnet | medium |',
    '| 2 | Write the second note | sonnet | medium |',
    '',
    '## Frozen paths',
    '',
    '- `docs/spec.md`',
    '- `.claude/rb-phase-workflow.json`',
    '',
    '## Carry-overs',
    '',
    '- Every note file is one line with an LF ending and no trailing spaces.',
    '',
    '## Open questions for the owner',
    '',
    '- None; the fixture has no open questions.',
    '',
    '## Spec proposals',
    '',
    '- None.',
    '',
    '## Execution protocol',
    '',
    'The skill reference `references/execution-protocol.md`, with the arguments plan, phase and dryRun.',
    '',
    '## Handoffs',
    '',
    '- The last task leaves `notes/one.txt` and `notes/two.txt` in place; there is no results file.'
)

git -C $Path init -b main | Out-Null
git -C $Path config user.name "Fixture" | Out-Null
git -C $Path config user.email "fixture@example.invalid" | Out-Null
git -C $Path add -A | Out-Null
git -C $Path commit -m "The fixture repository: the spec, the config and the two-task plan" | Out-Null
$head = (git -C $Path rev-parse --short HEAD).Trim()
Write-Output ("fixture at " + $Path + ", head " + $head)
