const fs = require('fs'), vm = require('vm'), path = require('path'), assert = require('assert/strict')
const workflowPath = path.resolve(__dirname, '../../../workflows/rb-phase-execution.js')
const source = fs.readFileSync(workflowPath, 'utf8').replace('export const meta', 'const meta')
const script = new vm.Script('(async () => {\n' + source + '\n})()', { filename: workflowPath })
const sha = 'abcdef1234567890', base = '1234567', root = 'C:/work/fixture'
const suite = { gutTests: 0, gutScripts: 0, gutFailing: 0, forgePassed: 0, forgeSkipped: 0, toolsPassed: 0, forgeHalf: 'not-run' }
const findings = ['F1', 'F2'].map(id => ({ id, severity: 'P2', location: 'notes/one.txt:1', finding: 'Wrong word', evidence: 'Fixture evidence', fix: 'Correct the word' }))
const cfg = { skillVersion: '1.0.0', product: 'Fixture', description: 'Two notes', spec: 'docs/spec.md', reviewsDir: 'docs/reviews/impl', verificationCommands: ['exit 0'], suiteShape: 'Every count is zero', pythonRoot: '', pythonAllow: [], exclude: [], textRules: [], staging: 'explicit paths', randomnessRoot: '', randomnessAllowed: [], simTypeRoots: [], root, cwdRoot: root, missingKeys: [] }
const task = n => ({ n, title: n === 1 ? 'Write the first note' : 'Write the second note', lineStart: 10, lineEnd: 20, suggestedModel: 'sonnet', suggestedEffort: 'medium' })
const plan = { tasks: [task(1), task(2)], sharedStart: 1, sharedEnd: 9, doneTasks: [], doneRoles: [], head: base, phaseBase: base, stages: [] }
const copy = value => JSON.parse(JSON.stringify(value))
const stage = name => ({ task: 1, stage: name, base, head: sha, model: 'sonnet', effort: 'medium', roles: 'normal', session: '' })
let passed = 0

// Only the source is read. Agents, journals, checkpoints, commits and review files are in-memory mocks.
async function run(options = {}) {
  const calls = [], logs = [], groups = [], counts = {}, responses = {}, stages = {}
  const args = { plan: 'docs/plans/2026-09-22-fixture-two-notes.md', phase: 'fixture', dryRun: true, root, ...options.args }
  let injected = false
  const result = await script.runInNewContext({
    args: Object.hasOwn(options, 'rawArgs') ? options.rawArgs : options.stringArgs ? JSON.stringify(args) : args,
    log: line => logs.push(line), phase: title => groups.push(title),
    parallel: thunks => Promise.all(thunks.map(thunk => thunk())),
    async agent(prompt, opts) {
      // A label is '<name>[ (N findings)] · <model> <effort>'; the mock routes on the name. A task's
      // labels carry no task number since 1.0.5, its group title 'Task N · <subject> · <percent>%'
      // does, so the journal keys a task's call '<NN> <name>', for example '01 implement'.
      const name = opts.label.split(' · ')[0].split(' (')[0]
      const group = /^Task (\d+) · /.exec(opts.phase || '')
      const label = group ? `${group[1].padStart(2, '0')} ${name}` : name
      calls.push({ label, name, prompt, ...opts, fullLabel: opts.label })
      calls[calls.length - 1].label = label
      const occurrence = counts[label] = (counts[label] || 0) + 1
      let value
      if (label === 'scout:config') value = { ...copy(cfg), codexModel: 'gpt-6-astra', codexSolModel: 'gpt-6-sol', codexEffortImplement: 'medium', codexEffortTask: 'high', codexEffortBranch: 'xhigh', codexWindowsSandbox: 'unelevated', ...options.config }
      else if (label === 'scout:plan') value = { ...copy(plan), stopDeleted: !!options.staleStop, ...copy(options.plan || {}) }
      else if (name === 'dispatch') value = { base, foreignCommits: [], model: 'sonnet', effort: 'medium', reason: 'Fixture', filesToRead: [], specSections: [] }
      else if (name.startsWith('checkpoint:')) {
        value = { stop: options.stop === label, head: sha }
        stages[label.split(' ')[0]] = name.split(':')[1]
      } else if (name === 'implement') value = { commits: [sha], suite: copy(suite), deviations: [], filesOutsideList: [], blockers: [], summary: 'Implemented' }
      else if (name === 'profile' || name === 'profile:recheck') value = { verdict: options.profile && name === 'profile' ? 'FAIL' : 'PASS', failures: options.profile && name === 'profile' ? ['Wrong line ending'] : [], warnings: [] }
      else if (name.startsWith('review:')) value = { findings: options.internal && name === 'review:spec' ? [findings[0]] : [] }
      else if (/^(codex:|branch:r\d)/.test(name)) {
        const branch = name.startsWith('branch:')
        const revise = branch ? options.branchRevise : options.revise
        value = { exit: revise ? 3 : 0, verdict: revise ? 'REVISE' : args.dryRun ? 'DRYRUN' : 'APPROVE', findings: revise ? copy(findings) : [], questions: [], reviewFile: 'saved.md', accountSwitched: false, note: 'Fixture gate' }
      } else if (/^(verify:|branch:verify:)/.test(name)) value = { verdicts: findings.map(f => ({ id: f.id, confirmed: !options.decline, reason: 'Fixture reason', evidence: 'notes/one.txt:1' })), answers: [] }
      else if (/^(fix:|branch:fix:)/.test(name)) {
        const ids = [...new Set([...prompt.matchAll(/^- (\S+) \[P[123]\]/gm)].map(m => m[1]))]
        // A verifier-declined finding appears in its own section of the branch fixer prompt.
        for (const m of prompt.matchAll(/^- (\S+): declined,/gm)) if (!ids.includes(m[1])) ids.push(m[1])
        value = { commits: options.decline ? [] : [sha], rows: ids.map(id => ({ id, disposition: options.decline ? 'declined' : 'fixed', detail: options.decline ? 'Fixture reason' : sha })), suite: copy(suite), blockers: [], summary: 'Answered' }
        responses[label] = ids
      } else if (name === 'recover:open' || name.startsWith('branch:recover:')) value = { ids: options.recoverOpen ? ['F2'] : [] }
      else if (name === 'disagreements' || name === 'branch:disagreements') value = 'F2'
      else if (name === 'record') value = { commit: sha, head: sha, leftover: '' }
      else if (label === 'branch:seams') value = { sharedFiles: 1, interfaces: 0, deferred: 0, evidence: 0, unapproved: 0, complete: true }
      else if (label === 'branch:acceptance') value = { fails: [] }
      else if (label === 'branch:record') value = { commit: args.dryRun ? 'NOTHING_TO_RECORD' : sha, head: sha, leftover: '' }
      else assert.fail('Unexpected label ' + label)
      if (options.override) value = options.override(label, value, prompt, occurrence)
      if (options.fail === label && occurrence === (options.occurrence || 1)) {
        value = Object.hasOwn(options, 'failure') ? options.failure : null
        injected = true
      }
      return value
    },
  })
  return { result: copy(result), calls, labels: calls.map(c => c.label), logs, groups, injected, responses, stages }
}

async function test(name, body) {
  try { await body(); passed++ } catch (error) { error.message = name + ': ' + error.message; throw error }
}
async function fails(name, options) {
  await test(name, async () => {
    const r = await run(options)
    assert.ok(r.injected, 'failure label reached')
    assert.ok(r.result.stoppedAt, 'returned stopped state')
    const index = r.labels.lastIndexOf(options.fail)
    const later = r.labels.slice(index + 1)
    // The sibling internal review is already part of the same parallel barrier.
    assert.ok(later.every(label => options.fail.includes(' review:') && label.includes(' review:')), 'no downstream agents: ' + later)
    if (/^(\d{2} codex:|\d{2} verify:|01 fix:codex)/.test(options.fail)) {
      const failedTask = Number(options.fail.slice(0, 2))
      assert.ok(r.result.ran.find(row => row.task === failedTask).codex.length, 'failed task round retained')
      assert.ok(r.result.remaining.includes(failedTask))
    }
    if (/^branch:(verify|fix):/.test(options.fail)) {
      const row = r.result.branch.at(-1)
      assert.equal(row.round, Number(options.fail.at(-1)))
      assert.equal(row.verdict, 'REVISE')
      assert.equal(row.findings, 2)
      assert.equal(row.fixed, 0)
      assert.equal(row.declined, 0)
      assert.equal(row.note, r.result.stoppedAt.reason)
    }
  })
}

