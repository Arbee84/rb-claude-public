export const meta = {
  name: 'rb-phase-execution',
  description: 'Execute a phase plan task by task: scout, implementer, profile check, two internal reviews, two Codex rounds with verification, the review commit, then the whole-branch review',
  whenToUse: 'The rb-phase-workflow skill launches this when the owner asks for the execution workflow for the next phase. Every project value comes from .claude/rb-phase-workflow.json. The script is the orchestrator; the session that launched it reads only the returned table.',
  phases: [
    { title: 'Scout', detail: 'the config, then the plan: the task list, what is done, the phase base' },
    { title: 'Whole branch', detail: 'a seam map, then one Codex review focused on it, or a recorded skip' },
  ],
}

// Contract: the rb-phase-workflow skill's references/execution-protocol.md. The script holds the state
// and the branches; every read of the config, a diff, a findings file or a test log happens inside an
// agent that returns the compact shape below. Tasks run strictly one after another (one working tree;
// Codex reads it during a gate), so there is no pipeline() over tasks; only the two read-only internal
// reviewers run side by side.
//
// Resume rule (2026-09-20): a Workflow resume replays only the longest UNCHANGED prefix of agent() calls;
// the first edited call and everything after it run live, so a resume after any edit to this file re-runs
// gates and implementers of finished tasks. Never resume after an edit: start a fresh run with `tasks`
// set to what is left and `startAtGate` for a task whose gate never closed. A named launch runs the
// script as registered when the session started; after an edit, pass the file's text inline. The three
// guards below (dispatch, gate, record) stop a run that reaches a task or a round an earlier run finished.

