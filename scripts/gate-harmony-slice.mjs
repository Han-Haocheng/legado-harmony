#!/usr/bin/env node
/**
 * gate-harmony-slice —— 切片行为门禁（commit 阶段，fail-closed）
 *
 * 用法：
 *   node harmony/scripts/gate-harmony-slice.mjs [--case <id>] [--refs <dir>] [--json]
 *                                              [--timeout <ms>] [--help]
 *
 * 每个 case 依次判定（任一不过即该 case 不过）：
 *   a) conventions —— 若 harmony/scripts/check-case-conventions.mjs 存在：
 *        node <该脚本> --case <id> --json，退出码必须为 0。
 *        该脚本不存在时降级 WARN —— 这是唯一允许降级的步骤（文件由并行子代理产出）。
 *   b) case.ts —— node cli/case.ts --case <id> --refs <refs> --json --timeout <ms>
 *        要求：退出码 0、报告 pass === true、counts.fail === 0、counts.skip === 0。
 *   c) adapt —— 仅当 cases/<id>/src/store-only/ 存在：
 *        node cli/adapt-arkts.ts --src <store-only> --out <tmp> --ets --fail-on-residual
 *        要求退出码 0。
 *        注：README / PIPELINE 里写的 "adapt-arkts --ts <dir> --ets <dir>" 是错的；
 *        2026-11-28 以 "node cli/adapt-arkts.ts --help" 实测为准，实际旗标是
 *        --src <输入目录> --out <输出目录> [--ets] [--fail-on-residual]。
 *
 * 范围（无 --case 时）：
 *   1. HARMONY_SLICE_ALL=1 → 全量。
 *   2. 否则取 git status --porcelain 命中 <CASES_DIR>/<id>/ 的 case。
 *   3. 没有命中 → 全量。
 *   已知事实（2026-11-28 起）：证据真身入库在 harmony/cases（CASES_DIR 默认即此，
 *   HARMONY_CASES_DIR 可覆盖）；tools/arkts-port 仍被 .gitignore:40 排除，因此
 *   tools/arkts-port/cases 只是指向真身的相对符号链接，git 只会看到 harmony/cases 下的改动。
 *   第 2 步命中为空时把原因（含 cases 根路径）写进报告 notes，不静默。
 *
 * 非切片（默认排除，口径见 harmony/docs/facts/gate-matrix.md 首段「跳过 js-ts / js-ts-yoga /
 * legado / _shared-stubs（非切片）」）：
 *   - case.json 里 mode 不是 "stages" 的 runner case（js-ts、js-ts-yoga）——机械判据；
 *   - NON_SLICE_CASES 显式列出的 legado（stages 模式，但带 acceptance 整仓验收 stage）。
 *   2026-11-28 实测这 3 个 case 的 case.ts 退出码都是 1，与 27 条切片口径无关，因此默认门禁
 *   不把它们算红；HARMONY_SLICE_ALL=1 会连它们一起查，--case <id> 也能单独查。
 *
 * fail-closed：解析不到 JSON、超时、文件缺失、子进程异常一律算不过。
 * 不写仓库内文件：本次报告、case.ts --report、adapt 产物全部落在 os.tmpdir() 下的临时目录，
 * 运行结束即删除（case.ts 自身 stages 的 out/ 由 case.json 决定，属工具既有产物，非本脚本写入）。
 *
 * 退出码：0 = 全部 case 通过；1 = 有 case 不过；2 = 参数 / 前置错误。
 */