async function main() {
  // A task's labels in order, each keyed '<NN> <label>' by the mock (1.0.5).
  const expectedTask = n => ['dispatch', 'checkpoint:dispatched', 'implement', 'checkpoint:implemented', 'profile', 'review:spec', 'review:quality', 'checkpoint:reviewed', 'codex:r1', 'checkpoint:codex-r1', 'record'].map(label => `0${n} ${label}`)
  const happy = await run()
  await test('fixture dry run journal and table', () => {
    assert.deepEqual(happy.labels, ['scout:config', 'scout:plan', ...expectedTask(1), ...expectedTask(2), 'branch:seams', 'branch:r1', 'branch:record'])
    assert.equal(happy.result.stoppedAt, null)
    assert.equal(happy.result.skillVersion, '1.0.0')
    assert.equal(happy.result.phaseBase, base)
    assert.deepEqual(happy.result.ran.map(r => r.codex), [['r1 DRYRUN'], ['r1 DRYRUN']])
    assert.equal(happy.result.branchRecord.commit, 'NOTHING_TO_RECORD')
    assert.deepEqual(happy.result.remaining, [])
    assert.ok(happy.logs.includes('100% complete: 2 of 2 tasks done; the whole-branch review remains'))
    for (const n of [1, 2]) {
      // 1.0.5: a short group title, the task, its subject and the phase done; the rest in the log line.
      const group = `Task ${n} · ${task(n).title} · ${(n - 1) * 50}%`
      const taskCalls = happy.calls.filter(c => c.label.startsWith(`0${n} `))
      assert.equal(taskCalls.length, expectedTask(n).length)
      for (const call of taskCalls) assert.equal(call.phase, group)
      assert.ok(happy.logs.some(line => line.startsWith(`Task ${n} of 2: ${task(n).title}: 50% of the phase (weight none, equal shares), ${(n - 1) * 50}% done before it. `)), 'task ' + n + ' log line')
      const record = happy.calls.find(c => c.label === `0${n} record`).prompt
      assert.ok(record.includes('; skill 1.0.0 roles normal" (one line, no line breaks).'))
      assert.ok(!record.includes('; roles normal; skill 1.0.0"'))
    }
  })
  // Null injection for every label encountered in each distinct path, including both task numbers.
  for (const options of [{}, { revise: true, branchRevise: true, decline: true }, { profile: true, internal: true }, { plan: { stages: [stage('fixed-r2')] }, recoverOpen: true }, { branchRevise: true, override: (label, value) => /^branch:r\d/.test(label) ? { ...value, reused: true, findings: [] } : value }]) {
    const baseline = await run(options)
    assert.equal(baseline.result.stoppedAt, null)
    for (const label of new Set(baseline.labels)) await fails('null ' + label, { ...options, fail: label })
  }
  for (const field of ['blockers', 'suite']) {
    await fails('implementation ' + field, { fail: '01 implement', failure: { commits: [sha], suite: { ...suite, gutFailing: field === 'suite' ? 1 : 0 }, blockers: field === 'blockers' ? ['partial commit then failure'] : [] } })
  }
  for (const failure of [null, { verdict: 'FAIL', failures: ['still wrong'], warnings: [] }]) await fails('profile recheck failure', { profile: true, fail: '01 profile:recheck', failure })
  for (const label of ['01 codex:r1', 'branch:r1']) {
    for (const [verdict, exit, dryRun] of [['DRYRUN', 1, true], ['APPROVE', 2, true], ['REVISE', 9, true], ['DRYRUN', 0, false]]) {
      await fails('invalid gate ' + label + verdict + exit + dryRun, { args: { dryRun }, fail: label, failure: { verdict, exit, findings: [], note: 'Command failed' } })
    }
  }
  for (const label of ['01 verify:r1', 'branch:verify:r1']) {
    for (const verdicts of [undefined, [], [{ id: 'F1', confirmed: true }]]) await fails('incomplete verifier ' + label, { revise: true, branchRevise: true, fail: label, failure: { verdicts, answers: [] } })
  }
  const validFix = { commits: [sha], rows: findings.map(f => ({ id: f.id, disposition: 'fixed', detail: sha })), suite, blockers: [], summary: 'Partial' }
  const badFixes = [{ ...validFix, blockers: ['failed after commit'] }, { ...validFix, suite: { ...suite, gutFailing: 1 } }, { ...validFix, suite: null }, { ...validFix, rows: [validFix.rows[0]] }, { ...validFix, rows: [...validFix.rows, validFix.rows[0]] }, { ...validFix, commits: [] }, { ...validFix, commits: ['FAILED'] }, { ...validFix, rows: [...validFix.rows, { id: 'F3', disposition: 'fixed' }] }]
  for (const label of ['01 fix:codex-r1', 'branch:fix:r1']) for (const failure of badFixes) await fails('bad fixer ' + label, { revise: true, branchRevise: true, fail: label, failure })
  for (const label of ['01 disagreements', 'branch:disagreements']) await fails('failed disagreement write ' + label, { revise: true, branchRevise: true, decline: true, fail: label, failure: '' })
  for (const label of ['01 record', 'branch:record']) {
    for (const commit of [undefined, '', 'NOTHING_TO_RECORD', 'FAILED']) await fails('bad record ' + label + commit, { args: { dryRun: false }, fail: label, failure: { commit, head: sha } })
  }
  await fails('config missing keys', { fail: 'scout:config', failure: { ...cfg, missingKeys: ['commit.staging'] } })
  await test('attended task only skips branch', async () => {
    const r = await run({ args: { tasks: [1] } })
    assert.equal(r.result.stoppedAt, null)
    assert.deepEqual(r.result.branch, [])
    assert.equal(r.result.ran.length, 1)
  })
  await test('all done branch-only launch', async () => {
    const r = await run({ plan: { doneTasks: [1, 2], doneRoles: ['normal', 'normal'] } })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', 'branch:seams', 'branch:r1', 'branch:record'])
    assert.deepEqual(r.result.ran, [])
  })
  for (const doneRoles of [['normal', 'flipped'], ['unknown', 'normal'], []]) await test('branch writer guard ' + doneRoles, async () => {
    const r = await run({ plan: { doneTasks: [1, 2], doneRoles } })
    assert.ok(r.result.stoppedAt)
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan'])
  })
  await test('saved role guard wins over named override', async () => {
    const r = await run({ plan: { stages: [{ ...stage('reviewed'), roles: 'flipped' }] }, args: { startAtGate: { 1: { base } } } })
    assert.ok(r.result.stoppedAt)
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan'])
  })
  await test('STOP followed by automatic resume', async () => {
    const stop = await run({ stop: '01 checkpoint:reviewed' })
    assert.deepEqual(stop.result.stoppedAt, { task: 1, stage: 'reviewed' })
    assert.deepEqual(stop.result.ran, [])
    assert.deepEqual(stop.result.branch, [])
    assert.deepEqual(stop.result.remaining, [1, 2])
    assert.equal(stop.stages['01'], 'reviewed')
    assert.equal(stop.labels.at(-1), '01 checkpoint:reviewed')
    const resume = await run({ staleStop: true, plan: { stages: [stage('reviewed')] } })
    assert.deepEqual(resume.labels, ['scout:config', 'scout:plan', '01 checkpoint:reviewed', '01 codex:r1', '01 checkpoint:codex-r1', '01 record', ...expectedTask(2), 'branch:seams', 'branch:r1', 'branch:record'])
    assert.ok(resume.logs.some(s => s.includes('STOP file left by an earlier run was deleted')))
    assert.ok(resume.logs.some(s => s.includes('task 1 at reviewed')))
    assert.ok(resume.result.ran[0].notes[0].startsWith('entered at the Codex gate, round 1 after an interrupted run'))
  })
  for (const name of ['dispatched', 'implemented', 'reviewed', 'codex-r1', 'fixed-r1', 'codex-r2', 'fixed-r2']) await test('resume from ' + name, async () => {
    const r = await run({ plan: { stages: [stage(name)] } })
    assert.equal(r.result.stoppedAt, null)
    const order = ['dispatched', 'implemented', 'reviewed', 'codex-r1', 'fixed-r1', 'codex-r2', 'fixed-r2']
    for (const label of r.labels.filter(l => l.startsWith('01 checkpoint:'))) assert.ok(order.indexOf(label.split(':')[1]) >= order.indexOf(name))
    if (name !== 'dispatched') assert.ok(!r.labels.includes('01 implement'))
    if (name === 'fixed-r2') assert.ok(!r.labels.includes('01 codex:r1') && !r.labels.includes('01 codex:r2'))
  })
  await test('notes-file dispatch guard', async () => {
    const r = await run({ fail: '01 dispatch', failure: { base: 'STOP', reason: 'task-01-notes.md' } })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', '01 dispatch'])
    assert.ok(r.result.stoppedAt.reason.includes('never a re-dispatch'))
    assert.deepEqual(r.result.branch, [])
  })
  await test('pending working-tree progress retries record with stage retained', async () => {
    const r = await run({ plan: { stages: [stage('fixed-r2')], doneTasks: [], doneRoles: [] } })
    const scout = r.calls.find(c => c.label === 'scout:plan').prompt
    const record = r.calls.find(c => c.label === '01 record').prompt
    assert.ok(scout.includes('git show HEAD:'))
    assert.ok(scout.includes('A pending row in the working tree after a failed record does not complete the task or make its stage stale.'))
    assert.ok(record.includes("replaces that task's pending row before staging instead of appending a duplicate, preserving every other row"))
    assert.ok(r.labels.includes('01 recover:open'))
    assert.ok(!r.labels.includes('01 dispatch'))
    assert.equal(r.result.ran.length, 2)
  })
  for (const branch of [false, true]) await test('truncated round 2 response re-answered: ' + branch, async () => {
    const r = await run({
      args: { dryRun: false }, revise: !branch, branchRevise: branch, decline: true,
      ...(branch ? { plan: { doneTasks: [1, 2], doneRoles: ['normal', 'normal'] } } : { plan: { stages: [stage('codex-r2')] } }),
      override(label, value, prompt) {
        if (label === (branch ? 'branch:r1' : '01 codex:r1')) return { ...value, reused: true, findings: [], note: 'round already answered' }
        if (label === (branch ? 'branch:r2' : '01 codex:r2')) {
          assert.ok(prompt.includes('exactly one Disposition row for every id'))
          assert.ok(prompt.includes('response incomplete, round re-answered'))
          return { ...value, exit: 0, reused: true, findings: copy(findings), note: 'response incomplete, round re-answered' }
        }
        if (label === (branch ? 'branch:fix:r2' : '01 fix:codex-r2')) {
          assert.ok(prompt.includes('name its existing commit in the row and returned commits instead of fixing it again'))
          assert.ok(prompt.includes('.part and atomically rename'))
          assert.ok(prompt.includes('only after every row is present'))
          return { ...value, commits: [sha], rows: [{ id: 'F1', disposition: 'fixed', detail: sha }, { id: 'F2', disposition: 'declined', detail: 'Still unresolved' }] }
        }
        if (label === (branch ? 'branch:disagreements' : '01 disagreements')) assert.ok(prompt.includes('F2'))
        return value
      },
    })
    assert.equal(r.result.stoppedAt, null)
    const fixLabel = branch ? 'branch:fix:r2' : '01 fix:codex-r2'
    assert.ok(r.labels.includes(branch ? 'branch:verify:r2' : '01 verify:r2'))
    assert.deepEqual(r.responses[fixLabel], ['F1', 'F2'])
    assert.ok(r.labels.indexOf(fixLabel) < r.labels.indexOf(branch ? 'branch:record' : '01 record'))
    if (branch) assert.equal(r.result.branchRecord.commit, sha)
    else assert.deepEqual(r.result.ran[0].open, ['F2'])
  })
  await test('round 2 approval clears earlier declines', async () => {
    const r = await run({ revise: true, decline: true, override: (label, value) => label === '01 codex:r2' ? { ...value, verdict: 'APPROVE', exit: 0, findings: [] } : value })
    assert.deepEqual(r.result.ran[0].open, [])
    assert.ok(!r.labels.includes('01 disagreements'))
  })
  for (const [key, first] of [['startAtGate', '01 checkpoint:reviewed'], ['startAtReviews', '01 profile'], ['resumeImplementer', '01 dispatch']]) await test('named resume wins: ' + key, async () => {
    const r = await run({ args: { [key]: { 1: key === 'resumeImplementer' ? true : { base, model: 'sonnet', effort: 'medium' } } }, plan: { stages: [stage('fixed-r2')] } })
    assert.equal(r.labels[2], first)
    assert.equal(r.result.stoppedAt, null)
  })
  await test('phase base argument wins', async () => {
    const r = await run({ args: { phaseBase: '7654321' } })
    assert.equal(r.result.phaseBase, '7654321')
    assert.ok(r.calls.find(c => c.label === 'branch:r1').prompt.includes('-Base 7654321'))
  })
  await test('question disposition remains open', async () => {
    const r = await run({ revise: true, override: (label, value) => label.startsWith('01 fix:codex-') ? { ...value, rows: value.rows.map(row => ({ ...row, disposition: 'question' })) } : value })
    assert.equal(r.result.stoppedAt, null)
    assert.deepEqual(r.result.ran[0].open, ['F1', 'F2'])
  })
  await test('live branch requires and retains a real record sha', async () => {
    const r = await run({ args: { dryRun: false } })
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.branchRecord.commit, sha)
  })
  for (const roles of ['normal', 'flipped']) for (const decline of [false, true]) await test(roles + ' task verifier answers reach the response writer in both rounds, declined: ' + decline, async () => {
    const answers = round => [{ question: `Why does task round ${round} keep this word?`, answer: `Round ${round}: notes/one.txt:1 matches the spec.\nThe required word is "one".` }]
    const r = await run({
      args: { dryRun: false, roles, tasks: [1] }, revise: true, decline,
      override(label, value, prompt) {
        for (const round of [1, 2]) {
          if (label === `01 codex:r${round}`) return { ...value, questions: answers(round).map(a => a.question) }
          if (label === `01 verify:r${round}`) {
            assert.ok(prompt.includes(answers(round)[0].question))
            return { ...value, answers: answers(round) }
          }
          if (label === `01 fix:codex-r${round}`) {
            assert.ok(prompt.includes(JSON.stringify(answers(round))), 'complete task question and answer payload reaches response writer')
            assert.ok(prompt.includes('Include every question and answer above in a separate "## Answers to Codex questions" section of the saved response'))
            assert.ok(prompt.includes('before atomically renaming the .part file'))
            assert.ok(prompt.includes(`task-01-round-${round}-response.md.part`))
            assert.ok(prompt.includes('Preserve the finding disposition table and its one row per finding id'))
            if (roles === 'normal') assert.ok(prompt.includes("declined rows carry the verifier's reason given below"))
            if (roles !== 'flipped') continue
            assert.ok(prompt.includes("declined rows carry the verifier's reason above or the job's declined text"))
            if (!decline) assert.ok(prompt.includes('is declined, never blocked'))
            // A declined fix job always leaves its session file, written after the snapshot: exempt, and checked.
            assert.ok(prompt.includes("equals the snapshot apart from the runner's own step c writes, which step b creates after the snapshot"))
            assert.ok(/this job's session file \S+-session\.txt, holding exactly the thread_id/.test(prompt))
          }
        }
        return value
      },
    })
    assert.equal(r.result.stoppedAt, null)
    for (const round of [1, 2]) {
      assert.ok(r.labels.includes(`01 fix:codex-r${round}`))
      assert.deepEqual(r.responses[`01 fix:codex-r${round}`], ['F1', 'F2'])
    }
    assert.equal(r.result.ran[0].notes.filter(note => note === 'answered 1 Codex questions in the response').length, 2)
  })
  for (const roles of ['normal', 'flipped']) await test('branch verifier answers reach the saved response writer in both rounds: ' + roles, async () => {
    const answers = round => [{ question: `Why does branch round ${round} keep the first note?`, answer: `Round ${round}: notes/one.txt:1 supplies the required word.\nTask 2 leaves it unchanged.` }]
    const r = await run({
      args: { dryRun: false, roles }, branchRevise: true,
      plan: { doneTasks: [1, 2], doneRoles: [roles, roles] },
      override(label, value, prompt) {
        for (const round of [1, 2]) {
          if (label === `branch:r${round}`) return { ...value, questions: answers(round).map(a => a.question) }
          if (label === `branch:verify:r${round}`) {
            assert.ok(prompt.includes(answers(round)[0].question))
            return { ...value, answers: answers(round) }
          }
          if (label === `branch:fix:r${round}`) {
            assert.ok(prompt.includes(JSON.stringify(answers(round))), 'complete question and answer payload reaches response writer')
            assert.ok(prompt.includes('Include every question and answer above in a separate "## Answers to Codex questions" section of the saved response'))
            assert.ok(prompt.includes('before atomically renaming the .part file'))
          }
        }
        return value
      },
    })
    assert.equal(r.result.stoppedAt, null)
    for (const round of [1, 2]) assert.ok(r.labels.includes(`branch:fix:r${round}`))
    assert.equal(r.result.branchRecord.commit, sha)
  })
  await test('reused branch record is accepted with valid head', async () => {
    const r = await run({ args: { dryRun: false }, override: (label, value) => label === 'branch:record' ? { commit: 'ALREADY_RECORDED', head: sha } : value })
    assert.equal(r.result.stoppedAt, null)
  })
  await test('flipped dryRun rejected before dispatch', () => assert.rejects(run({ args: { roles: 'flipped' } }), /flipped dryRun has no separate contract/))
  await test('invalid roles rejected', () => assert.rejects(run({ args: { roles: 'other' } }), /args.roles must be/))
  const flipped = { args: { roles: 'flipped', dryRun: false } }
  const flippedHappy = await run(flipped)
  await test('flipped label order, roles and records', () => {
    assert.deepEqual(flippedHappy.labels, happy.labels)
    assert.equal(flippedHappy.result.stoppedAt, null)
    assert.equal(flippedHappy.result.roles, 'flipped')
    assert.equal(flippedHappy.result.branchRecord.commit, sha)
    assert.deepEqual(flippedHappy.result.ran.map(r => r.codex), [['r1 APPROVE'], ['r1 APPROVE']])
    for (const n of [1, 2]) {
      const impl = flippedHappy.calls.find(c => c.label === `0${n} implement`)
      assert.equal(impl.model, 'sonnet')
      assert.equal(impl.effort, 'low')
      assert.ok(impl.prompt.includes("Write /tmp/rb-codex/<name>.msg: that subject line, a blank line, and the result's summary. Then"))
      assert.ok(impl.prompt.includes('rollout not found for session'))
      assert.ok(impl.prompt.includes('effort mismatch: asked'))
      assert.ok(impl.prompt.includes('"Session acceptance: none"'))
      assert.ok(impl.prompt.includes('The one exception is a fix job whose declined is not empty'))
      assert.ok(impl.prompt.includes('equals the snapshot apart from the runner\'s own step c writes, which step b creates after the snapshot'))
      for (const label of [`0${n} implement`, `0${n} review:spec`, `0${n} review:quality`]) assert.ok(flippedHappy.calls.find(c => c.label === label).prompt.includes('The subject is not a finding'))
      const schema = JSON.parse(impl.prompt.split('with exactly this JSON, UTF-8 without a BOM:\n')[1].split('\n  Validate that this schema')[0])
      const closed = node => {
        if (node.type === 'object') {
          assert.equal(node.additionalProperties, false)
          assert.deepEqual([...node.required].sort(), Object.keys(node.properties).sort())
          Object.values(node.properties).forEach(closed)
        }
        if (node.items) closed(node.items)
      }
      closed(schema)
      assert.equal(schema.properties.declined.type, 'string')
      // 1.0.6: flipped, Codex reviews, astra for spec compliance and sol for code quality, both at high.
      for (const [dimension, model] of [['spec', 'gpt-6-astra'], ['quality', 'gpt-6-sol']]) assert.equal(flippedHappy.calls.find(c => c.label === `0${n} review:${dimension}`).fullLabel, `review:${dimension} · ${model} high`)
      assert.ok(flippedHappy.result.ran[n - 1].notes[0].startsWith('implementer codex gpt-6-sol at medium through a sonnet runner: 1 commits'))
      assert.ok(flippedHappy.calls.find(c => c.label === `0${n} record`).prompt.includes('; skill 1.0.0 roles flipped"'))
    }
    for (const label of ['01 codex:r1', '02 codex:r1', 'branch:r1']) {
      const gate = flippedHappy.calls.find(c => c.label === label)
      assert.equal(gate.model, 'opus')
      assert.equal(gate.effort, 'high')
      assert.ok(gate.prompt.includes('-PromptOnly'))
      assert.ok(!gate.prompt.includes('-DryRun'))
      assert.ok(gate.prompt.includes('model = the exact model ID your own system prompt states'))
      assert.ok(gate.prompt.includes('states no model ID, write opus;'))
      assert.ok(gate.prompt.includes('codex_version = claude-agent'))
      assert.ok(gate.prompt.includes('response incomplete, round re-answered'))
      assert.ok(gate.prompt.includes('task-NN-acceptance.md exists, judge those steps from it'))
    }
  })
  for (const key of ['codexModel', 'codexEffortImplement', 'codexWindowsSandbox']) {
    await test('flipped missing ' + key, async () => {
      const r = await run({ ...flipped, config: { [key]: '' } })
      assert.deepEqual(r.labels, ['scout:config'])
      assert.equal(r.result.roles, 'flipped')
      assert.ok(r.result.stoppedAt.reason.includes('needs these keys'))
    })
  }
  await test('normal legacy config remains accepted', async () => {
    const r = await run({ config: { codexModel: '', codexEffortImplement: '', codexWindowsSandbox: '' } })
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.roles, 'normal')
    // With no codex.model to name, the gate row says codex (1.0.5).
    assert.equal(r.calls.find(c => c.label === '01 codex:r1').fullLabel, 'codex:r1 · codex high')
  })
  for (const options of [flipped, { ...flipped, revise: true, branchRevise: true }, { ...flipped, revise: true, branchRevise: true, decline: true }, { ...flipped, profile: true, internal: true }]) {
    const baseline = await run(options)
    assert.equal(baseline.result.stoppedAt, null)
    for (const label of new Set(baseline.labels)) await fails('flipped null ' + label, { ...options, fail: label })
    for (const call of baseline.calls.filter(c => /^(fix:|branch:fix:)/.test(c.name))) {
      assert.equal(call.model, 'sonnet')
      assert.equal(call.effort, 'low')
    }
  }
  for (const severity of ['P1', 'P2']) await test('flipped verifier effort ' + severity, async () => {
    const r = await run({ ...flipped, revise: true, branchRevise: true, override: (label, value) => /^(\d{2} codex:|branch:r\d)/.test(label) ? { ...value, findings: value.findings.map(f => ({ ...f, severity })) } : value })
    assert.equal(r.result.stoppedAt, null)
    for (const call of r.calls.filter(c => /^(verify:|branch:verify:)/.test(c.name))) {
      // 1.0.6: a Codex verifier through a sonnet runner: the task's on sol at high, on astra at high
      // when a P1 is among the findings; the whole branch's on astra at high.
      assert.equal(call.model, 'sonnet')
      assert.equal(call.effort, 'low')
      assert.ok(call.fullLabel.endsWith(` · ${severity === 'P1' || call.name.startsWith('branch:') ? 'gpt-6-astra' : 'gpt-6-sol'} high`), call.fullLabel)
    }
  })
  await test('flipped recorded phase reuses branch review', async () => {
    const r = await run({ ...flipped, plan: { doneTasks: [1, 2], doneRoles: ['flipped', 'flipped'] }, override: (label, value) => label === 'branch:r1' ? { ...value, reused: true } : label === 'branch:record' ? { commit: 'ALREADY_RECORDED', head: sha } : value })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', 'branch:seams', 'branch:r1', 'branch:record'])
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.branchRecord.commit, 'ALREADY_RECORDED')
  })
  await test('flipped orphan notes stop dispatch', async () => {
    const r = await run({ ...flipped, fail: '01 dispatch', failure: { base: 'STOP', reason: 'task-01-notes.md' } })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', '01 dispatch'])
    assert.ok(r.result.stoppedAt)
    assert.deepEqual(r.result.branch, [])
  })
  await fails('flipped DRYRUN verdict rejected', { ...flipped, fail: '01 codex:r1', failure: { verdict: 'DRYRUN', exit: 0, findings: [], note: 'Not a normal fixture' } })
  await fails('invalid branch ALREADY_RECORDED head', { fail: 'branch:record', failure: { commit: 'ALREADY_RECORDED', head: 'FAILED' } })
  await test('args given as a JSON string', async () => {
    const r = await run({ stringArgs: true })
    assert.deepEqual(r.labels, happy.labels)
    assert.deepEqual(r.result, happy.result)
  })
  for (const raw of ['not json', '[1]', '"plan"', 42]) await test('args rejected: ' + JSON.stringify(raw), async () => {
    await assert.rejects(run({ rawArgs: raw }), /args must be an object or a JSON object string/)
  })
  await test('models block maps the tiers', async () => {
    const r = await run({ ...flipped, config: { modelOpus: 'claude-opus-5-5', modelSonnet: '' } })
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.calls[0].model, 'sonnet')
    for (const call of r.calls) assert.ok(['claude-opus-5-5', 'sonnet'].includes(call.model), call.label + ' ran on ' + call.model)
    for (const label of ['01 codex:r1', '02 codex:r1', 'branch:r1']) {
      const gate = r.calls.find(c => c.label === label)
      assert.equal(gate.model, 'claude-opus-5-5')
      assert.ok(gate.prompt.includes('states no model ID, write claude-opus-5-5;'))
    }
  })
  // Session acceptance holds the whole-branch review until its evidence is committed (F1.3).
  const acceptanceDir = 'docs/reviews/impl/2026-09-22-fixture-two-notes'
  await test('pending session acceptance stops before the branch', async () => {
    const r = await run({ override: (label, value) => label === '02 record' ? { ...value, acceptance: ['Step 9: launch the fixture dry run; expect two group boxes'] } : value })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', ...expectedTask(1), ...expectedTask(2)])
    assert.equal(r.result.stoppedAt.stage, 'session acceptance')
    assert.deepEqual(r.result.stoppedAt.tasks, [2])
    assert.ok(r.result.stoppedAt.reason.includes(`${acceptanceDir}/task-02-acceptance.md`))
    assert.deepEqual(r.result.branch, [])
    assert.equal(r.result.branchRecord, null)
    assert.deepEqual(r.result.remaining, [])
    assert.ok(r.calls.find(c => c.label === '01 implement').prompt.includes('"Session acceptance: none"'))
    assert.ok(r.calls.find(c => c.label === '02 record').prompt.includes('5. Return acceptance'))
    assert.ok(!happy.calls.find(c => c.label === 'branch:r1').prompt.includes('Session acceptance evidence'))
    // F2.1: the normal reviewers and the normal task gate hear the exemption, without the flipped commit note.
    for (const label of ['02 review:spec', '02 review:quality']) {
      const prompt = r.calls.find(c => c.label === label).prompt
      assert.ok(prompt.includes('task-NN-acceptance.md exists, judge those steps from it'), label)
      assert.ok(prompt.includes('those steps not having run, are not findings'), label)
      assert.ok(!prompt.includes('The subject is not a finding'), label)
    }
    const taskGate = r.calls.find(c => c.label === '02 codex:r1').prompt
    assert.ok(taskGate.includes(`-Focus "Session acceptance: steps that ${acceptanceDir}/task-02-notes.md lists under its line Session acceptance:`))
    assert.ok(taskGate.includes(`nor the absence of ${acceptanceDir}/task-02-acceptance.md is a finding`))
    assert.ok(!taskGate.includes('Co-Authored-By'))
  })
  await test('session acceptance pending from an earlier launch stops before the branch', async () => {
    const r = await run({ plan: { doneTasks: [1, 2], doneRoles: ['normal', 'normal'], acceptancePending: [1], acceptanceFiles: [] } })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan'])
    assert.deepEqual(r.result.stoppedAt.tasks, [1])
    assert.ok(r.calls.find(c => c.label === 'scout:plan').prompt.includes('acceptancePending: the task numbers'))
  })
  for (const roles of ['normal', 'flipped']) await test('relaunch with the evidence runs the branch tail and names it: ' + roles, async () => {
    const evidence = [`${acceptanceDir}/task-02-acceptance.md`]
    const r = await run({ args: { dryRun: false, roles }, plan: { doneTasks: [1, 2], doneRoles: [roles, roles], acceptancePending: [], acceptanceFiles: evidence } })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', 'branch:seams', 'branch:r1', 'branch:record'])
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.branchRecord.commit, sha)
    assert.ok(r.calls.find(c => c.label === 'branch:r1').prompt.includes(`still report any defect you meet elsewhere. Session acceptance evidence, committed: ${evidence[0]}.`))
  })
  // 1.0.2: every label ends with the model and effort the call runs on, the models block included.
  await test('labels carry the model and the effort', async () => {
    // A normal Codex gate names the Codex model instead (1.0.5, the next test), and so, flipped, does a
    // Codex reviewer, verifier or seam map (1.0.6).
    for (const call of [...happy.calls.filter(c => !/^(codex:|branch:r\d)/.test(c.name)), ...flippedHappy.calls.filter(c => !/^(review:|verify:|branch:verify:|branch:seams)/.test(c.name))]) assert.ok(call.fullLabel.endsWith(` · ${call.model} ${call.effort}`), call.fullLabel)
    assert.equal(happy.calls[0].fullLabel, 'scout:config · sonnet low')
    assert.equal(happy.calls.find(c => c.label === '01 implement').fullLabel, 'implement · sonnet medium')
    assert.equal(flippedHappy.calls.find(c => c.label === '01 codex:r1').fullLabel, 'codex:r1 · opus high')
    const revised = await run({ revise: true })
    assert.equal(revised.calls.find(c => c.label === '01 fix:codex-r1').fullLabel, 'fix:codex-r1 (2 findings) · sonnet medium')
    const mapped = await run({ ...flipped, config: { modelOpus: 'claude-opus-5-5', modelSonnet: '' } })
    assert.equal(mapped.calls.find(c => c.label === 'branch:r1').fullLabel, 'branch:r1 · claude-opus-5-5 high')
  })
  // 1.0.8: the harness switches the login itself on a usage limit (codex-account.ps1 -Other) and exits 5
  // when every stored login is limited; the gate agent never switches, copies an auth file or reruns.
  await test('the gate leaves the account switch to the harness', async () => {
    const r = await run({ args: { dryRun: false } })
    for (const label of ['01 codex:r1', 'branch:r1']) {
      const prompt = r.calls.find(c => c.label === label).prompt
      assert.ok(prompt.includes("Exit 5 means Codex's usage limit is reached on every login stored on this machine") && prompt.includes('codex-account.ps1 -Other'), label)
      assert.ok(prompt.includes('never run the command a second time') && prompt.includes('Never switch, copy or edit a Codex auth file yourself'), label)
      assert.ok(!prompt.includes('backup.json') && !prompt.includes('-Use <that name>') && !prompt.includes('~/.codex/sessions'), label)
    }
  })
  await test('exit 5 stops the run with the usage-limit reason', async () => {
    const limited = { exit: 5, verdict: 'NONE', findings: [], questions: [], reviewFile: '', accountSwitched: true, note: 'Codex usage limit on every stored login; relaunch with the same arguments after the usage window resets' }
    const task = await run({ args: { dryRun: false }, override(label, value) { return label === '01 codex:r1' ? limited : value } })
    assert.ok(task.result.stoppedAt && task.result.stoppedAt.task === 1 && /exit 5, usage limit on every stored login/.test(task.result.stoppedAt.reason), task.result.stoppedAt && task.result.stoppedAt.reason)
    assert.ok(!task.labels.includes('01 record'), 'nothing is recorded after exit 5')
    const branch = await run({ args: { dryRun: false }, override(label, value) { return label === 'branch:r1' ? limited : value } })
    assert.ok(branch.result.stoppedAt && branch.result.stoppedAt.task === 'branch' && /exit 5, usage limit on every stored login/.test(branch.result.stoppedAt.reason), branch.result.stoppedAt && branch.result.stoppedAt.reason)
  })
  // 1.0.8: every implementer and fixer runs a long suite in the background and polls it (Phase 6b task 3
  // of None Will Rise, 2026-09-25: a 17-minute GUT suite in one foreground call ended with no commit).
  await test('the suite rules run long suites in the background', async () => {
    const r = await run({ args: { dryRun: false, roles: 'normal' }, revise: true })
    for (const label of ['01 implement', '01 fix:codex-r1']) {
      const call = r.calls.find(c => c.label === label)
      assert.ok(call, label)
      assert.ok(call.prompt.includes('timeout under 9 minutes (540000)') && call.prompt.includes("never end your turn or commit while a suite's exit code is unknown"), label)
    }
  })
  // 1.0.2: a commit returned as "<sha> <subject>" counts as its sha (Task 12 stopped twice on one).
  for (const roles of ['normal', 'flipped']) await test('commits returned with their subject: ' + roles, async () => {
    const withSubject = c => c + ' Fixture subject'
    const r = await run({
      args: { dryRun: false, roles }, revise: true, branchRevise: true,
      override(label, value) {
        if (/^(\d{2} implement|\d{2} fix:|branch:fix:)/.test(label)) return { ...value, commits: value.commits.map(withSubject) }
        if (/^\d{2} record$/.test(label) || label === 'branch:record') return { ...value, commit: withSubject(value.commit), head: withSubject(value.head) }
        return value
      },
    })
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.ran.length, 2)
    assert.deepEqual(r.result.ran.map(row => row.head), [sha, sha])
    assert.equal(r.result.branchRecord.commit, sha)
    assert.equal(r.result.branchRecord.head, sha)
    assert.deepEqual(r.result.branch.map(b => b.fixed), [2, 2])
  })
  // F1.1: a reused branch record whose head is "<sha> <subject>" completes on the head's sha.
  for (const roles of ['normal', 'flipped']) await test('reused branch record with a head given with its subject: ' + roles, async () => {
    const r = await run({
      args: { dryRun: false, roles }, plan: { doneTasks: [1, 2], doneRoles: [roles, roles] },
      override: (label, value) => label === 'branch:record' ? { commit: 'ALREADY_RECORDED', head: sha + ' Record the whole-branch Codex review of fixture' } : value,
    })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', 'branch:seams', 'branch:r1', 'branch:record'])
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.branchRecord.commit, 'ALREADY_RECORDED')
    assert.equal(r.result.branchRecord.head, sha)
  })
  // 1.0.4: the focused whole-branch review. A seam map comes before the first branch gate, the gate is
  // told to spend its depth on it, round 2 runs at the task effort, and a phase with one task or an
  // empty map skips the review and records the skip.
  const seamMap = `${acceptanceDir}/branch-seams.md`
  const noSeams = { sharedFiles: 0, interfaces: 0, deferred: 0, evidence: 0, unapproved: 0, complete: true }
  await test('the seam map comes before the first branch gate', async () => {
    for (const r of [happy, flippedHappy]) assert.equal(r.labels.indexOf('branch:seams') + 1, r.labels.indexOf('branch:r1'))
    const seams = happy.calls.find(c => c.label === 'branch:seams')
    assert.equal(seams.fullLabel, 'branch:seams · opus medium')
    // The map is published only by a rename once complete, so an interrupted write never leaves a
    // partial branch-seams.md that recovery would take for a finished one.
    assert.ok(seams.prompt.includes(`Otherwise write ${seamMap}.part`) && seams.prompt.includes(`rename it to ${seamMap}`))
    assert.ok(seams.prompt.includes(`Delete any ${seamMap}.part: it is never reused.`) && seams.prompt.includes(`If ${seamMap} exists, check it is complete`))
    assert.ok(seams.prompt.includes('An incomplete one is deleted and written afresh as below.'))
    for (const section of ['Files on the seams', 'Contracts crossing tasks', 'Findings left for later', 'Session acceptance evidence', 'Task gates without APPROVE']) assert.ok(seams.prompt.includes(section), section)
    assert.ok(happy.logs.includes('seam map: 1 files on the seams, 0 contracts, deviations and state transitions, 0 findings left for later, 0 acceptance files, 0 task gates without APPROVE'))
  })
  // 1.0.5: a blind check against None Will Rise phase 6 found the branch bugs in files only one task
  // touched, on a contract between tasks, where section a did not look. Section a lists the shared
  // files first, then every file on either side of a contract; section b gives every deviation from
  // the plan its own entry and names every state transition where two contracts meet.
  await test('the seam map names the files on a contract, each deviation and each state transition', async () => {
    const prompt = happy.calls.find(c => c.label === 'branch:seams').prompt
    const shared = prompt.indexOf('first every path two or more tasks changed, with those task numbers')
    const contract = prompt.indexOf('then every other file that sits on either side of a contract section b lists')
    assert.ok(shared > 0 && contract > shared, 'section a lists the shared files first')
    assert.ok(prompt.includes('even when only one task touched it, with its task and the contract'))
    assert.ok(prompt.includes(`every deviation from the plan that a task's notes (${acceptanceDir}/task-NN-notes.md) or its review rounds (task-NN-round-N.md and its -response.md) record`))
    assert.ok(prompt.includes('every state transition where two contracts meet'))
    assert.ok(prompt.indexOf('b. Contracts crossing tasks') < prompt.indexOf('every deviation from the plan'))
    assert.ok(prompt.indexOf('every state transition where two contracts meet') < prompt.indexOf('c. Findings left for later'))
  })
  for (const r of [happy, flippedHappy]) await test('the branch gate is focused on the seam map: ' + r.result.roles, async () => {
    const prompt = r.calls.find(c => c.label === 'branch:r1').prompt
    assert.ok(prompt.includes(`-Focus "Seam map: ${seamMap}. The full diff is yours to read; every task was already reviewed on its own. Spend your depth on the seams listed there, and still report any defect you meet elsewhere."`))
  })
  for (const roles of ['normal', 'flipped']) await test('branch round 2 runs at the task effort: ' + roles, async () => {
    const r = await run({ args: { dryRun: false, roles }, branchRevise: true, config: { codexEffortTask: 'medium' } })
    assert.equal(r.result.stoppedAt, null)
    assert.ok(r.calls.find(c => c.label === 'branch:r1').prompt.includes('-Round 1 -Exclude'))
    assert.ok(r.calls.find(c => c.label === 'branch:r2').prompt.includes('-Round 2 -Effort medium -Exclude'))
  })
  for (const roles of ['normal', 'flipped']) await test('a one-task phase skips the whole-branch review: ' + roles, async () => {
    const r = await run({ args: { dryRun: false, roles }, plan: { tasks: [task(1)] } })
    assert.deepEqual(r.labels, ['scout:config', 'scout:plan', ...expectedTask(1), 'branch:record'])
    assert.equal(r.result.stoppedAt, null)
    const note = 'skipped: the phase recorded exactly one task, which its task gate reviewed in full'
    assert.deepEqual(r.result.branch, [{ round: 0, verdict: 'SKIPPED', findings: 0, fixed: 0, declined: 0, note }])
    const record = r.calls.find(c => c.label === 'branch:record').prompt
    assert.ok(record.includes(`Write ${acceptanceDir}/branch-skipped.md`) && record.includes(`"${note}"`))
    assert.equal(r.result.branchRecord.commit, sha)
  })
  await test('an empty seam map skips, session acceptance evidence alone included', async () => {
    const r = await run({ args: { dryRun: false }, override: (label, value) => label === 'branch:seams' ? { ...noSeams, evidence: 2 } : value })
    assert.deepEqual(r.labels.slice(-2), ['branch:seams', 'branch:record'])
    assert.equal(r.result.stoppedAt, null)
    assert.equal(r.result.branch.length, 1)
    assert.equal(r.result.branch[0].verdict, 'SKIPPED')
    assert.equal(r.result.branch[0].note, 'skipped: the seam map lists no shared file, no cross-task interface, no finding left for later and no task gate without APPROVE')
    assert.ok(r.calls.find(c => c.label === 'branch:record').prompt.includes('branch-skipped.md'))
  })
  for (const section of ['sharedFiles', 'interfaces', 'deferred', 'unapproved']) await test('a seam in ' + section + ' runs the review', async () => {
    const r = await run({ args: { dryRun: false }, override: (label, value) => label === 'branch:seams' ? { ...noSeams, [section]: 1 } : value })
    assert.deepEqual(r.labels.slice(-3), ['branch:seams', 'branch:r1', 'branch:record'])
    assert.deepEqual(r.result.branch.map(b => b.verdict), ['APPROVE'])
    assert.ok(!r.calls.find(c => c.label === 'branch:record').prompt.includes('Write ' + acceptanceDir + '/branch-skipped.md'))
  })
  // S.1: a skipped review has no gate to read the session acceptance evidence, so a reader lists every
  // FAIL in it and the SKIPPED row's note carries each one to the owner handoff as an open item.
  const evidenceFiles = [`${acceptanceDir}/task-01-acceptance.md`, `${acceptanceDir}/task-02-acceptance.md`]
  // Two FAILs, one of whose step spans lines, so the committed two-line record must fold it to one line.
  const failing = [
    { file: evidenceFiles[1], step: 'Step 9: launch the fixture dry run; expect two group boxes' },
    { file: evidenceFiles[0], step: 'Step 4: relaunch after the stop;\n  printed no table' },
  ]
  const failNote = `. Session acceptance FAIL, an open item for the owner handoff: ${evidenceFiles[1]}: Step 9: launch the fixture dry run; expect two group boxes; ${evidenceFiles[0]}: Step 4: relaunch after the stop; printed no table`
  const skips = [
    { name: 'one task', plan: { tasks: [task(1)], doneTasks: [1], doneRoles: ['normal'], acceptanceFiles: evidenceFiles.slice(0, 1) }, reason: 'skipped: the phase recorded exactly one task, which its task gate reviewed in full', before: 'scout:plan' },
    { name: 'empty seam map', plan: { doneTasks: [1, 2], doneRoles: ['normal', 'normal'], acceptanceFiles: evidenceFiles }, seams: { ...noSeams, evidence: 2 }, reason: 'skipped: the seam map lists no shared file, no cross-task interface, no finding left for later and no task gate without APPROVE', before: 'branch:seams' },
  ]
  for (const skip of skips) await test('a skipped review carries each session acceptance FAIL to the handoff: ' + skip.name, async () => {
    const r = await run({ args: { dryRun: false }, plan: skip.plan, override: (label, value) => label === 'branch:seams' && skip.seams ? skip.seams : label === 'branch:acceptance' ? { fails: copy(failing) } : value })
    assert.deepEqual(r.labels.slice(-3), [skip.before, 'branch:acceptance', 'branch:record'])
    const reader = r.calls.find(c => c.label === 'branch:acceptance')
    assert.equal(reader.fullLabel, 'branch:acceptance · sonnet low')
    for (const file of skip.plan.acceptanceFiles) assert.ok(reader.prompt.includes(file), file)
    assert.ok(reader.prompt.includes('every step it records as FAIL'))
    assert.equal(r.result.stoppedAt, null)
    assert.deepEqual(r.result.branch, [{ round: 0, verdict: 'SKIPPED', findings: 0, fixed: 0, declined: 0, note: skip.reason + failNote }])
    assert.ok(r.logs.some(line => line.includes('session acceptance FAIL') && line.includes(evidenceFiles[1])))
    // F1.1: the committed branch-skipped.md carries the whole note, every FAIL's file and step with
    // it, so a handoff-only Close in a fresh session still lists each one.
    const record = r.calls.find(c => c.label === 'branch:record').prompt
    assert.ok(record.includes(`"${skip.reason + failNote}"`), 'the record writes the full note')
    for (const f of failing) assert.ok(record.includes(`${f.file}: ${f.step.replace(/\s+/g, ' ')}`), f.step)
  })
  await test('a skipped review whose session acceptance evidence all passed keeps the plain note', async () => {
    const r = await run({ args: { dryRun: false }, plan: skips[0].plan })
    assert.deepEqual(r.labels.slice(-2), ['branch:acceptance', 'branch:record'])
    assert.equal(r.result.branch[0].note, skips[0].reason)
  })
  await test('a skipped review without session acceptance evidence reads none', async () => {
    const r = await run({ args: { dryRun: false }, plan: { tasks: [task(1)] } })
    assert.ok(!r.labels.includes('branch:acceptance'))
  })
  await test('an unreadable session acceptance evidence stops, never drops a FAIL', async () => {
    for (const failure of [null, { fails: [{ file: evidenceFiles[0] }] }, { fails: 'none' }]) {
      const r = await run({ args: { dryRun: false }, plan: skips[0].plan, fail: 'branch:acceptance', failure })
      assert.ok(r.injected, 'failure label reached')
      assert.equal(r.labels.at(-1), 'branch:acceptance')
      assert.equal(r.result.stoppedAt.stage, 'acceptance evidence')
      assert.deepEqual(r.result.branch, [])
      assert.equal(r.result.branchRecord, null)
    }
  })
  // Recovery after an interrupted map write: a reply with a count missing, or one whose map the mapper
  // could not confirm complete, stops at the seam map, so zero counts from a partial map never skip.
  // The first input claims complete: true with counts missing, so it exercises the counts guard alone;
  // the second has every count and complete: false, so it exercises the complete guard alone.
  await test('an interrupted or incomplete seam map stops, never skips', async () => {
    for (const failure of [{ sharedFiles: 1, complete: true }, { ...noSeams, complete: false }]) {
      const r = await run({ fail: 'branch:seams', failure })
      assert.ok(r.injected, 'failure label reached')
      assert.equal(r.labels.at(-1), 'branch:seams')
      assert.equal(r.result.stoppedAt.stage, 'seam map')
      assert.ok(!r.result.branch.some(b => b.verdict === 'SKIPPED'))
    }
  })
  // 1.0.4: no prompt of either assignment asks for a trailer or names a co-author key, and a config
  // that still carries the keys runs the same launch with them ignored.
  for (const options of [{ args: { dryRun: false }, revise: true, branchRevise: true, decline: true }, { ...flipped, revise: true, branchRevise: true }]) await test('no prompt carries a trailer: ' + (options.args.roles || 'normal'), async () => {
    const r = await run(options)
    assert.equal(r.result.stoppedAt, null)
    for (const call of r.calls) assert.ok(!/co.?author/i.test(call.prompt), call.label)
  })
  await test('a config with the old co-author keys still runs, the keys ignored', async () => {
    const r = await run({ ...flipped, revise: true, config: { coAuthor: 'Legacy <legacy@example.com>', codexCoAuthor: 'Legacy Codex <legacy@example.com>' } })
    assert.equal(r.result.stoppedAt, null)
    for (const call of r.calls) assert.ok(!call.prompt.includes('Legacy'), call.label)
  })
  // 1.0.9: every task on opus at medium, documentation and scripts included (until 1.0.8 those ran on
  // sonnet at medium, and phase 6b task 3 of None Will Rise spent a hundred minutes of fix rounds on
  // it), opus at high only for a task the plan raises; the fixer keeps the task's model and effort,
  // and a task entered without one, and the whole-branch fixer, run on opus at medium.
  await test('the implementer rule: opus at medium for every task', async () => {
    const prompt = happy.calls.find(c => c.label === '01 dispatch').prompt
    assert.ok(prompt.includes('every task is opus at medium, documentation and scripts included') && prompt.includes('opus at high only when the plan suggestion for this task is opus high'))
    assert.ok(!prompt.includes('is opus at high') && !prompt.includes('sonnet at medium') && !prompt.includes('sonnet at high'))
    const entered = await run({ args: { dryRun: false, tasks: [1], startAtGate: { 1: { base } } }, revise: true })
    assert.equal(entered.result.stoppedAt, null)
    assert.equal(entered.calls.find(c => c.label === '01 fix:codex-r1').fullLabel, 'fix:codex-r1 (2 findings) · opus medium')
    const branch = await run({ args: { dryRun: false }, branchRevise: true, plan: { doneTasks: [1, 2], doneRoles: ['normal', 'normal'] } })
    assert.equal(branch.calls.find(c => c.label === 'branch:fix:r1').fullLabel, 'branch:fix:r1 · opus medium')
  })
  // 1.0.5: a normal Codex gate's row names the model that reviews and the effort of its round, not the
  // sonnet agent that drives the call; flipped, the Claude gate keeps its own model.
  await test('a Codex gate row names the Codex model and the effort of its round', async () => {
    const r = await run({ args: { dryRun: false }, revise: true, branchRevise: true, config: { codexModel: 'gpt-test', codexEffortTask: 'medium', codexEffortBranch: 'max' } })
    assert.equal(r.result.stoppedAt, null)
    for (const key of ['01 codex:r1', '01 codex:r2', '02 codex:r1', '02 codex:r2']) {
      const gate = r.calls.find(c => c.label === key)
      assert.equal(gate.fullLabel, key.slice(3) + ' · gpt-test medium')
      assert.equal(gate.model, 'sonnet')
      assert.equal(gate.effort, 'low')
    }
    assert.equal(r.calls.find(c => c.label === 'branch:r1').fullLabel, 'branch:r1 · gpt-test max')
    assert.equal(r.calls.find(c => c.label === 'branch:r2').fullLabel, 'branch:r2 · gpt-test medium')
    for (const call of r.calls) assert.ok(!Object.hasOwn(call, 'shows'), call.label)
    const mapped = await run({ ...flipped, revise: true, branchRevise: true, config: { modelOpus: 'claude-opus-5-5' } })
    for (const key of ['01 codex:r1', '01 codex:r2', 'branch:r1', 'branch:r2']) assert.equal(mapped.calls.find(c => c.label === key).fullLabel, key.replace(/^\d{2} /, '') + ' · claude-opus-5-5 high')
  })
  // 1.0.5: a task's labels carry no task number (its group title does), and every label is unique
  // within its group.
  await test('no task number in a label, and each label unique within its group', async () => {
    for (const r of [await run({ args: { dryRun: false }, revise: true, branchRevise: true, profile: true, internal: true }), await run({ ...flipped, revise: true, branchRevise: true, decline: true })]) {
      assert.equal(r.result.stoppedAt, null)
      const seen = new Set()
      for (const call of r.calls) {
        assert.ok(!/:0\d/.test(call.fullLabel), call.fullLabel)
        const key = (call.phase || 'Scout') + ' | ' + call.name
        assert.ok(!seen.has(key), key)
        seen.add(key)
      }
    }
  })
  // 1.0.5: the group title is 'Task N · <subject> · <percent of the phase done>%'; the task's weight and
  // its share of the phase go to the log line when the task starts.
  await test('a short group title, the progress wording in the log', async () => {
    const r = await run({ plan: { tasks: [{ ...task(1), weight: 30 }, { ...task(2), weight: 70 }] } })
    assert.equal(r.result.stoppedAt, null)
    const two = r.calls.filter(c => c.label.startsWith('02 '))
    assert.equal(two.length, expectedTask(2).length)
    for (const call of two) assert.equal(call.phase, 'Task 2 · Write the second note · 30%')
    assert.ok(r.logs.some(line => line.startsWith('Task 1 of 2: Write the first note: 30% of the phase (weight 30), 0% done before it. ')))
    assert.ok(r.logs.some(line => line.startsWith('Task 2 of 2: Write the second note: 70% of the phase (weight 70), 30% done before it. ')))
  })
  // 1.0.5: an empty list argument is left out of the profile check and the harness commands, never
  // passed as "": PowerShell drops the empty argument, and Task 16 stopped on "Missing an argument for
  // parameter 'Frozen'".
  await test('empty list arguments are omitted', async () => {
    const profile = happy.calls.find(c => c.label === '01 profile').prompt
    assert.ok(!profile.includes('-Frozen'))
    assert.ok(profile.includes(` -Base ${base} -Exclude "${acceptanceDir},docs/plans/2026-09-22-fixture-two-notes.md" -Out `))
    const frozen = await run({ args: { frozen: ['sim', 'data/rules.json'] } })
    assert.ok(frozen.calls.find(c => c.label === '01 profile').prompt.includes(` -Base ${base} -Frozen "sim,data/rules.json" -Exclude "`))
    for (const options of [{ args: { dryRun: false, exclude: [] }, revise: true, branchRevise: true }, { ...flipped, args: { ...flipped.args, exclude: [] }, revise: true, branchRevise: true }]) {
      const r = await run(options)
      assert.equal(r.result.stoppedAt, null)
      for (const call of r.calls) assert.ok(!/-(Frozen|Exclude) ""/.test(call.prompt), call.label)
      assert.ok(r.calls.find(c => c.label === '01 profile').prompt.includes(` -Base ${base} -Out `))
      const gate = r.calls.find(c => c.label === '01 codex:r1').prompt
      assert.ok(gate.includes(options.args.roles === 'flipped' ? '-Round 1 -PromptOnly' : '-Round 1 -Focus "Session acceptance:'))
      assert.ok(r.calls.find(c => c.label === 'branch:r2').prompt.includes('-Round 2 -Effort high -Focus "Seam map:'))
    }
  })
  // 1.0.6: the pinned root. Every agent prompt of every path, in both assignments, starts with the root
  // and the rule to work only inside it; one loop over every call of these runs, whatever its label.
  const rootLine = `Repository root: ${root}. Work only inside this repository: every repository-relative path below is under ${root}. Use absolute paths and git -C "${root}", and never cd`
  await test('every agent prompt starts with the pinned root', async () => {
    const runs = [happy, flippedHappy]
    for (const options of [{ args: { dryRun: false }, revise: true, branchRevise: true, decline: true, profile: true, internal: true }, { plan: { stages: [stage('fixed-r2')] }, recoverOpen: true }, { branchRevise: true, override: (label, value) => /^branch:r\d/.test(label) ? { ...value, reused: true, findings: [] } : value }, { args: { dryRun: false }, plan: skips[0].plan }, { ...flipped, revise: true, branchRevise: true, decline: true, profile: true, internal: true }]) runs.push(await run(options))
    const labels = new Set()
    for (const r of runs) for (const call of r.calls) {
      assert.ok(call.prompt.startsWith(rootLine), call.label)
      labels.add(call.name)
    }
    for (const name of ['scout:config', 'scout:plan', 'dispatch', 'implement', 'profile:recheck', 'review:spec', 'verify', 'fix:internal', 'recover:open', 'disagreements', 'record', 'branch:seams', 'branch:verify', 'branch:recover:r1', 'branch:disagreements', 'branch:acceptance', 'branch:record']) assert.ok([...labels].some(l => l.startsWith(name)), name)
  })
  await test('the scripts get -Root and Codex works in the root', async () => {
    let scripts = 0
    for (const r of [await run({ args: { dryRun: false }, revise: true, branchRevise: true, profile: true }), await run({ ...flipped, revise: true, branchRevise: true })]) {
      for (const call of r.calls) for (const m of call.prompt.matchAll(/scripts\/(profile-check|codex-review)\.ps1" (\S+) "([^"]*)"/g)) {
        assert.equal(m[2], '-Root', call.label)
        assert.equal(m[3], root, call.label)
        scripts++
      }
    }
    assert.ok(scripts >= 12, 'every profile check and harness command: ' + scripts)
    const impl = flippedHappy.calls.find(c => c.label === '01 implement').prompt
    assert.equal(impl.split(`--cd "$(cygpath -w "${root}")"`).length - 1, 2)
    assert.ok(!impl.includes('git rev-parse --show-toplevel'))
  })
  await test('a launch without an absolute root stops before any agent', async () => {
    for (const [value, message] of [[undefined, /args.root is required/], ['', /args.root is required/], ['docs/project', /args.root must be an absolute path/]]) await assert.rejects(run({ args: { root: value } }), message)
  })
  await test('a root git does not confirm stops at the config scout', async () => {
    const r = await run({ config: { root: 'C:/work' } })
    assert.deepEqual(r.labels, ['scout:config'])
    assert.ok(r.result.stoppedAt.reason.includes('args.root C:/work/fixture is not the top level of a git repository (git -C names C:/work)'))
    // Backslashes, a Git Bash drive, letter case and a trailing slash spell the same root.
    for (const spelled of ['c:\\work\\fixture\\', '/c/work/fixture']) assert.equal((await run({ args: { root: spelled } })).result.stoppedAt, null, spelled)
  })
  await test('a session in another repository is logged, and the run stays in the root', async () => {
    const r = await run({ config: { cwdRoot: 'C:/work/other' } })
    assert.equal(r.result.stoppedAt, null)
    assert.ok(r.logs.includes(`the launching session is in C:/work/other, not in ${root}; every agent works in ${root}`))
    assert.ok(!happy.logs.some(line => line.startsWith('the launching session is')))
  })
  // 1.0.6: Codex implements on the sol tier at codex.effort.implement, at high for a task the plan
  // raises (the dispatch scout's opus at high); the fixer keeps its implementer's model and effort; a
  // config without codex.sol_model implements on codex.model.
  await test('Codex implements on the sol tier, at high for a raised task', async () => {
    const one = { ...flipped, args: { ...flipped.args, tasks: [1] }, revise: true }
    const cases = [
      [await run(one), 'gpt-6-sol', 'medium'],
      [await run({ ...one, override: (label, value) => label === '01 dispatch' ? { ...value, model: 'opus', effort: 'high' } : value }), 'gpt-6-sol', 'high'],
      [await run({ ...one, config: { codexSolModel: '' } }), 'gpt-6-astra', 'medium'],
    ]
    for (const [r, model, effort] of cases) {
      assert.equal(r.result.stoppedAt, null)
      for (const label of ['01 implement', '01 fix:codex-r1', '01 fix:codex-r2']) {
        const prompt = r.calls.find(c => c.label === label).prompt
        assert.equal(prompt.split(`--model ${model} -c model_reasoning_effort="${effort}"`).length - 1, 2, label)
        assert.ok(prompt.includes(`when the model differs from ${model}, and FAIL "effort mismatch: asked <a>, ran <b>" when effort differs from ${effort},`), label)
      }
      assert.ok(r.result.ran[0].notes[0].startsWith(`implementer codex ${model} at ${effort} through a sonnet runner`))
    }
    const branch = await run({ ...flipped, branchRevise: true })
    assert.ok(branch.calls.find(c => c.label === 'branch:fix:r1').prompt.includes('--model gpt-6-sol -c model_reasoning_effort="medium"'))
  })
  // 1.0.6: the stale STOP file is deleted in the review folder the script computed, by the plan scout
  // that is handed that folder; no scout composes the path (a composed review folder sent the Task 18
  // plan review's round 1 over a recorded one, 2026-09-23).
  await test('the stale STOP is deleted in the computed review folder', async () => {
    const config = happy.calls.find(c => c.label === 'scout:config').prompt
    assert.ok(!config.includes('STOP') && !config.includes('you just read>/'), 'the config scout composes no review folder')
    assert.ok(happy.calls.find(c => c.label === 'scout:plan').prompt.includes(`10. Before you return, delete ${acceptanceDir}/STOP if it exists`))
    const other = await run({ args: { reviewDir: 'docs/reviews/elsewhere' } })
    assert.ok(other.calls.find(c => c.label === 'scout:plan').prompt.includes('10. Before you return, delete docs/reviews/elsewhere/STOP if it exists'))
  })
  // 1.0.6 (owner decision 2026-09-23): flipped, Codex reviews, verifies and maps the seams. Each job is a
  // sonnet runner at low effort driving one codex exec on the role's tier and effort, read-only but for
  // the seam map's own files, with the provenance check; its row names the Codex model and effort.
  await test('flipped: Codex reviews, verifies and maps the seams', async () => {
    const r = await run({ ...flipped, revise: true, branchRevise: true, override: (label, value) => label === '02 codex:r1' ? { ...value, findings: value.findings.map((f, i) => i ? f : { ...f, severity: 'P1' }) } : value })
    assert.equal(r.result.stoppedAt, null)
    const jobs = [
      ['01 review:spec', 'review:spec · gpt-6-astra high', 'gpt-6-astra', 'high', 'task-01-review-spec'],
      ['01 review:quality', 'review:quality · gpt-6-sol high', 'gpt-6-sol', 'high', 'task-01-review-quality'],
      ['01 verify:r1', 'verify:r1 (2 findings) · gpt-6-sol high', 'gpt-6-sol', 'high', 'task-01-verify-r1'],
      ['02 verify:r1', 'verify:r1 (2 findings) · gpt-6-astra high', 'gpt-6-astra', 'high', 'task-02-verify-r1'],
      ['branch:verify:r1', 'branch:verify:r1 · gpt-6-astra high', 'gpt-6-astra', 'high', 'branch-verify-r1'],
      ['branch:seams', 'branch:seams · gpt-6-astra medium', 'gpt-6-astra', 'medium', 'branch-seams'],
    ]
    const closed = node => {
      if (node.type === 'object') {
        assert.equal(node.additionalProperties, false)
        assert.deepEqual([...node.required].sort(), Object.keys(node.properties).sort())
        Object.values(node.properties).forEach(closed)
      }
      if (node.items) closed(node.items)
    }
    for (const [key, fullLabel, model, effort, stem] of jobs) {
      const call = r.calls.find(c => c.label === key)
      assert.equal(call.fullLabel, fullLabel)
      assert.equal(call.model, 'sonnet')
      assert.equal(call.effort, 'low')
      assert.ok(call.prompt.includes(`"$CODEX" exec --model ${model} -c model_reasoning_effort="${effort}" -c windows.sandbox="unelevated" -c approval_policy="never" --sandbox ${key === 'branch:seams' ? 'workspace-write' : 'read-only'} --cd "$(cygpath -w "${root}")"`), key)
      assert.ok(call.prompt.includes(`when the model differs from ${model}, and FAIL "effort mismatch: asked <a>, ran <b>" when effort differs from ${effort},`), key)
      assert.ok(call.prompt.includes(`/tmp/rb-codex/${stem}.packet.md`) && call.prompt.includes('<<<PACKET\nYou are Codex, doing this job for the flipped assignment'), key)
      assert.equal(call.schema.required.at(-1), 'blockers')
      closed(JSON.parse(call.prompt.split('with exactly this JSON, UTF-8 without a BOM:\n')[1].split('\n   Write /tmp/rb-codex/')[0]))
      // The tree check compares contents, not only status lines: a file already modified or untracked
      // before the job keeps its status line when the job changes it again. The hash is unfiltered:
      // .gitattributes' text=auto eol=lf makes a filtered hash read LF and CRLF content as the same.
      // Every tracked file is hashed, not only those status prints: the same normalization keeps a clean
      // tracked file clean in status after a rewrite of its line endings alone (round 18).
      assert.ok(call.prompt.includes(`and for every path git -C "${root}" ls-files --cached --others --exclude-standard prints (every tracked file, clean or not, and every untracked file that is not ignored, each path once`), key)
      assert.ok(!call.prompt.includes('for every path that status prints'), key)
      assert.ok(call.prompt.includes(`its content hash, git -C "${root}" hash-object --no-filters -- <path>`) && call.prompt.includes(`its index entry, git -C "${root}" ls-files --stage -- <path>`), key)
      assert.ok(!call.prompt.includes('hash-object -- <path>'), key)
      assert.ok(call.prompt.includes('prints the lines step 2 saved, the same git ls-files --cached --others --exclude-standard prints the paths step 2 recorded, and every path step 2 recorded has the content hash and the index entry step 2 saved (taken with the same git hash-object --no-filters and git ls-files --stage commands)'), key)
      // The owner's STOP file is never the job's change (the stop-at-reviewed test below).
      assert.ok(call.prompt.includes(`Leave ${acceptanceDir}/STOP out of both sides of this comparison`), key)
    }
    // Only the seam map writes, and only its own map; every other job writes nothing.
    const seams = r.calls.find(c => c.label === 'branch:seams').prompt
    assert.ok(seams.includes(`differs from what step 2 saved only in ${seamMap} and ${seamMap}.part, the only files this job may write: apart from those files, git status`))
    assert.ok(seams.includes(`never create, change or delete ${acceptanceDir}/STOP, which only the owner writes`))
    // The published map is complete, and each count equals its section's bullets: a zero count read
    // from a nonempty section would skip the branch gate.
    assert.ok(seams.includes(`${seamMap} exists, no ${seamMap}.part is left, and the map is complete`))
    assert.ok(seams.includes('and each count the result returns equals the number of bullets under its section, 0 for "None.".'))
    assert.ok(r.calls.find(c => c.label === '01 review:spec').prompt.includes('is exactly what step 2 saved: this job writes nothing: git status'))
    // The packet is the prompt a Claude agent of the role would have had.
    assert.ok(r.calls.find(c => c.label === '01 review:quality').prompt.includes('Dimension: code quality and test adequacy.'))
    assert.ok(seams.includes('Files on the seams') && seams.includes(`Otherwise write ${seamMap}.part`))
    // Unchanged: scouts, the profile check and the record steps on sonnet at low; the flipped gate on opus.
    for (const key of ['scout:plan', '01 dispatch', '01 profile', '01 record', 'branch:record']) assert.ok(r.calls.find(c => c.label === key).fullLabel.endsWith(' · sonnet low'), key)
    assert.equal(r.calls.find(c => c.label === '01 codex:r1').fullLabel, 'codex:r1 · opus high')
  })
  await test('normal: Claude reviews, verifies and maps the seams, unchanged', async () => {
    const r = await run({ args: { dryRun: false }, revise: true, branchRevise: true })
    for (const [key, fullLabel] of [['01 review:spec', 'review:spec · opus high'], ['01 review:quality', 'review:quality · sonnet high'], ['01 verify:r1', 'verify:r1 (2 findings) · sonnet high'], ['branch:verify:r1', 'branch:verify:r1 · opus high'], ['branch:seams', 'branch:seams · opus medium']]) {
      const call = r.calls.find(c => c.label === key)
      assert.equal(call.fullLabel, fullLabel)
      assert.ok(!call.prompt.includes('codex exec'), key)
    }
  })
  await test('flipped: a Codex job that reports a blocker stops the run there, and a STOP stops it at the next checkpoint', async () => {
    for (const label of ['01 review:quality', '01 verify:r1', 'branch:seams', 'branch:verify:r1']) {
      const r = await run({ ...flipped, revise: true, branchRevise: true, override: (key, value) => key === label ? { ...value, blockers: ['model mismatch: asked gpt-6-sol, ran gpt-6-astra'] } : value })
      assert.ok(r.result.stoppedAt, label)
      assert.equal(r.labels.at(-1), label)
      assert.ok(r.logs.some(line => line.includes('on Codex stopped: model mismatch: asked gpt-6-sol, ran gpt-6-astra')), label)
    }
    // The owner writes STOP while the two Codex reviews run: they pass (their tree check leaves STOP
    // out), the 'reviewed' checkpoint is saved and ends the run, and the relaunch resumes at the gate.
    const stop = await run({ ...flipped, stop: '01 checkpoint:reviewed' })
    assert.deepEqual(stop.result.stoppedAt, { task: 1, stage: 'reviewed' })
    assert.equal(stop.stages['01'], 'reviewed')
    assert.deepEqual(stop.labels.slice(-3), ['01 review:spec', '01 review:quality', '01 checkpoint:reviewed'])
    for (const key of ['01 review:spec', '01 review:quality']) assert.ok(stop.calls.find(c => c.label === key).prompt.includes(`Leave ${acceptanceDir}/STOP out of both sides of this comparison`), key)
    const resume = await run({ ...flipped, staleStop: true, plan: { stages: [{ ...stage('reviewed'), roles: 'flipped' }] } })
    assert.equal(resume.result.stoppedAt, null)
    assert.deepEqual(resume.labels.slice(2, 4), ['01 checkpoint:reviewed', '01 codex:r1'])
    assert.ok(!resume.labels.includes('01 review:spec') && !resume.labels.includes('01 review:quality'))
  })
  await test('a plan named X.MD reviews in <reviews_dir>/X, the folder the harness GetFileNameWithoutExtension names', async () => {
    const r = await run({ args: { plan: 'docs/plans/X.MD', phase: undefined } })
    assert.equal(r.result.stoppedAt, null)
    for (const key of ['scout:plan', '01 checkpoint:dispatched', '01 codex:r1']) {
      const prompt = r.calls.find(c => c.label === key).prompt
      assert.ok(prompt.includes('docs/reviews/impl/X/'), key)
      assert.ok(!prompt.includes('docs/reviews/impl/X.MD'), key)
    }
    // With no phase argument the phase is named after the plan the same way: X, never X.MD.
    assert.ok(r.calls.find(c => c.label === '01 record').prompt.includes(' of X. From the repository root:'))
  })
  // 1.0.7: the record steps stage a list the workflow computes. The prompt carries every candidate path
  // and three commands to run as given, and the agent returns what the last one printed as leftover; a
  // listed file still uncommitted stops the run, naming it (two of three 1.0.6 fixture dry runs left
  // task-01-notes.md or task-01-profile.md untracked while the record committed progress.md alone).
  const recordDir = 'docs/reviews/impl/2026-09-22-fixture-two-notes'
  const quotedList = names => names.map(n => `'${recordDir}/${n}'`).join(' ')
  const commandsFor = (names, message) => ({
    stage: `( for p in ${quotedList(names)}; do if [ -e '${root}'/"$p" ]; then git -C '${root}' add -- "$p" || exit 1; fi; done )`,
    commit: `( paths=(); for p in ${quotedList(names)}; do if [ -e '${root}'/"$p" ]; then paths+=("$p"); fi; done; printf '%s\\n' '${message}' | git -C '${root}' commit -F - -- "\${paths[@]}" )`,
    leftover: `git -C '${root}' status --porcelain --untracked-files=all -- ${quotedList(names)}`,
  })
  const taskNames = n => [1, 2].flatMap(round => ['.md', '.sha', '-response.md'].map(ext => `task-0${n}-round-${round}${ext}`)).concat([`task-0${n}-profile.md`, `task-0${n}-notes.md`, 'usage.csv', 'open-disagreements.md', 'progress.md'])
  await test('the task record prompt carries every candidate path and the exact stage, commit and leftover commands', () => {
    for (const n of [1, 2]) {
      const prompt = happy.calls.find(c => c.label === `0${n} record`).prompt
      const commands = commandsFor(taskNames(n), `Record the Codex reviews of fixture task ${n}`)
      assert.equal(taskNames(n).length, 11)
      for (const [name, command] of Object.entries(commands)) assert.ok(prompt.includes('\n' + command + '\n'), `task ${n} ${name}: ${command}`)
      assert.ok(!prompt.includes('Stage exactly these paths if they exist'), 'no staging left to the agent')
      assert.ok(prompt.includes('return everything it prints as leftover'))
    }
  })
  const branchNames = [1, 2].flatMap(round => ['.md', '.sha', '-response.md'].map(ext => `diff-${base}-round-${round}${ext}`)).concat(['branch-seams.md', 'branch-skipped.md', 'usage.csv', 'open-disagreements.md'])
  await test('the branch record prompt carries every candidate path and the exact commands', () => {
    const prompt = happy.calls.find(c => c.label === 'branch:record').prompt
    const commands = commandsFor(branchNames, 'Record the whole-branch Codex review of fixture')
    for (const [name, command] of Object.entries(commands)) assert.ok(prompt.includes('\n' + command + '\n'), `branch ${name}: ${command}`)
    assert.ok(prompt.includes(`\ngit -C '${root}' diff --cached --quiet -- ${quotedList(branchNames)}\n`), 'the nothing-staged check on the list')
    assert.ok(!prompt.includes('Stage exactly these paths if they exist'))
  })
  const leftover = `?? ${recordDir}/task-01-notes.md\n?? ${recordDir}/task-01-profile.md\n`
  await test('a task record that leaves a listed file uncommitted stops the run and names the files', async () => {
    const r = await run({ args: { dryRun: false }, override: (label, value) => label === '01 record' ? { ...value, leftover } : value })
    assert.equal(r.labels.at(-1), '01 record')
    assert.equal(r.result.stoppedAt.task, 1)
    assert.equal(r.result.stoppedAt.stage, 'record')
    for (const file of ['task-01-notes.md', 'task-01-profile.md']) assert.ok(r.result.stoppedAt.reason.includes(`${recordDir}/${file}`), file)
    assert.ok(r.result.stoppedAt.reason.includes(sha), 'the reason names the record commit')
    // The commit was made, so the task is recorded and not remaining.
    assert.deepEqual(r.result.ran.map(row => row.task), [1])
    assert.deepEqual(r.result.remaining, [2])
  })
  await test('an empty or blank leftover continues', async () => {
    for (const value of ['', '\n', undefined]) {
      const r = await run({ args: { dryRun: false }, override: (label, v) => /record$/.test(label) ? { ...v, leftover: value } : v })
      assert.equal(r.result.stoppedAt, null, JSON.stringify(value))
      assert.equal(r.labels.at(-1), 'branch:record')
    }
  })
  await test('a branch record that leaves a listed file uncommitted stops the run and names it', async () => {
    const r = await run({ args: { dryRun: false }, override: (label, value) => label === 'branch:record' ? { ...value, leftover: ` M ${recordDir}/usage.csv` } : value })
    assert.equal(r.result.stoppedAt.task, 'branch')
    assert.equal(r.result.stoppedAt.stage, 'record')
    assert.ok(r.result.stoppedAt.reason.includes(`${recordDir}/usage.csv`))
    assert.equal(r.result.branchRecord.commit, sha)
  })
  console.log(`execution mocks: ${passed} passed, 0 failed, 0 skipped`)
}
main().catch(error => { console.error(error); process.exitCode = 1 })