// The five command-and-copy roles (plan scout, dispatch scout, profile check, Codex gate, record) are
// pinned to sonnet at low effort (2026-09-22): before this they inherited the launching session's model,
// which was then Fable, four calls per task for work that runs commands and copies results.
// The Workflow tool passes args as given; the Skill tool passes one string. Accept an object, or the
// same object as a JSON string, and stop on anything else before any agent runs.
const A = (raw => {
  if (raw === undefined || raw === null || raw === '') return {}
  let value = raw
  if (typeof raw === 'string') {
    try { value = JSON.parse(raw) } catch (e) { throw new Error(`args must be an object or a JSON object string; this string is not JSON: ${raw.slice(0, 80)}`) }
  }
  if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new Error(`args must be an object or a JSON object string, not ${JSON.stringify(value).slice(0, 80)}`)
  return value
})(args)
if (!A.plan) throw new Error('args.plan is required: the plan path, e.g. docs/superpowers/plans/2026-09-19-phase-5-backend-core.md')
// The repository root (owner decision 2026-09-23, 1.0.6). A workflow agent starts in the directory the
// launching session is in, so a session that had changed into another repository sent Task 17's first
// run there. The session names the repository it was opened in, the config scout confirms that git sees
// it as a repository's top level, and every agent prompt starts with ROOT_LINE.
const slashed = p => String(p || '').replace(/\\/g, '/').replace(/^\/([A-Za-z])\//, (m, d) => d.toUpperCase() + ':/').replace(/\/+$/, '')
if (!A.root) throw new Error('args.root is required: the absolute path of the repository the launching session was opened in, for example C:/Users/me/Dev/project')
const ROOT = slashed(A.root)
if (!/^[A-Za-z]:\//.test(ROOT)) throw new Error(`args.root must be an absolute path such as C:/Users/me/Dev/project, not ${JSON.stringify(A.root)}`)
const ROOT_LINE = `Repository root: ${ROOT}. Work only inside this repository: every repository-relative path below is under ${ROOT}. Use absolute paths and git -C "${ROOT}", and never cd, except in a Bash subshell for a command that must run from the root: ( cd "${ROOT}" && <command> ).`
// git prints the top level in its own spelling: compare two spellings of a path without case.
const sameRoot = p => slashed(p).toLowerCase() === ROOT.toLowerCase()
const PLAN = A.plan.replace(/\\/g, '/')
// Must match the harness's GetFileNameWithoutExtension: drop the last extension whatever its case (Plan.MD gives Plan).
const SLUG = PLAN.split('/').pop().replace(/\.[^.]*$/, '')
// The skill folder is a junction into the rb-claude clone; forward slashes and $USERPROFILE because
// every command below runs through the Bash tool, where Git Bash strips backslashes.
const SKILL = '$USERPROFILE/.claude/skills/rb-phase-workflow'
const CONFIG_PATH = (A.config || '.claude/rb-phase-workflow.json').replace(/\\/g, '/')
// DESIGN.md section 7: fixture-only dryRun uses harness -DryRun for every review gate (no Codex, DRYRUN branches as APPROVE), still commits implementation/fixes and runs the record steps, and never pushes.
const DRY = A.dryRun === true
// roles: who writes and who gates. "normal" is Claude implements and Codex gates; "flipped" is Codex
// implements and Claude gates (DESIGN.md section 14). The owner chooses before every launch, the
// skill's Execute step asks the question, and the answer holds for the whole launch, through every
// fix, and is written into each progress.md row.
const ROLES = A.roles || 'normal'
if (ROLES !== 'normal' && ROLES !== 'flipped') throw new Error(`args.roles must be "normal" or "flipped", not ${JSON.stringify(A.roles)}`)
const FLIPPED = ROLES === 'flipped'
if (DRY && FLIPPED) throw new Error('flipped dryRun has no separate contract; use a normal fixture dry run or a live flipped launch')
const FROZEN = A.frozen || []
const PHASE_NAME = A.phase || SLUG
const CARRY = A.carryOvers || '(none given)'
// startAtGate: { "4": { base: 'd0dd354', model: 'opus', effort: 'medium' } } enters that task at the Codex gate,
// for a task whose implementer committed and whose internal reviews ran but whose gate never closed
// (a failed run). Dispatch, implementer, profile and internal reviews are skipped for it; nothing else.
const START_AT_GATE = A.startAtGate || {}
// resumeImplementer: { "7": true } continues a task whose implementer was interrupted (a lost connection)
// after editing the working tree and writing its notes but before committing. The fresh implementer is
// told to finish from the uncommitted tree, never to start over; the dispatch guard ignores the notes
// file for that task. Everything after the implementer runs as usual.
const RESUME_IMPL = A.resumeImplementer || {}
// startAtReviews: { "9": { base, model, effort } } enters that task at the profile check and the internal
// reviews, for a task whose implementer committed but whose reviews never finished (a dead machine).
// Dispatch and implementer are skipped; profile, internal reviews, gates and record run as usual.
const START_AT_REVIEWS = A.startAtReviews || {}
const PS = 'powershell -NoProfile -ExecutionPolicy Bypass -File'
// The Codex account switch goes through the skill's helper, never a copy of auth files: the helper
// saves the live login's refreshed tokens first and prints no token.
const USAGE_LIMIT = `Exit 5 means Codex's usage limit is reached on every login stored on this machine: the harness already switched to the other stored login with the skill's helper (codex-account.ps1 -Other) and retried once, and nothing was recorded. Return verdict NONE, exit 5, accountSwitched true when the console printed "switched the login to", and note "Codex usage limit on every stored login; relaunch with the same arguments after the usage window resets". Never switch, copy or edit a Codex auth file yourself and never run the command a second time. On exit 4 return verdict NONE with the console's last lines in note. On exit 0 or 3, return accountSwitched true when the console printed "switched the login to", otherwise false.`
const pad = n => String(n).padStart(2, '0')
const list = xs => (xs && xs.length ? xs.join(', ') : '(none)')
// A list argument of the profile check or the harness, left out when the list is empty: PowerShell drops
// an empty "" argument, so the flag before it takes the next flag as its value or fails with "Missing an
// argument for parameter" (Task 16's profile check, 2026-09-23). The scripts treat an absent list as none.
const listArg = (name, xs) => (xs && xs.length ? ` -${name} "${xs.join(',')}"` : '')
// The record steps' staging (1.0.7). The script lists every review file a record may commit, and the
// record agent runs these commands exactly as given: stage each listed path that exists, check the
// list for staged changes, commit the listed paths that exist, and last print what git still sees
// changed among them, which the agent returns as leftover and the script stops on. Until 1.0.7 the
// agent was told to stage the files "if they exist", and in two of three fixture dry runs it
// committed progress.md alone and left task-01-notes.md or task-01-profile.md untracked. Single
// quotes keep every path and the message literal in Git Bash.
const sq = s => `'${String(s).replace(/'/g, "'\\''")}'`
const recordCommands = (paths, message) => {
  const listed = paths.map(sq).join(' ')
  const exists = `[ -e ${sq(ROOT)}/"$p" ]`
  return {
    stage: `( for p in ${listed}; do if ${exists}; then git -C ${sq(ROOT)} add -- "$p" || exit 1; fi; done )`,
    staged: `git -C ${sq(ROOT)} diff --cached --quiet -- ${listed}`,
    commit: `( paths=(); for p in ${listed}; do if ${exists}; then paths+=("$p"); fi; done; printf '%s\\n' ${sq(message)} | git -C ${sq(ROOT)} commit -F - -- "\${paths[@]}" )`,
    leftover: `git -C ${sq(ROOT)} status --porcelain --untracked-files=all -- ${listed}`,
  }
}
const LEFTOVER_RULE = 'A listed file it prints is still uncommitted, and the workflow stops on it; never stage, commit or delete anything to quiet it.'
const leftoverOf = rec => (rec && typeof rec.leftover === 'string' ? rec.leftover.trim() : '')
const leftoverFiles = text => text.split(/\r?\n/).map(line => line.trim()).filter(Boolean).join(', ')
// Every agent label ends with the model and the effort the call runs on, so the /workflows view shows
// both (owner request 2026-09-23); a normal Codex gate's label ends with the Codex model and the effort
// of its round instead (1.0.5). A task's labels carry no task number: its group title does. Code that
// reads a label reads the part before " · ".
const tagged = (label, model, effort) => `${label} · ${model} ${effort}`
// An agent may return a commit as "<sha> <subject>": only the first token is the commit. No trim, so
// a value that starts with a space still fails validation.
const firstToken = c => (typeof c === 'string' ? c.split(/\s/)[0] : c)
const shaOnly = r => {
  if (!r || typeof r !== 'object') return r
  if (Array.isArray(r.commits)) r.commits = r.commits.map(firstToken)
  for (const key of ['commit', 'head']) if (typeof r[key] === 'string') r[key] = firstToken(r[key])
  return r
}
// One subject per task for the progress view (DESIGN.md section 7): the plan's heading up to its
// first ':', ';', ',' or '(', then at most six words. The whole heading stays on task.title for the
// prompts that quote the task. A heading that leaves nothing falls back to itself, trimmed.
const subjectOf = t => {
  const head = String(t == null ? '' : t).split(/[:;,(]/)[0].replace(/\s+/g, ' ').trim()
  const words = head === '' ? [] : head.split(' ')
  const subject = words.slice(0, 6).join(' ')
  return subject === '' ? String(t == null ? '' : t).replace(/\s+/g, ' ').trim() : subject
}
const fixFailed = (result, findings) => !result || (result.blockers && result.blockers.length > 0) || !result.suite || result.suite.gutFailing > 0 || !Array.isArray(result.rows) || !Array.isArray(result.commits) || findings.some(f => result.rows.filter(r => r.id === f.id).length !== 1) || result.rows.some(r => !findings.some(f => f.id === r.id)) || result.commits.some(c => !/^[0-9a-f]{7,40}$/i.test(c)) || (result.rows.some(r => r.disposition === 'fixed') && result.commits.length === 0)

// Compact shapes. Every agent returns one of these; nothing else reaches the launching session.
const SUITE = {
  type: 'object',
  properties: {
    gutTests: { type: 'integer' }, gutScripts: { type: 'integer' }, gutFailing: { type: 'integer' },
    forgePassed: { type: 'integer' }, forgeSkipped: { type: 'integer' }, toolsPassed: { type: 'integer' },
    forgeHalf: { type: 'string', enum: ['sqlite', 'both', 'not-run'] },
  },
  required: ['gutTests', 'gutScripts', 'gutFailing', 'forgePassed', 'forgeSkipped', 'toolsPassed', 'forgeHalf'],
}
const PLAN_SCOUT = {
  type: 'object',
  properties: {
    tasks: { type: 'array', items: { type: 'object', properties: {
      n: { type: 'integer' }, title: { type: 'string' }, lineStart: { type: 'integer' }, lineEnd: { type: 'integer' },
      suggestedModel: { type: 'string' }, suggestedEffort: { type: 'string' }, weight: { type: 'integer' },
    }, required: ['n', 'title', 'lineStart', 'lineEnd'] } },
    sharedStart: { type: 'integer' }, sharedEnd: { type: 'integer' },
    doneTasks: { type: 'array', items: { type: 'integer' } },
    doneRoles: { type: 'array', items: { type: 'string' } },
    head: { type: 'string' },
    phaseBase: { type: 'string' },
    stages: { type: 'array', items: { type: 'object', properties: {
      task: { type: 'integer' }, stage: { type: 'string' }, base: { type: 'string' }, head: { type: 'string' },
      model: { type: 'string' }, effort: { type: 'string' }, roles: { type: 'string' }, session: { type: 'string' },
    }, required: ['task', 'stage', 'base'] } },
    acceptancePending: { type: 'array', items: { type: 'integer' } },
    acceptanceFiles: { type: 'array', items: { type: 'string' } },
    // Not required: the STOP file is deleted whether or not the scout says so; this only decides
    // whether the deletion is logged (1.0.6: the plan scout, handed the review folder, deletes it).
    stopDeleted: { type: 'boolean' },
  },
  required: ['tasks', 'sharedStart', 'sharedEnd', 'doneTasks', 'doneRoles', 'head', 'phaseBase', 'stages', 'acceptancePending', 'acceptanceFiles'],
}
const DISPATCH = {
  type: 'object',
  properties: {
    base: { type: 'string' },
    foreignCommits: { type: 'array', items: { type: 'string' } },
    model: { type: 'string', enum: ['opus', 'sonnet'] },
    effort: { type: 'string', enum: ['medium', 'high'] },
    reason: { type: 'string' },
    filesToRead: { type: 'array', items: { type: 'string' } },
    specSections: { type: 'array', items: { type: 'string' } },
  },
  required: ['base', 'foreignCommits', 'model', 'effort', 'reason', 'filesToRead', 'specSections'],
}
const IMPL = {
  type: 'object',
  properties: {
    commits: { type: 'array', items: { type: 'string' } },
    suite: SUITE,
    deviations: { type: 'array', items: { type: 'string' } },
    filesOutsideList: { type: 'array', items: { type: 'string' } },
    blockers: { type: 'array', items: { type: 'string' } },
    summary: { type: 'string', description: 'at most 120 words' },
  },
  required: ['commits', 'suite', 'deviations', 'filesOutsideList', 'blockers', 'summary'],
}
const PROFILE = {
  type: 'object',
  properties: {
    verdict: { type: 'string', enum: ['PASS', 'FAIL'] },
    failures: { type: 'array', items: { type: 'string' } },
    warnings: { type: 'array', items: { type: 'string' } },
  },
  required: ['verdict', 'failures', 'warnings'],
}
const FINDING = {
  type: 'object',
  properties: {
    id: { type: 'string' }, severity: { type: 'string', enum: ['P1', 'P2', 'P3'] },
    location: { type: 'string' }, finding: { type: 'string' }, evidence: { type: 'string' }, fix: { type: 'string' },
  },
  required: ['id', 'severity', 'location', 'finding', 'evidence', 'fix'],
}
const FINDINGS = { type: 'object', properties: { findings: { type: 'array', items: FINDING } }, required: ['findings'] }
const GATE = {
  type: 'object',
  properties: {
    exit: { type: 'integer' },
    verdict: { type: 'string', enum: ['APPROVE', 'REVISE', 'NONE', 'DRYRUN'] },
    findings: { type: 'array', items: FINDING },
    questions: { type: 'array', items: { type: 'string' } },
    reviewFile: { type: 'string' },
    accountSwitched: { type: 'boolean' },
    note: { type: 'string' },
    reused: { type: 'boolean' },
  },
  required: ['exit', 'verdict', 'findings', 'questions', 'reviewFile', 'accountSwitched', 'note'],
}
const VERIFY_SCHEMA = {
  type: 'object',
  properties: {
    verdicts: { type: 'array', items: { type: 'object', properties: {
      id: { type: 'string' }, confirmed: { type: 'boolean' }, reason: { type: 'string' }, evidence: { type: 'string' },
    }, required: ['id', 'confirmed', 'reason', 'evidence'] } },
    answers: { type: 'array', items: { type: 'object', properties: {
      question: { type: 'string' }, answer: { type: 'string' },
    }, required: ['question', 'answer'] } },
  },
  required: ['verdicts', 'answers'],
}
const FIX = {
  type: 'object',
  properties: {
    commits: { type: 'array', items: { type: 'string' } },
    rows: { type: 'array', items: { type: 'object', properties: {
      id: { type: 'string' }, disposition: { type: 'string', enum: ['fixed', 'declined', 'question'] }, detail: { type: 'string' },
    }, required: ['id', 'disposition', 'detail'] } },
    suite: SUITE,
    blockers: { type: 'array', items: { type: 'string' } },
    summary: { type: 'string', description: 'at most 80 words' },
  },
  required: ['commits', 'rows', 'suite', 'summary'],
}
// leftover: what the record's last command printed, the listed review files still uncommitted (1.0.7).
const RECORD = {
  type: 'object',
  properties: { commit: { type: 'string' }, head: { type: 'string' }, leftover: { type: 'string' } },
  required: ['commit', 'head', 'leftover'],
}
// A task record also returns the notes' "Session acceptance:" bullets: the whole-branch review waits
// until the session has run them and committed their evidence.
const TASK_RECORD = { ...RECORD, properties: { ...RECORD.properties, acceptance: { type: 'array', items: { type: 'string' } } }, required: [...RECORD.required, 'acceptance'] }
// The seam map of the whole-branch review returns one count per section of branch-seams.md (1.0.4),
// and complete: true only once the map is published whole at its final path.
const SEAMS = {
  type: 'object',
  properties: {
    sharedFiles: { type: 'integer' }, interfaces: { type: 'integer' }, deferred: { type: 'integer' },
    evidence: { type: 'integer' }, unapproved: { type: 'integer' }, complete: { type: 'boolean' },
  },
  required: ['sharedFiles', 'interfaces', 'deferred', 'evidence', 'unapproved', 'complete'],
}
// A skipped whole-branch review has no gate to judge the session acceptance evidence, so a reader
// returns every step it records as FAIL, each an open item of the owner handoff (1.0.4, S.1).
const ACCEPTANCE_FAILS = {
  type: 'object',
  properties: { fails: { type: 'array', items: { type: 'object', properties: { file: { type: 'string' }, step: { type: 'string' } }, required: ['file', 'step'] } } },
  required: ['fails'],
}
const CHECKPOINT = {
  type: 'object',
  properties: { stop: { type: 'boolean' }, head: { type: 'string' } },
  required: ['stop', 'head'],
}
const CONFIG = {
  type: 'object',
  properties: {
    skillVersion: { type: 'string' },
    root: { type: 'string' },
    cwdRoot: { type: 'string' },
    product: { type: 'string' },
    description: { type: 'string' },
    spec: { type: 'string' },
    reviewsDir: { type: 'string' },
    verificationCommands: { type: 'array', items: { type: 'string' } },
    suiteShape: { type: 'string' },
    pythonRoot: { type: 'string' },
    pythonAllow: { type: 'array', items: { type: 'string' } },
    exclude: { type: 'array', items: { type: 'string' } },
    textRules: { type: 'array', items: { type: 'string' } },
    staging: { type: 'string' },
    randomnessRoot: { type: 'string' },
    randomnessAllowed: { type: 'array', items: { type: 'string' } },
    simTypeRoots: { type: 'array', items: { type: 'string' } },
    codexModel: { type: 'string' },
    codexSolModel: { type: 'string' },
    codexEffortImplement: { type: 'string' },
    codexEffortTask: { type: 'string' },
    codexEffortBranch: { type: 'string' },
    codexWindowsSandbox: { type: 'string' },
    modelOpus: { type: 'string' },
    modelSonnet: { type: 'string' },
    missingKeys: { type: 'array', items: { type: 'string' } },
  },
  required: ['skillVersion', 'product', 'description', 'spec', 'reviewsDir', 'verificationCommands', 'suiteShape', 'pythonRoot', 'pythonAllow', 'exclude', 'textRules', 'staging', 'randomnessRoot', 'randomnessAllowed', 'simTypeRoots', 'root', 'cwdRoot', 'codexModel', 'codexSolModel', 'codexEffortImplement', 'codexEffortTask', 'codexEffortBranch', 'codexWindowsSandbox', 'modelOpus', 'modelSonnet', 'missingKeys'],
}

// The config scout is the first agent: the script reads no file itself, so every project value that
// this script used to hard-code arrives here.
phase('Scout')
const cfg = await agent(`${ROOT_LINE}
You are the config scout for the rb-phase-execution workflow. Read-only; do not edit anything.
0. Your FIRST tool call, before any other command and before any cd, is one Bash call running exactly \`git rev-parse --show-toplevel\`, with no cd and no -C: you start in the launching session's directory, and this call is how the workflow learns where that is. Return its output, unchanged, as cwdRoot, whatever repository it names: when it differs from the root, that difference is exactly what the workflow reports, so never blank it. cwdRoot is an empty string only when that call fails because the directory is in no git repository. Then run git -C "${ROOT}" rev-parse --show-toplevel and return its output, unchanged, as root, or an empty string when it fails.
1. Read ${CONFIG_PATH} (JSON) from the repository root and return: product, description, spec, reviewsDir = reviews_dir, verificationCommands = verification_commands, suiteShape = suite_shape, pythonRoot = python_root, pythonAllow = python_allow, exclude, textRules = text_rules, staging = commit.staging, codexEffortTask = codex.effort.task, codexEffortBranch = codex.effort.branch. Return skillVersion = the single line of ${SKILL}/VERSION.
2. The optional checks block: randomnessRoot = checks.randomness.src_root and randomnessAllowed = checks.randomness.allowed, or an empty string and an empty list when checks.randomness is absent; simTypeRoots = checks.sim_types.roots, or an empty list when checks.sim_types is absent. The optional models block: modelOpus = models.opus and modelSonnet = models.sonnet, each an empty string when absent.
3. The Codex keys the flipped assignment needs: codexModel = codex.model, codexEffortImplement = codex.effort.implement, codexWindowsSandbox = codex.windows_sandbox. Return an empty string for any of the three this config lacks; do not list them in missingKeys. Return codexSolModel = codex.sol_model, the model Codex implements on (1.0.6), or an empty string when absent; it is optional and never a missing key.
4. missingKeys: the required keys this config lacks, dotted, for example "commit.staging". Required: skill_version, product, description, owner_notes, spec, plans_dir, reviews_dir, spec_reviews_dir, consults_dir, handoffs_dir, results, phase_pattern, verification_commands, suite_shape, python_root, python_allow, python, exclude, text_rules, commit.staging, codex.effort.spec, codex.effort.spec_recheck, codex.effort.plan, codex.effort.task, codex.effort.branch, codex.auth_accounts. Return an empty list when none is missing; checks and models are optional and are never missing keys.
Every path you return is repository-relative with forward slashes.`,
  { label: tagged('scout:config', 'sonnet', 'low'), schema: CONFIG, model: 'sonnet', effort: 'low' })
// The pinned root must be a repository's top level; a mistyped or nested path stops here, before any work.
if (cfg && !sameRoot(cfg.root)) return { plan: PLAN, skillVersion: cfg.skillVersion, roles: ROLES, phaseBase: A.phaseBase || '', ran: [], branch: [], branchRecord: null, stoppedAt: { task: 'scout', reason: `args.root ${ROOT} is not the top level of a git repository (git -C names ${cfg.root || 'nothing'})` }, remaining: [] }
if (!cfg || cfg.missingKeys.length) return { plan: PLAN, skillVersion: cfg ? cfg.skillVersion : '', roles: ROLES, phaseBase: A.phaseBase || '', ran: [], branch: [], branchRecord: null, stoppedAt: { task: 'scout', reason: cfg ? `${CONFIG_PATH} is missing required keys: ${cfg.missingKeys.join(', ')}` : 'the config scout returned nothing' }, remaining: [] }
// The flipped assignment is the only caller of these three, so a normal launch on a config written
// before they existed still runs; a flipped launch stops here rather than half way through a task.
if (FLIPPED) {
  const needed = [['codex.model', cfg.codexModel], ['codex.effort.implement', cfg.codexEffortImplement], ['codex.windows_sandbox', cfg.codexWindowsSandbox]].filter(p => !p[1]).map(p => p[0])
  if (needed.length) return { plan: PLAN, skillVersion: cfg.skillVersion, phaseBase: A.phaseBase || '', roles: ROLES, ran: [], branch: [], branchRecord: null, stoppedAt: { task: 'scout', reason: `roles "flipped" needs these keys in ${CONFIG_PATH}: ${needed.join(', ')}` }, remaining: [] }
}

// The models block (DESIGN.md section 3): the model each Claude tier runs on, the alias when absent.
// Every agent after the config scout goes through ask(), so a new model is a config edit.
const MODEL = { opus: cfg.modelOpus || 'opus', sonnet: cfg.modelSonnet || 'sonnet' }
// ask() also tags the label and keeps the first token of every returned commit. A Codex gate's row
// names the model that reviews, not the sonnet agent that drives the call: opts.shows is that
// "<model> <effort>" and takes the place of the agent's own (1.0.5).
const ask = async (prompt, opts) => {
  const { shows, ...rest } = opts
  const model = MODEL[rest.model] || rest.model
  // Every prompt starts with the pinned root and the rule to stay inside it (1.0.6).
  return shaOnly(await agent(`${ROOT_LINE}\n${prompt}`, { ...rest, model, label: shows ? `${rest.label} · ${shows}` : tagged(rest.label, model, rest.effort) }))
}
// What a normal Codex gate row shows: the configured Codex model and the effort of that round.
const codexShows = effort => `${cfg.codexModel || 'codex'} ${effort}`
// The Codex tiers (owner decision 2026-09-23, 1.0.6): codex.model is the astra tier, which gates;
// codex.sol_model is the sol tier, which implements and fixes, codex.model when a config written before
// 1.0.6 lacks it. A task the plan raises to opus at high runs Codex at high too, every other task at
// codex.effort.implement, and a fixer keeps its implementer's model and effort. dispatch null is the
// whole-branch fixer, which has no task.
const SOL = cfg.codexSolModel || cfg.codexModel
const EFFORTS = ['low', 'medium', 'high', 'xhigh', 'max']
const codexWriter = dispatch => ({ model: SOL, effort: dispatch && dispatch.effort === 'high' && EFFORTS.indexOf(cfg.codexEffortImplement) < EFFORTS.indexOf('high') ? 'high' : cfg.codexEffortImplement })

const VERSION = cfg.skillVersion
const SPEC = cfg.spec.replace(/\\/g, '/')
const REVIEW_DIR = (A.reviewDir || `${cfg.reviewsDir}/${SLUG}`).replace(/\\/g, '/')
const EXCLUDE = A.exclude || cfg.exclude.concat([REVIEW_DIR, PLAN])
const PYTHON_ROOT = A.pythonRoot || cfg.pythonRoot
const PYTHON_ALLOW = A.pythonAllow || cfg.pythonAllow
const VERIFY = A.verificationCommands || cfg.verificationCommands
log(`${cfg.product}, skill ${VERSION}: plan ${PLAN}, review folder ${REVIEW_DIR}, roles ${ROLES}${DRY ? ', fixture dry run (no Codex, commits enabled, no push)' : ''}`)
if (!sameRoot(cfg.cwdRoot)) log(`the launching session is ${cfg.cwdRoot ? 'in ' + cfg.cwdRoot : 'outside any git repository'}, not in ${ROOT}; every agent works in ${ROOT}`)

const REPO_RULES = `Repository rules that apply to every change. The project: ${cfg.description}. ${cfg.textRules.join(' ')} Python under ${PYTHON_ROOT} with type hints on every public function and no dependency beyond the standard library and ${list(PYTHON_ALLOW)}. No secret in a log, a commit or a command line.${cfg.simTypeRoots.length ? ` No Node types and no dependence on Dictionary iteration order under ${list(cfg.simTypeRoots)}.` : ''}${cfg.randomnessAllowed.length ? ` Randomness under ${cfg.randomnessRoot} only from ${list(cfg.randomnessAllowed)}, and only from secrets on a server.` : ''} Frozen paths for this plan (never changed): ${list(FROZEN)}.`

const SUITE_RULES = `Run the verification commands and report the counts:\n${VERIFY.map(c => '  ' + c).join('\n')}\n${cfg.suiteShape} Never run the suites while a Codex review is running. A suite may run longer than one foreground Bash call allows (10 minutes), so run each verification command in the background with its output in a log file under the scratchpad and its exit code appended (for example "(<command> ; echo EXIT=$?) > <scratchpad>/verify-1.log 2>&1"), then wait for it with a FOREGROUND Bash until-loop that greps that log for ^EXIT= with a timeout under 9 minutes (540000), running the same loop again as many times as needed; never as one foreground call and never on the Monitor tool, and never end your turn or commit while a suite's exit code is unknown. While iterating, run the narrowest selection the project's runner offers (one test script); the full commands run once before the commit.`

// ---- The flipped assignment (roles: "flipped") ------------------------------------------------
// Codex writes and Claude reviews (DESIGN.md section 14, from the 2026-09-22 consult). These choices
// depend on the assignment and nothing else does: who implements, who fixes, who reviews spec
// compliance and code quality, who verifies, who maps the seams (the last four Codex from 1.0.6), who
// gates, and the writer named in the progress row. Every label name, schema, guard, review file, response file and commit message is the
// same in both assignments, so progress.md, the review folder and the returned table have one shape.

// What Codex must return. The runner writes this file and passes it as --output-schema, so the
// result is machine-checkable and no model has to read Codex's transcript.
const CODEX_RESULT_SCHEMA = JSON.stringify({
  type: 'object',
  additionalProperties: false,
  properties: {
    status: { type: 'string', enum: ['ready', 'blocked', 'interrupted'] },
    session_id: { type: 'string' },
    changed_paths: { type: 'array', items: { type: 'string' } },
    unexpected_paths: { type: 'array', items: { type: 'object', additionalProperties: false, properties: { path: { type: 'string' }, reason: { type: 'string', minLength: 1 } }, required: ['path', 'reason'] } },
    checks: { type: 'array', items: { type: 'object', additionalProperties: false, properties: {
      id: { type: 'string' }, exit: { type: 'integer' }, passed: { type: 'integer' },
      failed: { type: 'integer' }, skipped: { type: 'integer' },
    }, required: ['id', 'exit', 'passed', 'failed', 'skipped'] } },
    deviations: { type: 'array', items: { type: 'string' } },
    blockers: { type: 'array', items: { type: 'string' } },
    notes: { type: 'string' },
    subject: { type: 'string' },
    summary: { type: 'string' },
    declined: { type: 'string' },
  },
  required: ['status', 'session_id', 'changed_paths', 'unexpected_paths', 'checks', 'deviations', 'blockers', 'notes', 'subject', 'summary', 'declined'],
}, null, 2)

// Who runs session-only acceptance, said the same way in both assignments to the implementer's
// reviewers and gates; who writes the commit metadata, said only in the flipped assignment, where the
// runner writes the commit (references/plan-shape.md, the commit step).
const acceptanceNote = () => `Acceptance steps that task-NN-notes.md lists under "Session acceptance:" are run by the launching session, never by the implementer: when ${REVIEW_DIR}/task-NN-acceptance.md exists, judge those steps from it (a FAIL there is a finding); its absence, and those steps not having run, are not findings.`
const writerNote = () => `This launch's implementation commits are written by the runner. Their subject is the one the task's commit step names, or the runner's default when it names none. The subject is not a finding, because no fixer may amend a commit. ${acceptanceNote()}`
// The normal task gate hears the same exemption through the harness's -Focus (Step 10 (p) makes task
// mode read it). The text goes inside double quotes on a Bash command line, so it holds no double
// quote, dollar sign, backtick or backslash.
const acceptanceFocus = nn => ` -Focus "Session acceptance: steps that ${REVIEW_DIR}/task-${nn}-notes.md lists under its line Session acceptance: (a workflow launch, a slash command, a fresh Claude Code session) are run by the launching session after this workflow returns, never by the implementer, so this review has no evidence for them. Neither those steps not having run nor the absence of ${REVIEW_DIR}/task-${nn}-acceptance.md is a finding; judge everything else in the task."`

// The packet Codex receives on stdin: the same material the Claude implementer prompt carries, as one
// immutable file, so Codex never reads the plan for it and the packet survives an interruption.
const codexPacket = (heading, read, work, baseSha) => `# ${heading}

You are the implementer. The working directory is the repository and you may edit files and run
commands in it. Do not commit, do not amend, do not push and do not touch .git: a runner checks your
work and makes the commit.

## What to read
${read}
Read the section "## Global Constraints" of ${PLAN} (grep -n '^## Global Constraints' finds its line)
and nothing else of the plan.

## The work
${work}

## Repository rules
${REPO_RULES}
${writerNote()}
Carry-overs every task states: ${CARRY}

## Verification
${SUITE_RULES}
Every command must exit 0 before you report status "ready"; report each one's exit code and its counts
in checks; use 0 for a count the command does not report.

## Frozen paths, never changed
${list(FROZEN)}

## The commit you start from
${baseSha}. Change only what the work above needs; every other file stays as it is.

## What to return
Your last message is the JSON of the output schema and nothing else. status "ready" only when the work
is complete and every verification command exited 0; "blocked" when you could not finish, with the
reason in blockers; "interrupted" when you stopped part way. changed_paths: every file you created or
edited, repository-relative with forward slashes. unexpected_paths: any other path that changed, each
as an object { path, reason } with a non-empty reason. Never write workflow trail files under the review folder; the runner writes your notes. notes: at most 300 words, the deviations, what changed outside the work's file
list and why, and what the next task needs to know; end it with a line "Session acceptance:" and one bullet per
acceptance step of the work that only a Claude Code session can perform (a workflow launch, a slash command such as
/rb-phase-workflow, a fresh Claude Code session), each with its exact launch line and its expected result, or the
line "Session acceptance: none". Do not attempt those steps and do not report blocked for them; report "ready" when
everything else is done. subject: the exact commit subject explicitly named
for this job in the work, or an empty string when none is named. summary: at most 120 words, written to be read as
a commit message body. declined: an empty string, unless the work says when to fill it.`

// The provenance check a Codex runner makes after each session (1.0.6: one text, so every runner checks
// the model and the effort it asked for the same way): the session's rollout names what really ran.
const provenance = codex => `Read thread_id from the thread.started event in this job's events file, failing if absent; find the rollout under $env:USERPROFILE/.codex/sessions using PowerShell Get-ChildItem -LiteralPath "$env:USERPROFILE/.codex/sessions" -Recurse -File -Filter "rollout-*-$ThreadId.jsonl", with $ThreadId set to that id. If no file matches, FAIL "rollout not found for session <id>". Parse the rollout JSONL and take the first turn_context event's payload.model and payload.effort; FAIL "model mismatch: asked <a>, ran <b>" when the model differs from ${codex.model}, and FAIL "effort mismatch: asked <a>, ran <b>" when effort differs from ${codex.effort}, including absent fields. The CLI events carry no model; the returned session_id is this thread_id.`

// The runner: sonnet at low effort. It writes the packet, runs one fresh `codex exec` per commit,
// checks what came back against rules this prompt spells out, and commits. It writes no code and
// judges no code; every decision it makes is a comparison stated here. `jobs` is one entry per commit;
// codex is the { model, effort } every session of this runner asks for (codexWriter, 1.0.6).
const codexRunner = (codex, who, jobs, tail, sessionStem, continuation = false) => `You are the Codex runner for ${who}. The assignment is flipped: Codex writes the code, Claude reviews it. You do not write code and you do not judge code; you prepare the packet, start Codex, check what it produced, and commit. Every command runs through the Bash tool from the repository root. Git Bash's /tmp is the Windows temp folder; codex.exe and powershell need Windows paths, so wrap a path in $(cygpath -w <path>) whenever you hand one to them.
Once, before the jobs:
  mkdir -p /tmp/rb-codex
  Write /tmp/rb-codex/result-schema.json with exactly this JSON, UTF-8 without a BOM:
${CODEX_RESULT_SCHEMA}
  Validate that this schema parses, closes every object and requires every declared property before the first implementation call.
  Find Codex the way the harness does: CODEX="$(command -v codex || ls -t "$USERPROFILE"/.vscode/extensions/openai.chatgpt-*/bin/windows-x86_64/codex.exe | head -1)". If it is empty, stop at once: no commits, and the blocker "codex.exe not found on PATH or in the Codex VS Code extension".
Then do each job below in order, and stop at the first one that fails.

${jobs}

The steps of every job, with <name> its name and <subject> its subject line:
a. Write /tmp/rb-codex/<name>.packet.md with exactly the packet text the job gives, UTF-8 without a BOM, LF endings; on continuation retain the pending job's existing packet unchanged. Snapshot \`git status --porcelain --untracked-files=all\` and the content hashes of those paths before step b.
b. This job's session file is ${REVIEW_DIR}/${sessionStem}-session.txt, untracked and never committed. Start one fresh Codex session unless this is a continuation (${continuation}) and that file exists. For a continuation, resume that exact saved id with the preserved packet of the interrupted job; never start over or use --last. Skip concerns whose successful commits are already recorded in the runner's job log, and resume the pending concern before any later job. Use unique <name> values prefixed with ${sessionStem} and the round/kind, so packets and logs from different jobs never overwrite each other. A continuation with evidence of interrupted work but no saved id is blocked; a dispatched checkpoint with no earlier Codex work may start fresh. The fresh command, in the background with the exit appended:
   ( "$CODEX" exec --model ${codex.model} -c model_reasoning_effort="${codex.effort}" -c windows.sandbox="${cfg.codexWindowsSandbox}" -c approval_policy="never" --sandbox workspace-write --cd "$(cygpath -w "${ROOT}")" --json --output-schema "$(cygpath -w /tmp/rb-codex/result-schema.json)" --output-last-message "$(cygpath -w /tmp/rb-codex/<name>.result.json)" - < /tmp/rb-codex/<name>.packet.md ; echo EXIT=$? ) > /tmp/rb-codex/<name>.events.jsonl 2>&1
   Then wait for it with a FOREGROUND Bash until-loop that greps that log for ^EXIT= (timeout 600000); if the loop times out, run the same loop again, as many times as needed. Never use the Monitor tool for this wait, never end your turn while the exit code is unknown, and never start a second Codex while one is running. A job takes 2 to 60 minutes.
c. While waiting, read the thread_id from the thread.started event as soon as it arrives and write that exact id to ${REVIEW_DIR}/${sessionStem}-session.txt. For a task, also update its stage file's session field without changing its base, roles or last completed stage. This must happen before completion so a crash retains the id. Then read /tmp/rb-codex/<name>.result.json. It must be JSON of the shape { status, session_id, changed_paths, unexpected_paths, checks, deviations, blockers, notes, subject, summary, declined }. A missing file, a file that does not parse, or an EXIT other than 0 fails the job. Set the returned result's session_id to that same thread_id, never infer it from the result or the first log line, and put it in every blocker you write: an interrupted job is resumed by that exact session and by nothing else.
For a resumed job, use this command with the same wait (parent-only flags precede resume):
   ( "$CODEX" exec --sandbox workspace-write --cd "$(cygpath -w "${ROOT}")" resume "$(cat "${REVIEW_DIR}/${sessionStem}-session.txt")" --model ${codex.model} -c model_reasoning_effort="${codex.effort}" -c windows.sandbox="${cfg.codexWindowsSandbox}" -c approval_policy="never" --json --output-schema "$(cygpath -w /tmp/rb-codex/result-schema.json)" --output-last-message "$(cygpath -w /tmp/rb-codex/<name>.result.json)" - < /tmp/rb-codex/<name>.packet.md ; echo EXIT=$? ) > /tmp/rb-codex/<name>.events.jsonl 2>&1
The saved id is read from the session file, never inferred. Keep the pending job identity, packet path and successful job commits in /tmp/rb-codex/${sessionStem}-jobs.json, keyed by repository root and round/kind. After each successful job, update that log and delete its session file; a failed job keeps it, and the record step cleans up any remainder.
d. Validate. The job passes only when all six hold, and you check each one yourself:
   1. status is "ready".
   2. Every path \`git status --porcelain --untracked-files=all\` prints now must be in changed_paths, in unexpected_paths (by its path), unchanged from the snapshot (same status line and content), or under ${REVIEW_DIR}/ as this workflow's own trail files, which Codex never writes. Every implementation path in changed_paths must be under the task's **Files:** list in the packet or in unexpected_paths with a non-empty reason; every additional implementation path requires that reason even if also in changed_paths. For a whole-branch fix use the union of the phase tasks' Files lists. Any other path fails the job; workflow trail files are never staged as implementation changes.
   3. No path in changed_paths, in unexpected_paths or printed by \`git status --porcelain --untracked-files=all\` is under a frozen pathspec: ${list(FROZEN)}.
   4. Every verification command exits 0 when YOU rerun it now, in this order: ${VERIFY.map(c => '"' + c + '"').join('; ')}. Codex's checks rows are its report, never the evidence.
   5. changed_paths is not empty and declined is empty. The one exception is a fix job whose declined is not empty: it passes only when changed_paths and unexpected_paths are empty and \`git status --porcelain --untracked-files=all\` equals the snapshot apart from the runner's own step c writes, which step b creates after the snapshot: this job's session file ${REVIEW_DIR}/${sessionStem}-session.txt, holding exactly the thread_id, and for a task its stage file, changed only in its session field. Check each of those against what you wrote; any other difference, or one of them holding anything else, fails the job. It makes no commit (skip step e), and its finding's response row is declined with that text as the reason.
   6. ${provenance(codex)}
e. Commit, and only then. Use the result's subject verbatim when non-empty; otherwise use the job's default <subject> cut to 69 characters. Write /tmp/rb-codex/<name>.msg: that subject line, a blank line, and the result's summary. Then \`git add\` the paths of changed_paths, space separated, and \`git commit -F "$(cygpath -w /tmp/rb-codex/<name>.msg)" --\` the same paths. Check the exit status after each staging and commit command; a nonzero status fails the job, preserves the tree and session, returns a blocker, and skips later jobs and the completed response. Never \`git add -A\`, never \`git commit -a\`, never amend, never push. Keep the new sha only after the commit succeeds.
Check every runner-owned notes, response and job-log write as well; any failure returns a blocker, preserves recovery state, and prevents a completed response and stage advancement.
f. A job that fails any check of c, d or e: make no commit, run no \`git checkout\`, \`git restore\`, \`git reset\` and no \`git clean\`, and leave every file exactly as Codex left it. Put one sentence in blockers naming the job, what failed and the session id, and stop; the later jobs do not run.

${tail}`

// The implementer in the flipped assignment: one job, one commit.
const codexImplPrompt = (P, NN, task, taskRef, base, resuming, codex) => codexRunner(codex, `${P} of ${PLAN}`,
  `Job task-${NN}: implement the task. Subject: "${PHASE_NAME} task ${task.n}: ${task.title}". Packet:
<<<PACKET
${codexPacket(`${PHASE_NAME} task ${task.n}: ${task.title}`,
    `${taskRef}\nRead the two or three files the task text names as its starting points.`,
    `Do the implementation and verification steps of the task text in order. The task's commit and push steps belong to the runner and must not be performed by you; the runner commits and leaves any push to the owning session. Return any commit subject the task explicitly names verbatim in subject, or an empty string when it names none. The plan gives interfaces, rules and test assertions; you write the bodies. Names and types in the Shared interfaces section are binding; if you must deviate, say so in deviations and apply the deviation to that section in the same change.${resuming ? `\n\nCONTINUATION: an earlier attempt at this task was interrupted after editing the working tree and writing ${REVIEW_DIR}/task-${NN}-notes.md, before anything was committed. Its changes are what \`git status\` and \`git diff\` show now. Do not start over and do not discard them: read that notes file and the diff, check them against the steps above, finish what is missing, rerun the verification commands, and write the notes field so it describes the finished task.` : ''}`,
    base)}
PACKET`,
  `After the job: write ${REVIEW_DIR}/task-${NN}-notes.md with the result's notes field, UTF-8 without a BOM, LF endings, and do NOT commit it; the record step stages it.
Return the report shape only: commits = the shas you made, empty when the job failed; suite = the counts the checks rows give (a project without a GUT suite or a forge suite returns 0 for those counts and forgeHalf "not-run"); deviations = the result's deviations; filesOutsideList = the result's unexpected_paths mapped to strings "<path>: <reason>"; blockers = the result's blockers plus one sentence per failed check of step d, each with the session id; summary = the result's summary, or, when the job failed, one sentence saying what failed and that the tree was left as Codex left it.`, `task-${NN}`, resuming)

// The fixer in the flipped assignment: one job, one commit, per concern. A finding the verifier
// declined gets no job and only a response row.
const codexFixPrompt = (who, base, readLine, findings, responseFile, sessionStem, answers, codex) => {
  const toFix = findings.filter(f => !f.declinedReason)
  const declined = findings.filter(f => f.declinedReason)
  const jobs = toFix.map((f, i) => `Job fix-${i + 1}: finding ${f.id}. Subject: "${PHASE_NAME} ${f.id}: ${f.finding}" (cut it to 69 characters). Packet:
<<<PACKET
${codexPacket(`${PHASE_NAME}, finding ${f.id}`, readLine,
    `Fix exactly this finding and nothing else:
- ${f.id} [${f.severity}] ${f.location}: ${f.finding} Evidence: ${f.evidence} Suggested fix: ${f.fix}
Where the finding is about behavior, write a test that fails before your fix and passes after it. Change nothing the finding does not name.
A finding you cannot resolve inside the repository rules above (it needs work outside this repository, a commit, an amend or a push, a workflow launch, or another step only a Claude Code session can take), or whose resolution changes no file (a notes-only answer, or no change at all), is declined, never blocked: make no edits, report status "ready" with empty changed_paths, and put the reason, or the note text, in declined. Status "blocked" is only for a job you could not finish.`,
    base)}
PACKET`).join('\n\n')
  const answerNote = responseFile ? `Verifier's answers to Codex questions (question/answer pairs): ${JSON.stringify(answers)}
Include every question and answer above in a separate "## Answers to Codex questions" section of the saved response before atomically renaming the .part file. Preserve the finding disposition table and its one row per finding id; answers are additional response content for the next review round.` : ''
  return codexRunner(codex, who, jobs || '(no job: the verifier declined every finding of this round; make no commit)',
     `${answerNote}
On re-entry, an id may already be fixed: name its existing commit from the job log in that row and returned commits instead of fixing it again. ${declined.length ? 'Findings the verifier declined. They get no job, only a response row, with this reason:\n' + declined.map(f => `- ${f.id}: declined, ${f.declinedReason}`).join('\n') + '\n' : ''}${responseFile ? `After all jobs succeed: write ${responseFile}.part and atomically rename it to ${responseFile} only after every row is present, replacing any incomplete response, a markdown table with columns Id, Disposition, Detail, one row per finding id of this round in order: fixed rows name the commit, declined rows carry the verifier's reason above or the job's declined text, question rows carry the question. Do not commit that file; the record step stages it.\n` : ''}Return the shape only: commits = the shas you made or recovered from completed jobs; blockers = all failed checks or interrupted jobs with the saved session id, empty only when all jobs succeeded; one row per finding id of this round; suite = the counts of the last job's checks rows (a project without a GUT suite or a forge suite returns 0 for those counts and forgeHalf "not-run"); a summary of at most 80 words. Do not write a completed response file after a failure.`, sessionStem, true)
}

// The gate in the flipped assignment: opus reads the prompt the harness would have sent to Codex and
// performs that review itself, then writes the same three records the harness writes, so the
// verifier, the fixer, the response file and the record step are untouched.
const claudeGatePrompt = (what, stem, command, effort) => `You are the review gate for ${what}. The assignment is flipped: Codex wrote the code, you review it, at ${effort} effort. Read-only: change nothing in the repository except the three record files named below, and do not run the verification suites.
${writerNote()}
Guard, before anything else: if ${REVIEW_DIR}/${stem}.sha already exists, an earlier run recorded this round. Do not run the command and do not review again. Read ${REVIEW_DIR}/${stem}.md and return its verdict (APPROVE or REVISE), every Findings row and Questions bullet, reviewFile = that path, exit 0, accountSwitched false, reused true, and note "recorded round reused". If ${REVIEW_DIR}/${stem}-response.md exists and carries exactly one Disposition row for every id in that review's Findings table, return the same verdict with reused true, an EMPTY findings list, empty questions and note "round already answered"; the loop recovers its saved dispositions before recording. If the response exists but fails that coverage check, ignore it and return the review's full findings and questions with reused true and note "response incomplete, round re-answered", so verification and fixing rewrite the whole response. Write nothing on this reuse path.
1. Run this command once, in the FOREGROUND, from the repository root. It builds the review prompt and writes it to a file instead of calling Codex; it writes no review, no .sha and no usage row, and it takes seconds.
${command}
Its first console line is the harness's usual "Codex review: <subject> round <n>, model <m>, effort <e>, codex <v>, skill <V>, head <sha7>, prompt <n> characters, fallbacks: <list>"; keep the subject, the character count and the fallbacks from it. A non-zero exit fails the round: write nothing and return verdict NONE with the console's last lines in note and that exit code.
2. Read the prompt file. It addresses Codex; you are the independent reviewer it describes. Follow every instruction in it: the severity definitions, the job paragraph, what to read, and the markdown to output. You have the same read-only access to the repository at the head commit it names and may run git diff and git show. "No findings" is a welcome answer; do not invent findings to fill the table. Ignore only what cannot apply to you: you are not Codex and you have no Codex session.
3. Perform the review and write ${REVIEW_DIR}/${stem}.md: exactly the markdown the prompt's "Output exactly this markdown" block prescribes, starting with its first heading, nothing before it. Write nothing before you have a verdict line; if you cannot reach one, write no file at all and return verdict NONE with the reason in note. That is the harness's fail-closed rule: a round that did not complete records nothing, so a later round can never read a stale verdict.
4. Write ${REVIEW_DIR}/${stem}.sha: the full 40 character head sha, \`git rev-parse HEAD\`, and one newline, nothing else. The harness writes exactly that, and the next round diffs from it.
5. Append one row to ${REVIEW_DIR}/usage.csv, UTF-8 without a BOM, LF endings, creating the file with this header line when it is absent:
timestamp,review,round,model,effort,codex_version,head,prompt_chars,fallbacks,elapsed_s,input_tokens,cached_input_tokens,output_tokens,reasoning_output_tokens,verdict
The row, in that column order: timestamp = \`date -u +%Y-%m-%dT%H:%M:%SZ\`; review = the subject from the console line, every comma replaced by a space; round = the round number; model = the exact model ID your own system prompt states (its line "The exact model ID is ..."), without a bracketed suffix such as [1m], for example claude-opus-5-5; when your system prompt states no model ID, write ${MODEL.opus}; effort = ${effort}; codex_version = claude-agent; head = the first seven characters of the head sha; prompt_chars = the character count from the console line; fallbacks = the fallbacks from the console line, every comma replaced by a semicolon; elapsed_s = the whole seconds your review took; input_tokens, cached_input_tokens, output_tokens and reasoning_output_tokens = 0, because this round had no Codex call to meter; verdict = the word you wrote under ## Verdict.
6. Return the shape: exit 0 when your verdict is APPROVE and 3 when it is REVISE; the verdict; every row of your own Findings table (id, severity, location, finding, evidence, suggested fix); every bullet you wrote under "## Questions for the implementer"; reviewFile ${REVIEW_DIR}/${stem}.md; accountSwitched false; reused true when you read a recorded review, otherwise false; note one sentence.`

// Who plays each role. These are the whole difference between the assignments.
const implementerFor = (roles, dispatch) => (roles === 'flipped'
  ? { model: 'sonnet', effort: 'low', writer: `codex ${codexWriter(dispatch).model} at ${codexWriter(dispatch).effort} through a sonnet runner` }
  : { model: dispatch.model, effort: dispatch.effort, writer: `${dispatch.model}/${dispatch.effort}` })
const fixerFor = (roles, claudeRole) => (roles === 'flipped' ? { model: 'sonnet', effort: 'low' } : { model: claudeRole.model, effort: claudeRole.effort })
// The reviewers, the verifiers and the seam mapper (owner decision 2026-09-23, 1.0.6). The flipped
// column mirrors the normal one with sonnet to Codex's sol tier and opus to its astra tier: no reviewer
// inside the gate's scope runs on the gate's model (opus gates, flipped), and every gate finding is
// verified by the other vendor. A role is { model, effort } for a Claude agent, or { codex: { model,
// effort } } for a Codex session that a sonnet runner drives (codexJob below).
const onCodex = (model, effort) => ({ codex: { model, effort } })
const specReviewerFor = roles => (roles === 'flipped' ? onCodex(cfg.codexModel, 'high') : { model: 'opus', effort: 'high' })
const qualityReviewerFor = roles => (roles === 'flipped' ? onCodex(SOL, 'high') : { model: 'sonnet', effort: 'high' })
const verifierFor = (roles, hasP1) => (roles === 'flipped'
  ? onCodex(hasP1 ? cfg.codexModel : SOL, 'high')
  : { model: hasP1 ? 'opus' : 'sonnet', effort: 'high' })
const branchVerifierFor = roles => (roles === 'flipped' ? onCodex(cfg.codexModel, 'high') : { model: 'opus', effort: 'high' })
const seamMapperFor = roles => (roles === 'flipped' ? onCodex(cfg.codexModel, 'medium') : { model: 'opus', effort: 'medium' })
const gateFor = (roles, isBranch) => (roles === 'flipped'
  // high for the whole branch too: Opus 5.5 scores lower at xhigh than at high (execution-protocol.md).
  ? { model: 'opus', effort: 'high' }
  : { model: 'sonnet', effort: 'low' })

// A Codex review job (1.0.6): the runner, sonnet at low effort, hands Codex the prompt a Claude agent
// of the same role would have had, in a read-only sandbox, or for the seam map one that may write only
// the files the job names. It checks the session ran on the model and the effort asked (provenance)
// and that nothing else in the tree changed, and returns Codex's JSON unchanged. It reviews nothing
// and judges nothing itself. Codex's --output-schema takes closed objects that require every property.
const strict = node => {
  if (Array.isArray(node)) return node.map(strict)
  if (!node || typeof node !== 'object') return node
  const out = Object.fromEntries(Object.entries(node).filter(([key]) => key !== 'description').map(([key, value]) => [key, strict(value)]))
  if (out.type === 'object') { out.additionalProperties = false; out.required = Object.keys(out.properties) }
  return out
}
const withBlockers = schema => ({ ...schema, properties: { ...schema.properties, blockers: { type: 'array', items: { type: 'string' } } }, required: [...schema.required, 'blockers'] })
const codexJob = (codex, stem, prompt, schema, job) => `You are the Codex runner for one ${job.writes.length ? 'mapping' : 'review'} job of the flipped assignment: Codex does the job and you run it. You do not review and you do not judge; you start Codex, check what came back, and return it. Every command runs through the Bash tool. Git Bash's /tmp is the Windows temp folder; codex.exe and powershell need Windows paths, so wrap a path in $(cygpath -w <path>) whenever you hand one to them.
1. mkdir -p /tmp/rb-codex. Write /tmp/rb-codex/${stem}.schema.json with exactly this JSON, UTF-8 without a BOM:
${JSON.stringify(strict(schema), null, 2)}
   Write /tmp/rb-codex/${stem}.packet.md with exactly the packet between the markers at the end, UTF-8 without a BOM, LF endings.
2. Save the tree as it is now, in /tmp/rb-codex/${stem}.before.txt: the output of git -C "${ROOT}" rev-parse HEAD and of git -C "${ROOT}" status --porcelain --untracked-files=all, and for every path git -C "${ROOT}" ls-files --cached --others --exclude-standard prints (every tracked file, clean or not, and every untracked file that is not ignored, each path once: .gitattributes' eol=lf keeps a tracked file clean in status after a rewrite of its line endings alone, so status alone does not name every file a job could change) its content hash, git -C "${ROOT}" hash-object --no-filters -- <path> (--no-filters hashes the bytes on disk, so a change of line endings alone still shows) or "absent" when the working tree has no such file, and its index entry, git -C "${ROOT}" ls-files --stage -- <path> (empty when the index has none).
3. Find Codex the way the harness does: CODEX="$(command -v codex || ls -t "$USERPROFILE"/.vscode/extensions/openai.chatgpt-*/bin/windows-x86_64/codex.exe | head -1)". If it is empty, stop with the blocker "codex.exe not found on PATH or in the Codex VS Code extension".
4. Start one fresh Codex session, in the background with the exit appended:
   ( "$CODEX" exec --model ${codex.model} -c model_reasoning_effort="${codex.effort}" -c windows.sandbox="${cfg.codexWindowsSandbox}" -c approval_policy="never" --sandbox ${job.writes.length ? 'workspace-write' : 'read-only'} --cd "$(cygpath -w "${ROOT}")" --json --output-schema "$(cygpath -w /tmp/rb-codex/${stem}.schema.json)" --output-last-message "$(cygpath -w /tmp/rb-codex/${stem}.result.json)" - < /tmp/rb-codex/${stem}.packet.md ; echo EXIT=$? ) > /tmp/rb-codex/${stem}.events.jsonl 2>&1
   Then wait for it with a FOREGROUND Bash until-loop that greps that log for ^EXIT= (timeout 600000); if the loop times out, run the same loop again, as many times as needed. Never use the Monitor tool for this wait, never end your turn while the exit code is unknown, and never start a second Codex. A job takes 2 to 40 minutes.
5. Check each of these yourself; the job fails at the first that does not hold. EXIT is 0. /tmp/rb-codex/${stem}.result.json exists and parses as JSON of the schema above. ${provenance(codex)} HEAD is still the sha step 2 saved. The tree ${job.writes.length ? `differs from what step 2 saved only in ${job.writes.join(' and ')}, the only files this job may write` : 'is exactly what step 2 saved: this job writes nothing'}: ${job.writes.length ? 'apart from those files, ' : ''}git status --porcelain --untracked-files=all prints the lines step 2 saved, the same git ls-files --cached --others --exclude-standard prints the paths step 2 recorded, and every path step 2 recorded has the content hash and the index entry step 2 saved (taken with the same git hash-object --no-filters and git ls-files --stage commands), because a status line alone does not show a new change to a file that was already modified or untracked (?? scratch.txt reads the same whatever scratch.txt holds). Leave ${REVIEW_DIR}/STOP out of both sides of this comparison: the owner may write it at any time to end the run at its next checkpoint, so its appearing, changing or going away is never this job's change and never fails the job.${job.check ? ` ${job.check}` : ''}
6. Return the result's fields unchanged, with blockers an empty list. When a check fails, return blockers with one sentence naming what failed and the session id when there is one, and every other field empty (an empty list, 0, false or an empty string). Change no file, run no git checkout, restore, reset or clean, and never start Codex again.
Packet:
<<<PACKET
You are Codex, doing this job for the flipped assignment, where Codex wrote the code and a Claude agent gates it. The working directory is the repository ${ROOT}. ${job.writes.length ? `Write no file but ${job.writes.join(' and ')}, as the job below says; never create, change or delete ${REVIEW_DIR}/STOP, which only the owner writes.` : 'Change no file: this is a read-only review.'} Do not run the test suites (they write files); read files and run read-only commands such as git diff and git show. Your last message is the JSON of the output schema and nothing else.

${prompt}
PACKET`
// One role, Claude or Codex. A Codex job's row names the Codex model and effort, not its runner; a
// runner that reports a blocker returns null, which stops the run like an agent that returned nothing.
const byRole = async (role, stem, prompt, opts, job = { writes: [] }) => {
  if (!role.codex) return ask(prompt, { ...opts, model: role.model, effort: role.effort })
  const done = await ask(codexJob(role.codex, stem, prompt, opts.schema, job), { ...opts, schema: withBlockers(opts.schema), model: 'sonnet', effort: 'low', shows: `${role.codex.model} ${role.codex.effort}` })
  if (done && Array.isArray(done.blockers) && done.blockers.length) { log(`${opts.label} on Codex stopped: ${list(done.blockers)}`); return null }
  return done
}
// ------------------------------------------------------------------------------------------------

// Scout the plan once: the task list with line ranges, the Shared interfaces range, what is done.
phase('Scout')
const plan = await ask(`You are the plan scout for a phase execution. Read-only except for deleting the stale STOP file as step 10 says.
Plan: ${PLAN}. Review folder: ${REVIEW_DIR}.
1. Find the task headings with \`grep -n '^### Task'\` and the section headings with \`grep -n '^## '\` in the plan. A task's range runs from its heading to the line before the next task heading or the next '## ' heading. Return each task's number, title, lineStart and lineEnd.
2. Find the '## Shared interfaces' section's range the same way (sharedStart to the line before the next '## ').
3. If the plan carries a model-and-effort table per task, read only that table and return each task's suggested model (opus or sonnet) and effort (medium or high), and, when the table has a Weight column, its weight as an integer percent; otherwise leave them empty.
4. A task is done when the committed progress file (\`git show HEAD:${REVIEW_DIR}/progress.md\`) has a row for it; read that file if it exists and return doneTasks. Use that same committed file for doneRoles, the phaseBase fallback and deciding whether a stage file is stale.
5. Return head = \`git rev-parse --short HEAD\`.
6. Return phaseBase: the Base column of the FIRST row of ${REVIEW_DIR}/progress.md when that file exists and has at least one row; otherwise the base of the stage file with the lowest task number when any task-*-stage.json exists; otherwise the same value as head, because the phase starts at this commit. Read every column of progress.md by its header name and never by its position: the file carries a Subject column from skill 1.0.0 on.
7. Return doneRoles: one assignment per doneTasks entry, in the same order, read from its progress.md Notes tail (\`roles normal\` or \`roles flipped\`). For a legacy row without a roles tail, return normal only when its implementer note explicitly names opus or sonnet; otherwise return unknown. Never infer a missing assignment from this launch.
8. Return stages: one entry for each file ${REVIEW_DIR}/task-*-stage.json whose task has NO row in progress.md. List the folder; each file is one JSON object a checkpoint of an earlier run wrote. Each entry carries that file's task, stage, base, head, model, effort, roles and session, read from the file and never guessed. A file whose task already has a progress row is stale: leave it out. Return an empty list when the folder holds none, or does not exist.
9. Return acceptancePending and acceptanceFiles. For every task in doneTasks read its committed notes, \`git show HEAD:${REVIEW_DIR}/task-NN-notes.md\` with NN the task number in two digits (an absent file lists nothing): the task needs session acceptance when its line "Session acceptance:" is followed by at least one bullet, and not when that line says none or is absent. acceptanceFiles: every task-NN-acceptance.md that \`git ls-tree -r --name-only HEAD -- ${REVIEW_DIR}\` lists, as that full repository-relative path, in task order. acceptancePending: the task numbers that need session acceptance and have no such committed file. Return empty lists when there are none.
10. Before you return, delete ${REVIEW_DIR}/STOP if it exists, and return stopDeleted true when you deleted one, false when there was none. That file is how the owner ends a run at its next checkpoint; one left behind by an earlier run must never stop this one. Delete nothing else.
Read the committed progress file for done-task and ALREADY_RECORDED checks; an absent committed file means no recorded tasks. A pending row in the working tree after a failed record does not complete the task or make its stage stale. The record step replaces that task's pending row before staging instead of appending a duplicate, preserving every other row.`,
  { label: 'scout:plan', schema: PLAN_SCOUT, model: 'sonnet', effort: 'low' })
if (!plan) return { plan: PLAN, skillVersion: VERSION, roles: ROLES, phaseBase: A.phaseBase || '', ran: [], branch: [], branchRecord: null, stoppedAt: { task: 'scout', reason: 'the plan scout returned nothing' }, remaining: [] }
// The argument wins, then the scout's first progress base or lowest task stage base, then the head.
const PHASE_BASE = (A.phaseBase || plan.phaseBase || plan.head).replace(/\\/g, '/')
// The stale STOP is deleted by the plan scout, in the review folder this script computed: no agent
// composes that path (1.0.6).
if (plan.stopDeleted) log(`a STOP file left by an earlier run was deleted; write ${REVIEW_DIR}/STOP again to end this run at its next checkpoint`)
if (plan.stages && plan.stages.length) log(`stage files from an earlier run: ${plan.stages.map(s => `task ${s.task} at ${s.stage}`).join(', ')}`)

const wanted = Array.isArray(A.tasks) && A.tasks.length ? A.tasks : plan.tasks.map(t => t.n)
const todo = plan.tasks.filter(t => wanted.includes(t.n) && !plan.doneTasks.includes(t.n))
// The plan's task count, by plan number, so an attended or resumed run reads the same way as a full one.
const TOTAL = plan.tasks.length
// Each task's share of the phase, from the plan's Weight column; equal shares when the plan has none.
const weightOf = t => (Number.isInteger(t.weight) && t.weight > 0) ? t.weight : 0
const anyWeights = plan.tasks.some(t => weightOf(t) > 0)
const W = t => anyWeights ? weightOf(t) : 1
const TOTAL_W = plan.tasks.reduce((s, t) => s + W(t), 0)
const pct = w => Math.round(100 * w / TOTAL_W)
const doneSet = new Set(plan.doneTasks)
const doneW = () => plan.tasks.filter(t => doneSet.has(t.n)).reduce((s, t) => s + W(t), 0)
const board = current => plan.tasks.map(t => `${t.n}/${TOTAL} ${doneSet.has(t.n) ? 'Done' : (t.n === current ? 'Implementing' : 'Pending')} ${pct(W(t))}%`).join(' | ')
log(`${plan.tasks.length} tasks in the plan, ${plan.doneTasks.length} done, ${todo.length} to run: ${list(todo.map(t => t.n))}`)

// The checkpoint stages, in the order a task passes them. A stage file names the last one reached,
// so the entry it implies is the step after it.
const STAGES = ['dispatched', 'implemented', 'reviewed', 'codex-r1', 'fixed-r1', 'codex-r2', 'fixed-r2']
// Where a task whose stage file says this starts, when no resume argument names that task.
const stageEntry = stage => ({ dispatched: 'implementer', implemented: 'reviews', reviewed: 'gate', 'codex-r1': 'verify-r1', 'fixed-r1': 'gate-r2', 'codex-r2': 'verify-r2', 'fixed-r2': 'record' }[stage] || 'dispatch')
// The stage index an entry point has already passed. A checkpoint earlier than this is not written:
// it would send the next launch backwards over work this one is not redoing.
const AT_REACHED = { dispatch: -1, implementer: 0, reviews: 1, gate: 2, 'verify-r1': 3, 'gate-r2': 4, 'verify-r2': 5, record: 6 }
// What a resumed task's dispatch line and its progress row say about where it started.
const ENTRY_NOTE = { implementer: 'the implementer, continued from the uncommitted tree', reviews: 'the profile check and the internal reviews', gate: 'the Codex gate, round 1', 'verify-r1': 'the verification of Codex round 1', 'gate-r2': 'the Codex gate, round 2', 'verify-r2': 'the verification of Codex round 2', record: 'the record step' }
// One checkpoint: the stage file the next launch resumes from, and whether the owner asked to stop.
// It reads nothing and judges nothing, so it is sonnet at low effort like the other copy roles.
const checkpoint = (NN, task, stage, extra, group) => ask(`You are the checkpoint agent for ${PHASE_NAME} task ${task.n}, stage ${stage}. Two jobs and nothing else: do not read the plan, the diff, a review file or a test log, and do not fix anything.
1. Write ${REVIEW_DIR}/task-${NN}-stage.json, overwriting whatever is there, as exactly this JSON object with these nine keys and no other:
{ "task": ${task.n}, "stage": "${stage}", "base": "${extra.base}", "head": "<the output of \`git rev-parse --short HEAD\`>", "model": "${extra.model}", "effort": "${extra.effort}", "roles": "${A.roles || 'normal'}", "session": "<the id in ${REVIEW_DIR}/task-${NN}-session.txt if present, otherwise empty>", "written": "<the local time from the shell, \`date "+%Y-%m-%d %H:%M:%S"\` in Bash or \`Get-Date -Format "yyyy-MM-dd HH:mm:ss"\` in PowerShell, never from your own knowledge>" }
Create the folder if it is missing. Never stage it, never commit it, never push.
2. Report whether ${REVIEW_DIR}/STOP exists right now: stop true when that file is there, false when it is not. The owner writes it to end the run at the next checkpoint. Never create it and never delete it.
Return stop and head, nothing else.`,
  { label: `checkpoint:${stage}`, phase: group, schema: CHECKPOINT, model: 'sonnet', effort: 'low' })

const results = []
let activeRow = null
let stoppedAt = null

for (const task of todo) {
  const NN = pad(task.n)
  todo.slice(0, todo.indexOf(task)).forEach(t => doneSet.add(t.n))
  // P names the task in the prompts. G is its group title in the progress view, short enough for a
  // phone (1.0.5): the task, its subject and how much of the phase is done. The longer wording, the
  // task's weight and its share of the phase, goes to the log line.
  const P = `Task ${task.n} of ${TOTAL}: ${subjectOf(task.title)}`
  const G = `Task ${task.n} · ${subjectOf(task.title)} · ${pct(doneW())}%`
  log(`${P}: ${pct(W(task))}% of the phase (weight ${anyWeights ? W(task) : 'none, equal shares'}), ${pct(doneW())}% done before it. ${board(task.n)}`)
  const taskRef = `Task ${task.n} "${task.title}" is lines ${task.lineStart}-${task.lineEnd} of ${PLAN}; the Shared interfaces section is lines ${plan.sharedStart}-${plan.sharedEnd}. Read the task by line range and the Shared interfaces section; never the whole plan.`
  const row = { n: task.n, title: subjectOf(task.title), fullTitle: task.title, base: '', head: '', codex: [], open: [], foreign: [], notes: [] }
  activeRow = row

  // Where this task starts. A resume argument always wins; otherwise the task's stage file, written by
  // the last checkpoint an earlier run reached, decides, so a relaunch with no argument continues.
  const named = START_AT_GATE[String(task.n)] || START_AT_REVIEWS[String(task.n)] || RESUME_IMPL[String(task.n)] || null
  const savedStage = (plan.stages || []).find(s => s.task === task.n) || null
  if (savedStage && savedStage.roles && savedStage.roles !== (A.roles || 'normal')) {
    stoppedAt = { task: task.n, reason: 'task ' + task.n + ' was started with roles ' + savedStage.roles + '; relaunch with roles: "' + savedStage.roles + '"' }
    break
  }
  const stageFile = named ? null : savedStage
  // A dispatched stage file is an implementer that never committed: exactly what resumeImplementer
  // asks for, so it takes that path and the dispatch scout's notes-file guard stands down for it.
  if (stageFile && stageFile.stage === 'dispatched') RESUME_IMPL[String(task.n)] = true
  const AT = START_AT_GATE[String(task.n)] ? 'gate' : (START_AT_REVIEWS[String(task.n)] ? 'reviews' : (stageFile ? stageEntry(stageFile.stage) : 'dispatch'))
  const REACHED = AT_REACHED[AT]
  // A task entered past the implementer: the base and the model come from the argument or the stage
  // file, nothing is re-dispatched.
  const resumeGate = AT === 'gate' || AT === 'verify-r1' || AT === 'gate-r2' || AT === 'verify-r2' || AT === 'record'
  const resumeReviews = AT === 'reviews'
  const entry = (resumeGate || resumeReviews) ? (START_AT_GATE[String(task.n)] || START_AT_REVIEWS[String(task.n)] || stageFile) : null
  let dispatch = null
  if (entry) {
    dispatch = { base: entry.base, foreignCommits: [], model: entry.model || 'opus', effort: entry.effort || 'medium', reason: `entered at ${ENTRY_NOTE[AT]}`, filesToRead: [], specSections: entry.specSections || [] }
    row.notes.push(`entered at ${ENTRY_NOTE[AT]} after an interrupted run; everything before it is from that run`)
    log(`task ${task.n}: ${dispatch.reason} from base ${dispatch.base}`)
  }

  // Dispatch scout: the base, foreign commits, the model for this task, the files the task names.
  if (!entry) dispatch = await ask(`You are the dispatch scout for one task. Read-only; do not edit anything.
${taskRef}
0. Guard, before anything else: if the committed file (\`git show HEAD:${REVIEW_DIR}/progress.md\`) has a row for task ${task.n}, or any ${REVIEW_DIR}/task-${NN}-round-*.sha exists${RESUME_IMPL[String(task.n)] ? '' : `, or ${REVIEW_DIR}/task-${NN}-notes.md exists`}, this task was already implemented or recorded by an earlier run and must not be dispatched again: return base "STOP" and put which file you found in reason. Otherwise continue.${RESUME_IMPL[String(task.n)] ? ` (${REVIEW_DIR}/task-${NN}-notes.md and uncommitted changes in the working tree are expected: an earlier implementer of this task was interrupted before committing and is being continued.)` : ''}
1. base = \`git rev-parse --short HEAD\`.
2. foreignCommits: commits on this branch since the previous task's review commit that this phase did not make (the phase's commits are the implementer's and the "Record the Codex reviews" commits). Usually none; list any others as "sha subject".
3. Pick the implementer's model and effort from the task's scope, not from habit. Plan suggestion: ${task.suggestedModel || 'none'} ${task.suggestedEffort || ''}. Rule: every task is opus at medium, documentation and scripts included (a plan suggestion of sonnet is not followed: owner decision 2026-09-25, 1.0.9); opus at high only when the plan suggestion for this task is opus high, which a plan gives a task it judges unusually risky. Say the reason in one sentence.
4. filesToRead: the two or three existing files the task text names as its starting points (the files it edits or builds on), as they stand now. specSections: the spec sections the task text cites.`,
    { label: 'dispatch', phase: G, schema: DISPATCH, model: 'sonnet', effort: 'low' })
  if (!dispatch) { stoppedAt = { task: task.n, reason: 'dispatch scout returned nothing' }; break }
  if (dispatch.base === 'STOP') { stoppedAt = { task: task.n, reason: `task already implemented or recorded (${dispatch.reason}); enter it with startAtGate or a progress row, never a re-dispatch` }; break }
  // The stage file's base is what the interrupted run recorded; the scout's fresh HEAD is the same
  // commit unless something else committed meanwhile, and then the stage file is the one to trust.
  if (stageFile && stageFile.stage === 'dispatched') dispatch.base = stageFile.base
  row.base = dispatch.base
  row.foreign = dispatch.foreignCommits
  if (dispatch.foreignCommits.length) log(`task ${task.n}: foreign commits reported, not absorbed: ${list(dispatch.foreignCommits)}`)
  log(`task ${task.n}: ${dispatch.model} at ${dispatch.effort} (${dispatch.reason})`)

  // One checkpoint and its answer. A true return means this run stops here: the caller breaks out of
  // the loop at once, so nothing after the checkpoint runs. A stage this task was entered past is
  // not written at all.
  const mark = async (stage) => {
    if (STAGES.indexOf(stage) < REACHED) return false
    const cp = await checkpoint(NN, task, stage, dispatch, G)
    if (!cp) { stoppedAt = { task: task.n, stage, reason: 'checkpoint returned nothing' }; return true }
    if (!cp.stop) return false
    log(`stopping after task ${task.n}, stage ${stage}, by the owner's request; relaunch with no arguments to continue`)
    stoppedAt = { task: task.n, stage }
    return true
  }
  if (await mark('dispatched')) break

  const implPrompt = `You are the implementer of ${P} of the plan ${PLAN}, working on branch main in the repository as it stands.
${taskRef}
Read first: ${list(dispatch.filesToRead)}; spec sections cited: ${list(dispatch.specSections)} in ${SPEC}.
The plan gives interfaces, rules and test assertions; you write the bodies. Names and types in the Shared interfaces section are binding; if you must deviate, say so in the commit message and apply the deviation to that section in the same commit.
${REPO_RULES}
Carry-overs every task states: ${CARRY}
${SUITE_RULES}
Commit your work in one or more commits with clear messages. Never amend and never push. Do not run any Codex review.
Write ${REVIEW_DIR}/task-${NN}-notes.md (do not commit it; the record step commits it): the deviations, what changed outside the task's file list and why, what the next task needs to know. At most 300 words. End it with a line "Session acceptance:" and one bullet per acceptance step of the task that only a Claude Code session can perform (a workflow launch, a slash command such as /rb-phase-workflow, a fresh Claude Code session), each with its exact launch line and its expected result, or the line "Session acceptance: none". Do not attempt those steps and do not report them as blockers.
Return the report shape only: the commit shas, the suite counts, deviations, files outside the task's list, blockers, and a summary of at most 120 words. The suite shape is fixed for every project: a project without a GUT suite or a forge suite returns 0 for those counts and forgeHalf "not-run".${RESUME_IMPL[String(task.n)] ? `
CONTINUATION: an earlier implementer of this task lost its connection after editing the working tree and writing ${REVIEW_DIR}/task-${NN}-notes.md but before committing. Its uncommitted changes are what \`git status\` and \`git diff\` show now. Do not start over and do not discard them: read the notes file and the diff, check them against the task's steps and the Shared interfaces, finish what is missing, run the verification commands, and commit. Rewrite the notes file so it describes the finished task. If \`git status\` shows nothing uncommitted and there is no notes file, the earlier run stopped at its dispatch checkpoint before any work was done: implement the task from the start, as a first implementer would.` : ''}`
  const implRole = implementerFor(ROLES, dispatch)
  const impl = entry ? { blockers: [], commits: [] } : await ask(FLIPPED ? codexImplPrompt(P, NN, task, taskRef, dispatch.base, Boolean(RESUME_IMPL[String(task.n)]), codexWriter(dispatch)) : implPrompt, { label: 'implement', phase: G, schema: IMPL, model: implRole.model, effort: implRole.effort, agentType: 'general-purpose' })
  if (!impl) { stoppedAt = { task: task.n, reason: 'implementer returned nothing' }; break }
  if (impl.blockers.length) log(`task ${task.n}: blockers reported: ${list(impl.blockers)}`)
  if (!entry && (impl.blockers.length || (impl.suite && impl.suite.gutFailing > 0))) { stoppedAt = { task: task.n, reason: 'the implementer reported blockers or a failing suite: ' + list(impl.blockers) }; break }
  if (!entry) row.notes.push(`implementer ${implRole.writer}: ${impl.commits.length} commits${RESUME_IMPL[String(task.n)] ? ' (continued after an interrupted implementer)' : ''}`)
  if (!entry && await mark('implemented')) break

  // Fixer: a fresh agent with the findings and the base; it reads only what the findings name.
  const fixer = async (findings, kind, roundFile, answers = []) => {
    const table = findings.map(f => `- ${f.id} [${f.severity}] ${f.location}: ${f.finding} Evidence: ${f.evidence} Suggested fix: ${f.fix}`).join('\n')
    const responseNote = roundFile
      ? `Then write ${roundFile}.part and atomically rename it to ${roundFile} only after every row is present, replacing any incomplete response: a markdown table with columns Id, Disposition, Detail; one row per finding id of this round, in order: fixed rows name the commit, declined rows carry the verifier's reason given below, question rows carry the question. Do not commit that file.`
      : ''
    // The verifier's answers to the gate's questions travel into the saved response, as in the flipped
    // and whole-branch fixers, so the next round reads them.
    const answerNote = roundFile
      ? `\nVerifier's answers to Codex questions (question/answer pairs): ${JSON.stringify(answers)}
Include every question and answer above in a separate "## Answers to Codex questions" section of the saved response before atomically renaming the .part file. Preserve the finding disposition table and its one row per finding id; answers are additional response content for the next review round.`
      : ''
    const declined = findings.filter(f => f.declinedReason).map(f => `- ${f.id}: declined, ${f.declinedReason}`).join('\n')
    if (FLIPPED) {
      const fixed = await ask(codexFixPrompt(`${P} of ${PLAN} (${kind})`, dispatch.base, `${taskRef}\nRead only the files the finding names, with enough context to fix it.`, findings, roundFile || '', `task-${NN}`, answers, codexWriter(dispatch)), { label: `fix:${kind} (${findings.length} findings)`, phase: G, schema: FIX, ...fixerFor(ROLES, dispatch), agentType: 'general-purpose' })
      if (!fixed || (fixed.blockers && fixed.blockers.length)) stoppedAt = { task: task.n, reason: fixed ? 'fixer blockers or a failing suite: ' + list(fixed.blockers) : 'the Codex fixer returned nothing' }
      return fixed
    }
    return ask(`You are the fixer for ${P} of ${PLAN} (${kind}). The task's commits start after base ${dispatch.base}; see them with \`git log --oneline ${dispatch.base}..HEAD\` and \`git diff ${dispatch.base}..HEAD --stat\`. Read only the files the findings name, with enough context to fix them.
${taskRef}
Findings to fix (every one is confirmed; fix each with a failing-first test where the finding is about behavior):
${table || '(none)'}
${declined ? 'Findings already declined by the verifier (do not fix; carry them into the response rows as declined with this reason):\n' + declined : ''}
${REPO_RULES}
${SUITE_RULES}
Commit as new commits (never amend). Never push. On re-entry, an id may already be fixed: name its existing commit in the row and returned commits instead of fixing it again. ${responseNote}${answerNote}
Return blockers on any failed check or interrupted work, even after partial commits, and write a completed response only after all fixes and verification succeed. Check every write, staging and commit operation; on failure return the shas you did make and a blocker, write no completed response file, and say what failed in the summary. Check $LASTEXITCODE explicitly after native Git commands in PowerShell.
Return the shape only: commits, one row per finding id, the suite counts, blockers, a summary of at most 80 words.`,
      { label: `fix:${kind} (${findings.length} findings)`, phase: G, schema: FIX, model: dispatch.model, effort: dispatch.effort, agentType: 'general-purpose' })
  }

  // Profile check: a script, no model reads. A failure goes to the fixer once, then the check reruns.
  const runProfile = label => ask(`Run exactly this command from the repository root and return its result; do not fix anything:
${PS} "${SKILL}/scripts/profile-check.ps1" -Root "${ROOT}" -Config "${CONFIG_PATH}" -Base ${dispatch.base}${listArg('Frozen', FROZEN)}${listArg('Exclude', EXCLUDE)} -Out ${REVIEW_DIR}/task-${NN}-profile.md
Exit 0 is PASS, 1 is FAIL. Return the verdict, the FAIL rows' details as failures, the WARN rows' details as warnings.`,
    { label, phase: G, schema: PROFILE, model: 'sonnet', effort: 'low' })
  let profile = null
  if (!resumeGate) {
  profile = await runProfile('profile')
  if (!profile) { stoppedAt = { task: task.n, reason: 'profile agent returned nothing' }; break }
  if (profile.verdict === 'FAIL') {
    log(`task ${task.n}: profile check failed (${profile.failures.length}); fixing`)
    const profileFix = await fixer(profile.failures.map((f, i) => ({ id: `PR.${i + 1}`, severity: 'P1', location: '', finding: f, evidence: 'profile-check.ps1', fix: 'make the check pass' })), 'profile')
    if (stoppedAt || fixFailed(profileFix, profile.failures.map((f, i) => ({ id: `PR.${i + 1}` })))) { stoppedAt = stoppedAt || { task: task.n, reason: profileFix ? 'profile fixer failed or returned incomplete dispositions/commits: ' + profileFix.summary : 'profile fixer returned nothing' }; break }
    profile = await runProfile('profile:recheck')
    if (!profile || profile.verdict !== 'PASS') { stoppedAt = { task: task.n, reason: profile ? 'profile still failing: ' + list(profile.failures) : 'profile recheck returned nothing' }; break }
  }

  // Internal reviews: read-only, side by side. Spec compliance at opus high; code quality at sonnet high
  // over what the profile script cannot judge. Flipped, Codex: astra and sol at high (1.0.6).
  const reviewBase = `Read-only review of ${P} of ${PLAN}; do not edit anything. The task's diff is \`git diff ${dispatch.base}..HEAD -- . ${EXCLUDE.map(e => `":(exclude)${e}"`).join(' ')}\`; read the whole diff, not a sample, and open files for context when needed.
${taskRef}
Report only P1 (incorrect behavior, a violated constraint or requirement) and P2 (a likely defect, or a stated behavior with no test that would catch its absence); P3 only when it is one line to fix. Each finding names the location (file:line), the requirement, the actual and expected behavior, the evidence, and the smallest fix. "No findings" is welcome; do not invent any.${FLIPPED ? `\n${writerNote()}` : `\n${acceptanceNote()}`}`
  const [spec, quality] = await parallel([
    () => byRole(specReviewerFor(ROLES), `task-${NN}-review-spec`, `${reviewBase}
Dimension: spec compliance. Judge the diff against the task text and the spec sections it cites (${list(dispatch.specSections)} of ${SPEC}), and against the plan's Global Constraints (read that section of the plan). Ids S.1, S.2, ...`,
      { label: 'review:spec', phase: G, schema: FINDINGS }),
    () => byRole(qualityReviewerFor(ROLES), `task-${NN}-review-quality`, `${reviewBase}
Dimension: code quality and test adequacy. The mechanical profile (line endings, frozen paths, randomness, imports, secrets) was already checked by a script: ${profile ? profile.verdict + (profile.warnings.length ? ', warnings: ' + list(profile.warnings) : '') : 'not run'}; do not repeat those. Judge what a script cannot: read-then-write without the row held, a network call inside a store transaction, a save that bypasses the revision, a test that would pass against a wrong implementation, a control unreachable by keyboard or controller, strict typing gaps, the warnings above. Ids Q.1, Q.2, ...`,
      { label: 'review:quality', phase: G, schema: FINDINGS }),
  ])
  if (!spec || !quality) { stoppedAt = { task: task.n, reason: 'an internal reviewer returned nothing' }; break }
  const internal = [...spec.findings, ...quality.findings].filter(f => f.severity !== 'P3')
  if (internal.length) {
    log(`task ${task.n}: ${internal.length} internal findings; fixing`)
    const fixed = await fixer(internal, 'internal')
    if (stoppedAt || fixFailed(fixed, internal)) { stoppedAt = stoppedAt || { task: task.n, reason: fixed ? 'internal fixer failed or returned incomplete dispositions/commits: ' + fixed.summary : 'internal fixer returned nothing' }; break }
    row.notes.push(`internal review: ${internal.length} findings, ${fixed ? fixed.commits.length : 0} fix commits`)
  } else {
    row.notes.push('internal reviews: nothing sent back')
  }
  }
  if (await mark('reviewed')) break

  // Codex gate: two rounds at most; every finding verified before it is fixed. A resumed task starts
  // at the round its stage file names, and a round already recorded is reused, never paid for twice.
  let openIds = []
  const rounds = AT === 'record' ? [] : ((AT === 'gate-r2' || AT === 'verify-r2') ? [2] : [1, 2])
  if (AT === 'record') row.codex.push('r1 and r2 by the interrupted run; see the round files')
  else if (AT === 'gate-r2' || AT === 'verify-r2') row.codex.push(`r1 by the interrupted run; see task-${NN}-round-1.md`)
  for (const round of rounds) {
    const gateRole = gateFor(ROLES, false)
    const gate = await ask(FLIPPED ? claudeGatePrompt(`${P} of ${PLAN}, round ${round}`, `task-${NN}-round-${round}`, `${PS} "${SKILL}/scripts/codex-review.ps1" -Root "${ROOT}" -Config "${CONFIG_PATH}" -Plan ${PLAN} -Task ${task.n} -Base ${dispatch.base} -Round ${round}${listArg('Exclude', EXCLUDE)} -PromptOnly "$(cygpath -w /tmp/rb-codex/task-${NN}-round-${round}.prompt.md)"`, gateRole.effort) : `Run the Codex review gate for ${P}, round ${round}, and return its result. Do not fix anything and do not run the test suites (Codex reads the working tree).
Command, from the repository root. Run it with the Bash tool in the background so its output goes to a log file with the exit code appended (for example: "(... ; echo EXIT=$?) > <scratchpad>/codex-r${round}.log 2>&1"), then wait for it with a FOREGROUND Bash until-loop that greps the log for ^EXIT= (timeout 600000); if that loop times out, run the same wait loop again, as many times as needed. Never use the Monitor tool for this wait, never end your turn while the exit code is unknown, and never start the command a second time while the first is still running. A review takes 5 to 40 minutes.
The command:
${PS} "${SKILL}/scripts/codex-review.ps1" -Root "${ROOT}" -Config "${CONFIG_PATH}" -Plan ${PLAN} -Task ${task.n} -Base ${dispatch.base} -Round ${round}${listArg('Exclude', EXCLUDE)}${acceptanceFocus(NN)}${DRY ? ' -DryRun' : ''}
Guard, before running anything: if ${REVIEW_DIR}/task-${NN}-round-${round}.sha already exists, an earlier run already ran and recorded this round. Do not run Codex and do not run the command. Read ${REVIEW_DIR}/task-${NN}-round-${round}.md instead and return its verdict (APPROVE when its verdict line says APPROVE, REVISE when it says REVISE), every row of its Findings table, every bullet under Questions for the implementer, reviewFile = that path, exit 0, accountSwitched false, reused true, and note "round ${round} reused from the recorded review". If ${REVIEW_DIR}/task-${NN}-round-${round}-response.md exists and carries exactly one Disposition row for every id in that review's Findings table, that round was also answered by an earlier run: return the same verdict with reused true, an EMPTY findings list, an empty questions list and note "round ${round} already answered". If the response exists but fails that coverage check, ignore it and return the review's full findings and questions with reused true and note "response incomplete, round re-answered", so verification and fixing rewrite the whole response. A task an earlier run truly finished is stopped before this point by the dispatch scout's progress-row guard and after it by the record step's ALREADY_RECORDED, so reusing here only ever continues an interrupted run.
${DRY ? 'This is a dry run: the harness builds the prompt, prints one console line with its size and the fallbacks, writes no file and exits 0 without calling Codex. Run the command once in the FOREGROUND, return exit = its exit code, verdict "DRYRUN", no findings, no questions, accountSwitched false and the console line in note, and skip every instruction below.\n' : ''}Exit 0 is APPROVE, 3 is REVISE, 4 means nothing was recorded. ${USAGE_LIMIT}
Then read ${REVIEW_DIR}/task-${NN}-round-${round}.md and return every row of its Findings table (id, severity, location, finding, evidence, suggested fix) and every bullet under Questions for the implementer.`,
      { label: `codex:r${round}`, phase: G, schema: GATE, ...gateRole, shows: FLIPPED ? '' : codexShows(cfg.codexEffortTask) })
    if (!gate || !['APPROVE', 'REVISE', 'DRYRUN'].includes(gate.verdict) || (gate.verdict === 'REVISE' ? ![0, 3].includes(gate.exit) : gate.exit !== 0) || (gate.verdict === 'DRYRUN' && (!DRY || (A.roles || 'normal') !== 'normal'))) {
      row.codex.push(`r${round} ${gate ? gate.verdict : 'NONE'} (failed: ${gate ? gate.note : 'gate agent returned nothing'})`)
      stoppedAt = { task: task.n, reason: `Codex round ${round} recorded nothing${gate && gate.exit === 5 ? ' (exit 5, usage limit on every stored login; relaunch with the same arguments after the usage window resets)' : ''}: ${gate ? gate.note : 'gate agent returned nothing'}` }
      break
    }
    if (gate.accountSwitched) row.notes.push(`Codex account switched in round ${round}`)
    if (gate.reused) log(`task ${task.n}: round ${round} read from ${REVIEW_DIR}/task-${NN}-round-${round}.md, not run again`)
    row.codex.push(`r${round} ${gate.verdict}${gate.findings.length ? ' (' + gate.findings.length + ')' : ''}${gate.reused ? ' reused' : ''}`)
    log(`task ${task.n}: Codex round ${round} ${gate.verdict}, ${gate.findings.length} findings`)
    if (await mark(`codex-r${round}`)) break
    if (gate.verdict === 'APPROVE' || gate.verdict === 'DRYRUN') { openIds = []; break }
    // A reused round with no findings left is one an earlier run answered in full: nothing to verify
    // and nothing to fix, so the next round is where this task continues.
    if (gate.reused && !gate.findings.length) { row.notes.push(`round ${round} was already answered by the interrupted run`); continue }

    const hasP1 = gate.findings.some(f => f.severity === 'P1')
    const verify = await byRole(verifierFor(ROLES, hasP1), `task-${NN}-verify-r${round}`, `You are the verifier of Codex's round ${round} findings for ${P} of ${PLAN}. Read-only; do not edit anything. The task's commits start after base ${dispatch.base}. For every finding, read the code it names (and the test it says is missing) and decide whether it is real: confirmed when the trigger is reachable and the behavior is wrong or the constraint is violated as stated; not confirmed when the code already handles it, the trigger is unreachable, or the requirement is misread. Give the file:line evidence for each verdict in one or two sentences. A P3 is never confirmed as blocking; confirm it only when the fix is one line.
${taskRef}
Findings:
${gate.findings.map(f => `- ${f.id} [${f.severity}] ${f.location}: ${f.finding} Evidence: ${f.evidence} Suggested fix: ${f.fix}`).join('\n')}
Questions for the implementer (answer each from the code, briefly): ${list(gate.questions)}`,
      { label: `verify:r${round} (${gate.findings.length} findings)`, phase: G, schema: VERIFY_SCHEMA })
    if (!verify || !Array.isArray(verify.verdicts) || gate.findings.some(f => !verify.verdicts.some(v => v.id === f.id))) { stoppedAt = { task: task.n, reason: 'the verifier returned no result or omitted a finding' }; break }
    const verdicts = verify.verdicts
    const confirmed = gate.findings.filter(f => verdicts.some(v => v.id === f.id && v.confirmed))
    const declined = gate.findings.filter(f => !confirmed.includes(f)).map(f => ({ ...f, declinedReason: (verdicts.find(v => v.id === f.id) || {}).reason || 'not confirmed' }))
    log(`task ${task.n}: round ${round}: ${confirmed.length} confirmed, ${declined.length} declined`)

    const responseFile = `${REVIEW_DIR}/task-${NN}-round-${round}-response.md`
    const fixed = await fixer([...confirmed, ...declined], `codex-r${round}`, responseFile, verify.answers)
    if (stoppedAt || fixFailed(fixed, gate.findings)) { stoppedAt = stoppedAt || { task: task.n, reason: fixed ? 'gate fixer failed or returned incomplete dispositions/commits: ' + fixed.summary : 'gate fixer returned nothing' }; break }
    row.notes.push(`round ${round}: ${fixed.rows.filter(r => r.disposition === 'fixed').length} fixed (${fixed.commits.length} commits), ${declined.length} declined`)
    openIds = fixed.rows.filter(r => r.disposition !== 'fixed').map(r => r.id)
    if (verify && verify.answers.length) row.notes.push(`answered ${verify.answers.length} Codex questions in the response`)
    if (await mark(`fixed-r${round}`)) break
  }
  if (stoppedAt) break

  // After the cap: what Claude still declines and Codex still asserts goes to the owner.
  if (!openIds.length && (AT === 'record' || AT === 'gate-r2' || AT === 'verify-r2' || row.codex.some(v => v.includes('reused'))) && !row.codex.some(v => v.startsWith('r2 APPROVE'))) {
    const recovered = await ask(`Read ${REVIEW_DIR}/task-${NN}-round-*-response.md and the saved round-2 review, read-only. Reconstruct each id's latest Disposition in round order. An id in the saved review with no Disposition row in any response is open and must also be returned when unresolved. Return ids whose latest Disposition is declined or question and which round 2 still leaves unresolved; exclude fixed, resolved or withdrawn ids. Do not restore superseded round-1 dispositions. Return an empty ids list when none remain.`,
      { label: 'recover:open', phase: G, model: 'sonnet', effort: 'low', schema: { type: 'object', properties: { ids: { type: 'array', items: { type: 'string' } } }, required: ['ids'] } })
    if (!recovered) { stoppedAt = { task: task.n, reason: 'saved dispositions could not be recovered' }; break }
    openIds = recovered.ids
  }
  if (openIds.length && row.codex.length >= 1 && !row.codex.some(v => v.startsWith('r2 APPROVE'))) {
    const disagreements = await ask(`Write the open disagreements of ${P} of ${PLAN} into ${REVIEW_DIR}/open-disagreements.md (create it from this shape if absent: a title line "# Open disagreements: ${PHASE_NAME}", one sentence that the owner decides from this file, then one "## Task N, <id>: <one-line title>" entry per finding). Entries for ids ${list(openIds)} that Codex's round 2 review (${REVIEW_DIR}/task-${NN}-round-2.md) still lists as unresolved. Each entry: a "**Holds:**" line naming the dependent tasks it blocks or "nothing"; "**Codex.**" one paragraph with its position from the two reviews; "**Claude.**" one paragraph with the verifier's reason from ${REVIEW_DIR}/task-${NN}-round-1-response.md and task-${NN}-round-2-response.md; "**For the owner.**" the choice in one or two sentences. Skip ids Codex withdrew or marked resolved. Do not commit. Check every write; if any write fails return an empty string, never a success message, so the workflow stops before recording. Return the ids written, one per line.`,
      { label: 'disagreements', phase: G, model: dispatch.model, effort: 'medium' })
    if (!disagreements) { stoppedAt = { task: task.n, reason: 'the disagreements writer returned nothing' }; break }
    row.open = openIds
  }

  // Record: the review files, the notes, the progress row, one commit. The script lists the files (1.0.7).
  const taskRecord = recordCommands([1, 2].flatMap(r => ['.md', '.sha', '-response.md'].map(ext => `task-${NN}-round-${r}${ext}`)).concat([`task-${NN}-profile.md`, `task-${NN}-notes.md`, 'usage.csv', 'open-disagreements.md', 'progress.md']).map(name => `${REVIEW_DIR}/${name}`), `Record the Codex reviews of ${PHASE_NAME} task ${task.n}`)
  const record = await ask(`Record ${P} of ${PHASE_NAME}. From the repository root:
0. Guard: if the committed file (\`git show HEAD:${REVIEW_DIR}/progress.md\`) already has a row for task ${task.n}, do not append, stage or commit anything; return commit "ALREADY_RECORDED" and the current head.
Read the committed progress file for done-task and ALREADY_RECORDED checks; an absent committed file means no recorded tasks. A pending row in the working tree after a failed record does not complete the task or make its stage stale. The record step replaces that task's pending row before staging instead of appending a duplicate, preserving every other row.
1. Replace this task's pending row, or append one row when absent, in ${REVIEW_DIR}/progress.md (create it with the header "| Task | Subject | Base | Head | Codex | Open | Notes |" and its separator if absent; when the file exists with the older six-column header, first widen its header, its separator and every existing row with an empty Subject cell, changing nothing else, then write this task's row): task ${task.n}, subject "${row.title}", base ${dispatch.base}, head = \`git rev-parse --short HEAD\`, Codex "${row.codex.join('; ')}", open "${list(row.open)}", notes "${row.notes.join('; ').replace(/"/g, "'")}; skill ${VERSION} roles ${ROLES}" (one line, no line breaks).
2. Stage with this one command, run with the Bash tool exactly as given; it stages every review file of this task that exists, and nothing else:
${taskRecord.stage}
Its list is every file this record may commit. Do not stage any other path, and leave every other change in the tree alone.
3. Commit with this one command, run exactly as given; it commits the listed files that exist with the message "Record the Codex reviews of ${PHASE_NAME} task ${task.n}" and nothing else of the index, the configured explicit-path staging rule (${cfg.staging}) applied to that list:
${taskRecord.commit}
Never amend or push; unrelated staged changes stay staged and outside this commit.
4. Delete ${REVIEW_DIR}/task-${NN}-session.txt and ${REVIEW_DIR}/task-${NN}-stage.json if they exist: the progress row replaces it, so a task with a row has no stage file. Both are untracked by design, never staged and never committed.
5. Return acceptance: one entry per bullet under the line "Session acceptance:" in ${REVIEW_DIR}/task-${NN}-notes.md, each bullet's text; an empty list when that line says none or the notes have no such line. Run none of those steps.
6. Last, in every case (after the guard and after a failure too), run this command exactly as given and return everything it prints as leftover, an empty string when it prints nothing:
${taskRecord.leftover}
${LEFTOVER_RULE}
Check every write, staging and commit operation. On failure, preserve the stage/session files, return an empty commit and the current head, and stop; never return an old HEAD as a successful new commit or delete recovery files. Only a successful commit or the explicit ALREADY_RECORDED guard permits cleanup. Check $LASTEXITCODE explicitly after every native Git command in PowerShell.
Return the commit sha, the new head and leftover.`,
    { label: 'record', phase: G, schema: TASK_RECORD, model: 'sonnet', effort: 'low' })
  if (record && record.commit === 'ALREADY_RECORDED') { stoppedAt = { task: task.n, reason: 'progress.md already has a row for this task; an earlier run recorded it' }; break }
  if (!record || !/^[0-9a-f]{7,40}$/i.test(record.commit || '')) { stoppedAt = { task: task.n, reason: 'task ' + task.n + ' was not recorded (' + (record ? record.commit : 'the record agent returned nothing') + ')' }; break }
  row.head = record ? record.head : ''
  row.acceptance = Array.isArray(record.acceptance) ? record.acceptance : []
  results.push(row)
  // The commit is made, so the task is recorded; a listed file it left behind stops the run (1.0.7).
  const taskLeftover = leftoverOf(record)
  if (taskLeftover) {
    stoppedAt = { task: task.n, stage: 'record', reason: `task ${task.n} was recorded as ${record.commit}, but these listed review files are still uncommitted: ${leftoverFiles(taskLeftover)}; commit them by their paths, then relaunch` }
    log(stoppedAt.reason)
    break
  }
  log(`task ${task.n} done: ${row.codex.join(', ')}${row.open.length ? '; open ' + list(row.open) : ''}`)
}

