#!/usr/bin/env node
/**
 * gate-harmony-slice —— 切片行为门禁（commit 阶段，fail-closed）
 *
 * 用法：
 *   node scripts/gate-harmony-slice.mjs [--case <id>] [--refs <dir>] [--json]
 *                                              [--timeout <ms>] [--help]
 *
 * 每个 case 依次判定（任一不过即该 case 不过）：
 *   a) conventions —— 若 scripts/check-case-conventions.mjs 存在：
 *        node <该脚本> --case <id> --json，退出码必须为 0。
 *        该脚本不存在时降级 WARN —— 这是唯一允许降级的步骤（文件由并行子代理产出）。
 *   b) case —— apk2hap case --case <绝对路径 cases/<id>> --refs <绝对 refs> --json --timeout <ms>
 *      （cwd=本仓根；env 的 PATH 前置 CLI 目录，供 stage 里的裸 `apk2hap ...` 解析）
 *        要求：退出码 0、报告 pass === true、counts.fail === 0、counts.skip === 0。
 *   c) adapt —— 仅当 cases/<id>/src/store-only/ 存在：
 *        apk2hap adapt-arkts --src <store-only> --out <tmp> --ets --fail-on-residual
 *        要求退出码 0。
 *        注：README / PIPELINE 里写的 "adapt-arkts --ts <dir> --ets <dir>" 是错的；
 *        2026-11-28 以 "apk2hap adapt-arkts --help" 实测为准，实际旗标是
 *        --src <输入目录> --out <输出目录> [--ets] [--fail-on-residual]。
 *
 * 范围（无 --case 时）：
 *   1. HARMONY_SLICE_ALL=1 → 全量。
 *   2. 否则取 git status --porcelain 命中 <CASES_DIR>/<id>/ 的 case。
 *   3. 没有命中 → 全量。
 *   已知事实（2026-11-29 起本仓为独立仓）：证据真身入库在 cases/（CASES_DIR 默认即此，
 *   HARMONY_CASES_DIR 可覆盖）。工具已改为全局 CLI（apk2hap），仓内不再有工具副本或 cases 软链，
 *   因此 git 只会看到 cases/ 下的改动。
 *   第 2 步命中为空时把原因（含 cases 根路径）写进报告 notes，不静默。
 *
 * 非切片（默认排除，口径见 docs/facts/gate-matrix.md 首段「跳过 js-ts / js-ts-yoga /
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
 * 退出码：0 = 全部 case 通过；1 = 有 case 不过（含「选中 0 个 case」）；2 = 参数 / 前置错误。
 *
 * 空集判红（fail-closed）：选中 0 个 case 时门禁一条都没验，默认 exit 1 并写「选中 0 个 case，这不是通过」；
 * 只有显式 --allow-empty 才 rc=0，且报告 notes 写「空选择（已显式放行）」。
 * 缓存命中判红（fail-closed，#422）：ran=0（选中项全部命中结果缓存）时本次同样一条都没验，默认 exit 1；
 * 不设任何放行口，要真跑一遍请加 --no-cache。
 * --changed 的选中数等于切片池总数时按「全池重跑」记账（scope.mode=changed-all），不许写成「只跑变更」。
 */

import { createHash } from 'node:crypto'
import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, readdirSync, readFileSync, realpathSync, rmSync, statSync, symlinkSync, writeFileSync } from 'node:fs'
import { homedir, tmpdir } from 'node:os'
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
// 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..
const REPO_ROOT = resolve(HERE, '..')
// 工具自 2026-11-28 起是**全局 CLI**（apk2hap-cli@0.2.0，32 个子命令）：仓内不再有工具副本/shim。
// 解析顺序：APK2HAP_BIN → $HOME/.local/bin/apk2hap → PATH 上的 apk2hap；都找不到显式报错退 2（不静默跳过）。
// 独立仓里「产品树根」就是仓根本身；保留 HARMONY_ROOT 这个名字，免得几十处调用点跟着改。
const HARMONY_ROOT = REPO_ROOT
const APK2HAP_CANDIDATES = [
  process.env.APK2HAP_BIN,
  join(homedir(), '.local', 'bin', 'apk2hap'),
  ...(process.env.PATH ?? '').split(':').filter((dir) => dir !== '').map((dir) => join(dir, 'apk2hap')),
].filter((value, index, list) => typeof value === 'string' && value !== '' && list.indexOf(value) === index)
const APK2HAP_BIN = APK2HAP_CANDIDATES.find((file) => existsSync(file)) ?? null
// stage 子进程是 argv 里的 `apk2hap gen-golden ...`（裸命令），继承的 PATH 里没有 ~/.local/bin 时
// 会 ENOENT。这里把 CLI 所在目录前置到 PATH（与原 PATH 去重），保证 stage 一定能解析到同一个 CLI。
// 同时按既有约定下发 ARKTS_PORT_CASE_REFS（绝对路径），避免 prepare 用相对 --refs 在不同 cwd 下漂移。
const CLI_DIR = APK2HAP_BIN === null ? '' : dirname(APK2HAP_BIN)
const PATH_ENTRIES = (process.env.PATH ?? '')
  .split(':')
  .filter((dir) => dir !== '' && dir !== CLI_DIR)