import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const REPO_ROOT = resolve(HERE, '..', '..')
const TOOL_DIR = join(REPO_ROOT, 'tools', 'arkts-port')
// 证据真身入库在 harmony/cases；tools/arkts-port/cases 只是指向它的相对符号链接
// （由 harmony/scripts/link-cases.sh 重建），case.ts 仍按 --case <id> 经链接解析。
const CASES_DIR = resolve(
  process.env.HARMONY_CASES_DIR
    ? (isAbsolute(process.env.HARMONY_CASES_DIR) ? process.env.HARMONY_CASES_DIR : join(REPO_ROOT, process.env.HARMONY_CASES_DIR))
    : join(REPO_ROOT, 'harmony', 'cases'),
)
const CASES_REL = relative(REPO_ROOT, CASES_DIR).split(sep).join('/')
const CASE_CLI = join(TOOL_DIR, 'cli', 'case.ts')
const ADAPT_CLI = join(TOOL_DIR, 'cli', 'adapt-arkts.ts')
const CONVENTIONS_CLI = join(REPO_ROOT, 'harmony', 'scripts', 'check-case-conventions.mjs')
const CONVENTIONS_LABEL = 'harmony/scripts/check-case-conventions.mjs'
const DEFAULT_REFS = join(REPO_ROOT, '.refs')
const DEFAULT_STAGE_TIMEOUT_MS = 600000
// 一个 case.ts 运行最多串 5-6 个 stage，进程级超时给 stage 超时的 6 倍上限。
const STAGE_BUDGET = 6
// 非切片 case：mode=stages 但整体不是切片的（runner case 由 mode 判据自动排除，无需在此列）。
const NON_SLICE_CASES = new Map([
  ['legado', 'case.json mode=stages，但带 acceptance 整仓验收 stage，不是切片（gate-matrix 首段列为非切片）'],
])

const EXIT_OK = 0
const EXIT_FAIL = 1
const EXIT_USAGE = 2

const USAGE = [
  '用法：',
  '  node harmony/scripts/gate-harmony-slice.mjs [--case <id>] [--refs <dir>] [--json]',
  '                                            [--timeout <ms>] [--help]',
  '',
  '  --case <id>    只查一个 case（目录名，如 regex-cast-store）；缺省按改动/全量选择',
  '  --refs <dir>   外部证据根，默认 <repo>/.refs（传给 case.ts --refs）',
  '  --json         stdout 只输出汇总 JSON（进度与告警走 stderr）',
  '  --timeout <ms> 单个 stage 超时，默认 600000（同时已按 6 倍作为 case.ts 进程超时）',
  '  --help, -h     显示本帮助',
  '',
  '判据：conventions 退出码 0；case.ts 退出码 0 且 pass=true 且 counts.fail=0 且 counts.skip=0；',
  '      adapt（有 store-only 时）退出码 0。',
].join('\n')

function printUsage() {
  console.log(USAGE)
}

function failUsage(message) {
  console.error('gate-harmony-slice: ' + message)
  console.error('')
  printUsage()
  return EXIT_USAGE
}

function parseArgs(argv) {
  const options = {
    caseId: null,
    refs: null,
    json: false,
    stageTimeoutMs: DEFAULT_STAGE_TIMEOUT_MS,
    help: false,
  }
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index]
    if (arg === '--help' || arg === '-h') {
      options.help = true
      continue
    }
    if (arg === '--json') {
      options.json = true
      continue
    }
    if (arg === '--case' || arg === '--refs' || arg === '--timeout') {
      const value = argv[index + 1]
      if (value === undefined || value.startsWith('--')) throw new Error(arg + ' 需要一个值')
      index++
      if (arg === '--case') options.caseId = value
      else if (arg === '--refs') options.refs = value
      else {
        const ms = Number(value)
        if (!Number.isFinite(ms) || ms <= 0) throw new Error('--timeout 必须是正整数毫秒，收到 ' + JSON.stringify(value))
        options.stageTimeoutMs = ms
      }
      continue
    }
    throw new Error('未知参数：' + arg)
  }
  return options
}

function exec(command, args, options) {
  const result = spawnSync(command, args, {
    cwd: options.cwd,
    encoding: 'utf8',
    timeout: options.timeoutMs,
    maxBuffer: 64 * 1024 * 1024,
    env: process.env,
  })
  return {
    exitCode: result.status,
    signal: result.signal === undefined ? null : result.signal,
    timedOut: result.error !== undefined && result.error !== null && result.error.code === 'ETIMEDOUT',
    error: result.error === undefined || result.error === null ? '' : result.error.message,
    stdout: typeof result.stdout === 'string' ? result.stdout : '',
    stderr: typeof result.stderr === 'string' ? result.stderr : '',
  }
}

