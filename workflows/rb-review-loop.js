export const meta = {
  name: 'rb-review-loop',
  description: 'Run the Codex review loop over a spec or a plan until APPROVE: gate, verifier, fixer, the review commits, one round at a time',
  whenToUse: 'The rb-phase-workflow skill launches this in planning half A (kind spec), in half B (kind plan), and after an owner answer changed one task (onlyTask). The launching session reads only the returned table.',
  phases: [
    { title: 'Config', detail: 'the project config, the skill version, the review trail' },
    { title: 'Rounds', detail: 'gate, verify, fix, record, one round at a time' },
  ],
}

// Contract: the rb-phase-workflow skill's references/execution-protocol.md (the roles and the shapes)
// and references/planning-protocol.md (where this loop runs). The script holds the state and the
// branches; every read of the config, the document, a review file or a diff happens inside an agent
// that returns one of the compact shapes below. Rounds are strictly sequential: the harness builds
// round N+1's prompt from round N's review and from the response to it, so nothing here runs side by
// side and there is no pipeline() over rounds.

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
if (A.kind !== 'spec' && A.kind !== 'plan') throw new Error('args.kind is required and is "spec" or "plan"')
const KIND = A.kind
const PATH_ARG = A.path ? A.path.replace(/\\/g, '/') : ''
if (KIND === 'plan' && !PATH_ARG) throw new Error('args.path is required for kind "plan": the plan path, for example docs/superpowers/plans/2026-09-22-phase-6-the-climb.md')
// The repository root (owner decision 2026-09-23, 1.0.6), as in rb-phase-execution: the launching
// session names the repository it was opened in, the config scout confirms that git sees it as a
// repository's top level, and every agent prompt starts with ROOT_LINE.
const slashed = p => String(p || '').replace(/\\/g, '/').replace(/^\/([A-Za-z])\//, (m, d) => d.toUpperCase() + ':/').replace(/\/+$/, '')
if (!A.root) throw new Error('args.root is required: the absolute path of the repository the launching session was opened in, for example C:/Users/me/Dev/project')
const ROOT = slashed(A.root)
if (!/^[A-Za-z]:\//.test(ROOT)) throw new Error(`args.root must be an absolute path such as C:/Users/me/Dev/project, not ${JSON.stringify(A.root)}`)
const ROOT_LINE = `Repository root: ${ROOT}. Work only inside this repository: every repository-relative path below is under ${ROOT}. Use absolute paths and git -C "${ROOT}", and never cd, except in a Bash subshell for a command that must run from the root: ( cd "${ROOT}" && <command> ).`
const sameRoot = p => slashed(p).toLowerCase() === ROOT.toLowerCase()
const SKILL = '$USERPROFILE/.claude/skills/rb-phase-workflow'
const PS = 'powershell -NoProfile -ExecutionPolicy Bypass -File'
const CONFIG_PATH = (A.config || '.claude/rb-phase-workflow.json').replace(/\\/g, '/')
const DRY = A.dryRun === true
const RECORD_ONLY = A.recordOnly === true
const ONLY_TASK = typeof A.onlyTask === 'number' && A.onlyTask > 0 ? A.onlyTask : 0
const MAX_ROUNDS = A.maxRounds || (ONLY_TASK ? 1 : KIND === 'plan' ? 6 : 4)
const list = xs => (xs && xs.length ? xs.join(', ') : '(none)')
// A list argument of the harness, left out when the list is empty: PowerShell drops an empty ""
// argument, so the flag before it takes the next flag as its value or fails with "Missing an argument
// for parameter" (1.0.5). The harness treats an absent list as none.
const listArg = (name, xs) => (xs && xs.length ? ` -${name} "${xs.join(',')}"` : '')
// Every agent label ends with the model and the effort the call runs on, so the /workflows view shows
// both (owner request 2026-09-23). Code that reads a label reads the part before " · ".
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
// The Codex account switch goes through the skill's helper, never a copy of auth files: the helper
// saves the live login's refreshed tokens first and prints no token.
const USAGE_LIMIT = `Exit 5 means Codex's usage limit is reached on every login stored on this machine: the harness already switched to the other stored login with the skill's helper (codex-account.ps1 -Other) and retried once, and nothing was recorded. Return verdict NONE, exit 5, accountSwitched true when the console printed "switched the login to", and note "Codex usage limit on every stored login; relaunch with the same arguments after the usage window resets". Never switch, copy or edit a Codex auth file yourself and never run the command a second time. On exit 4 return verdict NONE with the console's last lines in note. On exit 0 or 3, return accountSwitched true when the console printed "switched the login to", otherwise false.`
const rows = fs => (fs.length ? fs.map(f => `- ${f.id} [${f.severity}] ${f.location}: ${f.summary}`).join('\n') : '(none)')
const recordSha = rec => {
  const sha = rec && (rec.commit === 'ALREADY_RECORDED' ? rec.head : rec.commit)
  return typeof sha === 'string' && /^[0-9a-f]{7,40}$/i.test(sha) ? sha : ''
}
// The record step's staging (1.0.7), as in rb-phase-execution: the script lists the round's review
// files, and the record agent runs these commands exactly as given: stage each listed path that
// exists, check the list for staged changes, commit the listed paths that exist, and last print what
// git still sees changed among them, which it returns as leftover and the script stops on. Until
// 1.0.7 the agent was told to stage the files "if they exist", which the execution record's agent
// skipped in two of three fixture dry runs. Single quotes keep every path and the message literal.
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
const leftoverOf = rec => (rec && typeof rec.leftover === 'string' ? rec.leftover.trim() : '')
const leftoverFiles = text => text.split(/\r?\n/).map(line => line.trim()).filter(Boolean).join(', ')
// A recorded round whose record left a listed file uncommitted: what the stop says (1.0.7).
const leftoverNote = (rec, recorded) => {
  const left = recorded ? leftoverOf(rec) : ''
  return left ? `the record ${recorded} left these listed review files uncommitted: ${leftoverFiles(left)}; commit them by their paths` : ''
}

// Compact shapes. Every agent returns one of these; nothing else reaches the launching session.
const CONFIG = {
  type: 'object',
  properties: {
    skillVersion: { type: 'string' },
    root: { type: 'string' },
    cwdRoot: { type: 'string' },
    product: { type: 'string' },
    spec: { type: 'string' },
    reviewsDir: { type: 'string' },
    specReviewsDir: { type: 'string' },
    exclude: { type: 'array', items: { type: 'string' } },
    staging: { type: 'string' },
    modelOpus: { type: 'string' },
    modelSonnet: { type: 'string' },
    codexModel: { type: 'string' },
    codexEffortSpec: { type: 'string' },
    codexEffortSpecRecheck: { type: 'string' },
    codexEffortPlan: { type: 'string' },
    missingKeys: { type: 'array', items: { type: 'string' } },
  },
  required: ['skillVersion', 'root', 'cwdRoot', 'product', 'spec', 'reviewsDir', 'specReviewsDir', 'exclude', 'staging', 'modelOpus', 'modelSonnet', 'codexModel', 'codexEffortSpec', 'codexEffortSpecRecheck', 'codexEffortPlan', 'missingKeys'],
}
// The rounds recorded in the review folder the script computed (1.0.6).
const ROUNDS = {
  type: 'object',
  properties: {
    lastRound: { type: 'integer' },
    lastVerdict: { type: 'string', enum: ['APPROVE', 'REVISE', 'NONE'] },
    lastResponseExists: { type: 'boolean' },
  },
  required: ['lastRound', 'lastVerdict', 'lastResponseExists'],
}
const FINDING = {
  type: 'object',
  properties: {
    id: { type: 'string' }, severity: { type: 'string', enum: ['P1', 'P2', 'P3'] },
    location: { type: 'string' }, summary: { type: 'string', description: 'the finding, its evidence and the suggested fix, at most three sentences' },
  },
  required: ['id', 'severity', 'location', 'summary'],
}
const GATE = {
  type: 'object',
  properties: {
    exit: { type: 'integer' },
    verdict: { type: 'string', enum: ['APPROVE', 'REVISE', 'NONE', 'DRYRUN'] },
    findings: { type: 'array', items: FINDING },
    questions: { type: 'array', items: { type: 'string' } },
    accountSwitched: { type: 'boolean' },
    note: { type: 'string' },
  },
  required: ['exit', 'verdict', 'findings', 'questions', 'accountSwitched', 'note'],
}
const VERDICTS = {
  type: 'object',
  properties: {
    verdicts: { type: 'array', items: { type: 'object', properties: {
      id: { type: 'string' }, confirmed: { type: 'boolean' }, needsOwner: { type: 'boolean' },
      evidence: { type: 'string', description: 'the file:line evidence, and for a declined id the reason the fixer writes into the response row' },
    }, required: ['id', 'confirmed', 'needsOwner', 'evidence'] } },
  },
  required: ['verdicts'],
}
const FIX = {
  type: 'object',
  properties: {
    commits: { type: 'array', items: { type: 'string' } },
    blockers: { type: 'array', items: { type: 'string' } },
    rows: { type: 'array', items: { type: 'object', properties: {
      id: { type: 'string' }, disposition: { type: 'string', enum: ['fixed', 'declined', 'question'] }, detail: { type: 'string' },
    }, required: ['id', 'disposition', 'detail'] } },
    summary: { type: 'string', description: 'at most 80 words' },
    // What the fixer's last command printed: the files of its recording commits still uncommitted (1.0.7).
    leftover: { type: 'string' },
  },
  required: ['commits', 'rows', 'summary', 'leftover'],
}
// leftover: what the record's last command printed, the listed review files still uncommitted (1.0.7).
const RECORD = {
  type: 'object',
  properties: { commit: { type: 'string' }, head: { type: 'string' }, leftover: { type: 'string' } },
  required: ['commit', 'head', 'leftover'],
}

// The config scout is the first agent: the script reads no file itself.
phase('Config')
const cfg = await agent(`${ROOT_LINE}
You are the config scout for the rb-review-loop workflow. Read-only; do not edit anything.
0. Your FIRST tool call, before any other command and before any cd, is one Bash call running exactly \`git rev-parse --show-toplevel\`, with no cd and no -C: you start in the launching session's directory, and this call is how the workflow learns where that is. Return its output, unchanged, as cwdRoot, whatever repository it names: when it differs from the root, that difference is exactly what the workflow reports, so never blank it. cwdRoot is an empty string only when that call fails because the directory is in no git repository. Then run git -C "${ROOT}" rev-parse --show-toplevel and return its output, unchanged, as root, or an empty string when it fails.
1. Read ${CONFIG_PATH} (JSON) from the repository root. Return product, spec, exclude, staging = commit.staging, reviewsDir = reviews_dir and specReviewsDir = spec_reviews_dir (each exactly as the config holds it), and from the optional models block modelOpus = models.opus and modelSonnet = models.sonnet, each an empty string when absent. Return codexModel = codex.model, codexEffortSpec = codex.effort.spec, codexEffortSpecRecheck = codex.effort.spec_recheck and codexEffortPlan = codex.effort.plan, each an empty string when absent. Return skillVersion = the single line of ${SKILL}/VERSION.
2. missingKeys: the required keys this config lacks, dotted, for example "commit.staging". Required: skill_version, product, description, owner_notes, spec, plans_dir, reviews_dir, spec_reviews_dir, consults_dir, handoffs_dir, results, phase_pattern, verification_commands, suite_shape, python_root, python_allow, python, exclude, text_rules, commit.staging, codex.model, codex.effort.spec, codex.effort.spec_recheck, codex.effort.plan, codex.effort.task, codex.effort.branch, codex.windows_sandbox, codex.auth_accounts. Return an empty list when none is missing. Do not report checks or models.
Every path you return is repository-relative with forward slashes.`,
  { label: tagged('scout:config', 'sonnet', 'low'), schema: CONFIG, model: 'sonnet', effort: 'low' })
// The pinned root must be a repository's top level; a mistyped or nested path stops here, before any work.
if (cfg && !sameRoot(cfg.root)) return { kind: KIND, document: PATH_ARG, phase: A.phase || PATH_ARG, rounds: [], final: 'NEEDS_OWNER', stoppedAt: `args.root ${ROOT} is not the top level of a git repository (git -C names ${cfg.root || 'nothing'})`, dryRun: DRY, skillVersion: cfg.skillVersion }
if (!cfg || cfg.missingKeys.length) return { kind: KIND, document: PATH_ARG, phase: A.phase || PATH_ARG, rounds: [], final: 'NEEDS_OWNER', stoppedAt: cfg ? `${CONFIG_PATH} is missing required keys: ${cfg.missingKeys.join(', ')}` : 'the config scout returned nothing', dryRun: DRY, skillVersion: cfg ? cfg.skillVersion : '' }

// The models block (DESIGN.md section 3): the model each Claude tier runs on, the alias when absent.
// Every agent after the config scout goes through ask(), so a new model is a config edit.
const MODEL = { opus: cfg.modelOpus || 'opus', sonnet: cfg.modelSonnet || 'sonnet' }
// ask() also tags the label and keeps the first token of every returned commit. The gate's row names
// the model that reviews, not the sonnet agent that drives the call: opts.shows is that "<model>
// <effort>" and takes the place of the agent's own (1.0.5).
const ask = async (prompt, opts) => {
  const { shows, ...rest } = opts
  const model = MODEL[rest.model] || rest.model
  // Every prompt starts with the pinned root and the rule to stay inside it (1.0.6).
  return shaOnly(await agent(`${ROOT_LINE}\n${prompt}`, { ...rest, model, label: shows ? `${rest.label} · ${shows}` : tagged(rest.label, model, rest.effort) }))
}

const DOC = (KIND === 'spec' ? PATH_ARG || cfg.spec : PATH_ARG).replace(/\\/g, '/')
const SPEC = (A.spec || cfg.spec).replace(/\\/g, '/')
// The review folder and the stem are computed here, from the config's raw values and the document's
// path, as the harness computes its own output folder; no agent composes them (1.0.6). The Task 18
// plan review's config scout once wrote the folder with a stray suffix, counted no rounds there, and
// its round 1 overwrote the recorded plan-round-1.md. DOC_NAME drops the file name's last extension
// whatever its case, as the harness's GetFileNameWithoutExtension does (docs/Design.MD gives Design).
const trimDir = d => String(d || '').replace(/\\/g, '/').replace(/\/+$/, '')
const DOC_NAME = DOC.split('/').pop().replace(/\.[^.]*$/, '')
const REVIEW_DIR = KIND === 'spec' ? trimDir(cfg.specReviewsDir) : `${trimDir(cfg.reviewsDir)}/${DOC_NAME}`
const STEM_BASE = KIND === 'spec' ? DOC_NAME : 'plan'
const PHASE_NAME = A.phase || DOC_NAME
const EXCLUDE = A.exclude || cfg.exclude.concat([DOC, REVIEW_DIR])
// -Spec only when this run reviews a document other than the config's spec; the harness resolves the
// default itself, so the plain case is the command the protocol documents.
const SPEC_ARG = KIND === 'spec' ? (DOC === cfg.spec ? '' : ` -Spec ${DOC}`) : (SPEC === cfg.spec ? '' : ` -Spec ${SPEC}`)
// The rounds already recorded, counted in that folder and nowhere else (1.0.6).
const LAST = await ask(`You are the rounds scout for the rb-review-loop workflow. Read-only; do not edit anything. The review folder is ${REVIEW_DIR} and the stem is ${STEM_BASE}; use both exactly as written here and look in no other folder.
lastRound: the highest N for which ${REVIEW_DIR}/${STEM_BASE}-round-N.md exists; 0 when the folder is absent or holds no such file. lastVerdict: the single word on the line under the heading "## Verdict" in ${REVIEW_DIR}/${STEM_BASE}-round-<lastRound>.md, one of APPROVE or REVISE; NONE when lastRound is 0 or that file carries no verdict word. lastResponseExists: whether ${REVIEW_DIR}/${STEM_BASE}-round-<lastRound>-response.md exists; false when lastRound is 0.`,
  { label: 'scout:rounds', schema: ROUNDS, model: 'sonnet', effort: 'low' })
if (!LAST) return { kind: KIND, document: DOC, phase: PHASE_NAME, rounds: [], final: 'NEEDS_OWNER', stoppedAt: 'the rounds scout returned nothing', dryRun: DRY, skillVersion: cfg.skillVersion }
// The document-review dry run (DESIGN.md section 11) builds a prompt and writes nothing; the
// execution fixture dry run in section 7 still commits and records; this loop rebuilds the last round (1 when
// none is recorded): the next round's prompt needs the previous round's response file, which only a
// live round produces.
const DRY_ROUND = LAST.lastRound > 0 ? LAST.lastRound : 1
log(`${KIND} review of ${DOC} as ${PHASE_NAME}: ${LAST.lastRound} rounds recorded in ${REVIEW_DIR} (last ${LAST.lastVerdict}), skill ${cfg.skillVersion}${DRY ? ', dry run' : ''}${ONLY_TASK ? `, only task ${ONLY_TASK}` : ''}`)
if (!sameRoot(cfg.cwdRoot)) log(`the launching session is ${cfg.cwdRoot ? 'in ' + cfg.cwdRoot : 'outside any git repository'}, not in ${ROOT}; every agent works in ${ROOT}`)

phase('Rounds')
const rounds = []
let final = 'MAX_ROUNDS'
let stoppedAt = null
let round = LAST.lastRound + 1
let prevRound = LAST.lastRound
let prevResponse = LAST.lastResponseExists

for (let i = 0; i < MAX_ROUNDS; i++) {
  const gateRound = DRY ? DRY_ROUND : round
  const stem = `${STEM_BASE}-round-${gateRound}`
  const prevStem = `${STEM_BASE}-round-${prevRound}`
  const mode = KIND === 'spec' ? `-SpecReview -Round ${gateRound}` : `-Plan ${DOC} -Round ${gateRound}`
  const cmd = `${PS} "${SKILL}/scripts/codex-review.ps1" -Root "${ROOT}" -Config "${CONFIG_PATH}" ${mode}${SPEC_ARG}${listArg('Exclude', EXCLUDE)}${DRY ? ' -DryRun' : ''}${ONLY_TASK ? ` -Focus "Only Task ${ONLY_TASK} changed since the previous round; confine findings to it and to what produces or consumes what it touches."` : ''}`

  const gatePrompt = DRY
    ? `Run the Codex ${KIND} review gate for ${PHASE_NAME} in dry-run mode and return its result. Do not edit anything and do not commit anything.
The harness builds the prompt for round ${gateRound}, prints one console line with the prompt size and the fallbacks, writes no file and exits 0 without calling Codex.
Run this command once from the repository root with the Bash tool in the FOREGROUND; it returns within a minute:
${cmd}
Return exit = the command's exit code, verdict "DRYRUN", an empty findings list, an empty questions list, accountSwitched false, and the harness's console line in note. If the exit code is not 0, return verdict NONE and put the console's last lines in note.`
    : `Run the Codex ${KIND} review gate for ${PHASE_NAME}, round ${gateRound}, and return its result. Do not edit the reviewed document and do not fix anything.
Guard, before running anything: if ${REVIEW_DIR}/${stem}.sha already exists, this round was recorded by an earlier run; do not run Codex, return verdict NONE with note "round ${gateRound} already recorded" and exit -1.${gateRound > 1 && !prevResponse ? `
Previous response, before running the command: the harness refuses a round whose previous response file is missing, and round ${prevRound} left none. Read the word under the heading "## Verdict" in ${REVIEW_DIR}/${prevStem}.md. When it is APPROVE, write ${REVIEW_DIR}/${prevStem}-response.md with three lines, "| Id | Disposition | Detail |", "|---|---|---|" and "| (none) | n/a | Round ${prevRound} was APPROVE: no findings to answer. |", do not commit it (the record step stages it), and go on. When it is anything else, return verdict NONE with note "round ${prevRound} left no response file" and exit -1.` : ''}
Command, from the repository root. Run it with the Bash tool in the background so its output goes to a log file with the exit code appended (for example: "(... ; echo EXIT=$?) > <scratchpad>/codex-${stem}.log 2>&1"), then wait for it with a FOREGROUND Bash until-loop that greps the log for ^EXIT= (timeout 600000); if that loop times out, run the same wait loop again, as many times as needed. Never use the Monitor tool for this wait, never end your turn while the exit code is unknown, and never start the command a second time while the first is still running. A review takes 5 to 40 minutes.
The command:
${cmd}
Exit 0 is APPROVE, 3 is REVISE, 4 means nothing was recorded. ${USAGE_LIMIT}
Then read ${REVIEW_DIR}/${stem}.md and return every row of its Findings table as one finding each (id, severity, location, and a summary of at most three sentences carrying the finding, its evidence and its suggested fix) and every bullet under "## Questions for the implementer". Put the verdict word of that file in verdict and the console's last line in note.`

  // The effort the harness runs this round at: the plan effort, or for a spec its first-round effort in
  // round 1 and its recheck effort after it (scripts/codex-review.ps1).
  const gateEffort = KIND === 'plan' ? cfg.codexEffortPlan : (gateRound >= 2 ? cfg.codexEffortSpecRecheck : cfg.codexEffortSpec)
  const gate = await ask(gatePrompt, { label: `gate:r${gateRound}`, schema: GATE, model: 'sonnet', effort: 'low', shows: `${cfg.codexModel || 'codex'} ${gateEffort}` })
  if (!gate || !['APPROVE', 'REVISE', 'DRYRUN'].includes(gate.verdict) || (gate.verdict === 'REVISE' ? ![0, 3].includes(gate.exit) : gate.exit !== 0) || (DRY ? gate.verdict !== 'DRYRUN' : gate.verdict === 'DRYRUN')) {
    stoppedAt = gate ? gate.note : 'the gate agent returned nothing'
    rounds.push({ round: gateRound, verdict: 'NONE', findings: 0, fixed: [], declined: [], needsOwner: [], commits: [] })
    final = 'NEEDS_OWNER'
    log(`round ${gateRound}: nothing recorded (${stoppedAt}); only the launching session can decide what happens next`)
    break
  }
  if (gate.accountSwitched) log(`round ${gateRound}: the Codex account was switched`)
  log(`round ${gateRound}: ${gate.verdict}, ${gate.findings.length} findings`)

  if (gate.verdict === 'DRYRUN') {
    rounds.push({ round: gateRound, verdict: 'DRYRUN', findings: 0, fixed: [], declined: [], needsOwner: [], commits: [] })
    final = 'APPROVE'
    break
  }

  const recordRun = recordCommands([`${REVIEW_DIR}/${stem}.md`, `${REVIEW_DIR}/${stem}.sha`, `${REVIEW_DIR}/${prevStem}-response.md`, `${REVIEW_DIR}/usage.csv`], `Record the Codex ${KIND} review of ${PHASE_NAME}: round ${gateRound} ${gate.verdict}`)
  const recordPrompt = `Record the Codex ${KIND} review of ${PHASE_NAME}, round ${gateRound}. From the repository root:
0. Guard: if \`git log -1 --pretty=%s\` is already "Record the Codex ${KIND} review of ${PHASE_NAME}: round ${gateRound} ${gate.verdict}", do not stage or commit anything; return commit "ALREADY_RECORDED" and the current head.
1. Stage with this one command, run with the Bash tool exactly as given; it stages every review file of this round that exists, and nothing else, the project's staging rule (${cfg.staging}) applied to that list:
${recordRun.stage}
Its list is every file this record may commit. Do not stage any other path, and leave every other change in the tree alone.
2. Then run this check exactly as given:
${recordRun.staged}
Exit 0 means none of the listed files has a staged change: do not commit; return commit "NOTHING_TO_RECORD" and the current head. Exit 1 means review changes are staged; any other exit is a failure.
3. Commit with this one command, run exactly as given; it commits the listed files that exist with the message "Record the Codex ${KIND} review of ${PHASE_NAME}: round ${gateRound} ${gate.verdict}" and nothing else of the index. Never amend and never push.
${recordRun.commit}
4. Last, in every case (after the guard and after a failure too), run this command exactly as given and return everything it prints as leftover, an empty string when it prints nothing:
${recordRun.leftover}
A listed file it prints is still uncommitted, and the workflow stops on it; never stage, commit or delete anything to quiet it.
Check every write, staging and commit operation; on failure return an empty commit and the current head, preserve the review files, and stop; never return an old HEAD as a successful new commit.
Return the commit sha, the new head and leftover.`

  if (gate.verdict === 'APPROVE') {
    const rec = await ask(recordPrompt, { label: `record:r${gateRound}`, schema: RECORD, model: 'sonnet', effort: 'low' })
    const recorded = recordSha(rec)
    rounds.push({ round: gateRound, verdict: 'APPROVE', findings: 0, fixed: [], declined: [], needsOwner: [], commits: recorded ? [recorded] : [] })
    final = 'APPROVE'
    const left = leftoverNote(rec, recorded)
    if (!recorded) {
      stoppedAt = `round ${gateRound} was APPROVE but nothing was recorded (${rec ? rec.commit : 'the record agent returned nothing'})`
      final = 'NEEDS_OWNER'
    } else if (left) {
      stoppedAt = `round ${gateRound} was APPROVE, but ${left}`
      final = 'NEEDS_OWNER'
    }
    log(stoppedAt || `round ${gateRound}: APPROVE recorded as ${recorded}`)
    break
  }

  if (RECORD_ONLY) {
    const rec = await ask(recordPrompt, { label: `record:r${gateRound}`, schema: RECORD, model: 'sonnet', effort: 'low' })
    const recorded = recordSha(rec)
    rounds.push({ round: gateRound, verdict: 'REVISE', findings: gate.findings.length, fixed: [], declined: [], needsOwner: [], commits: recorded ? [recorded] : [] })
    final = 'NEEDS_OWNER'
    const left = leftoverNote(rec, recorded)
    stoppedAt = `recordOnly: round ${gateRound} was REVISE; the document was not edited${recorded ? '' : '; the record failed'}${left ? '; ' + left : ''}`
    break
  }

  const verify = await ask(`You are the verifier of Codex's round ${gateRound} findings for the ${KIND} ${DOC} (${PHASE_NAME}). Read-only; do not edit anything.
For every finding, read the part of the document it names and whatever it cites (a spec section, a plan task, a source file) and decide whether it is real: confirmed when the document says what the finding says it says and the consequence follows; not confirmed when the finding misreads the document, the point is already covered elsewhere in it, or the concern is outside the document's stated scope. Give the file:line evidence for each verdict in one or two sentences; the evidence of a not-confirmed id is the reason the fixer writes into the response row, so make it read as a reason.
needsOwner is true for a finding whose fix is a decision only the owner can make (a design call, money, art, the phase's scope) and false otherwise; a needsOwner id is never fixed and ends the loop after this round.${KIND === 'plan' ? ` The document is an implementation plan: judge each finding against the plan text and the spec ${SPEC}, never against code that does not exist yet.` : ' The document is a design spec: judge each finding against the spec itself, its decisions section and its internal consistency.'}${ONLY_TASK ? ` Only Task ${ONLY_TASK} was changed since the last round; a finding that names any other task is not confirmed, with the reason "outside the re-reviewed task".` : ''}
Findings:
${rows(gate.findings)}
Questions Codex asked (treat each as a finding id of its own only when it names one; otherwise ignore them here): ${list(gate.questions)}`,
    // The verifier and the fixer run on opus at medium (owner decision 2026-09-23, 1.0.6).
    { label: `verify:r${gateRound}`, schema: VERDICTS, model: 'opus', effort: 'medium' })
  if (!verify || gate.findings.some(f => !verify.verdicts.some(v => v.id === f.id))) {
    const rec = await ask(recordPrompt, { label: `record:r${gateRound}`, schema: RECORD, model: 'sonnet', effort: 'low' })
    const recorded = recordSha(rec)
    rounds.push({ round: gateRound, verdict: gate.verdict, findings: gate.findings.length, fixed: [], declined: [], needsOwner: [], commits: recorded ? [recorded] : [] })
    const left = leftoverNote(rec, recorded)
    stoppedAt = `the verifier of round ${gateRound} returned no result or omitted a finding; ${recorded ? 'the review is recorded' : 'the review record failed'} and the document was not edited${left ? '; ' + left : ''}`
    final = 'NEEDS_OWNER'
    break
  }
  const verdicts = verify.verdicts
  const vOf = id => verdicts.find(v => v.id === id)
  const owner = gate.findings.filter(f => vOf(f.id).needsOwner)
  const confirmed = gate.findings.filter(f => vOf(f.id).confirmed && !vOf(f.id).needsOwner)
  const declined = gate.findings.filter(f => !vOf(f.id).confirmed && !vOf(f.id).needsOwner)
  log(`round ${gateRound}: ${confirmed.length} confirmed, ${declined.length} declined, ${owner.length} for the owner`)

  const responseFile = `${REVIEW_DIR}/${stem}-response.md`
  // The fixer's recording commits, a (the review) and c (the response), stage lists the script computes,
  // as the record step does, and its last command prints what git still sees changed among both lists
  // (1.0.7, Codex review of efca5fe..2dc85c5). Commit b edits the document and is not a record.
  const reviewFiles = [`${REVIEW_DIR}/${stem}.md`, `${REVIEW_DIR}/${stem}.sha`, `${REVIEW_DIR}/${prevStem}-response.md`, `${REVIEW_DIR}/usage.csv`]
  const fixRecordA = recordCommands(reviewFiles, `Record the Codex ${KIND} review of ${PHASE_NAME}: round ${gateRound} ${gate.verdict}`)
  const fixRecordC = recordCommands([responseFile], `Record the response to the ${PHASE_NAME} ${KIND} review round ${gateRound}`)
  const fixLeftover = recordCommands(reviewFiles.concat([responseFile]), '').leftover
  const fix = await ask(`You are the fixer for the Codex ${KIND} review of ${PHASE_NAME}, round ${gateRound}. The document is ${DOC}. Read the parts of the document the findings name and the files they cite, with enough context to correct them; never read the whole repository. The fix for a ${KIND} finding is an edit to ${DOC}, never a change to code.${ONLY_TASK ? ` Only Task ${ONLY_TASK} of the plan may be edited in this round; a confirmed finding outside that task becomes a declined row with the reason "outside the re-reviewed task".` : ''}
Confirmed findings, fix each in the document:
${rows(confirmed)}
Declined findings, do not change the document for them and carry them into the response rows as declined with the reason given here:
${declined.length ? declined.map(f => `- ${f.id}: ${vOf(f.id).evidence}`).join('\n') : '(none)'}
Findings that need the owner, do not change the document for them and carry them into the response rows as question rows with the question they raise:
${owner.length ? owner.map(f => `- ${f.id}: ${f.summary} Verifier: ${vOf(f.id).evidence}`).join('\n') : '(none)'}
Then:
1. Prepare the rows for ${responseFile}: a markdown table with columns Id, Disposition, Detail; one row per finding id of this round, in order; a fixed row names what changed in the document, a declined row carries the reason above, a question row carries the question for the owner; write ${responseFile}.part only after commits a and b (when needed) succeed and atomically rename it to ${responseFile} only after every row is present, replacing any incomplete response.
2. Make commits a and c always, and commit b only when your edits changed ${DOC}; when no confirmed finding produced an edit, skip b and say so in the summary. Keep this order. Never amend and never push.
   a. Record the review. Stage with this one command, run with the Bash tool exactly as given; it stages every review file of this round that exists, and nothing else, the project's staging rule (${cfg.staging}) applied to that list:
${fixRecordA.stage}
Then commit with this one command, run exactly as given; it commits the listed files that exist with the message "Record the Codex ${KIND} review of ${PHASE_NAME}: round ${gateRound} ${gate.verdict}" and nothing else of the index:
${fixRecordA.commit}
   b. "${PHASE_NAME} ${KIND}: answer the Codex ${KIND} review round ${gateRound}", staging ${DOC} and nothing else, with the project's staging rule (${cfg.staging}).
   c. Record the response. Stage with this one command, run exactly as given:
${fixRecordC.stage}
Then commit with this one command, run exactly as given; it commits the response with the message "Record the response to the ${PHASE_NAME} ${KIND} review round ${gateRound}" and nothing else of the index:
${fixRecordC.commit}
   The lists in a and c are every review file these commits may record. Do not stage any other path for them, and leave every other change in the tree alone.
3. Last, in every case (after a failure too), run this command exactly as given and return everything it prints as leftover, an empty string when it prints nothing:
${fixLeftover}
A listed file it prints is still uncommitted, and the workflow stops on it; never stage, commit or delete anything to quiet it.
Check every write, staging and commit operation; on failure return the shas you did make, write no completed response file, and say what failed in the summary and blockers, even after partial commits. If staging or committing c fails, remove the uncommitted completed response so a later launch cannot treat it as answered.
Return the shape only: the commit shas you made, in order (two when there was no document edit), one row per finding id, blockers (empty only on success), a summary of at most 80 words, and leftover.`,
    { label: `fix:r${gateRound}`, schema: FIX, model: 'opus', effort: 'medium' })

  if (!fix || (fix.blockers && fix.blockers.length) || fix.commits.length < 2 || fix.commits.some(c => !/^[0-9a-f]{7,40}$/i.test(c)) || gate.findings.some(f => fix.rows.filter(r => r.id === f.id).length !== 1) || fix.rows.some(r => !gate.findings.some(f => f.id === r.id)) || (fix.rows.some(r => r.disposition === 'fixed') && fix.commits.length < 3)) {
    const fixLeft = leftoverOf(fix)
    stoppedAt = `round ${gateRound} is unfixed and possibly unrecorded: ${fix ? fix.summary : 'the fixer returned nothing'}${fixLeft ? `; these listed review files are still uncommitted: ${leftoverFiles(fixLeft)}` : ''}`
    final = 'NEEDS_OWNER'
    rounds.push({ round: gateRound, verdict: gate.verdict, findings: gate.findings.length, fixed: [], declined: [], needsOwner: [], commits: fix && Array.isArray(fix.commits) ? fix.commits.filter(c => /^[0-9a-f]{7,40}$/i.test(c)) : [] })
    break
  }
  const fixedIds = fix.rows.filter(r => r.disposition === 'fixed').map(r => r.id)
  rounds.push({
    round: gateRound,
    verdict: gate.verdict,
    findings: gate.findings.length,
    fixed: fixedIds,
    declined: fix.rows.filter(r => r.disposition === 'declined').map(r => r.id),
    needsOwner: fix.rows.filter(r => r.disposition === 'question').map(r => r.id),
    commits: fix.commits,
  })
  const ownerIds = [...new Set([...owner.map(f => f.id), ...fix.rows.filter(r => r.disposition === 'question').map(r => r.id)])]
  // A listed review file the fixer's records left behind stops the loop before another gate: the next
  // round's lists no longer carry it (1.0.7).
  const fixLeft = leftoverOf(fix)
  if (fixLeft) {
    stoppedAt = `round ${gateRound} was answered in ${fix.commits.join(', ')}, but these listed review files are still uncommitted: ${leftoverFiles(fixLeft)}; commit them by their paths${ownerIds.length ? `; the round also carries findings only the owner can settle: ${list(ownerIds)}` : ''}`
    final = 'NEEDS_OWNER'
    log(stoppedAt)
    break
  }
  if (ownerIds.length) {
    stoppedAt = `round ${gateRound} carries findings only the owner can settle: ${list(ownerIds)}`
    final = 'NEEDS_OWNER'
    log(stoppedAt)
    break
  }
  if (ONLY_TASK) { log(`round ${gateRound}: the single re-review round for task ${ONLY_TASK} is done`); break }
  prevRound = round
  prevResponse = true
  round += 1
}

return {
  kind: KIND,
  document: DOC,
  phase: PHASE_NAME,
  rounds,
  final,
  stoppedAt,
  dryRun: DRY,
  skillVersion: cfg.skillVersion,
}
