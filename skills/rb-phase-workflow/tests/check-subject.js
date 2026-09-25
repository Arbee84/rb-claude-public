// Proves the execution workflow's subjectOf shortens a real heading and leaves a short one alone.
//     node skills/rb-phase-workflow/tests/check-subject.js workflows/rb-phase-execution.js
const fs = require('fs')
const vm = require('vm')
const assert = require('assert/strict')
const target = process.argv[2] || 'workflows/rb-phase-execution.js'
const src = fs.readFileSync(target, 'utf8')
const found = src.match(/const subjectOf = t => \{[\s\S]*?\n\}/)
if (!found) { console.error('no subjectOf in ' + target); process.exit(1) }
const subjectOf = eval('(' + found[0].slice('const subjectOf = '.length) + ')')
const cases = [
  ["The Codex runner, the gate prompt and this repository's config (Codex writes it; the session drives one `codex exec` by hand)", 'The Codex runner'],
  ['Write the first note', 'Write the first note'],
  ['Write the second note', 'Write the second note'],
  ['The skill skeleton, the config contract and its checker', 'The skill skeleton'],
  ['Migrate None Will Rise to the skill (after phase 6 has executed)', 'Migrate None Will Rise to the'],
  ['Phase 0: first-time setup on an empty project', 'Phase 0'],
  ['Extending the forge menu; the daily shop comes later', 'Extending the forge menu'],
  ['   Spaced   out   heading   ', 'Spaced out heading'],
  [': starts with a separator', ': starts with a separator'],
  ['', ''],
]
let bad = 0
for (const pair of cases) {
  const got = subjectOf(pair[0])
  if (got !== pair[1]) {
    console.error('subjectOf(' + JSON.stringify(pair[0]) + ') = ' + JSON.stringify(got) + ', wanted ' + JSON.stringify(pair[1]))
    bad += 1
  }
}
if (bad > 0) { console.error(bad + ' of ' + cases.length + ' cases failed'); process.exit(1) }
console.log('subjectOf: ' + cases.length + ' cases pass')
if (!/const row = \{[^\n]*\bfullTitle: task\.title\b/.test(src)) {
  console.error('task row does not carry fullTitle: task.title'); process.exit(1)
}
if (!/ran: results[^\n]*\.map\(r => \(\{[^\n]*\bfullTitle: r\.fullTitle\b/.test(src)) {
  console.error('ran map does not carry fullTitle: r.fullTitle'); process.exit(1)
}
console.log('ran carries fullTitle')
// 1.0.5: the group title is short enough for a phone, 'Task N · <subject> · <percent of the phase done>%'.
if (!/const G = `Task \$\{task\.n\} · \$\{subjectOf\(task\.title\)\} · \$\{pct\(doneW\(\)\)\}%`/.test(src)) {
  console.error('group title is not Task N · <subject> · <percent done>%'); process.exit(1)
}
console.log('group title uses subjectOf')
if (!src.includes('| Task | Subject | Base | Head | Codex | Open | Notes |') || !src.includes('subject "${row.title}"')) {
  console.error('record prompt lacks the Subject column'); process.exit(1)
}
console.log('record prompt carries the Subject column')
if (!src.includes('when the file exists with the older six-column header, first widen its header, its separator and every existing row with an empty Subject cell, changing nothing else, then write this task\'s row')) {
  console.error('record prompt lacks the six-column widening instruction'); process.exit(1)
}
console.log('record prompt carries the six-column widening instruction')

// Regression: the static checks above only look at fullTitle's presence, never its value, so a revert
// of Step 3's row initializer (back to `title: task.title`) still passes them while both the record
// prompt's subject and the returned `ran` title silently regain the whole heading. Run the workflow
// for real, with a heading long enough to shorten (the same pair the subjectOf table above checks),
// and assert the shortened subject reaches both outputs while fullTitle keeps the whole heading.
async function verifyRowWiring() {
  const [longTitle, shortSubject] = cases.find(pair => pair[0] === 'Phase 0: first-time setup on an empty project')
  const script = new vm.Script('(async () => {\n' + src.replace('export const meta', 'const meta') + '\n})()', { filename: target })
  const sha = 'abcdef1234567890', base = '1234567'
  const cfg = { skillVersion: '1.0.0', product: 'Fixture', description: 'One note', spec: 'docs/spec.md', reviewsDir: 'docs/reviews/impl', verificationCommands: ['exit 0'], suiteShape: 'Every count is zero', pythonRoot: '', pythonAllow: [], exclude: [], textRules: [], staging: 'explicit paths', randomnessRoot: '', randomnessAllowed: [], simTypeRoots: [], root: 'C:/work/fixture', cwdRoot: 'C:/work/fixture', missingKeys: [] }
  const suite = { gutTests: 0, gutScripts: 0, gutFailing: 0, forgePassed: 0, forgeSkipped: 0, toolsPassed: 0, forgeHalf: 'not-run' }
  // A second, not-run task keeps allDone false so the whole-branch review is skipped: only task 1's
  // record prompt and returned row matter here.
  const plan = { tasks: [{ n: 1, title: longTitle, lineStart: 1, lineEnd: 2, suggestedModel: 'sonnet', suggestedEffort: 'medium' }, { n: 2, title: 'Write the second note', lineStart: 3, lineEnd: 4, suggestedModel: 'sonnet', suggestedEffort: 'medium' }], sharedStart: 1, sharedEnd: 1, doneTasks: [], doneRoles: [], head: base, phaseBase: base, stages: [] }
  const args = { plan: 'docs/plans/2026-09-22-fixture-phase-0.md', phase: 'fixture', dryRun: true, tasks: [1], root: 'C:/work/fixture' }
  const recordPrompts = [], groups = new Set()
  const result = await script.runInNewContext({
    args, log: () => {}, phase: () => {},
    parallel: thunks => Promise.all(thunks.map(thunk => thunk())),
    async agent(prompt, opts) {
      // A task's labels carry no task number since 1.0.5; its group title does.
      const label = opts.label.split(' · ')[0].split(' (')[0]
      if (opts.phase) groups.add(opts.phase)
      if (label === 'scout:config') return cfg
      if (label === 'scout:plan') return plan
      if (label === 'dispatch') return { base, foreignCommits: [], model: 'sonnet', effort: 'medium', reason: 'Fixture', filesToRead: [], specSections: [] }
      if (label.startsWith('checkpoint:')) return { stop: false, head: sha }
      if (label === 'implement') return { commits: [sha], suite, deviations: [], filesOutsideList: [], blockers: [], summary: 'Implemented' }
      if (label === 'profile') return { verdict: 'PASS', failures: [], warnings: [] }
      if (label.startsWith('review:')) return { findings: [] }
      if (label.startsWith('codex:')) return { exit: 0, verdict: 'DRYRUN', findings: [], questions: [], reviewFile: 'saved.md', accountSwitched: false, note: 'Fixture gate' }
      if (label === 'record') { recordPrompts.push(prompt); return { commit: sha, head: sha } }
      throw new Error('Unexpected label ' + label)
    },
  })
  assert.equal(result.ran.length, 1, 'one task ran')
  assert.equal(result.ran[0].title, shortSubject, 'ran[0].title must carry the shortened subject')
  assert.equal(result.ran[0].fullTitle, longTitle, 'ran[0].fullTitle must carry the whole heading')
  assert.ok(new RegExp('subject "' + shortSubject.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '", base').test(recordPrompts[0]), 'record prompt must carry the shortened subject, not the whole heading')
  assert.deepEqual([...groups], ['Task 1 · ' + shortSubject + ' · 0%'], 'every call of the task carries the short group title')
  console.log('row wiring: subjectOf reaches ran.title, the record prompt and the group title; fullTitle keeps the heading')
}
verifyRowWiring().catch(error => { console.error(error); process.exitCode = 1 })