// The whole branch: one Codex review of everything the phase did, the owner's standing rule since
// 2026-09-22. It runs after the last record commit and before the push, and no implementer runs
// between, so Codex reads the tree the tasks left. Two rounds at most, the roles of a task gate, in
// diff mode over ${PHASE_BASE}: round 1 at the config's branch effort (the harness resolves it),
// round 2 at its task effort, both focused on the seam map (owner decision 2026-09-23, 1.0.4).
const branch = []
let branchRecord = null
const allDone = plan.tasks.every(t => plan.doneTasks.includes(t.n) || results.some(r => r.n === t.n))
// Session acceptance (owner decision 2026-09-22): steps only a Claude Code session can run are listed
// under "Session acceptance:" in a task's notes, and the whole-branch review reads their evidence. A
// launch that completes the phase while a task's task-NN-acceptance.md is not committed stops here,
// before any branch step; the session runs the steps, commits the files and relaunches with the same
// arguments, and that launch, with no task left to run, runs the branch tail and names the files to its gate.
const acceptancePending = [...new Set([...(plan.acceptancePending || []), ...results.filter(r => r.acceptance && r.acceptance.length).map(r => r.n)])].sort((a, b) => a - b)
const acceptanceFiles = plan.acceptanceFiles || []
const EVIDENCE = acceptanceFiles.length ? ` Session acceptance evidence, committed: ${acceptanceFiles.join(', ')}. Read each file: it records the steps only a Claude Code session can run, each with its launch line, where it ran, what it printed, and PASS or FAIL. Judge those steps from it; a FAIL there is a finding.` : ''
// The focused whole-branch review (owner decision 2026-09-23, 1.0.4). Round 1 of the branch gate
// found 4 to 6 P1s per phase after every task gate had approved, most of them on the seams between
// tasks, and on a one-task range it only repeated the task gate. So a seam map comes first and the
// gate spends its depth there while it still reads the full diff. The text goes inside double quotes
// on a Bash command line, so it holds no double quote, dollar sign, backtick or backslash.
const SEAM_MAP = `${REVIEW_DIR}/branch-seams.md`
// Flipped, Codex maps the seams (1.0.6); its runner checks the map it published as the guard below does.
const SEAM_CHECK = `${SEAM_MAP} exists, no ${SEAM_MAP}.part is left, and the map is complete: the title line, then the five section headings in order, each followed by at least one bullet or the single line "None."; and each count the result returns equals the number of bullets under its section, 0 for "None.".`
const BRANCH_FOCUS = ` -Focus "Seam map: ${SEAM_MAP}. The full diff is yours to read; every task was already reviewed on its own. Spend your depth on the seams listed there, and still report any defect you meet elsewhere.${EVIDENCE}"`
if (!stoppedAt && allDone && acceptancePending.length) {
  stoppedAt = { task: 'branch', stage: 'session acceptance', tasks: acceptancePending, reason: `session acceptance pending for task${acceptancePending.length > 1 ? 's' : ''} ${list(acceptancePending)}: run the steps each task-NN-notes.md lists under "Session acceptance:" in a throwaway clone, commit ${acceptancePending.map(n => `${REVIEW_DIR}/task-${pad(n)}-acceptance.md`).join(', ')}, then relaunch with the same arguments; that launch runs the whole-branch review, which reads them` }
  log(`the whole-branch review waits: ${stoppedAt.reason}`)
}
const branchRoles = ROLES
const doneRoles = plan.doneRoles || []
if (!stoppedAt && allDone && (doneRoles.length !== plan.doneTasks.length || doneRoles.some(r => r !== branchRoles))) {
  stoppedAt = { task: 'branch', reason: 'the branch scope mixes assignments or has unknown writers (' + list(doneRoles) + '); relaunch the whole-branch gate with a model that wrote none of it' }
}
if (!stoppedAt && allDone) {
  todo.forEach(t => doneSet.add(t.n))
  log(`${pct(doneW())}% complete: ${doneSet.size} of ${TOTAL} tasks done; the whole-branch review remains`)
  phase('Whole branch')
  const B7 = PHASE_BASE.substring(0, 7)
  // Round 2 checks the fixes, so it runs at the task effort; round 1 keeps the harness's branch effort.
  const branchCommand = round => `${PS} "${SKILL}/scripts/codex-review.ps1" -Root "${ROOT}" -Config "${CONFIG_PATH}" -Plan ${PLAN} -Base ${PHASE_BASE} -Round ${round}${round === 2 ? ` -Effort ${cfg.codexEffortTask}` : ''}${listArg('Exclude', EXCLUDE)}${BRANCH_FOCUS}`
  // The skip rule: a phase that recorded one task, or whose seam map lists nothing in sections a, b, c
  // and e, has no seam a task gate could not see. Session acceptance evidence (section d) alone never
  // forces a review: its steps exercise code the task gates judged, and a FAIL in it goes to the
  // owner handoff as an open item.
  let skipped = TOTAL === 1 ? 'the phase recorded exactly one task, which its task gate reviewed in full' : ''
  if (!skipped) {
    const seams = await byRole(seamMapperFor(ROLES), 'branch-seams', `You are the seam mapper for the whole-branch review of ${PHASE_NAME} (${PLAN}). Read-only apart from the map below and its .part file: edit, stage and commit nothing else, and do not run the suites. The phase's commits start after base ${PHASE_BASE}; its tasks are ${list(plan.tasks.map(t => t.n))}, and ${REVIEW_DIR}/progress.md has one row per task with its base and head.
Guard: ${SEAM_MAP} appears only by a rename once all five sections are written, so a run interrupted mid-write leaves ${SEAM_MAP}.part, never a partial ${SEAM_MAP}. Delete any ${SEAM_MAP}.part: it is never reused. If ${SEAM_MAP} exists, check it is complete: the title line below, then the five section headings in order, each followed by at least one bullet or the single line "None.". A complete map an earlier run wrote is not rewritten: read it and return its counts with complete true. An incomplete one is deleted and written afresh as below.
Otherwise write ${SEAM_MAP}.part, UTF-8 without a BOM, LF endings: a title line "# Seam map: ${PHASE_NAME}", then these five sections in this order, each a heading and one bullet per entry, or the single line "None." when it has no entry:
a. Files on the seams: from each task's commits (\`git diff --name-only <base> <head>\` with its progress row's base and head), first every path two or more tasks changed, with those task numbers; then every other file that sits on either side of a contract section b lists (the file that defines, writes or returns it, and each file that reads, calls or checks it), even when only one task touched it, with its task and the contract.
b. Contracts crossing tasks: from the plan's Shared interfaces section (lines ${plan.sharedStart}-${plan.sharedEnd}) and each task's Interfaces block (its Produces and Consumes lines), every name one task produces and a different task consumes, with the producer and the consumers. Then, each as its own entry: every deviation from the plan that a task's notes (${REVIEW_DIR}/task-NN-notes.md) or its review rounds (task-NN-round-N.md and its -response.md) record, with its task and the contract it changes; and every state transition where two contracts meet (a value one contract writes and another reads to decide what happens next, such as a file one task writes and another task's guard or resume reads), with the two contracts and the file where they meet.
c. Findings left for later: every finding of the task rounds (${REVIEW_DIR}/task-NN-round-N.md and its -response.md) that was deferred to a later task, declined or left open (a question, or an id with no Disposition row), and every entry of ${REVIEW_DIR}/open-disagreements.md, each with its id, its task and the file it names.
d. Session acceptance evidence: every committed ${REVIEW_DIR}/task-NN-acceptance.md, with its task.
e. Task gates without APPROVE: every task whose gate stopped at round 2 without APPROVE (its progress row's Codex column), with its open ids.
Once all five sections are in ${SEAM_MAP}.part, read it back and check it is complete as the guard does, then rename it to ${SEAM_MAP} in one move (mv on the same folder), never copying it there piece by piece.
Return the number of entries in each section: sharedFiles (a), interfaces (b), deferred (c), evidence (d), unapproved (e); and complete: true only when ${SEAM_MAP} now exists and passes the guard's check, false when you could not write, rename or check it.`,
      { label: 'branch:seams', phase: 'Whole branch', schema: SEAMS }, { writes: [SEAM_MAP, `${SEAM_MAP}.part`], check: SEAM_CHECK })
    const counts = seams ? [seams.sharedFiles, seams.interfaces, seams.deferred, seams.evidence, seams.unapproved] : []
    // An incomplete map never counts as an empty one: zero counts read from a partial map would skip the review.
    if (!seams || seams.complete !== true || counts.some(n => !Number.isInteger(n) || n < 0)) stoppedAt = { task: 'branch', stage: 'seam map', reason: 'the seam map agent returned no counts or no complete map' }
    else {
      log(`seam map: ${seams.sharedFiles} files on the seams, ${seams.interfaces} contracts, deviations and state transitions, ${seams.deferred} findings left for later, ${seams.evidence} acceptance files, ${seams.unapproved} task gates without APPROVE`)
      if (seams.sharedFiles + seams.interfaces + seams.deferred + seams.unapproved === 0) skipped = 'the seam map lists no shared file, no cross-task interface, no finding left for later and no task gate without APPROVE'
    }
  }
  // No gate reads the session acceptance evidence of a skipped review, so a FAIL in it reaches the
  // owner handoff through the SKIPPED row's note; a reader that returns nothing stops the run rather
  // than drop a FAIL.
  let acceptanceFails = ''
  if (skipped && !stoppedAt && acceptanceFiles.length) {
    const reader = await ask(`Read-only: edit, stage and commit nothing, and do not run the suites. Read each of these committed session acceptance evidence files with \`git show HEAD:<path>\`: ${acceptanceFiles.join(', ')}. Each records the steps only a Claude Code session can run, each with its launch line, where it ran, what it printed, and PASS or FAIL. Return fails: every step it records as FAIL, one entry per step, with file (the path exactly as listed above) and step (the step as the file names it, with what it printed in one short clause); an empty list when every step passed.`,
      { label: 'branch:acceptance', phase: 'Whole branch', schema: ACCEPTANCE_FAILS, model: 'sonnet', effort: 'low' })
    if (!reader || !Array.isArray(reader.fails) || reader.fails.some(f => !f || typeof f.file !== 'string' || !f.file || typeof f.step !== 'string' || !f.step)) stoppedAt = { task: 'branch', stage: 'acceptance evidence', reason: 'the session acceptance evidence reader returned no list of FAIL steps, so a FAIL could not reach the owner handoff' }
    else if (reader.fails.length) {
      // One line per FAIL entry: the note is the second line of the two-line branch-skipped.md.
      const entries = reader.fails.map(f => `${f.file}: ${f.step}`.replace(/\s+/g, ' ').trim()).join('; ')
      acceptanceFails = '. Session acceptance FAIL, an open item for the owner handoff: ' + entries
      log('session acceptance FAIL, an open item for the owner handoff: ' + entries)
    }
  }
  // The committed branch-skipped.md carries this whole note, FAILs included, so a handoff-only Close
  // in a fresh session reads them from the record instead of this run's return value.
  const skipNote = skipped ? 'skipped: ' + skipped + acceptanceFails : ''
  if (skipped && !stoppedAt) {
    branch.push({ round: 0, verdict: 'SKIPPED', findings: 0, fixed: 0, declined: 0, note: skipNote })
    log(`whole-branch review skipped: ${skipped}`)
  }
  let branchOpen = []
  for (const round of skipped || stoppedAt ? [] : [1, 2]) {
    const stem = `diff-${B7}-round-${round}`
    const gateRole = gateFor(ROLES, true)
    const gate = await ask(FLIPPED ? claudeGatePrompt(`the whole branch of ${PHASE_NAME} (${PLAN}), round ${round}`, stem, `${branchCommand(round)} -PromptOnly "$(cygpath -w /tmp/rb-codex/${stem}.prompt.md)"`, gateRole.effort) : `Run the Codex whole-branch review gate for ${PHASE_NAME}, round ${round}, and return its result. Do not fix anything and do not run the test suites (Codex reads the working tree).
Guard, before running anything: if ${REVIEW_DIR}/${stem}.sha already exists, an earlier run already ran and recorded this round. Do not run Codex. Read ${REVIEW_DIR}/${stem}.md instead and return its verdict (APPROVE when its verdict line says APPROVE, REVISE when it says REVISE), every row of its Findings table, every bullet under "## Questions for the implementer", reviewFile = that path, exit 0, accountSwitched false, reused true, and note "round ${round} reused from the recorded review". If ${REVIEW_DIR}/${stem}-response.md exists and carries exactly one Disposition row for every id in that review's Findings table, that round was also answered by an earlier run: return the same verdict with reused true, an EMPTY findings list, an empty questions list and note "round ${round} already answered". If the response exists but fails that coverage check, ignore it and return the review's full findings and questions with reused true and note "response incomplete, round re-answered", so verification and fixing rewrite the whole response. The record step's own guard is what stops a review an earlier run finished.
Command, from the repository root. Run it with the Bash tool in the background so its output goes to a log file with the exit code appended (for example: "(... ; echo EXIT=$?) > <scratchpad>/codex-branch-r${round}.log 2>&1"), then wait for it with a FOREGROUND Bash until-loop that greps the log for ^EXIT= (timeout 600000); if that loop times out, run the same wait loop again, as many times as needed. Never use the Monitor tool for this wait, never end your turn while the exit code is unknown, and never start the command a second time while the first is still running. A whole-branch review takes 10 to 60 minutes.
The command:
${branchCommand(round)}${DRY ? ' -DryRun' : ''}
${DRY ? 'This is a dry run: the harness builds the prompt, prints one console line with its size and the fallbacks, writes no file and exits 0 without calling Codex. Run the command once in the FOREGROUND, return exit = its exit code, verdict "DRYRUN", no findings, no questions, accountSwitched false and the console line in note, and skip every instruction below.\n' : ''}Exit 0 is APPROVE, 3 is REVISE, 4 means nothing was recorded. ${USAGE_LIMIT}
Then read ${REVIEW_DIR}/${stem}.md and return every row of its Findings table (id, severity, location, finding, evidence, suggested fix) and every bullet under "## Questions for the implementer".`,
      { label: `branch:r${round}`, phase: 'Whole branch', schema: GATE, ...gateRole, shows: FLIPPED ? '' : codexShows(round === 2 ? cfg.codexEffortTask : cfg.codexEffortBranch) })
    if (!gate || !['APPROVE', 'REVISE', 'DRYRUN'].includes(gate.verdict) || (gate.verdict === 'REVISE' ? ![0, 3].includes(gate.exit) : gate.exit !== 0) || (gate.verdict === 'DRYRUN' && (!DRY || (A.roles || 'normal') !== 'normal'))) {
      branch.push({ round, verdict: 'NONE', findings: 0, fixed: 0, declined: 0, note: gate ? gate.note : 'the gate agent returned nothing' })
      stoppedAt = { task: 'branch', stage: 'branch round ' + round, reason: gate ? ((gate.exit === 5 ? 'exit 5, usage limit on every stored login; relaunch with the same arguments after the usage window resets: ' : '') + gate.note) : 'the branch gate agent returned nothing' }
      break
    }
    log(`whole branch round ${round}: ${gate.verdict}, ${gate.findings.length} findings`)
    if (gate.verdict === 'APPROVE' || gate.verdict === 'DRYRUN') {
      branch.push({ round, verdict: gate.verdict, findings: 0, fixed: 0, declined: 0, note: gate.note })
      break
    }
    // A reused round with no findings left was answered by the run that was interrupted; the next
    // round is where the review continues, and no fixer repeats a commit that already exists.
    if (gate.reused && !gate.findings.length) {
      const recovered = await ask(`Read ${REVIEW_DIR}/${stem}-response.md and ${REVIEW_DIR}/${stem}.md, read-only. An id in the saved review with no Disposition row in any response is open and must also be returned when unresolved. Return ids whose Disposition is declined or question and which this review still leaves unresolved; exclude fixed, resolved or withdrawn ids.`,
        { label: `branch:recover:r${round}`, phase: 'Whole branch', model: 'sonnet', effort: 'low', schema: { type: 'object', properties: { ids: { type: 'array', items: { type: 'string' } } }, required: ['ids'] } })
      if (!recovered) { stoppedAt = { task: 'branch', reason: 'saved branch dispositions could not be recovered' }; break }
      branchOpen = recovered.ids
      branch.push({ round, verdict: gate.verdict, findings: 0, fixed: 0, declined: branchOpen.length, note: `round ${round} was run and answered by the interrupted run` })
      continue
    }

    const verify = await byRole(branchVerifierFor(ROLES), `branch-verify-r${round}`, `You are the verifier of Codex's whole-branch round ${round} findings for ${PHASE_NAME} of ${PLAN}. Read-only; do not edit anything. The phase's commits start after base ${PHASE_BASE}; see them with \`git log --oneline ${PHASE_BASE}..HEAD\`. A whole-branch finding can name anything the phase touched, so for every finding read the code it names (and the test it says is missing) and decide whether it is real: confirmed when the trigger is reachable and the behavior is wrong or the constraint is violated as stated; not confirmed when the code already handles it, the trigger is unreachable, or the requirement is misread. Give the file:line evidence for each verdict in one or two sentences. A P3 is never confirmed as blocking; confirm it only when the fix is one line.
Findings:
${gate.findings.map(f => `- ${f.id} [${f.severity}] ${f.location}: ${f.finding} Evidence: ${f.evidence} Suggested fix: ${f.fix}`).join('\n')}
Questions for the implementer (answer each from the code, briefly): ${list(gate.questions)}`,
      { label: `branch:verify:r${round}`, phase: 'Whole branch', schema: VERIFY_SCHEMA })
    if (!verify || !Array.isArray(verify.verdicts) || gate.findings.some(f => !verify.verdicts.some(v => v.id === f.id))) {
      stoppedAt = { task: 'branch', reason: 'the branch verifier returned no result or omitted a finding' }
      branch.push({ round, verdict: gate.verdict, findings: gate.findings.length, fixed: 0, declined: 0, note: stoppedAt.reason })
      break
    }
    const verdicts = verify.verdicts
    const confirmed = gate.findings.filter(f => verdicts.some(v => v.id === f.id && v.confirmed))
    const declined = gate.findings.filter(f => !confirmed.includes(f)).map(f => ({ ...f, declinedReason: (verdicts.find(v => v.id === f.id) || {}).reason || 'not confirmed' }))
    log(`whole branch round ${round}: ${confirmed.length} confirmed, ${declined.length} declined`)

    const responseFile = `${REVIEW_DIR}/${stem}-response.md`
    const fix = await ask(FLIPPED ? codexFixPrompt(`the whole branch of ${PHASE_NAME} (${PLAN}), round ${round}`, PHASE_BASE, `The phase's commits start after base ${PHASE_BASE}; see them with \`git log --oneline ${PHASE_BASE}..HEAD\`. Read the Files lists of the phase tasks as the allowed paths, then only the files the finding names with enough context to fix it.`, [...confirmed, ...declined], responseFile, 'branch', verify.answers, codexWriter(null)) : `You are the fixer for the whole-branch Codex review of ${PHASE_NAME} (${PLAN}), round ${round}. The phase's commits start after base ${PHASE_BASE}; see them with \`git log --oneline ${PHASE_BASE}..HEAD\` and \`git diff ${PHASE_BASE}..HEAD --stat\`. Read only the files the findings name, with enough context to fix them.
Findings to fix (every one is confirmed; one commit per concern, each with a failing-first test where the finding is about behavior):
${confirmed.map(f => `- ${f.id} [${f.severity}] ${f.location}: ${f.finding} Evidence: ${f.evidence} Suggested fix: ${f.fix}`).join('\n') || '(none)'}
${declined.length ? 'Findings already declined by the verifier (do not fix; carry them into the response rows as declined with this reason):\n' + declined.map(f => `- ${f.id}: declined, ${f.declinedReason}`).join('\n') : ''}
Verifier's answers to Codex questions (question/answer pairs): ${JSON.stringify(verify.answers)}
Include every question and answer above in a separate "## Answers to Codex questions" section of the saved response before atomically renaming the .part file. Preserve the finding disposition table and its one row per finding id; answers are additional response content for the next review round.
${REPO_RULES}
${SUITE_RULES}
Commit as new commits (never amend), one commit per concern. Never push. On re-entry, an id may already be fixed: name its existing commit in the row and returned commits instead of fixing it again. Then write ${responseFile}.part and atomically rename it to ${responseFile} only after every row is present, replacing any incomplete response: a markdown table with columns Id, Disposition, Detail; one row per finding id of this round, in order: fixed rows name the commit, declined rows carry the verifier's reason given above, question rows carry the question. Do not commit that file; the record step stages it.
Return blockers on any failed check or interrupted work, even after partial commits, and write a completed response only after all fixes and verification succeed. Check every write, staging and commit operation; on failure return the shas you did make and a blocker, write no completed response file, and say what failed in the summary. Check $LASTEXITCODE explicitly after native Git commands in PowerShell.
Return the shape only: commits, one row per finding id, the suite counts, blockers, a summary of at most 80 words.`,
      { label: `branch:fix:r${round}`, phase: 'Whole branch', schema: FIX, ...fixerFor(ROLES, { model: 'opus', effort: 'medium' }) })
    if (fixFailed(fix, gate.findings)) {
      stoppedAt = { task: 'branch', stage: 'branch fix ' + round, reason: fix ? 'fixer failed or returned incomplete dispositions/commits: ' + fix.summary : 'the branch fixer returned nothing' }
      branch.push({ round, verdict: gate.verdict, findings: gate.findings.length, fixed: 0, declined: 0, note: stoppedAt.reason })
      break
    }
    branch.push({ round, verdict: gate.verdict, findings: gate.findings.length, fixed: fix.rows.filter(r => r.disposition === 'fixed').length, declined: fix.rows.filter(r => r.disposition === 'declined').length, note: fix.summary })
    branchOpen = fix.rows.filter(r => r.disposition !== 'fixed').map(r => r.id)
  }

  // After the cap: what Claude still declines and Codex still asserts goes to the owner. It never
  // blocks the push.
  if (!stoppedAt && branchOpen.length && branch.length === 2 && branch[1].verdict === 'REVISE') {
    const disagreements = await ask(`Write the open disagreements of the whole-branch review of ${PHASE_NAME} into ${REVIEW_DIR}/open-disagreements.md (create it from this shape if absent: a title line "# Open disagreements: ${PHASE_NAME}", one sentence that the owner decides from this file, then one entry per finding). Entries for ids ${list(branchOpen)} that Codex's round 2 review (${REVIEW_DIR}/diff-${B7}-round-2.md) still lists as unresolved, each under a heading "## Whole branch, <id>: <one-line title>". Each entry: a "**Holds:**" line naming what it blocks or "nothing"; "**Codex.**" one paragraph with its position from the two reviews; "**Claude.**" one paragraph with the verifier's reason from ${REVIEW_DIR}/diff-${B7}-round-1-response.md and ${REVIEW_DIR}/diff-${B7}-round-2-response.md; "**For the owner.**" the choice in one or two sentences. Skip ids Codex withdrew or marked resolved. Do not commit. Check every write; if any write fails return an empty string, never a success message, so the workflow stops before recording. Return the ids written, one per line.`,
      { label: 'branch:disagreements', phase: 'Whole branch', model: 'opus', effort: 'medium' })
    if (!disagreements) stoppedAt = { task: 'branch', reason: 'the branch disagreements writer returned nothing' }
  }

  const branchRecordRun = recordCommands([1, 2].flatMap(r => ['.md', '.sha', '-response.md'].map(ext => `diff-${B7}-round-${r}${ext}`)).concat(['branch-seams.md', 'branch-skipped.md', 'usage.csv', 'open-disagreements.md']).map(name => `${REVIEW_DIR}/${name}`), `Record the whole-branch Codex review of ${PHASE_NAME}`)
  if (!stoppedAt) branchRecord = await ask(`Record the whole-branch Codex review of ${PHASE_NAME}. From the repository root:
0. Guard: if \`git log -1 --pretty=%s\` is already "Record the whole-branch Codex review of ${PHASE_NAME}", do not stage or commit anything; return commit "ALREADY_RECORDED" and the current head.
${skipped ? `0a. The review was skipped. Write ${REVIEW_DIR}/branch-skipped.md, UTF-8 without a BOM, LF endings, as exactly two lines, "# Whole-branch review of ${PHASE_NAME}: skipped" and "${skipNote}", the second line verbatim with every session acceptance FAIL it names; it stands in for the review files, and a handoff-only Close reads the owner handoff's whole-branch note from it.\n` : ''}1. Stage with this one command, run with the Bash tool exactly as given; it stages every review file of the whole-branch review that exists, and nothing else:
${branchRecordRun.stage}
Its list is every file this record may commit. Do not stage any other path, leave every other change in the tree alone, and preserve unrelated staged changes in the index.
2. Then run this check exactly as given:
${branchRecordRun.staged}
Exit 0 means none of the listed files has a staged change (none exists, or none changed): do not commit; return commit "NOTHING_TO_RECORD" and the current head. Exit 1 means review changes are staged; any other exit is a failure. Never run the staged-change check without the listed paths.
3. Commit with this one command, run exactly as given; it commits the listed files that exist with the message "Record the whole-branch Codex review of ${PHASE_NAME}" and nothing else of the index, the configured explicit-path staging rule (${cfg.staging}) applied to that list:
${branchRecordRun.commit}
Never amend or push; unrelated staged changes stay staged and outside this commit.
4. Delete ${REVIEW_DIR}/branch-session.txt if it remains; it is untracked and never staged.
5. Last, in every case (after the guard and after a failure too), run this command exactly as given and return everything it prints as leftover, an empty string when it prints nothing:
${branchRecordRun.leftover}
${LEFTOVER_RULE}
Check every write, staging and commit operation. On failure, preserve the stage/session files, return an empty commit and the current head, and stop; never return an old HEAD as a successful new commit or delete recovery files. Only a successful commit or the explicit ALREADY_RECORDED guard permits cleanup. Check $LASTEXITCODE explicitly after every native Git command in PowerShell.
Return the commit sha, the new head and leftover.`,
    { label: 'branch:record', phase: 'Whole branch', schema: RECORD, model: 'sonnet', effort: 'low' })
  if (!stoppedAt && (!branchRecord || !(/^[0-9a-f]{7,40}$/i.test(branchRecord.commit || '') || (branchRecord.commit === 'ALREADY_RECORDED' && /^[0-9a-f]{7,40}$/i.test(branchRecord.head || '')) || (branchRecord.commit === 'NOTHING_TO_RECORD' && DRY && branchRoles === 'normal')))) stoppedAt = { task: 'branch', reason: 'the whole-branch review was not recorded (' + (branchRecord ? branchRecord.commit : 'the record agent returned nothing') + ')' }
  // A listed file the record left behind stops the run before the push (1.0.7).
  if (!stoppedAt && leftoverOf(branchRecord)) {
    stoppedAt = { task: 'branch', stage: 'record', reason: `the whole-branch record (${branchRecord.commit}) left these listed review files uncommitted: ${leftoverFiles(leftoverOf(branchRecord))}; commit them by their paths before the push` }
    log(stoppedAt.reason)
  }
}

return {
  plan: PLAN,
  skillVersion: VERSION,
  roles: ROLES,
  phaseBase: PHASE_BASE,
  ran: results.concat(stoppedAt && stoppedAt.reason && activeRow && activeRow.codex.length && !results.includes(activeRow) ? [activeRow] : []).map(r => ({ task: r.n, title: r.title, fullTitle: r.fullTitle, base: r.base, head: r.head, codex: r.codex, open: r.open, foreign: r.foreign, notes: r.notes })),
  branch,
  branchRecord,
  stoppedAt,
  remaining: todo.filter(t => !results.some(r => r.n === t.n)).map(t => t.n),
}
