# Per-project config

The skill, both workflows and both scripts read `.claude/rb-phase-workflow.json` in the project. Paths are relative to the project root. The exact None Will Rise fixture is [tests/nwr.config.json](../tests/nwr.config.json).

| Key | Meaning | None Will Rise value |
|---|---|---|
| `skill_version` | The VERSION the config was written or last migrated under; the entry step migrates it (below). | `"1.0.5"` |
| `product` | The product name, used in prompts and text rules. | `"None Will Rise"` |
| `description` | One paragraph for the first line of every Codex prompt; a new project uses a placeholder until phase 0 derives it from the approved spec. | `"Godot 4.7.2, statically typed GDScript with strict warnings, GUT tests, a pure deterministic simulation under src/sim, a Python backend under tools/forge on Postgres, Python tooling under tools/art, tools/audio and tools/model"` |
| `owner_notes` | The owner's notes file. | `"ideas.md"` |
| `spec` | The design document. | `"docs/superpowers/specs/2026-09-13-game-design.md"` |
| `plans_dir` | The plans folder. | `"docs/superpowers/plans"` |
| `reviews_dir` | Plan and task review records, one folder per plan slug. | `"docs/superpowers/reviews/impl"` |
| `spec_reviews_dir` | Spec review records. | `"docs/superpowers/reviews/spec"` |
| `consults_dir` | Codex consult records. | `"docs/superpowers/reviews"` |
| `handoffs_dir` | Prompts and handoffs. | `"docs/superpowers/handoffs"` |
| `results` | The per-phase results file pattern; {N} is the phase number. | `"docs/phase-{N}-results.md"` |
| `phase_pattern` | How a plan or handoff names its phase; {N} is the phase number. | `"phase-{N}"` |
| `verification_commands` | Commands every implementer and fixer runs, in order. Before a suite exists, use the bootstrap command until phase 1 replaces it. | `["powershell -NoProfile -ExecutionPolicy Bypass -File tools/godot.ps1 --headless --import", "powershell -NoProfile -ExecutionPolicy Bypass -File tools/test.ps1 -Summary", "tools/art/.venv/Scripts/python -m pytest tools/art/tests tools/audio/tests tools/model/tests -q", "tools/art/.venv/Scripts/python -m pytest tools/forge/tests -q"]` |
| `suite_shape` | What a passing verification run prints. | `"A passing GUT run prints no SCRIPT ERROR and no Failed to load script and ends with a Totals block; without NWR_TEST_DATABASE_URL the forge suite skips its Postgres cases with the reason."` |
| `python_root` | The Python tree. | `"tools/forge"` |
| `python_allow` | The Python import allowlist. | `["requests", "PIL", "pytest", "psycopg"]` |
| `python` | The Python interpreter. | `"tools/art/.venv/Scripts/python.exe"` |
| `exclude` | Pathspecs excluded from reviewed diffs; the plan and its review folder are always added. | `["addons/gut"]` |
| `checks` | Optional profile checks and their roots; an absent check is reported as skipped. | `{"randomness": {"src_root": "src", "allowed": ["src/sim/rng.gd"]}, "sim_types": {"roots": ["src/sim", "src/items"]}, "secret_env_prefix": "NWR"}` |
| `checks.randomness` | Optional randomness check configuration. | `{"src_root": "src", "allowed": ["src/sim/rng.gd"]}` |
| `checks.randomness.src_root` | Source tree scanned for randomness. | `"src"` |
| `checks.randomness.allowed` | Files allowed to use randomness. | `["src/sim/rng.gd"]` |
| `checks.sim_types` | Optional simulation type check configuration. | `{"roots": ["src/sim", "src/items"]}` |
| `checks.sim_types.roots` | Trees scanned for simulation type violations. | `["src/sim", "src/items"]` |
| `checks.secret_env_prefix` | Optional project environment-variable prefix for secret checks. | `"NWR"` |
| `text_rules` | Rules every implementer states. | `["The game is called None Will Rise everywhere.", "No em dashes in player-facing text.", "LF line endings in every committed file.", "Strict GDScript profile: no member or local named like a built-in (seed, log, range, floor, len), no local shadowing a member, no unused private member.", "Any new data folder Godot would import gets a .gdignore.", "Every network call is made outside a store transaction."]` |
| `commit` | Commit staging and push settings. | `{"staging": "git add <paths> && git commit -F <msg> -- <paths>"}` |
| `commit.staging` | Explicit-path staging and commit command. | `"git add <paths> && git commit -F <msg> -- <paths>"` |
| `codex` | Codex harness and implementation settings. | `{"model": "gpt-6-astra", "effort": {"spec": "xhigh", "spec_recheck": "high", "plan": "xhigh", "task": "high", "branch": "xhigh", "implement": "high"}, "windows_sandbox": "unelevated", "auth_accounts": 2}` |
| `codex.model` | The astra tier: the Codex model every gate reviews on, and in the flipped assignment the spec-compliance reviewer, the verifier on a P1, the whole-branch verifier and the seam map (1.0.6). The progress view names it on every Codex gate row, with the effort of that round (1.0.5). | `"gpt-6-astra"` |
| `codex.sol_model` | Optional (1.0.6): the sol tier, the Codex model that implements and fixes in the flipped assignment and in `codex-task.ps1`, and there also reviews code quality and verifies a task's findings without a P1; `codex.model` when absent, so a config written before 1.0.6 implements as it did. The template writes `"gpt-6-sol"`. | Absent (`codex.model`). |
| `codex.effort` | Reasoning effort by mode: low, medium, high, xhigh or max. ultra is rejected by the checker, the harness and the runner, because it delegates on its own and makes a review nondeterministic. | `{"spec": "xhigh", "spec_recheck": "high", "plan": "xhigh", "task": "high", "branch": "xhigh", "implement": "high"}` |
| `codex.effort.spec` | Effort for the first spec review. | `"xhigh"` |
| `codex.effort.spec_recheck` | Effort for spec review rounds 2 and later. | `"high"` |
| `codex.effort.plan` | Effort for plan reviews. | `"xhigh"` |
| `codex.effort.task` | Effort for task reviews, and for round 2 of the whole-branch review, which checks the fixes (1.0.4). | `"high"` |
| `codex.effort.branch` | Effort for round 1 of the whole-branch review; its round 2 runs at `codex.effort.task` (1.0.4). | `"xhigh"` |
| `codex.effort.implement` | Effort for Codex implementation and fixes, used from Task 10. A task the plan raises to opus at high runs Codex at high, or at this effort when it is higher (1.0.6). | `"high"` |
| `codex.windows_sandbox` | Windows sandbox mode. | `"unelevated"` |
| `codex.auth_accounts` | Number of Codex authentication accounts. | `2` |
| `models` | Optional. opus and sonnet: the model each Claude tier of the role tables runs on, the alias of the same name when absent; a full model id pins a tier or moves it to a new model. Both workflows apply it to every agent after the config scout, which itself runs on the sonnet alias. The checker rejects any other key. | `{}` |
| `commit.push` | Optional, true when absent; false when the project has no `origin` remote, which turns every push step of SKILL.md into a line saying so. First-time setup writes it; neither workflow reads it. | Absent (true). |