function firstLine(text) {
  if (typeof text !== 'string') return ''
  const trimmed = text.trim()
  if (trimmed === '') return ''
  const line = trimmed.split('\n')[0].trim()
  return line.length > 240 ? line.slice(0, 240) + '…' : line
}

// 输出里常是缩进 JSON，首行只有一个 "{"，直接截首行会把原因截掉。取不打头只括行号的实义行。
function meaningfulLines(text, count) {
  if (typeof text !== 'string') return ''
  const lines = text
    .split('\n')
    .map((line) => line.trim())
    .filter((line) => line !== '' && line !== '{' && line !== '}' && line !== '[' && line !== ']' && line !== '},' && line !== '],')
  return lines.slice(0, count).join(' | ')
}

// 子命令用 --json 输出时，把机器可读的判据压成一行，避免门禁红只说 "退出码=1"。
function compactJsonReason(text) {
  if (typeof text !== 'string') return ''
  let payload
  try {
    payload = JSON.parse(text)
  } catch (error) {
    return ''
  }
  if (payload === null || typeof payload !== 'object') return ''
  const parts = []
  if (payload.summary !== undefined) parts.push('summary=' + JSON.stringify(payload.summary))
  if (Array.isArray(payload.cases)) {
    for (const item of payload.cases) {
      if (item === null || typeof item !== 'object') continue
      if (!Array.isArray(item.violations) || item.violations.length === 0) continue
      const described = item.violations
        .slice(0, 3)
        .map((violation) => {
          if (typeof violation === 'string') return violation
          if (violation === null || typeof violation !== 'object') return JSON.stringify(violation)
          if (violation.message !== undefined) return String(violation.message)
          if (violation.rule !== undefined) return String(violation.rule)
          return JSON.stringify(violation)
        })
        .join('; ')
      parts.push(item.id + ' violations=' + described)
    }
  }
  return parts.join('；')
}

function discoverCases() {
  const items = []
  for (const name of readdirSync(CASES_DIR).sort()) {
    const dir = join(CASES_DIR, name)
    let stats
    try {
      stats = statSync(dir)
    } catch (error) {
      continue
    }
    if (!stats.isDirectory()) continue
    const manifestPath = join(dir, 'case.json')
    if (!existsSync(manifestPath)) continue
    const item = { id: name, dir, manifestError: '', nonSliceReason: '' }
    try {
      const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'))
      if (typeof manifest.id === 'string' && manifest.id !== name) {
        item.manifestError = 'case.json 的 id=' + JSON.stringify(manifest.id) + ' 与目录名 ' + name + ' 不一致（case.ts 按目录解析）'
      }
      if (manifest.mode !== 'stages') item.nonSliceReason = 'case.json 的 mode=' + JSON.stringify(manifest.mode) + '，不是切片'
      else if (NON_SLICE_CASES.has(name)) item.nonSliceReason = NON_SLICE_CASES.get(name)
    } catch (error) {
      item.manifestError = 'case.json 解析失败：' + error.message
    }
    items.push(item)
  }
  return items
}

function collectChangedPaths() {
  const result = exec('git', ['-C', REPO_ROOT, 'status', '--porcelain'], { cwd: REPO_ROOT, timeoutMs: 120000 })
  if (result.error !== '') return { ok: false, reason: 'git status 未能完成：' + result.error, paths: [] }
  if (result.exitCode !== 0) return { ok: false, reason: 'git status 退出码 ' + result.exitCode, paths: [] }
  const paths = []
  for (const rawLine of result.stdout.split('\n')) {
    if (rawLine.length < 4) continue
    const rest = rawLine.slice(3)
    const arrow = rest.indexOf(' -> ')
    const strip = (value) => (value.startsWith('"') && value.endsWith('"') ? value.slice(1, -1) : value)
    if (arrow >= 0) {
      paths.push(strip(rest.slice(0, arrow)))
      paths.push(strip(rest.slice(arrow + 4)))
    } else {
      paths.push(strip(rest))
    }
  }
  return { ok: true, reason: '', paths }
}

