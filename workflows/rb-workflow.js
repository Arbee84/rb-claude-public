export const meta = {
  name: 'rb-workflow',
  description: 'Build a job task by task with a review after each task, then review the whole branch',
  whenToUse: 'Started by the rb-workflow skill for a job of several tasks. args: root, dir, slug, base, codex, checks, tasks, total, names, models, skipBranch.',
  phases: [{ title: 'Whole branch', detail: 'the full checks, the review of everything, its fixes' }],
}
// The live view of rb-workflow, and nothing more: it runs the steps in order and shows them. It keeps no
// memory and checks no records. Every agent commits its own work, so what is done is read from git,
// and the session starts this script again with the tasks that are left. Hard limit: 150 lines.
const { root, dir, slug, base, checks = [], tasks = [], models: M } = args
let codexOn = args.codex !== false
const out = { tasks: [], branch: null, codexDropped: '', stopped: '' }
// The job's task count, so a resumed run that gets only the tasks left still shows "Task 5 of 7".
const total = args.total || Math.max(0, ...tasks.map(t => t.n))
const names = args.names || {} // the session's full name of each Claude model, e.g. { opus: 'Opus 5.5' }

const HERE = `Repository: ${root}. Work only there, on the branch that is checked out, and never push. The job's request and tasks are in ${dir}/job.md; the project's situation and the review rules are in ${dir}/review-context.md. Stage by explicit path, never "git add -A".`
const BUILT = { type: 'object', properties: { base: { type: 'string' }, commit: { type: 'string' }, blocked: { type: 'string' } }, required: ['base', 'commit', 'blocked'] }
const REVIEWED = { type: 'object', properties: { verdict: { type: 'string', enum: ['APPROVE', 'REVISE', 'FAILED'] }, why: { type: 'string' } }, required: ['verdict', 'why'] }
const FIXED = { type: 'object', properties: { fixed: { type: 'integer' }, listed: { type: 'integer' }, notReal: { type: 'integer' }, blocked: { type: 'string' } }, required: ['fixed', 'listed', 'notReal', 'blocked'] }
const CHECKED = { type: 'object', properties: { pass: { type: 'boolean' }, output: { type: 'string' } }, required: ['pass', 'output'] }
const SHORT = { type: 'object', properties: { short: { type: 'string' } }, required: ['short'] }
const OPEN = { type: 'object', properties: { real: { type: 'integer' }, listed: { type: 'integer' }, notReal: { type: 'integer' } }, required: ['real', 'listed', 'notReal'] }

const OWNER = 'Some fixes are the owner\'s decision, not yours: one that changes what the product does for its users or what something costs, and one that rebuilds the task instead of repairing it. Do not make such a fix: change nothing for it and return blocked with the finding and the choice to be made.'

// Every label ends with the model and effort that does the work; for a Codex review, shown names the Codex model.
const run = (who, prompt, label, phase, schema, shown = `${names[who.model] || who.model} ${who.effort}`) =>
  agent(`${HERE}\n\n${prompt}`, { label: `${label} (${shown})`, phase, schema, model: who.model, effort: who.effort, agentType: 'general-purpose' })

// One review. With Codex on, a small agent runs the review script; when Codex does not answer, the
// switch goes off for the rest of the run and a Claude agent that did not build the work reviews.
async function review(what, round, phase) {
  const step = M[round === 1 ? what.step : `${what.step}_recheck`]
  const file = `${dir}/${what.stem}-round-${round}.md`
  if (codexOn) {
    const cmd = `powershell -NoProfile -ExecutionPolicy Bypass -File "$USERPROFILE/.claude/skills/rb-codex-review/scripts/codex-review.ps1" ${what.mode} -Round ${round}${round > 1 ? ' -FixesOnly' : ''} -Model ${step.codex.model} -Effort ${step.codex.effort} -OutDir "${dir}" -Context "${dir}/review-context.md"`
    const r = await run(M.runner.claude, `Run the command below once, from the repository root, with the Bash tool in the background, its output in a log file in your scratchpad with the exit code appended: (<command>; echo EXIT=$?) > <log> 2>&1
Then wait in the foreground: until grep -q "^EXIT=" <log> || [ $SECONDS -gt 580 ]; do sleep 10; done (timeout 600000), again as often as needed, 40 minutes in all at most. Never start the command a second time and change no file.
Exit 0 is APPROVE and exit 3 is REVISE. Any other exit, or none after 40 minutes, is FAILED, with the last lines of the log as why; after 40 minutes, stop the background command before you answer, so it cannot write a review later.

${cmd}`, `${what.label}: Codex review ${round}`, phase, REVIEWED, `${step.codex.model} ${step.codex.effort}`)
    if (r && r.verdict !== 'FAILED') return r.verdict
    codexOn = false
    out.codexDropped = `${what.label} round ${round}: ${r ? r.why : 'the runner gave no answer'}`
    log(`Codex did not answer (${out.codexDropped}). A Claude reviewer takes over for the rest of this run.`)
  }
  const later = round === 1 ? '' : ` This is round ${round}: read ${dir}/${what.stem}-round-${round - 1}.md and its -response.md, and judge only whether each fix resolves its finding and whether a fix broke something. Do not hunt for new findings in code the fixes did not touch.`
  const r = await run(step.claude, `You are the independent reviewer of ${what.subject}. You did not build it. Read ${dir}/review-context.md first and follow its rules.${later}
Write your review to ${file} and change no other file: a heading "# Review", then "## Verdict" with APPROVE or REVISE alone on the next line (REVISE only when a finding of severity P1 or P2 is a defect in behaviour), then "## Findings" as a table with the columns Severity, Location, Finding, Evidence, Suggested fix, or the words "No findings". Every finding says how it happens in the project's situation.`, `${what.label}: Claude review ${round}`, phase, REVIEWED)
  return r ? r.verdict : 'FAILED'
}