Every key in the fixture is required except `checks` (including its nested check settings) and `models`; `commit.push` and `codex.sol_model` are also optional. A missing required key makes consuming scripts error naming it; [check-config.ps1](../tests/check-config.ps1) lists every missing required key as `missing <key>`, one per line, and exits 1. It exits 2 for an unreadable file or a JSON parse error and 0 when every required key is present and filled. From 1.0.0 the checker also reports a required key that is present but empty as `empty <key>`, except `python_root`, `python_allow`, `python` and `exclude`, which a project with no Python tree leaves empty; `-Template` checks presence only and is for `templates/config.json`. A `commit.push` that is present but not a boolean is reported as `invalid commit.push: must be true or false`, also exit 1. A `codex.sol_model` that is present but not a model name is reported as `invalid codex.sol_model: must be a model name, for example gpt-6-sol`, also exit 1 (1.0.6).

Commits carry no trailer (1.0.4). A config written before 1.0.4 may still carry `commit.co_author`, `commit.codex_co_author` and `checks.em_dash`: nothing reads them and the checker passes them, and from 1.0.7 the migration removes them. [tests/legacy-1.0.3.config.json](../tests/legacy-1.0.3.config.json) is one, and a verification command checks it.

`description` supplies the exact parenthetical after "for the <product> project (" in the harness prompt. The fixture holds None Will Rise's values as migrated on 2026-09-23 (skill 1.0.5); Task 2's byte-identical prompt comparison ran on the 1.0.0 fixture, which git history keeps.

The template's Codex defaults (owner decision 2026-09-23, 1.0.6): `sol_model` `"gpt-6-sol"`; efforts `spec` and `plan` high (xhigh before), `spec_recheck` and `task` high, `branch` xhigh, `implement` medium. The None Will Rise values in the table are that project's own.

**Migration (1.0.7).** When `skill_version` is behind the skill's `VERSION`, the entry step runs [scripts/migrate-config.ps1](../scripts/migrate-config.ps1) with no owner step. [templates/migrations.json](../templates/migrations.json) lists, for every version from 1.0.0 on, the template defaults that changed (`path`, `from`, `to`) and the keys that were added (`path`, `value`). A key still at the old default takes the new one; a key the owner set to anything else is kept and reported as the owner's choice; an absent added key is written and a present one kept; a key a release dropped (`removed`) is deleted when present, with its line and its comma; within a step, changes come first, then adds, then removals; then `skill_version` becomes `VERSION`. The script edits the text in place, so key order, indentation and inline blocks stay, writes UTF-8 without a BOM with LF endings, prints one line per change, and changes nothing on a second run; `-DryRun` prints the lines and writes nothing. It exits 1, writing nothing, on an unreadable config, a `skill_version` newer than `VERSION`, or a version with no step. The 1.0.4 step removes `commit.co_author`, `commit.codex_co_author` and `checks.em_dash`. The session commits the migrated config alone with the message "Migrate the rb-phase-workflow config to <VERSION>".

First-time setup copies [templates/config.json](../templates/config.json) and fills it. It infers `spec`, `plans_dir` and `owner_notes` from the tree when their folders and files exist, then asks the owner for the remaining values one key at a time. DESIGN.md section 15 is the whole of first-time setup: the Codex and git checks, the config, the owner notes file and the trail folders, the config check, the CLAUDE.md line and the commit.

**The bootstrap values.** A project whose suite does not exist yet gets this one-command `verification_commands` list and this `suite_shape` (DESIGN.md section 15):

```json
  "verification_commands": [
    "powershell -NoProfile -ExecutionPolicy Bypass -Command \"Get-Content .claude/rb-phase-workflow.json -Raw | ConvertFrom-Json | Out-Null\""
  ],
  "suite_shape": "The bootstrap config parse exits 0",
```

The checker recognizes exactly that one-command list and, once every other check has passed, prints `bootstrap: verification_commands is the config parse check; phase 1's plan replaces it` before its `complete` line and still exits 0; a bootstrap config with a fault prints the fault and exits 1 without the `bootstrap:` line. Phase 1's plan replaces both keys with the suite that phase builds.