function selectCases(items, caseId) {
  if (caseId !== null) {
    const hit = items.find((item) => item.id === caseId)
    if (hit === undefined) {
      return {
        error: '找不到 case ' + JSON.stringify(caseId) + '（可用：' + items.map((item) => item.id).join(', ') + '）',
      }
    }
    const notes = hit.nonSliceReason === '' ? [] : [{ id: hit.id, reason: hit.nonSliceReason }]
    return { mode: 'explicit', reason: '--case ' + caseId, selected: [hit], excluded: notes }
  }
  if (process.env.HARMONY_SLICE_ALL === '1') {
    return { mode: 'all', reason: 'HARMONY_SLICE_ALL=1（含非切片）', selected: items, excluded: [] }
  }
  const sliceItems = items.filter((item) => item.nonSliceReason === '')
  const excluded = items
    .filter((item) => item.nonSliceReason !== '')
    .map((item) => ({ id: item.id, reason: item.nonSliceReason }))
  const changed = collectChangedPaths()
  if (!changed.ok) {
    return { mode: 'all', reason: changed.reason + '，回退全量', selected: sliceItems, excluded }
  }
  const hits = sliceItems.filter((item) => changed.paths.some((path) => path.startsWith(CASES_REL + '/' + item.id + '/')))
  if (hits.length === 0) {
    return {
      mode: 'all',
      reason: '工作区没有命中 ' + CASES_REL + '/<id>/ 的改动，回退全量',
      selected: sliceItems,
      excluded,
    }
  }
  return { mode: 'changed', reason: 'git status 命中 ' + hits.length + ' 个 case', selected: hits, excluded }
}

function judgeConventions(result) {
  if (result.error !== '') return { status: 'FAIL', detail: '未能完成：' + result.error }
  if (result.timedOut) return { status: 'FAIL', detail: '超时' }
  if (result.exitCode !== 0) {
    const reason = compactJsonReason(result.stdout) || meaningfulLines(result.stdout, 3)
    return {
      status: 'FAIL',
      detail:
        '退出码=' + result.exitCode +
        (reason === '' ? '' : '；' + reason) +
        '；stderr=' + (meaningfulLines(result.stderr, 2) || '<空>'),
    }
  }
  return { status: 'PASS', detail: 'exit 0' }
}

function countsText(counts) {
  if (counts === null || typeof counts !== 'object') return 'counts=<缺失>'
  return 'counts={pass:' + counts.pass + ',warn:' + counts.warn + ',fail:' + counts.fail + ',skip:' + counts.skip + '}'
}

function judgeCaseTs(result, stageTimeoutMs) {
  if (result.error !== '') {
    const suffix = result.timedOut ? '（进程超时 ' + stageTimeoutMs * STAGE_BUDGET + 'ms）' : ''
    return { status: 'FAIL', detail: 'case.ts 未能完成：' + result.error + suffix }
  }
  let report
  try {
    report = JSON.parse(result.stdout)
  } catch (error) {
    return {
      status: 'FAIL',
      detail:
        '解析不到 case.ts 的 JSON（退出码=' + result.exitCode + '；stdout=' + (meaningfulLines(result.stdout, 3) || '<空>') +
        '；stderr=' + (meaningfulLines(result.stderr, 2) || '<空>') + '）',
    }
  }
  if (report === null || typeof report !== 'object') {
    return { status: 'FAIL', detail: 'case.ts 报告不是 JSON 对象（退出码=' + result.exitCode + '）' }
  }
  const counts = typeof report.counts === 'object' && report.counts !== null ? report.counts : null
  const reasons = []
  if (result.exitCode !== 0) reasons.push('退出码=' + result.exitCode)
  if (report.pass !== true) reasons.push('pass=' + String(report.pass))
  if (counts === null) reasons.push('counts 缺失')
  else {
    if (counts.fail !== 0) reasons.push('counts.fail=' + counts.fail)
    if (counts.skip !== 0) reasons.push('counts.skip=' + counts.skip)
  }
  const summary = 'pass=' + String(report.pass) + ' ' + countsText(counts)
  if (reasons.length === 0) return { status: 'PASS', detail: summary }
  const badStages = (Array.isArray(report.stages) ? report.stages : [])
    .filter((stage) => stage !== null && typeof stage === 'object' && stage.status !== 'PASS')
    .map((stage) => stage.name + ':' + stage.status + (typeof stage.exitCode === 'number' && stage.exitCode !== 0 ? '(exit ' + stage.exitCode + ')' : ''))
  return {
    status: 'FAIL',
    detail: reasons.join(' ') + '；' + summary + (badStages.length === 0 ? '' : '；非 PASS 阶段 ' + badStages.join(',')),
  }
}