// stage 模式（绝大多数字面切片）：工具已按 --cases-dir / --case 优先解析 stage argv 里的 cases/<id>/…
// （case.js resolveStagePath：语料根优先 + 双基准 fail-closed）。我们传的是绝对 --case，这类 case
// **不需要**假 code root。
// runner 模式（case.json mode!=="stages"）仍按 toolDataPath(repoRoot) 解析，cases/<id>/… 会落到安装包
// 自带的同名 case（只读 → EROFS，或静默跑错语料）。只有这类 case 才把 APK2HAP_CODE_ROOT 指到本仓
// 「数据根」：package.json 带 harmonySupportRole 标记，cli/src/rules/templates/adapters/skills 软链到
// 安装包，cases 软链到本仓 cases/。
const TOOL_ROOT = join(HARMONY_ROOT, '.tmp-work', 'toolroot')
function findPackageRoot(binPath) {
  let dir = dirname(binPath)
  for (let depth = 0; depth < 4; depth++) {
    if (existsSync(join(dir, 'package.json'))) return dir
    dir = dirname(dir)
  }
  return null
}
function ensureToolRoot() {
  const packageRoot = findPackageRoot(realpathSync(APK2HAP_BIN))
  if (packageRoot === null) return { ok: false, error: '找不到 apk2hap 安装包根（从 ' + APK2HAP_BIN + ' 上溯 4 层无 package.json）' }
  mkdirSync(TOOL_ROOT, { recursive: true })
  writeFileSync(join(TOOL_ROOT, 'package.json'), JSON.stringify({ name: 'harmony-toolroot', private: true, harmonySupportRole: 'cli' }, null, 2) + '\n')
  for (const name of ['cli', 'src', 'rules', 'templates', 'adapters', 'skills']) {
    const target = join(packageRoot, name)
    if (!existsSync(target)) continue
    const link = join(TOOL_ROOT, name)
    rmSync(link, { force: true })
    symlinkSync(target, link)
  }
  const casesLink = join(TOOL_ROOT, 'cases')
  rmSync(casesLink, { force: true })
  symlinkSync(CASES_DIR, casesLink)
  return { ok: true, packageRoot }
}
let toolRootCache = null
// 只有 runner 模式要假 code root；stage 模式返回 root=null，childEnv 就不下发 APK2HAP_CODE_ROOT。
function toolRootFor(mode) {
  if (mode === 'stages') return { ok: true, root: null }
  if (toolRootCache === null) toolRootCache = ensureToolRoot()
  return toolRootCache
}
const childEnv = (refsDir, codeRoot) => ({
  ...process.env,
  PATH: [CLI_DIR, ...PATH_ENTRIES].filter((dir) => dir !== '').join(':'),
  ARKTS_PORT_CASE_REFS: refsDir,
  // apk2hap 的 DEFAULT_HVIGOR 是写死的绝对路径（工具缺陷），独立仓必须显式给本仓 shim。
  HVIGOR_HOME: process.env.HVIGOR_HOME ?? join(REPO_ROOT, '.ohos-tools', 'node_modules'),
  ...(codeRoot === null || codeRoot === undefined ? {} : { APK2HAP_CODE_ROOT: codeRoot }),
})
// 结果缓存与报告默认落 .tmp-work（gitignored），不入库。
const DEFAULT_CACHE_DIR = join(REPO_ROOT, '.tmp-work', 'cache')
const DEFAULT_REPORT_PATH = join(REPO_ROOT, '.tmp-work', 'reports', 'gate-harmony-slice.json')
const LEGACY_REPORT_CANDIDATES = [DEFAULT_REPORT_PATH]
// 证据真身入库在 cases/；工具是全局 CLI，按 --case cases/<id>（cwd=仓根）解析。
const CASES_DIR = resolve(
  process.env.HARMONY_CASES_DIR
    ? (isAbsolute(process.env.HARMONY_CASES_DIR) ? process.env.HARMONY_CASES_DIR : join(REPO_ROOT, process.env.HARMONY_CASES_DIR))
    : join(REPO_ROOT, 'cases'),
)
const CASES_REL = relative(REPO_ROOT, CASES_DIR).split(sep).join('/')
// case 一律用「相对仓根的 cases/<id>」调用（cwd=仓根），不再有工具脚本路径。
const CONVENTIONS_CLI = join(REPO_ROOT, 'scripts', 'check-case-conventions.mjs')
const CONVENTIONS_LABEL = 'scripts/check-case-conventions.mjs'
// 冷 refs 自 2026-11-29 起入仓（refs/），默认 --refs 就指这里，不再依赖父仓 .refs。
const DEFAULT_REFS = join(REPO_ROOT, 'refs')
const DEFAULT_STAGE_TIMEOUT_MS = 600000
// 一个 case.ts 运行最多串 5-6 个 stage，进程级超时给 stage 超时的 6 倍上限。
const STAGE_BUDGET = 6
// 非切片 case：mode=stages 但整体不是切片的（runner case 由 mode 判据自动排除，无需在此列）。
const NON_SLICE_CASES = new Map([
  ['legado', 'case.json mode=stages，但带 acceptance 整仓验收 stage，不是切片（gate-matrix 首段列为非切片）'],
])