const fix = (what, round, phase) => run(M.fix.claude, `${what.subject} was reviewed. The review is ${dir}/${what.stem}-round-${round}.md. If that file does not exist, change nothing and return blocked with the name you were given. For every finding, open the code and check the claim, then sort it by the rules in ${dir}/review-context.md:
- real, and it can happen in the project's situation: fix it, however small. Fix its cause, not only the case the reviewer gives: find every path that changes the same state and check each one, and check what your fix could break around it;
- real, but it cannot happen there, or it is a remark about tests, wording or notes: list it, do not fix it;
- wrong about the code: say what the code does instead.
${OWNER}
A test only for behaviour someone would notice breaking, never one that only proves a review point. Run the checks that touch what you changed. Write ${dir}/${what.stem}-round-${round}-response.md with one line per finding: fixed (what you did), listed (why), or not real (the proof). Commit the fixes, the review and the response together, subject "${what.commit}: review fixes, round ${round}, <n> findings, <n> fixed".
Return how many findings you fixed, listed and found not real, and blocked: empty, or what stops you.`, `${what.label}: fix ${round}`, phase, FIXED)

// The last round fixes nothing: every finding is checked and written up for the owner to read.
const writeUp = (what, round, phase) => run(M.fix.claude, `${what.subject} had its last review, round ${round}: ${dir}/${what.stem}-round-${round}.md. Nothing is fixed any more, so change no code and no test. For every finding, open the code and check the claim, then sort it by the rules in ${dir}/review-context.md: real and it can happen in the project's situation; real but it cannot happen there, or a remark about tests, wording or notes; or wrong about the code.
Add a section "## ${what.label}, round ${round}" to ${dir}/open-after-review.md (start the file with the heading "# Still open after the last review round" when it does not exist). The owner reads it and is not a programmer: plain everyday words, no jargon. Per finding: what the reviewer says; what you found in the code; whether it can happen in normal use and what it would cost when it does; and what you would do (fix it in a job of its own, leave it, or nothing because the reviewer is wrong).
Write ${dir}/${what.stem}-round-${round}-response.md with one line per finding: open (real, not fixed), listed (why), or not real (the proof). Commit the review, the response and open-after-review.md together, subject "${what.commit}: round ${round} written up for the owner, <n> findings".
Return how many findings are real, listed and not real.`, `${what.label}: write-up ${round}`, phase, OPEN)

// Up to four rounds. Round 1 reviews the work, every later round the fixes of the round before; round 4 is
// written up for the owner, never fixed (owner 2026-11-28: no stop on a round that finds as much as the one before).
const LAST = 4
async function gate(what, phase) {
  const row = { r1: await review(what, 1, phase), fixed: 0, listed: 0, stop: '' }
  if (row.r1 === 'FAILED') row.stop = 'no review could be made'
  for (let n = 1; row[`r${n}`] === 'REVISE' && n < LAST; n++) {
    const f = await fix(what, n, phase)
    if (!f || f.blocked) { row.stop = `the fixes of round ${n} are blocked: ${f ? f.blocked : 'the fixer gave no answer'}`; return row }
    row.fixed += f.fixed; row.listed += f.listed
    if (!f.fixed) return row
    row[`r${n + 1}`] = await review(what, n + 1, phase)
    if (row[`r${n + 1}`] === 'FAILED') row.stop = `the fixes of round ${n} could not be reviewed`
  }
  if (row[`r${LAST}`] === 'REVISE') {
    const w = await writeUp(what, LAST, phase)
    if (!w) row.stop = `round ${LAST} is not written up for the owner: the write-up gave no answer`
    else { row.open = w.real; row.listed += w.listed } // open: real findings left unfixed
  }
  return row
}