function judgeAdapt(result) {
  if (result.error !== '') return { status: 'FAIL', detail: 'adapt-arkts 未能完成：' + result.error }
  if (result.timedOut) return { status: 'FAIL', detail: '超时' }
  if (result.exitCode !== 0) {
    let residuals = ''
    try {
      const report = JSON.parse(result.stdout)
      if (report !== null && typeof report === 'object' && report.summary !== undefined) {
        residuals = '；summary=' + JSON.stringify(report.summary)
      }
    } catch (error) {
      residuals = ''
    }
    return {
      status: 'FAIL',
      detail: '退出码=' + result.exitCode + residuals + '；stderr=' + (firstLine(result.stderr) || '<空>'),
    }
  }
  return { status: 'PASS', detail: 'exit 0' }
}

function runCase(item, context) {
  const steps = []
  if (item.manifestError !== '') {
    steps.push({ step: 'discover', status: 'FAIL', detail: item.manifestError })
    return { id: item.id, pass: false, steps }
  }

  if (existsSync(CONVENTIONS_CLI)) {
    const result = exec(process.execPath, [CONVENTIONS_CLI, '--case', item.id, '--json'], {
      cwd: REPO_ROOT,
      timeoutMs: context.stageTimeoutMs,
    })
    steps.push({ step: 'conventions', ...judgeConventions(result) })
  } else {
    steps.push({
      step: 'conventions',
      status: 'WARN',
      detail: '未找到 ' + CONVENTIONS_LABEL + '（由并行子代理产出），本步骤降级放行',
    })
  }

  const caseReportPath = join(context.tmpRoot, item.id + '.case-report.json')
  const caseResult = exec(
    process.execPath,
    [CASE_CLI, '--case', item.id, '--refs', context.refsDir, '--json', '--report', caseReportPath, '--timeout', String(context.stageTimeoutMs)],
    { cwd: TOOL_DIR, timeoutMs: context.stageTimeoutMs * STAGE_BUDGET },
  )
  steps.push({ step: 'case.ts', ...judgeCaseTs(caseResult, context.stageTimeoutMs) })

  const storeOnly = join(item.dir, 'src', 'store-only')
  if (!existsSync(storeOnly)) {
    steps.push({ step: 'adapt', status: 'NA', detail: '无 src/store-only/，该步骤不适用' })
  } else {
    const outDir = join(context.tmpRoot, item.id, 'ets')
    mkdirSync(outDir, { recursive: true })
    const adaptResult = exec(
      process.execPath,
      [ADAPT_CLI, '--src', storeOnly, '--out', outDir, '--ets', '--fail-on-residual', '--json'],
      { cwd: TOOL_DIR, timeoutMs: context.stageTimeoutMs },
    )
    steps.push({ step: 'adapt', ...judgeAdapt(adaptResult) })
  }

  return { id: item.id, pass: steps.every((step) => step.status !== 'FAIL'), steps }
}

