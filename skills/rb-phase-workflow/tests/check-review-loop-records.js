const fs = require('fs'), vm = require('vm')
const p = require('path').resolve(__dirname, '../../../workflows/rb-review-loop.js')
const s = fs.readFileSync(p, 'utf8').replace('export const meta', 'const meta')

// Isolated review-loop regression mocks: no filesystem writes or live agents.
checkRecords().catch(error => {
  console.error(error)
  process.exitCode = 1
})

async function checkRecords() {
  const assert = require('assert/strict')
  const sha = 'a'.repeat(40)
  const shortSha = 'ABC1234'
  // 1.0.6: every launch names the repository root, and every agent prompt starts with it.
  const root = 'C:/work/fixture'
  const rootLine = `Repository root: ${root}. Work only inside this repository: every repository-relative path below is under ${root}. Use absolute paths and git -C "${root}", and never cd`
  const prompts = []
  const cases = [
    ['null result', null, ''],
    ['empty commit with old head', { commit: '', head: sha }, ''],
    ['non-SHA commit with old head', { commit: 'FAILED', head: sha }, ''],
    ['nothing staged with old head', { commit: 'NOTHING_TO_RECORD', head: sha }, ''],
    ['short commit', { commit: 'abcdef', head: sha }, ''],
    ['long commit', { commit: 'a'.repeat(41), head: sha }, ''],
    ['non-hex commit', { commit: 'z'.repeat(40), head: sha }, ''],
    ['whitespace commit', { commit: ' ' + sha, head: sha }, ''],
    ['already recorded with empty head', { commit: 'ALREADY_RECORDED', head: '' }, ''],
    ['already recorded with invalid head', { commit: 'ALREADY_RECORDED', head: 'FAILED' }, ''],
    ['already recorded with short head', { commit: 'ALREADY_RECORDED', head: 'abcdef' }, ''],
    ['already recorded with long head', { commit: 'ALREADY_RECORDED', head: 'a'.repeat(41) }, ''],
    ['new abbreviated SHA', { commit: shortSha, head: sha }, shortSha],
    ['new full SHA', { commit: sha, head: sha }, sha],
    ['new full SHA with its subject', { commit: sha + ' Record the Codex plan review', head: sha }, sha],
    ['already recorded abbreviated SHA', { commit: 'ALREADY_RECORDED', head: shortSha }, shortSha],
    ['already recorded full SHA', { commit: 'ALREADY_RECORDED', head: sha }, sha],
    // F1.1: a reused record's head given as "<sha> <subject>" counts as its sha.
    ['already recorded full SHA with its subject', { commit: 'ALREADY_RECORDED', head: sha + ' Record the Codex plan review' }, sha],
  ]
  const cfg = {
    skillVersion: '1.0.0', product: 'Fixture', spec: 'spec.md',
    reviewsDir: 'reviews', specReviewsDir: 'reviews/spec', exclude: [],
    staging: 'explicit paths', lastRound: 4,
    lastVerdict: 'APPROVE', lastResponseExists: true, missingKeys: [], root, cwdRoot: root,
    codexModel: 'gpt-6-astra', codexEffortSpec: 'xhigh', codexEffortSpecRecheck: 'high', codexEffortPlan: 'xhigh',
  }
  const finding = { id: 'F1', severity: 'P2', location: 'plan.md:1', summary: 'Fixture finding' }
  // A label is '<name> · <model> <effort>' (1.0.2); the mocks route on the name.
  const bare = label => label.split(' · ')[0]
  let passed = 0
  for (const branch of ['approve', 'recordOnly', 'nullVerifier', 'incompleteVerifier']) {
    for (const [name, record, expectedSha] of cases) {
      const context = `${branch}: ${name}`
      const labels = []
      const approve = branch === 'approve'
      const verifierFailure = branch.endsWith('Verifier')
      const result = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
        args: { kind: 'plan', path: 'plan.md', root, recordOnly: branch === 'recordOnly' },
        phase() {}, log() {},
        async agent(prompt, opts) { const label = bare(opts.label); prompts.push(prompt)
          labels.push(label)
          // 1.0.4: no prompt asks for a trailer or names a co-author key.
          assert.ok(!/co.?author/i.test(prompt), `${context}: ${label} names a co-author`)
          if (label === 'scout:config' || label === 'scout:rounds') return cfg
          if (label === 'gate:r5') return {
            exit: approve ? 0 : 3, verdict: approve ? 'APPROVE' : 'REVISE',
            findings: approve ? [] : [finding], questions: [], accountSwitched: false, note: 'Fixture',
          }
          if (label === 'verify:r5' && verifierFailure) return branch === 'nullVerifier' ? null : { verdicts: [] }
          if (label === 'record:r5') return record
          assert.fail(`${context}: unexpected dispatch ${label}`)
        },
      })
      assert.deepEqual(labels, ['scout:config', 'scout:rounds', 'gate:r5', ...(verifierFailure ? ['verify:r5'] : []), 'record:r5'], context)
      assert.deepEqual(JSON.parse(JSON.stringify(result.rounds)), [{
        round: 5, verdict: approve ? 'APPROVE' : 'REVISE', findings: approve ? 0 : 1,
        fixed: [], declined: [], needsOwner: [], commits: expectedSha ? [expectedSha] : [],
      }], context)
      assert.equal(result.final, approve && expectedSha ? 'APPROVE' : 'NEEDS_OWNER', context)
      if (approve && expectedSha) assert.equal(result.stoppedAt, null, context)
      else {
        assert.ok(result.stoppedAt, context)
        if (!approve) assert.match(result.stoppedAt, expectedSha ? /document was not edited/ : /record failed/, context)
      }
      passed++
    }
  }
  // Exercise the fixer through the real workflow body, including partial commits.
  // Expected SHAs are explicit so the assertions do not repeat the workflow's filter.
  const reviewSha = sha
  const documentSha = 'b'.repeat(40)
  const responseSha = 'c'.repeat(40)
  const fixedRow = { id: finding.id, disposition: 'fixed', detail: 'Corrected plan.md:1' }
  const declinedRow = { id: finding.id, disposition: 'declined', detail: 'Already covered at plan.md:2' }
  const fixed = {
    commits: [reviewSha, documentSha, responseSha], rows: [fixedRow],
    blockers: [], summary: 'Fixed the finding and recorded the response',
  }
  const failure = (commits, summary) => ({ commits, rows: [fixedRow], blockers: [summary], summary })
  const fixerCases = [
    ['null fixer', null, []],
    ['empty commits and rows', { ...fixed, commits: [], rows: [] }, []],
    ['failed commit a', failure([], 'Review commit failed'), []],
    ['failed commit b', failure([reviewSha], 'Document commit failed'), [reviewSha]],
    ['response write failed after a and b', failure([reviewSha, documentSha], 'Response write failed'), [reviewSha, documentSha]],
    ['failed commit c', failure([reviewSha, documentSha], 'Response commit failed'), [reviewSha, documentSha]],
    ['blocker despite three commits', { ...fixed, blockers: ['Final operation failed'] }, fixed.commits],
    ['omitted disposition row', { ...fixed, rows: [] }, fixed.commits],
    ['duplicate disposition ids', { ...fixed, rows: [fixedRow, fixedRow] }, fixed.commits],
    ['unexpected disposition id', { ...fixed, rows: [fixedRow, { ...declinedRow, id: 'UNKNOWN' }] }, fixed.commits],
    ['fixed response with only two commits', { ...fixed, commits: [reviewSha, documentSha] }, [reviewSha, documentSha]],
    ['one commit without blockers', { ...fixed, commits: [reviewSha] }, [reviewSha]],
    ['blank commit', { ...fixed, commits: [reviewSha, '', documentSha] }, [reviewSha, documentSha]],
    ['non-SHA commit', { ...fixed, commits: [reviewSha, 'FAILED', documentSha] }, [reviewSha, documentSha]],
    ['short commit', { ...fixed, commits: [reviewSha, 'abcdef', documentSha] }, [reviewSha, documentSha]],
    ['long commit', { ...fixed, commits: [reviewSha, 'c'.repeat(41), documentSha] }, [reviewSha, documentSha]],
    ['whitespace commit', { ...fixed, commits: [reviewSha, ' ' + responseSha, documentSha] }, [reviewSha, documentSha]],
    ['all declined with two commits', { ...fixed, commits: [reviewSha, responseSha], rows: [declinedRow] }, [reviewSha, responseSha], 'declined'],
    ['fixed with three commits', fixed, fixed.commits, 'fixed'],
    ['commits returned with their subjects', { ...fixed, commits: fixed.commits.map(c => c + ' Fixture subject') }, fixed.commits, 'fixed'],
  ]
  for (const [name, fix, expectedCommits, disposition] of fixerCases) {
    const context = `fixer: ${name}`
    const labels = []
    const result = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
      args: { kind: 'plan', path: 'plan.md', root },
      phase() {}, log() {},
      async agent(prompt, opts) { const label = bare(opts.label); prompts.push(prompt)
        labels.push(label)
        assert.ok(!/co.?author/i.test(prompt), `${context}: ${label} names a co-author`)
        if (label === 'scout:config' || label === 'scout:rounds') return cfg
        if (label === 'gate:r5') {
          // 1.0.8: the harness switches the login itself on a usage limit and exits 5 when every stored
          // login is limited; the gate never switches, copies an auth file or reruns the command.
          assert.ok(prompt.includes("Exit 5 means Codex's usage limit is reached on every login stored on this machine") && prompt.includes('codex-account.ps1 -Other'), context)
          assert.ok(!prompt.includes('backup.json') && !prompt.includes('-Use <that name>') && !prompt.includes('~/.codex/sessions'), context)
          return { exit: 3, verdict: 'REVISE', findings: [finding], questions: [], accountSwitched: false, note: context }
        }
        if (label === 'verify:r5') return { verdicts: [{
          id: finding.id, confirmed: disposition !== 'declined', needsOwner: false,
          evidence: disposition === 'declined' ? declinedRow.detail : 'Confirmed at plan.md:1',
        }] }
        if (label === 'fix:r5') return fix
        if (disposition && label === 'gate:r6') {
          assert.match(prompt, /-Plan plan\.md -Round 6/, context)
          assert.doesNotMatch(prompt, /Previous response, before running the command/, context)
          return { exit: 0, verdict: 'APPROVE', findings: [], questions: [], accountSwitched: false, note: context }
        }
        if (disposition && label === 'record:r6') return { commit: shortSha, head: shortSha }
        assert.fail(`${context}: unexpected dispatch ${label}`)
      },
    })
    assert.deepEqual(labels, [
      'scout:config', 'scout:rounds', 'gate:r5', 'verify:r5', 'fix:r5',
      ...(disposition ? ['gate:r6', 'record:r6'] : []),
    ], context)
    const expectedRounds = [{
      round: 5, verdict: 'REVISE', findings: 1,
      fixed: disposition === 'fixed' ? [finding.id] : [],
      declined: disposition === 'declined' ? [finding.id] : [],
      needsOwner: [], commits: expectedCommits,
    }]
    if (disposition) expectedRounds.push({
      round: 6, verdict: 'APPROVE', findings: 0,
      fixed: [], declined: [], needsOwner: [], commits: [shortSha],
    })
    assert.deepEqual(JSON.parse(JSON.stringify(result.rounds)), expectedRounds, context)
    assert.equal(result.final, disposition ? 'APPROVE' : 'NEEDS_OWNER', context)
    if (disposition) assert.equal(result.stoppedAt, null, context)
    else assert.match(result.stoppedAt, /round 5 is unfixed and possibly unrecorded:/, context)
    passed++
  }

  // Complete the early-stop cases prescribed alongside the fixer regressions.
  for (const [name, config, gate] of [
    ['null scout', null, null],
    ['missing config key', { ...cfg, missingKeys: ['commit.staging'] }, null],
    ['null gate', cfg, null],
    ['gate failure', cfg, { exit: 4, verdict: 'NONE' }],
    ['exit 2 APPROVE', cfg, { exit: 2, verdict: 'APPROVE' }],
    ['exit 9 REVISE', cfg, { exit: 9, verdict: 'REVISE' }],
    ['live DRYRUN', cfg, { exit: 0, verdict: 'DRYRUN' }],
  ]) {
    const context = `early stop: ${name}`
    const labels = []
    const configFailed = !config || config.missingKeys.length > 0
    const result = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
      args: { kind: 'plan', path: 'plan.md', root },
      phase() {}, log() {},
      async agent(prompt, opts) { const label = bare(opts.label); prompts.push(prompt)
        labels.push(label)
        if (label === 'scout:config' || label === 'scout:rounds') return config
        if (label === 'gate:r5' && !configFailed) return gate && {
          ...gate, findings: [], questions: [], accountSwitched: false, note: context,
        }
        assert.fail(`${context}: unexpected dispatch ${label}`)
      },
    })
    assert.deepEqual(labels, ['scout:config', ...(configFailed ? [] : ['scout:rounds', 'gate:r5'])], context)
    assert.deepEqual(JSON.parse(JSON.stringify(result.rounds)), configFailed ? [] : [{
      round: 5, verdict: 'NONE', findings: 0, fixed: [], declined: [], needsOwner: [], commits: [],
    }], context)
    assert.equal(result.final, 'NEEDS_OWNER', context)
    assert.ok(result.stoppedAt, context)
    passed++
  }
  // 1.0.7: the record step stages a list the workflow computes. The prompt carries the round's four
  // candidate paths and the commands to run as given; the agent returns what the last one printed as
  // leftover, and a listed file still uncommitted stops the loop, naming it.
  const listed = ['reviews/plan/plan-round-5.md', 'reviews/plan/plan-round-5.sha', 'reviews/plan/plan-round-4-response.md', 'reviews/plan/usage.csv'].map(f => `'${f}'`).join(' ')
  const recordCommands = {
    stage: `( for p in ${listed}; do if [ -e '${root}'/"$p" ]; then git -C '${root}' add -- "$p" || exit 1; fi; done )`,
    staged: `git -C '${root}' diff --cached --quiet -- ${listed}`,
    commit: `( paths=(); for p in ${listed}; do if [ -e '${root}'/"$p" ]; then paths+=("$p"); fi; done; printf '%s\\n' 'Record the Codex plan review of plan: round 5 APPROVE' | git -C '${root}' commit -F - -- "\${paths[@]}" )`,
    leftover: `git -C '${root}' status --porcelain --untracked-files=all -- ${listed}`,
  }
  for (const [name, leftover, stops] of [['empty leftover', '', false], ['blank leftover', '\n', false], ['a listed file left untracked', '?? reviews/plan/plan-round-4-response.md\n', true]]) {
    const context = `record staging: ${name}`
    let recordPrompt = ''
    const result = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
      args: { kind: 'plan', path: 'plan.md', root },
      phase() {}, log() {},
      async agent(prompt, opts) { const label = bare(opts.label); prompts.push(prompt)
        if (label === 'scout:config' || label === 'scout:rounds') return cfg
        if (label === 'gate:r5') return { exit: 0, verdict: 'APPROVE', findings: [], questions: [], accountSwitched: false, note: context }
        if (label === 'record:r5') { recordPrompt = prompt; return { commit: sha, head: sha, leftover } }
        assert.fail(`${context}: unexpected dispatch ${label}`)
      },
    })
    for (const [key, command] of Object.entries(recordCommands)) assert.ok(recordPrompt.includes('\n' + command + '\n'), `${context}: ${key} ${command}`)
    assert.ok(!recordPrompt.includes('Stage exactly these paths if they exist'), context)
    assert.ok(recordPrompt.includes('return everything it prints as leftover'), context)
    assert.deepEqual(JSON.parse(JSON.stringify(result.rounds)), [{ round: 5, verdict: 'APPROVE', findings: 0, fixed: [], declined: [], needsOwner: [], commits: [sha] }], context)
    if (stops) {
      assert.equal(result.final, 'NEEDS_OWNER', context)
      assert.ok(result.stoppedAt.includes('reviews/plan/plan-round-4-response.md') && result.stoppedAt.includes(sha), `${context}: ${result.stoppedAt}`)
    } else {
      assert.equal(result.final, 'APPROVE', context)
      assert.equal(result.stoppedAt, null, context)
    }
    passed++
  }
  // 1.0.7 (Codex review of efca5fe..2dc85c5, P1): a REVISE round records through the fixer, so its
  // recording commits a (the review) and c (the response) run computed commands as the record step
  // does, and the fixer returns leftover over both lists. A listed file still uncommitted stops the
  // loop before the next gate, naming it; the next round's list would no longer carry it.
  const fixListA = ['reviews/plan/plan-round-5.md', 'reviews/plan/plan-round-5.sha', 'reviews/plan/plan-round-4-response.md', 'reviews/plan/usage.csv'].map(f => `'${f}'`).join(' ')
  const fixListC = `'reviews/plan/plan-round-5-response.md'`
  const fixCommands = {
    stageA: `( for p in ${fixListA}; do if [ -e '${root}'/"$p" ]; then git -C '${root}' add -- "$p" || exit 1; fi; done )`,
    commitA: `( paths=(); for p in ${fixListA}; do if [ -e '${root}'/"$p" ]; then paths+=("$p"); fi; done; printf '%s\\n' 'Record the Codex plan review of plan: round 5 REVISE' | git -C '${root}' commit -F - -- "\${paths[@]}" )`,
    stageC: `( for p in ${fixListC}; do if [ -e '${root}'/"$p" ]; then git -C '${root}' add -- "$p" || exit 1; fi; done )`,
    commitC: `( paths=(); for p in ${fixListC}; do if [ -e '${root}'/"$p" ]; then paths+=("$p"); fi; done; printf '%s\\n' 'Record the response to the plan plan review round 5' | git -C '${root}' commit -F - -- "\${paths[@]}" )`,
    leftover: `git -C '${root}' status --porcelain --untracked-files=all -- ${fixListA} ${fixListC}`,
  }
  for (const [name, leftover, stops, blocked] of [
    ['empty leftover', '', false, false],
    ['blank leftover', '\n', false, false],
    ['the round-5 .sha left untracked', '?? reviews/plan/plan-round-5.sha\n', true, false],
    ['the response left modified', ' M reviews/plan/plan-round-5-response.md\n', true, false],
    ['a failed fixer with a leftover', '?? reviews/plan/plan-round-5.sha\n', true, true],
  ]) {
    const context = `fixer record staging: ${name}`
    const labels = []
    let fixPrompt = ''
    const fixResult = blocked
      ? { commits: [reviewSha], rows: [fixedRow], blockers: ['Document commit failed'], summary: 'Document commit failed', leftover }
      : { ...fixed, leftover }
    const result = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
      args: { kind: 'plan', path: 'plan.md', root },
      phase() {}, log() {},
      async agent(prompt, opts) { const label = bare(opts.label); prompts.push(prompt)
        labels.push(label)
        if (label === 'scout:config' || label === 'scout:rounds') return cfg
        if (label === 'gate:r5') return { exit: 3, verdict: 'REVISE', findings: [finding], questions: [], accountSwitched: false, note: context }
        if (label === 'verify:r5') return { verdicts: [{ id: finding.id, confirmed: true, needsOwner: false, evidence: 'Confirmed at plan.md:1' }] }
        if (label === 'fix:r5') { fixPrompt = prompt; return fixResult }
        if (label === 'gate:r6') return { exit: 0, verdict: 'APPROVE', findings: [], questions: [], accountSwitched: false, note: context }
        if (label === 'record:r6') return { commit: shortSha, head: shortSha, leftover: '' }
        assert.fail(`${context}: unexpected dispatch ${label}`)
      },
    })
    for (const [key, command] of Object.entries(fixCommands)) assert.ok(fixPrompt.includes('\n' + command + '\n'), `${context}: ${key} ${command}`)
    assert.ok(!/staging \S+plan-round-5\.md/.test(fixPrompt), `${context}: commit a still delegates its staging`)
    assert.ok(!fixPrompt.includes(`staging reviews/plan/plan-round-5-response.md and nothing else`), `${context}: commit c still delegates its staging`)
    assert.ok(fixPrompt.includes('return everything it prints as leftover'), context)
    // Commit b edits the document and keeps its own staging: it is not a recording commit.
    assert.ok(fixPrompt.includes('staging plan.md and nothing else'), context)
    assert.deepEqual(labels, ['scout:config', 'scout:rounds', 'gate:r5', 'verify:r5', 'fix:r5', ...(stops ? [] : ['gate:r6', 'record:r6'])], context)
    if (stops) {
      assert.equal(result.final, 'NEEDS_OWNER', context)
      const file = leftover.trim().split(/\s+/).pop()
      assert.ok(result.stoppedAt.includes(file), `${context}: ${result.stoppedAt}`)
      assert.equal(result.rounds.length, 1, context)
      assert.deepEqual(JSON.parse(JSON.stringify(result.rounds[0].commits)), fixResult.commits, context)
    } else {
      assert.equal(result.final, 'APPROVE', context)
      assert.equal(result.stoppedAt, null, context)
    }
    passed++
  }
  console.log(`record mocks: ${passed} passed, 0 failed, 0 skipped`)

  let dryPassed = 0
  for (const [verdict, exit] of [['DRYRUN', 0], ['APPROVE', 0], ['REVISE', 3], ['DRYRUN', 2]]) {
    const context = `dryRun: ${verdict} exit ${exit}`
    const labels = []
    const success = verdict === 'DRYRUN' && exit === 0
    const result = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
      args: { kind: 'plan', path: 'plan.md', phase: 'Phase 6', dryRun: true, root },
      phase() {}, log() {},
      async agent(prompt, opts) { const label = bare(opts.label); prompts.push(prompt)
        labels.push(label)
        if (label === 'scout:config' || label === 'scout:rounds') return { ...cfg, lastResponseExists: false }
        if (label === 'gate:r4') {
          assert.match(prompt, /-Plan plan\.md -Round 4[^\n]* -DryRun/, context)
          assert.match(prompt, /Do not edit anything and do not commit anything/, context)
          assert.doesNotMatch(prompt, /Previous response, before running the command/, context)
          return {
            exit, verdict, findings: verdict === 'REVISE' ? [finding] : [],
            questions: [], accountSwitched: false, note: context,
          }
        }
        assert.fail(`${context}: unexpected dispatch ${label}`)
      },
    })
    assert.deepEqual(labels, ['scout:config', 'scout:rounds', 'gate:r4'], context)
    assert.deepEqual(JSON.parse(JSON.stringify(result)), {
      kind: 'plan', document: 'plan.md', phase: 'Phase 6',
      rounds: [{
        round: 4, verdict: success ? 'DRYRUN' : 'NONE', findings: 0,
        fixed: [], declined: [], needsOwner: [], commits: [],
      }],
      final: success ? 'APPROVE' : 'NEEDS_OWNER',
      stoppedAt: success ? null : context, dryRun: true, skillVersion: '1.0.0',
    }, context)
    dryPassed++
  }
  console.log(`dry-run mocks: ${dryPassed} passed, 0 failed, 0 skipped`)

  // The Skill tool passes args as one string; the script parses a JSON object string and nothing else.
  let argsPassed = 0
  const runRaw = (raw, config = {}) => {
    const calls = [], logs = []
    return new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
      args: raw, phase() {}, log: line => logs.push(line),
      async agent(prompt, opts) {
        calls.push({ ...opts, prompt })
        prompts.push(prompt)
        if (['scout:config', 'scout:rounds'].includes(bare(opts.label))) return { ...cfg, lastResponseExists: false, ...config }
        if (/^gate:r\d+$/.test(bare(opts.label))) return { exit: 0, verdict: 'DRYRUN', findings: [], questions: [], accountSwitched: false, note: 'args' }
        assert.fail(`args: unexpected dispatch ${opts.label}`)
      },
    }).then(result => ({ result: JSON.parse(JSON.stringify(result)), calls, logs }))
  }
  const dryArgs = { kind: 'plan', path: 'plan.md', phase: 'Phase 6', dryRun: true, root }
  const fromString = await runRaw(JSON.stringify(dryArgs))
  assert.deepEqual(fromString.result, (await runRaw(dryArgs)).result)
  assert.equal(fromString.result.final, 'APPROVE')
  argsPassed++
  for (const raw of ['not json', '[1]', '"plan"', 42]) {
    await assert.rejects(runRaw(raw), /args must be an object or a JSON object string/, JSON.stringify(raw))
    argsPassed++
  }
  // Every launch example SKILL.md prints is strict JSON that both parsers take as one string, unchanged:
  // the first agent call (the config scout) proves the args parsed, and a bare-key literal still stops.
  const skillText = fs.readFileSync(require('path').resolve(__dirname, '../SKILL.md'), 'utf8')
  const examples = [...skillText.matchAll(/`(\{"[^`]*\})`/g)].map(m => m[1])
  assert.ok(examples.some(e => e.includes('"kind"')) && examples.some(e => e.includes('"tasks"')), 'SKILL.md prints review-loop and execution launch examples')
  const scripts = { loop: s, exec: fs.readFileSync(require('path').resolve(__dirname, '../../../workflows/rb-phase-execution.js'), 'utf8').replace('export const meta', 'const meta') }
  const parsesUpToScout = (script, raw) => new vm.Script('(async () => {\n' + script + '\n})()', { filename: 'launch-example' }).runInNewContext({
    args: raw, phase() {}, log() {}, parallel: async () => [], pipeline: async () => [],
    async agent(prompt, opts) { throw new Error('ARGS_PARSED at ' + opts.label) },
  })
  for (const example of [...examples, '{ kind: "spec", phase: "Phase 0" }']) {
    const script = example.includes('"kind"') || example.startsWith('{ kind') ? scripts.loop : scripts.exec
    const expected = example.startsWith('{ kind') ? /args must be an object or a JSON object string/ : /ARGS_PARSED at scout:config/
    await assert.rejects(parsesUpToScout(script, example), expected, example)
    argsPassed++
  }
  const mapped = await runRaw(dryArgs, { modelOpus: '', modelSonnet: 'claude-sonnet-test' })
  assert.deepEqual(mapped.calls.map(c => c.model), ['sonnet', 'claude-sonnet-test', 'claude-sonnet-test'])
  argsPassed++
  // 1.0.2: every label ends with the model and the effort the call runs on, as the models block resolves
  // it; 1.0.5: the gate's ends with the Codex model and the effort of its round instead.
  assert.deepEqual(mapped.calls.map(c => c.label), ['scout:config · sonnet low', 'scout:rounds · claude-sonnet-test low', 'gate:r4 · gpt-6-astra xhigh'])
  argsPassed++
  // 1.0.5: a spec's gate row shows its first-round effort in round 1 and its recheck effort after it.
  for (const [lastRound, label] of [[0, 'gate:r1 · gpt-6-astra xhigh'], [2, 'gate:r2 · gpt-6-astra high']]) {
    const spec = await runRaw({ kind: 'spec', dryRun: true, root }, { lastRound })
    assert.deepEqual(spec.calls.map(c => c.label), ['scout:config · sonnet low', 'scout:rounds · sonnet low', label])
    assert.ok(!spec.calls.some(c => Object.hasOwn(c, 'shows')))
    argsPassed++
  }
  // 1.0.5: an empty exclude list is left out of the harness command, never passed as "".
  const excluded = await runRaw(dryArgs)
  assert.ok(excluded.calls[2].prompt.includes(' -Round 4 -Exclude "plan.md,reviews/plan" -DryRun'))
  const noExclude = await runRaw({ ...dryArgs, exclude: [] })
  assert.ok(noExclude.calls[2].prompt.includes(' -Round 4 -DryRun') && !noExclude.calls[2].prompt.includes('-Exclude'))
  argsPassed++
  // 1.0.6: the review loop's verifier and fixer run on opus at medium; a round's labels say so.
  const roundLabels = []
  const revised = await new vm.Script('(async () => {\n' + s + '\n})()', { filename: p }).runInNewContext({
    args: { kind: 'plan', path: 'plan.md', root }, phase() {}, log() {},
    async agent(prompt, opts) {
      const label = bare(opts.label)
      roundLabels.push(opts.label)
      prompts.push(prompt)
      if (label === 'scout:config' || label === 'scout:rounds') return cfg
      if (label === 'gate:r5') return { exit: 3, verdict: 'REVISE', findings: [finding], questions: [], accountSwitched: false, note: 'labels' }
      if (label === 'verify:r5') return { verdicts: [{ id: finding.id, confirmed: true, needsOwner: false, evidence: 'Confirmed at plan.md:1' }] }
      if (label === 'fix:r5') return fixed
      if (label === 'gate:r6') return { exit: 0, verdict: 'APPROVE', findings: [], questions: [], accountSwitched: false, note: 'labels' }
      if (label === 'record:r6') return { commit: shortSha, head: shortSha }
      assert.fail(`labels: unexpected dispatch ${label}`)
    },
  })
  assert.equal(revised.final, 'APPROVE')
  assert.deepEqual(roundLabels, ['scout:config · sonnet low', 'scout:rounds · sonnet low', 'gate:r5 · gpt-6-astra xhigh', 'verify:r5 · opus medium', 'fix:r5 · opus medium', 'gate:r6 · gpt-6-astra xhigh', 'record:r6 · sonnet low'])
  argsPassed++
  // 1.0.6: a launch without an absolute root stops before any agent; a root git does not confirm stops
  // at the config scout; a session in another repository is logged and the loop stays in the root.
  for (const [value, message] of [[undefined, /args.root is required/], ['docs/project', /args.root must be an absolute path/]]) {
    await assert.rejects(runRaw({ ...dryArgs, root: value }), message)
    argsPassed++
  }
  const wrongRoot = await runRaw(dryArgs, { root: 'C:/work' })
  assert.deepEqual(wrongRoot.calls.map(c => bare(c.label)), ['scout:config'])
  assert.equal(wrongRoot.result.final, 'NEEDS_OWNER')
  assert.equal(wrongRoot.result.stoppedAt, 'args.root C:/work/fixture is not the top level of a git repository (git -C names C:/work)')
  argsPassed++
  const elsewhere = await runRaw(dryArgs, { cwdRoot: 'C:/work/other' })
  assert.equal(elsewhere.result.final, 'APPROVE')
  assert.ok(elsewhere.logs.includes(`the launching session is in C:/work/other, not in ${root}; every agent works in ${root}`))
  argsPassed++
  // 1.0.6: every agent prompt the mocks of this file received starts with the pinned root, and the
  // harness is called with it as -Root: one loop over all of them.
  assert.ok(prompts.length > 150, 'prompts recorded: ' + prompts.length)
  for (const prompt of prompts) assert.ok(prompt.startsWith(rootLine), prompt.slice(0, 120))
  assert.ok(excluded.calls[2].prompt.includes(`codex-review.ps1" -Root "${root}" -Config "`))
  argsPassed++
  // 1.0.6: the review folder and the stem are the script's, from the config's raw reviews_dir or
  // spec_reviews_dir and the document's path; the rounds scout counts rounds there, and the config
  // scout composes no folder (one wrote it with a stray suffix and its round 1 overwrote a recorded one).
  const scouts = await runRaw(dryArgs, { reviewsDir: 'reviews\\' })
  assert.ok(!scouts.calls[0].prompt.includes('lastRound') && !scouts.calls[0].prompt.includes('reviewDir ='), 'the config scout counts no rounds and composes no folder')
  assert.ok(scouts.calls[1].prompt.includes('The review folder is reviews/plan and the stem is plan; use both exactly as written here'))
  assert.ok(scouts.calls[2].prompt.includes(' -Round 4 -Exclude "plan.md,reviews/plan" -DryRun'))
  const specScouts = await runRaw({ kind: 'spec', dryRun: true, root, path: 'docs/design.md' })
  assert.ok(specScouts.calls[1].prompt.includes('The review folder is reviews/spec and the stem is design; use both exactly as written here'))
  // An uppercase extension is dropped as the harness drops it: docs/Design.MD gives Design, not Design.MD.
  const upperPlan = await runRaw({ ...dryArgs, path: 'docs/Plan.MD' })
  assert.ok(upperPlan.calls[1].prompt.includes('The review folder is reviews/Plan and the stem is plan; use both exactly as written here'))
  const upperSpec = await runRaw({ kind: 'spec', dryRun: true, root, path: 'docs/Design.MD' })
  assert.ok(upperSpec.calls[1].prompt.includes('The review folder is reviews/spec and the stem is Design; use both exactly as written here'))
  argsPassed++
  // With no phase argument the phase is named after the document the same way: Plan, never Plan.MD.
  const { phase: _phase, ...noPhase } = dryArgs
  const upperPhase = await runRaw({ ...noPhase, path: 'docs/Plan.MD' })
  assert.equal(upperPhase.result.phase, 'Plan')
  assert.ok(upperPhase.calls[2].prompt.includes('review gate for Plan in dry-run mode'))
  argsPassed++
  console.log(`args and models mocks: ${argsPassed} passed, 0 failed, 0 skipped`)
}