// The review script names the whole-branch review by git's own short form of the base. Nobody passes that name in:
// before anything is built a runner asks git for it. The base must be a full commit id that git knows, and the
// answer must be the start of it, so a name cut or typed by hand cannot get in.
const shortOf = async P => {
  const s = await run(M.runner.claude, `Run this command from the repository root, change no file, and return exactly what it prints as short (an empty text when it prints an error):\ngit rev-parse --short "${base}^{commit}"`, 'the short name of the base', P, SHORT)
  const short = s && typeof s.short === 'string' ? s.short.trim() : ''
  return /^[0-9a-f]{7,40}$/.test(short) && base.startsWith(short) ? short : ''
}
if (typeof base !== 'string' || !/^[0-9a-f]{40}$/.test(base)) out.stopped = `"base" must be the full 40-character commit id (git rev-parse <ref>), not ${JSON.stringify(base)}`
else {
  phase('Start')
  if (!(await shortOf('Start'))) out.stopped = `the base ${base} names no commit here, or git's short name of it could not be read`
}
for (const t of out.stopped ? [] : tasks) {
  const P = `Task ${t.n} of ${total}: ${t.title}`
  phase(P)
  // A task that carries its base was built and committed by a run that was cut off: it starts at the review.
  const b = t.base ? { base: t.base, blocked: '' } : await run(t, `Build task ${t.n} of ${dir}/job.md ("${t.title}") and nothing beyond it. Before you change anything, note the commit you start from (git rev-parse HEAD). If the working tree already holds uncommitted changes of this task from a run that was cut off, read them and finish them. Tests only for behaviour someone would notice breaking, a handful at most. Run the checks that touch what you changed. Commit with the subject "${slug}: <what changed>".
Return the commit you started from as base, your last commit, and blocked: empty, or what stops you and what you need.`, `task ${t.n}: build`, P, BUILT)
  if (!b || b.blocked) { out.stopped = `task ${t.n} is not built: ${b ? b.blocked : 'the builder gave no answer'}`; break }
  const g = await gate({ label: `task ${t.n}`, commit: slug, step: 'task_review', stem: `job-task-${String(t.n).padStart(2, '0')}`,
    mode: `-Mode task -Plan "${dir}/job.md" -Task ${t.n} -Base ${b.base}`, subject: `Task ${t.n} of ${dir}/job.md, the changes ${b.base}..HEAD` }, P)
  out.tasks.push({ task: t.n, title: t.title, base: b.base, ...g })
  if (g.stop) { out.stopped = `task ${t.n}: ${g.stop}`; break }
  // The checkpoint: the finished task is ticked in job.md and committed before the next one is built.
  await run(M.runner.claude, `Task ${t.n} is finished. In ${dir}/job.md change its line "- [ ] done" into "- [x] done" and add one line under "## Log" naming the task and its review (${[1, 2, 3, 4].filter(n => g[`r${n}`]).map(n => `round ${n} ${g[`r${n}`]}`).join(', ')}). Change nothing else. Commit that one file, subject "${slug}: ${t.title}, done".`, `task ${t.n}: tick`, P)
}

if (!out.stopped && !args.skipBranch) {
  const P = 'Whole branch'
  phase(P)
  const check = () => run(M.runner.claude, `Run each of these commands from the repository root, in this order, and change no file:\n${checks.join('\n')}\nReport pass only when every one exits 0; otherwise the failing command and the lines that say why.`, 'full checks', P, CHECKED)
  // The project's full checks, with one repair when they fail; a second failure stops the run.
  const checked = async () => {
    let c = await check()
    if (c && c.pass) return true
    const f = await run(M.fix.claude, `The project's checks fail:\n${c ? c.output : 'the runner gave no answer'}\nFind the cause and fix it. Never weaken or delete a test to get a pass, unless the test itself is wrong. ${OWNER} Commit with the subject "${slug}: checks repaired".\nReturn fixed 1, listed 0, notReal 0 and blocked: empty, or what stops you.`, 'repair the checks', P, FIXED)
    if (!f || f.blocked) return false
    c = await check()
    return !!(c && c.pass)
  }
  out.branch = { checks: checks.length ? await checked() : true }
  if (!out.branch.checks) out.stopped = 'the full checks fail and one repair did not mend them, or the repair is blocked'
  else {
    // Asked again here, not kept from the start: git lengthens a short name when the job's new objects make it unclear.
    const short = await shortOf(P)
    if (!short) out.stopped = "whole branch: git's short name of the base could not be read"
    else {
      const g = await gate({ label: 'branch', commit: `${slug} branch`, step: 'branch_review', stem: `diff-${short}`,
        mode: `-Mode diff -Base ${base} -Head HEAD`, subject: `the whole job of ${dir}/job.md, the changes ${base}..HEAD` }, P)
      Object.assign(out.branch, g)
      if (g.stop) out.stopped = `whole branch: ${g.stop}`
      else if (g.fixed && checks.length && !(await checked())) out.stopped = 'the full checks fail after the review fixes and one repair did not mend them, or the repair is blocked'
    }
  }
}
out.codexOn = codexOn
return out