function renderHuman(report) {
  const lines = []
  lines.push('gate-harmony-slice')
  lines.push('  仓库: ' + report.repo)
  lines.push('  refs: ' + report.refs)
  lines.push('  范围: ' + report.scope.mode + '（' + report.scope.reason + '）共 ' + report.scope.total + ' 个 case')
  for (const note of report.notes) lines.push('  注意: ' + note)
  for (const item of report.cases) {
    lines.push('  ' + (item.pass ? 'PASS ' : 'FAIL ') + item.id)
    if (!item.pass) {
      for (const step of item.steps) {
        if (step.status === 'FAIL') lines.push('       - ' + step.step + ' ' + step.status + ': ' + step.detail)
      }
    }
  }
  const verdict = report.pass ? 'PASS' : 'FAIL'
  lines.push('结果: ' + verdict + '（PASS ' + report.counts.pass + ' / FAIL ' + report.counts.fail + '）  耗时 ' + report.durationMs + 'ms')
  return lines.join('\n')
}

function main() {
  let options
  try {
    options = parseArgs(process.argv.slice(2))
  } catch (error) {
    return failUsage(error.message)
  }
  if (options.help) {
    printUsage()
    return EXIT_OK
  }
  if (!existsSync(CASES_DIR)) return failUsage('cases 根不存在（HARMONY_CASES_DIR 或 harmony/cases）：' + CASES_DIR)
  if (!existsSync(CASE_CLI)) return failUsage('缺少 cli/case.ts：' + CASE_CLI)
  if (!existsSync(ADAPT_CLI)) return failUsage('缺少 cli/adapt-arkts.ts：' + ADAPT_CLI)

  const refsDir = resolve(options.refs === null ? DEFAULT_REFS : options.refs)
  if (!existsSync(refsDir)) {
    return failUsage(
      'refs 目录不存在：' + refsDir + '。case.ts 的 golden/closure 依赖它，缺失会让 stage SKIP，按前置错误退 2',
    )
  }

  const selection = selectCases(discoverCases(), options.caseId)
  if (selection.error !== undefined) return failUsage(selection.error)

  const notes = []
  if (selection.mode === 'all' && process.env.HARMONY_SLICE_ALL !== '1') notes.push(selection.reason)
  for (const entry of selection.excluded) notes.push('排除非切片 ' + entry.id + '：' + entry.reason)

  const startedAt = Date.now()
  const tmpRoot = join(tmpdir(), 'gate-harmony-slice-' + process.pid)
  mkdirSync(tmpRoot, { recursive: true })
  const context = { refsDir, stageTimeoutMs: options.stageTimeoutMs, tmpRoot }
  const cases = []
  try {
    const selected = selection.selected
    for (let index = 0; index < selected.length; index++) {
      if (!options.json) process.stderr.write('[' + (index + 1) + '/' + selected.length + '] ' + selected[index].id + ' …\n')
      const result = runCase(selected[index], context)
      cases.push(result)
      if (!options.json) {
        const verdict = result.pass ? 'PASS' : 'FAIL'
        process.stderr.write('[' + (index + 1) + '/' + selected.length + '] ' + verdict + ' ' + result.id + '\n')
      }
    }
  } finally {
    rmSync(tmpRoot, { recursive: true, force: true })
  }

  const failed = cases.filter((item) => !item.pass)
  const report = {
    schemaVersion: 1,
    gate: 'harmony-slice',
    repo: REPO_ROOT,
    refs: refsDir,
    scope: {
      mode: selection.mode,
      reason: selection.reason,
      total: cases.length,
      selected: cases.map((item) => item.id),
    },
    pass: failed.length === 0,
    counts: { pass: cases.length - failed.length, fail: failed.length },
    notes,
    cases,
    durationMs: Date.now() - startedAt,
  }

  if (options.json) {
    console.log(JSON.stringify(report, null, 2))
  } else {
    console.log(renderHuman(report))
  }
  return report.pass ? EXIT_OK : EXIT_FAIL
}

process.exitCode = main()