import { EXIT_OK, EXIT_FAIL, EXIT_USAGE } from './_cli.mjs';

const USAGE = [
  '用法：',
  '  node scripts/gate-harmony-slice.mjs [--case <id>] [--refs <dir>] [--json]',
  '                                            [--timeout <ms>] [--help]',
  '',
  '  --case <id>    只查一个 case（目录名，如 regex-cast-store）；缺省按改动/全量选择',
  '  --changed      只跑 select-tests.mjs 选中的 case（变更文件 + 直接依赖）；选中 0 个默认判红',
  '                 （exit 1，文案「选中 0 个 case，这不是通过」）；选中全部切片记「全池重跑」',
  '  --allow-empty  显式放行「选中 0 个 case」：rc=0，报告写「空选择（已显式放行）」',
  '  --base <ref>   --changed 的对比基线（默认读 UPSTREAM.lock 的 commit，比上游 Android 仓；',
  '                 给本仓 ref 时比本仓历史）',
  '  --rerun-failed 只重跑上一次报告里 FAIL / 非 optional SKIP 的 case（无报告则退化全量）',
  '  --report <f>   报告落盘路径；--rerun-failed 也默认从这里读上次结果',
  '  --no-cache     忽略结果缓存，强制全部重跑（合并前用）',
  '  --cache-dir <d> 缓存目录，默认 .tmp-work/cache/case-digests.json',
  '  --files <list> 干跑：把给定变更文件当变更集跑 --changed（不读 git，用于验证选择规则）',
  '  --refs <dir>   外部证据根，默认 <repo>/refs（传给 case.ts --refs）',
  '  --json         stdout 只输出汇总 JSON（进度与告警走 stderr）',
  '  --timeout <ms> 单个 stage 超时，默认 600000（同时已按 6 倍作为 case.ts 进程超时）',
  '  --help, -h     显示本帮助',
  '',
  '判据：conventions 退出码 0；case.ts 退出码 0 且 pass=true 且 counts.fail=0 且 counts.skip=0；',
  '      adapt（有 store-only 时）退出码 0；ran>=1（选中项全部命中缓存即 ran=0 时判红，#422）。',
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
    changed: false,
    allowEmpty: false,
    base: null,
    files: null,
    rerunFailed: false,
    report: null,
    noCache: false,
    cacheDir: null,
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
    if (arg === '--changed') {
      options.changed = true
      continue
    }
    if (arg === '--allow-empty') {
      options.allowEmpty = true
      continue
    }
    if (arg === '--rerun-failed') {
      options.rerunFailed = true
      continue
    }
    if (arg === '--no-cache') {
      options.noCache = true
      continue
    }
    if (arg === '--case' || arg === '--refs' || arg === '--timeout' || arg === '--base' || arg === '--report' || arg === '--cache-dir' || arg === '--files') {
      const value = argv[index + 1]
      if (value === undefined || value.startsWith('--')) throw new Error(arg + ' 需要一个值')
      index++
      if (arg === '--case') options.caseId = value
      else if (arg === '--refs') options.refs = value
      else if (arg === '--base') options.base = value
      else if (arg === '--report') options.report = resolve(value)
      else if (arg === '--cache-dir') options.cacheDir = resolve(value)
      else if (arg === '--files') options.files = value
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
    env: options.env === undefined || options.env === null ? process.env : options.env,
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
    const item = { id: name, dir, mode: 'stages', manifestError: '', nonSliceReason: '' }
    try {
      const manifest = JSON.parse(readFileSync(manifestPath, 'utf8'))
      if (typeof manifest.mode === 'string') item.mode = manifest.mode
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

// 工具报告的 stage.logPath 是相对路径（case.js relPath：相对 cwd 或包根）。门禁自己拼绝对：
// 先试 harmony 根，再试仓库根，都不存在就按 harmony 根拼（不静默丢路径）。
function absLogPath(rel) {
  if (typeof rel !== 'string' || rel === '') return ''
  if (isAbsolute(rel)) return rel
  for (const base of [HARMONY_ROOT, REPO_ROOT]) {
    const abs = join(base, rel)
    if (existsSync(abs)) return abs
  }
  return join(HARMONY_ROOT, rel)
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
  // 失败真因由工具直接给：stage 的 FAIL 摘要已含「真因 + stderr 末 3 行 + 日志路径」，这里不再从
  // stdout 反推；但 logPath 字段仍是相对路径，按 absLogPath 自己拼绝对（不再要求人去翻 out/logs）。
  const badStages = (Array.isArray(report.stages) ? report.stages : [])
    .filter((stage) => stage !== null && typeof stage === 'object' && stage.status !== 'PASS')
    .map((stage) => {
      const why = typeof stage.summary === 'string' && stage.summary !== '' ? '（' + stage.summary + '）' : ''
      const log = absLogPath(stage.logPath)
      return (
        stage.name + ':' + stage.status +
        (typeof stage.exitCode === 'number' && stage.exitCode !== 0 ? '(exit ' + stage.exitCode + ')' : '') +
        why + (log === '' ? '' : ' 日志=' + log)
      )
    })
  const shownStages = badStages.slice(0, 3)
  const moreStages = badStages.length > shownStages.length ? '；…还有 ' + (badStages.length - shownStages.length) + ' 个非 PASS 阶段' : ''
  return {
    status: 'FAIL',
    detail: reasons.join(' ') + '；' + summary + (shownStages.length === 0 ? '' : '；非 PASS 阶段 ' + shownStages.join('；') + moreStages),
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
  // stage 模式走工具自己的 casesDir 解析（不下发 APK2HAP_CODE_ROOT）；runner 模式才建假 code root。
  const toolRoot = toolRootFor(item.mode)
  if (!toolRoot.ok) {
    steps.push({ step: 'discover', status: 'FAIL', detail: 'runner 模式需要假 code root：' + toolRoot.error })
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
    APK2HAP_BIN,
    // --case 必须传绝对路径：相对 id 会被工具按安装包自带 cases 目录解析（只读、且在 /，prepare 会 EROFS）。
    ['case', '--case', join(CASES_DIR, item.id), '--refs', context.refsDir, '--json', '--report', caseReportPath, '--timeout', String(context.stageTimeoutMs)],
    { cwd: HARMONY_ROOT, timeoutMs: context.stageTimeoutMs * STAGE_BUDGET, env: childEnv(context.refsDir, toolRoot.root) },
  )
  steps.push({ step: 'case.ts', ...judgeCaseTs(caseResult, context.stageTimeoutMs) })

  const storeOnly = join(item.dir, 'src', 'store-only')
  if (!existsSync(storeOnly)) {
    steps.push({ step: 'adapt', status: 'NA', detail: '无 src/store-only/，该步骤不适用' })
  } else {
    const outDir = join(context.tmpRoot, item.id, 'ets')
    mkdirSync(outDir, { recursive: true })
    const adaptResult = exec(
      APK2HAP_BIN,
      ['adapt-arkts', '--src', storeOnly, '--out', outDir, '--ets', '--fail-on-residual', '--json'],
      { cwd: HARMONY_ROOT, timeoutMs: context.stageTimeoutMs, env: childEnv(context.refsDir, toolRoot.root) },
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
    const label = item.status === 'SKIPPED_CACHED' ? 'SKIPPED_CACHED' : (item.pass ? 'PASS' : 'FAIL')
    lines.push('  ' + label + ' ' + item.id)
    if (!item.pass) {
      for (const step of item.steps) {
        if (step.status === 'FAIL') lines.push('       - ' + step.step + ' ' + step.status + ': ' + step.detail)
      }
    }
  }
  const verdict = report.pass ? 'PASS' : 'FAIL'
  lines.push('结果: ' + verdict + '（PASS ' + report.counts.pass + ' / FAIL ' + report.counts.fail + '）  耗时 ' + report.durationMs + 'ms')
  for (const reason of report.verifyReasons ?? []) lines.push('  原因: ' + reason)
  return lines.join('\n')
}

// 空集报告的人类可读形态：必须一眼看出「这不是通过」，不能只说「无受影响切片」。
function renderEmptyHuman(report, allowed) {
  const lines = []
  lines.push('gate-harmony-slice')
  lines.push('  仓库: ' + report.repo)
  lines.push('  refs: ' + report.refs)
  lines.push('  范围: ' + report.scope.mode + '（' + report.scope.reason + '）共 0 个 case')
  for (const note of report.notes) lines.push('  注意: ' + note)
  lines.push(
    allowed
      ? '结果: PASS（空选择，已显式放行；本次未验证任何 case，不构成行为证据）'
      : '结果: FAIL（选中 0 个 case，这不是通过）',
  )
  if (!allowed) lines.push('  处理：检查选择集（--changed 的 --base/--files、cases 目录）确认为什么选不中；确需放行再加 --allow-empty。')
  return lines.join('\n')
}

// ---- 增量执行：选择器 / 上次报告 / 结果缓存 ---------------------------------
function sha256Text(text) {
  return createHash('sha256').update(text).digest('hex')
}

// case 目录内容摘要：相对路径 + size + mtime（不读文件内容，全量算一遍是毫秒级）。
function caseDigest(item) {
  const rows = []
  let rels = []
  try {
    rels = readdirSync(item.dir, { recursive: true })
  } catch (error) {
    rels = []
  }
  for (const rel of rels.map(String).sort()) {
    const abs = join(item.dir, rel)
    let stats
    try {
      stats = statSync(abs)
    } catch (error) {
      continue
    }
    if (!stats.isFile()) continue
    // 用内容 hash（不是 mtime）：prepare 会重写 src/store-only/ 副本，mtime 每次都变，
    // 但内容不变，按 mtime 做键会让缓存永远命中不了。
    let content = ''
    try {
      content = readFileSync(abs)
    } catch (error) {
      content = ''
    }
    rows.push(rel.split(sep).join('/') + ':' + sha256Text(content))
  }
  return sha256Text(rows.join('\n'))
}

// 工具版本 / 代码摘要：被调用的 CLI 源 + 工具 package.json + 本门禁与选择器自身。
function toolDigest() {
  const rows = []
  const push = (abs) => {
    try {
      const stats = statSync(abs)
      rows.push(relative(REPO_ROOT, abs).split(sep).join('/') + ':' + stats.size + ':' + Math.floor(stats.mtimeMs))
    } catch (error) {
      rows.push(abs + ':missing')
    }
  }
  push(APK2HAP_BIN ?? '<apk2hap-missing>')
  push(join(REPO_ROOT, 'scripts', 'gate-harmony-slice.mjs'))
  push(join(REPO_ROOT, 'scripts', 'select-tests.mjs'))
  push(join(REPO_ROOT, 'scripts', 'check-case-conventions.mjs'))
  // 版本号从全局安装的 package.json 读（apk2hap 没有 --version 子命令）；读不到就用 '<unknown>'，
  // 但 bin 本体的 size/mtime 已进摘要，升级/替换仍会失效缓存。
  let version = '<unknown>'
  if (APK2HAP_BIN !== null) {
    try {
      const real = realpathSync(APK2HAP_BIN)
      const pkg = join(dirname(real), '..', '..', 'package.json')
      if (existsSync(pkg)) version = String(JSON.parse(readFileSync(pkg, 'utf8')).version ?? '<unknown>')
    } catch (error) {
      version = '<unknown>'
    }
  }
  return sha256Text(['apk2hap@' + version, ...rows].join('\n'))
}

// refs 摘要：只对「本 case 的闭包子树」做内容 hash（闭包是几 KB 源码），
// 跳过 prepare 每次重写的 Main.kt/Main.java 与 stubs/（否则 mtime 变就永远命中不了缓存）。
function digestOfDirContents(root) {
  const rows = []
  let rels = []
  try {
    rels = readdirSync(root, { recursive: true })
  } catch (error) {
    return 'missing'
  }
  for (const rel of rels.map(String).sort()) {
    const name = rel.split(sep).join('/')
    if (/(^|\/)stubs\//.test(name) || /^Main\.(kt|java)$/.test(name)) continue
    const abs = join(root, rel)
    let stats
    try {
      stats = statSync(abs)
    } catch (error) {
      continue
    }
    if (!stats.isFile()) continue
    let content = ''
    try {
      content = readFileSync(abs)
    } catch (error) {
      content = ''
    }
    rows.push(name + ':' + sha256Text(content))
  }
  return sha256Text(rows.join('\n'))
}

// 找 refs 下 <lane>/<caseId> 形式的本案闭包（b1/b2/b3/s1/s2… 任意车道）。
function refsDigestFor(refsDir, caseId) {
  const parts = []
  let lanes = []
  try {
    lanes = readdirSync(refsDir).sort()
  } catch (error) {
    return 'missing'
  }
  for (const lane of lanes.map(String)) {
    const caseDir = join(refsDir, lane, caseId)
    if (existsSync(caseDir)) parts.push(lane + '/' + caseId + '=' + digestOfDirContents(caseDir))
  }
  if (parts.length === 0) parts.push('no-closure-under-refs')
  return sha256Text(parts.join('\n'))
}

// refs 摘要（浅层全量）：仅在诊断时使用，不参与缓存键（会随 prepare 重写而抖动）。
function refsDigest(refsDir) {
  const rows = []
  const push = (abs, label) => {
    try {
      const stats = statSync(abs)
      rows.push(label + ':' + (stats.isDirectory() ? 'd' : 'f') + ':' + stats.size + ':' + Math.floor(stats.mtimeMs))
    } catch (error) {
      rows.push(label + ':missing')
    }
  }
  let top = []
  try {
    top = readdirSync(refsDir).sort()
  } catch (error) {
    top = []
  }
  for (const name of top) {
    const abs = join(refsDir, name)
    push(abs, name)
    let subs = []
    try {
      subs = readdirSync(abs).sort()
    } catch (error) {
      continue
    }
    for (const sub of subs.map(String)) {
      const subAbs = join(abs, sub)
      push(subAbs, name + '/' + sub)
      let leaves = []
      try {
        leaves = readdirSync(subAbs).sort()
      } catch (error) {
        continue
      }
      for (const leaf of leaves.map(String)) push(join(subAbs, leaf), name + '/' + sub + '/' + leaf)
    }
  }
  return sha256Text(rows.join('\n'))
}

function loadCache(cacheFile) {
  try {
    const parsed = JSON.parse(readFileSync(cacheFile, 'utf8'))
    if (parsed !== null && typeof parsed === 'object' && typeof parsed.cases === 'object' && parsed.cases !== null) {
      return { schemaVersion: 1, cases: parsed.cases }
    }
  } catch (error) {
    // 缓存缺失/损坏都按空缓存处理（不是错误：缓存只是加速手段）。
  }
  return { schemaVersion: 1, cases: {} }
}

function saveCache(cacheFile, cache) {
  mkdirSync(dirname(cacheFile), { recursive: true })
  writeFileSync(cacheFile, JSON.stringify(cache, null, 2) + '\n', 'utf8')
}

// --changed 的唯一真源是 select-tests.mjs（避免两处规则漂移）。
function runSelector(options) {
  const args = [join(REPO_ROOT, 'scripts', 'select-tests.mjs'), '--json']
  if (options.files !== null) args.push('--files', options.files)
  else if (options.base !== null) args.push('--base', options.base)
  const result = exec(process.execPath, args, { cwd: REPO_ROOT, timeoutMs: 120000 })
  if (result.error !== '') return { error: 'select-tests 未能完成：' + result.error }
  if (result.exitCode !== 0) return { error: 'select-tests 退出码 ' + result.exitCode + '：' + (meaningfulLines(result.stderr, 3) || '<无输出>') }
  try {
    return { data: JSON.parse(result.stdout) }
  } catch (error) {
    return { error: 'select-tests 输出不是 JSON：' + error.message }
  }
}

// 上一次报告 → 需要重跑的 id 集合（FAIL，或含非 optional SKIP）。
function readLastReport(options) {
  const candidates = []
  if (options.report !== null) candidates.push(options.report)
  candidates.push(...LEGACY_REPORT_CANDIDATES)
  const found = candidates.find((path) => existsSync(path))
  if (found === undefined) return { path: null, ids: null, note: '没有上次报告（尝试：' + candidates.join(' / ') + '），退化为全量' }
  let parsed
  try {
    parsed = JSON.parse(readFileSync(found, 'utf8'))
  } catch (error) {
    return { path: found, ids: null, note: '上次报告解析失败：' + error.message + '，退化为全量' }
  }
  const ids = []
  for (const item of Array.isArray(parsed.cases) ? parsed.cases : []) {
    if (item === null || typeof item !== 'object' || typeof item.id !== 'string') continue
    const failed = item.pass === false || item.status === 'FAIL'
    const skipped = Array.isArray(item.steps) && item.steps.some((step) => step !== null && typeof step === 'object' && step.status === 'SKIP')
    if (failed || skipped) ids.push(item.id)
  }
  const unique = [...new Set(ids)]
  return {
    path: found,
    ids: unique,
    note: unique.length === 0 ? '上次报告没有 FAIL/SKIP（' + found + '），无需重跑' : '上次报告 ' + found + '：重跑 ' + unique.join(', '),
  }
}

function writeReport(path, report) {
  mkdirSync(dirname(path), { recursive: true })
  writeFileSync(path, JSON.stringify(report, null, 2) + '\n', 'utf8')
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
  if (!existsSync(CASES_DIR)) return failUsage('cases 根不存在（HARMONY_CASES_DIR 或 cases/）：' + CASES_DIR)
  if (APK2HAP_BIN === null) {
    return failUsage('找不到全局 CLI apk2hap（解析顺序 APK2HAP_BIN → ~/.local/bin/apk2hap → PATH；候选：' + APK2HAP_CANDIDATES.join(' / ') + '）')
  }
  const refsDir = resolve(options.refs === null ? DEFAULT_REFS : options.refs)
  if (!existsSync(refsDir)) {
    return failUsage(
      'refs 目录不存在：' + refsDir + '。case.ts 的 golden/closure 依赖它，缺失会让 stage SKIP，按前置错误退 2',
    )
  }

  const allItems = discoverCases()
  const sliceItems = allItems.filter((item) => item.nonSliceReason === '')
  const notes = []
  const startedAt = Date.now()
  let selected = []
  let mode = 'all'
  let reason = ''
  let retryIds = null

  if (options.caseId !== null) {
    const selection = selectCases(allItems, options.caseId)
    if (selection.error !== undefined) return failUsage(selection.error)
    selected = selection.selected
    mode = selection.mode
    reason = selection.reason
    for (const entry of selection.excluded) notes.push('排除非切片 ' + entry.id + '：' + entry.reason)
  } else if (options.changed) {
    const selector = runSelector(options)
    if (selector.error !== undefined) return failUsage(selector.error)
    const wanted = new Set((Array.isArray(selector.data.cases) ? selector.data.cases : []).map(String))
    selected = sliceItems.filter((item) => wanted.has(item.id))
    mode = selected.length === 0 ? 'changed-empty' : 'changed'
    reason =
      (options.files === null
        ? 'select-tests --base ' + (options.base === null ? 'UPSTREAM.lock commit' : options.base)
        : 'select-tests --files ' + options.files) +
      '：changed=' + (Array.isArray(selector.data.changed) ? selector.data.changed.length : 0) + ' files' +
      '，cases=' + wanted.size + '，reach=' + String(selector.data.reach) + '，device=' + String(selector.data.device)
    // 选中数 = 切片池总数时，本次实际是全池重跑；报告不许让人读成「只跑变更」。
    if (selected.length > 0 && selected.length === sliceItems.length) {
      mode = 'changed-all'
      reason += '；选中 ' + selected.length + '/' + sliceItems.length + ' 条切片 = 全部切片，本次是全池重跑'
      notes.push('--changed 命中全部切片（' + selected.length + '/' + sliceItems.length + '）：全池重跑，不是只跑变更')
    }
  } else if (options.rerunFailed) {
    const last = readLastReport(options)
    if (last.ids === null) {
      notes.push(last.note)
      selected = sliceItems
      mode = 'all'
      reason = '--rerun-failed 无可用上次报告，退化全量'
    } else if (last.ids.length === 0) {
      notes.push(last.note)
      selected = []
      mode = 'rerun-failed-empty'
      reason = last.note
    } else {
      retryIds = new Set(last.ids)
      selected = sliceItems.filter((item) => retryIds.has(item.id))
      mode = 'rerun-failed'
      reason = last.note
      notes.push('--rerun-failed：只重跑 ' + selected.length + ' 条（上次 FAIL/SKIP）')
    }
  } else {
    const selection = selectCases(allItems, options.caseId)
    selected = selection.selected
    mode = selection.mode
    reason = selection.reason
    if (mode === 'all' && process.env.HARMONY_SLICE_ALL !== '1') notes.push(reason)
    for (const entry of selection.excluded) notes.push('排除非切片 ' + entry.id + '：' + entry.reason)
  }

  // 空集不是通过（fail-closed）：0 个 case 时门禁什么都没验，默认判红，只有显式 --allow-empty 才放行。
  // 这道闸放在所有选择分支之后：--changed / --rerun-failed / 全量 选空走同一条口径。
  if (selected.length === 0) {
    const allowed = options.allowEmpty
    const emptyNotes = [...notes]
    emptyNotes.push(
      allowed
        ? '空选择（已显式放行）：本次未验证任何 case，不构成行为证据'
        : '选中 0 个 case，这不是通过：未验证任何 case（确需放行请显式 --allow-empty）',
    )
    if (mode === 'rerun-failed-empty') {
      emptyNotes.push(
        allowed
          ? '--rerun-failed 的上次报告没有 FAIL/SKIP（无红项可重跑）'
          : '--rerun-failed 的上次报告没有 FAIL/SKIP（无红项可重跑）；要 rc=0 请显式 --allow-empty',
      )
    }
    const emptyReport = {
      schemaVersion: 1,
      gate: 'harmony-slice',
      repo: REPO_ROOT,
      refs: refsDir,
      scope: { mode, reason, total: 0, selected: [] },
      pass: allowed,
      counts: { ran: 0, pass: 0, fail: 0, skippedCached: 0, skippedNotSelected: sliceItems.length, failedRetry: 0 },
      // 与正常报告 schema 对齐：空集没有缓存参与，显式给 null，消费方读 .cache 不会拿 undefined。
      cache: null,
      notes: emptyNotes,
      cases: [],
      durationMs: Date.now() - startedAt,
    }
    if (options.report !== null) writeReport(options.report, emptyReport)
    if (options.json) console.log(JSON.stringify(emptyReport, null, 2))
    else console.log(renderEmptyHuman(emptyReport, allowed))
    return allowed ? EXIT_OK : EXIT_FAIL
  }

  const cacheDir = options.cacheDir === null ? DEFAULT_CACHE_DIR : options.cacheDir
  const cacheFile = join(cacheDir, 'case-digests.json')
  const useCache = !options.noCache
  const cache = useCache ? loadCache(cacheFile) : { schemaVersion: 1, cases: {} }
  const currentToolDigest = useCache ? toolDigest() : ''

  const tmpRoot = join(tmpdir(), 'gate-harmony-slice-' + process.pid)
  mkdirSync(tmpRoot, { recursive: true })
  const context = { refsDir, stageTimeoutMs: options.stageTimeoutMs, tmpRoot }
  const cases = []
  const computed = new Map()
  let ran = 0
  let skippedCached = 0
  let failedRetry = 0
  try {
    for (let index = 0; index < selected.length; index++) {
      const item = selected[index]
      const label = '[' + (index + 1) + '/' + selected.length + '] ' + item.id
      const digest = useCache ? caseDigest(item) : ''
      const refsItemDigest = useCache ? refsDigestFor(refsDir, item.id) : ''
      computed.set(item.id, { caseDigest: digest, refsDigest: refsItemDigest })
      const cached = useCache ? cache.cases[item.id] : undefined
      const cacheHit =
        useCache && cached !== undefined && cached !== null && cached.pass === true &&
        cached.caseDigest === digest && cached.toolDigest === currentToolDigest && cached.refsDigest === refsItemDigest
      if (cacheHit) {
        skippedCached++
        cases.push({ id: item.id, status: 'SKIPPED_CACHED', pass: true, steps: [], cacheHit: true })
        if (!options.json) process.stderr.write(label + ' … SKIPPED_CACHED（case/tool/refs 三摘要未变）\n')
        continue
      }
      if (!options.json) process.stderr.write(label + ' …\n')
      const result = runCase(item, context)
      ran++
      if (retryIds !== null && retryIds.has(item.id)) failedRetry++
      cases.push({ ...result, status: result.pass ? 'PASS' : 'FAIL' })
      if (!options.json) process.stderr.write(label + ' ' + (result.pass ? 'PASS' : 'FAIL') + '\n')
    }
  } finally {
    rmSync(tmpRoot, { recursive: true, force: true })
  }

  if (useCache) {
    for (const item of cases) {
      if (item.status === 'FAIL') {
        delete cache.cases[item.id]
        continue
      }
      if (item.status === 'PASS') {
        const digests = computed.get(item.id) ?? { caseDigest: '', refsDigest: '' }
        cache.cases[item.id] = {
          caseDigest: digests.caseDigest,
          toolDigest: currentToolDigest,
          refsDigest: digests.refsDigest,
          pass: true,
          ranAt: new Date().toISOString(),
        }
      }
    }
    cache.schemaVersion = 1
    saveCache(cacheFile, cache)
  }

  const failed = cases.filter((item) => item.status === 'FAIL')
  const passed = cases.filter((item) => item.status === 'PASS')
  // 缓存命中不是本次通过（#422）：ran=0（选中项全部命中结果缓存）时门禁本次一条都没验，
  // 默认判红（fail-closed）。不设 --allow-* 放行口；要真跑一遍就加 --no-cache。
  const verdictReasons = []
  if (failed.length > 0) verdictReasons.push('有 ' + failed.length + ' 条 case FAIL')
  if (ran === 0 && skippedCached > 0) {
    verdictReasons.push('ran=0：' + skippedCached + ' 条全部命中结果缓存，本次未验证任何 case，缓存命中不构成本次通过（#422）')
    notes.push('ran=0（全部 ' + skippedCached + ' 条命中缓存）：本次未验证任何 case，这不是通过；要真跑一遍请加 --no-cache')
  }
  const pass = verdictReasons.length === 0
  const selectedIds = new Set(selected.map((item) => item.id))
  const skippedNotSelected = sliceItems.filter((item) => !selectedIds.has(item.id)).length
  const report = {
    schemaVersion: 1,
    gate: 'harmony-slice',
    repo: REPO_ROOT,
    refs: refsDir,
    scope: {
      mode,
      reason,
      total: cases.length,
      selected: cases.map((item) => item.id),
    },
    pass,
    verifyReasons: verdictReasons,
    counts: {
      ran,
      pass: passed.length,
      fail: failed.length,
      skippedCached,
      skippedNotSelected,
      failedRetry,
    },
    cache: useCache ? { file: cacheFile, toolDigest: currentToolDigest, keyedBy: 'case+futures+refs(per-case content)' } : null,
    notes,
    cases,
    durationMs: Date.now() - startedAt,
  }

  if (options.report !== null) writeReport(options.report, report)
  if (options.json) {
    console.log(JSON.stringify(report, null, 2))
  } else {
    console.log(renderHuman(report))
  }
  return report.pass ? EXIT_OK : EXIT_FAIL
}

process.exitCode = main()
