#!/usr/bin/env node
/**
 * gate-harmony-reach —— 产品接入可达性门禁（release 阶段，默认 enabled=false）
 *
 * 用法：
 *   node harmony/scripts/gate-harmony-reach.mjs [--product-tree] [--report <file>]
 *        [--case <id>] [--json] [--keep]
 *        [--sdk <dir>] [--hvigor <dir>] [--without-oh-modules] [--timeout <ms>]
 *        [--probe-json <file>] [--help]
 *
 * 为什么必须用 reachability-probe（口径见 harmony/AGENTS.md §4.2）：
 *   lint-arkts 对「没被任何页面 import 的孤儿 .ets」是 fail-open —— 实测同一文件
 *   lint 0 ERROR / reach 27 ERROR（facts/product-integration-pilot.md §2.2）。
 *   因此本门禁只认 reachability-probe，判据是输出 JSON 的 arktsErrors === 0；
 *   不看 rules 分桶是否为空（未具名错误 rule="?" 不进分桶会假绿），也不看 lint。
 *
 * 每个 case 的流程（产物全部落 os.tmpdir()，不改仓库）：
 *   1) adapt  —— node cli/adapt-arkts.ts --src cases/<id>/src/store-only --out <tmp>/ets --ets
 *   2) 复制   —— 把 harmony/ 复制成 <tmp>/project（跳过 build/.hvigor/oh_modules 等构建产物）
 *   3) 注入   —— <tmp>/project/entry/src/main/ets/legacy/<id>/<file>.ets
 *                （落点对齐 facts/product-integration-pilot.md §1 的 legacy/ 目录约定）
 *   4) 探针   —— node cli/reachability-probe.ts --project <tmp>/project --sdk <sdk> --hvigor <hvigor> --json
 *   5) 判定   —— arktsErrors === 0，且 hvigorExitCode === 0 / spawnError 为空
 *                （构建没成功时 arktsErrors=0 不能证明可达，按 fail-closed 判红）
 *
 * 前置环境变量（缺失退 2，不假装通过）：
 *   OHOS_BASE_SDK_HOME —— 需含 <sdk>/26.0.0/ets
 *   HVIGOR_HOME        —— 需含 <hvigor>/@ohos/hvigor/bin/hvigor.js
 *
 * 实测（2026-11-28，本机 /opt/deveco-sdk + /opt/deveco-studio hvigor shim）：
 *   - 不复制 oh_modules 时 hvigor 在 native CMake 配置阶段就失败（cmake -H.../main/cpp），
 *     arktsErrors 退化成 1 条构建异常，拿不到 ArkTS 结论；
 *   - 复制 oh_modules（本仓仅 6.6M）后构建成功，cache-download-state-store 的 .ets 报出
 *     arktsErrors=27 / rules{obj-literals-as-types:3, untyped-obj-literals:13, no-spread:10,
 *     destruct-decls:1} / probeModules=647 / totalEts=648 / injectedFiles=648 / missing=0 ——
 *     与 facts/product-integration-pilot.md §2 的试点数字一致。
 *   因此默认「带 oh_modules 复制 + 探针 --include-oh-modules」；--without-oh-modules 才走精简副本。
 *
 * 两种模式：
 *
 *   ① --product-tree（提交门禁的判据，默认启用）—— 不注入、不逐 case，直接把整棵产品树
 *      harmony/ 交给探针跑一次全量可达编译（冷跑 33–60s）。判据：arktsErrors === 0 且
 *      hvigorExitCode === 0 才 exit 0，否则 exit 1；报告落
 *      harmony/.tmp-work/gates/reach.json（.tmp-work 已在 .git/info/exclude 里排除，不入库），
 *      失败时把 errors[] 前 10 条打到 stderr。前置缺省直取本机布局（可用 --sdk/--hvigor 或
 *      环境变量覆盖）：
 *        sdk     /opt/deveco-sdk/openharmony-sdk   需含 26.0.0/ets
 *        hvigor  <repo>/.ohos-tools/node_modules   需含 @ohos/hvigor/bin/hvigor.js
 *      缺任一项即 fail-closed（exit 2 + 可读错误），绝不判绿。
 *
 *   ② 逐 case 注入模式（缺省，release 前按切片查）—— 每个 case 一次 hvigor 构建，
 *      分钟级到小时级；判据同上，只是逐个 case 另算 pass。
 *
 * --probe-json 只重做判定、不构建（用于复核已保存的 reach 报告，或验证判定逻辑）。
 *
 * 退出码：0 = 通过；1 = 产品树编译红 / 有 case 不过 / 探针报告解析不了；
 *         2 = 参数或前置环境缺失（fail-closed）。
 */

import { spawnSync } from 'node:child_process'
import { copyFileSync, cpSync, existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, readlinkSync, rmSync, statSync, symlinkSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { basename, dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const REPO_ROOT = resolve(HERE, '..', '..')
const HARMONY_DIR = join(REPO_ROOT, 'harmony')
const CASES_DIR = join(HARMONY_DIR, 'cases')
// 工具自 2026-11-28 起是全局 CLI（apk2hap-cli@0.2.0），仓内不再有工具副本。
// 解析顺序：APK2HAP_BIN → ~/.local/bin/apk2hap → PATH 上的 apk2hap；都找不到在 main 里显式报错。
const CLI_CANDIDATES = [
  process.env.APK2HAP_BIN,
  join(process.env.HOME ?? '', '.local', 'bin', 'apk2hap'),
  ...(process.env.PATH ?? '')
    .split(':')
    .filter((entry) => entry !== '')
    .map((entry) => join(entry, 'apk2hap')),
].filter((candidate) => typeof candidate === 'string' && candidate !== '')
const CLI_BIN = CLI_CANDIDATES.find((candidate) => existsSync(candidate)) ?? null
const ENV_SDK = 'OHOS_BASE_SDK_HOME'
const ENV_HVIGOR = 'HVIGOR_HOME'
const SDK_VERSION = '26.0.0'
const PROBE_TIMEOUT_MS = 1800000
// --product-tree 的缺省前置（本机布局；可用 --sdk/--hvigor 或环境变量覆盖）
const DEFAULT_SDK_DIR = '/opt/deveco-sdk/openharmony-sdk'
const DEFAULT_HVIGOR_DIR = join(REPO_ROOT, '.ohos-tools', 'node_modules')
// 探针 JSON 报告落盘位置：harmony/.tmp-work/ 已在 .git/info/exclude 里排除，不入库
const DEFAULT_REPORT_PATH = join(HARMONY_DIR, '.tmp-work', 'gates', 'reach.json')
// 复制工程时跳过的构建产物/依赖目录；默认保留 oh_modules/node_modules（见文件头实测记录），
// --without-oh-modules 时它们也跳过。
const COPY_SKIP = new Set(['.git', '.hvigor', '.cxx', '.preview', 'build', 'dist', '.tmp-work'])

const EXIT_OK = 0
const EXIT_FAIL = 1
const EXIT_USAGE = 2

const USAGE = [
  '用法：',
  '  node harmony/scripts/gate-harmony-reach.mjs [--product-tree] [--report <file>]',
  '       [--case <id>] [--json] [--keep]',
  '       [--sdk <dir>] [--hvigor <dir>] [--without-oh-modules] [--timeout <ms>]',
  '       [--probe-json <file>] [--help]',
  '',
  '  --product-tree       整棵产品树跑一次全量可达编译（不注入 case；冷跑 33–60s）',
  '  --report <file>      --product-tree 的探针 JSON 落盘路径（默认 harmony/.tmp-work/gates/reach.json）',
  '  --case <id>          只查一个 case；缺省查全部带 src/store-only/ 的 case（小时级）',
  '  --json               stdout 只输出汇总 JSON（进度与告警走 stderr）',
  '  --keep               保留临时工程副本与探针 workDir（排查用，结束不删）',
  '  --no-strip-signing   派生副本里保留 build-profile.json5 的 signingConfigs（默认剥离，报告记 signing）',
  '  --sdk <dir>          覆盖 OHOS_BASE_SDK_HOME',
  '  --hvigor <dir>       覆盖 HVIGOR_HOME',
  '  --without-oh-modules 精简副本：不复制 oh_modules/node_modules，也不给探针 --include-oh-modules',
  '  --timeout <ms>       单 case 探针超时，默认 1800000',
  '  --probe-json <file>  不构建：读取已保存的探针 JSON 只重做判定',
  '  --help, -h           显示本帮助',
  '',
  '判据：reach JSON 的 arktsErrors === 0（且 hvigorExitCode === 0、spawnError 为空）。',
  '      不看 rules 分桶，也不用 lint-arkts。',
  '前置（--product-tree）：sdk 默认 /opt/deveco-sdk/openharmony-sdk、hvigor 默认',
  '      <repo>/.ohos-tools/node_modules；缺任一 exit 2（fail-closed，不判绿）。',
].join('\n')

function printUsage() {
  console.log(USAGE)
}

function failUsage(message) {
  console.error('gate-harmony-reach: ' + message)
  console.error('')
  printUsage()
  return EXIT_USAGE
}

function parseArgs(argv) {
  const options = {
    productTree: false,
    reportPath: null,
    caseId: null,
    json: false,
    keep: false,
    sdk: null,
    hvigor: null,
    withOhModules: true,
    stripSigning: true,
    probeJson: null,
    probeTimeoutMs: PROBE_TIMEOUT_MS,
    help: false,
  }
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index]
    if (arg === '--help' || arg === '-h') {
      options.help = true
      continue
    }
    if (arg === '--product-tree') {
      options.productTree = true
      continue
    }
    if (arg === '--json') {
      options.json = true
      continue
    }
    if (arg === '--keep') {
      options.keep = true
      continue
    }
    if (arg === '--no-strip-signing') {
      options.stripSigning = false
      continue
    }
    if (arg === '--with-oh-modules') {
      options.withOhModules = true
      continue
    }
    if (arg === '--without-oh-modules') {
      options.withOhModules = false
      continue
    }
    if (arg === '--case' || arg === '--sdk' || arg === '--hvigor' || arg === '--timeout' || arg === '--probe-json' || arg === '--report') {
      const value = argv[index + 1]
      if (value === undefined || value.startsWith('--')) throw new Error(arg + ' 需要一个值')
      index++
      if (arg === '--case') options.caseId = value
      else if (arg === '--report') options.reportPath = value
      else if (arg === '--sdk') options.sdk = value
      else if (arg === '--hvigor') options.hvigor = value
      else if (arg === '--probe-json') options.probeJson = value
      else {
        const ms = Number(value)
        if (!Number.isFinite(ms) || ms <= 0) throw new Error('--timeout 必须是正整数毫秒，收到 ' + JSON.stringify(value))
        options.probeTimeoutMs = ms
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

function firstLines(text, count) {
  if (typeof text !== 'string') return ''
  const lines = text.trim() === '' ? [] : text.trim().split('\n')
  const picked = lines.slice(0, count).map((line) => line.trim()).filter((line) => line !== '')
  return picked.join(' | ')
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
    if (!existsSync(join(dir, 'case.json'))) continue
    items.push({ id: name, dir, storeOnly: join(dir, 'src', 'store-only') })
  }
  return items
}

function resolvePrerequisites(options, useDefaults) {
  // --product-tree 是提交门禁：缺省直取本机布局，缺任一仍然 fail-closed（exit 2）
  const sdkFallback = useDefaults === true ? DEFAULT_SDK_DIR : ''
  const hvigorFallback = useDefaults === true ? DEFAULT_HVIGOR_DIR : ''
  const sdkDir = options.sdk === null ? process.env[ENV_SDK] || sdkFallback : resolve(options.sdk)
  const hvigorDir = options.hvigor === null ? process.env[ENV_HVIGOR] || hvigorFallback : resolve(options.hvigor)
  const problems = []
  if (sdkDir === '') problems.push(ENV_SDK + ' 未设置')
  else if (!existsSync(join(sdkDir, SDK_VERSION, 'ets'))) problems.push('SDK=' + sdkDir + ' 下缺少 ' + SDK_VERSION + '/ets')
  if (hvigorDir === '') problems.push(ENV_HVIGOR + ' 未设置')
  else if (!existsSync(join(hvigorDir, '@ohos', 'hvigor', 'bin', 'hvigor.js'))) {
    problems.push('hvigor=' + hvigorDir + ' 下缺少 @ohos/hvigor/bin/hvigor.js')
  }
  return { sdkDir, hvigorDir, problems }
}

function printPrerequisiteHelp(prerequisites) {
  console.error('gate-harmony-reach: 前置环境不具备（fail-closed，不做任何判定）')
  for (const problem of prerequisites.problems) console.error('  - ' + problem)
  console.error('')
  console.error('示例（本机实测布局，2026-11-28）：')
  console.error('  export ' + ENV_SDK + '=/opt/deveco-sdk/openharmony-sdk      # 需含 ' + SDK_VERSION + '/ets')
  console.error('  export ' + ENV_HVIGOR + '=' + join(REPO_ROOT, '.refs', 'lead', 'hvigor-home') + '   # 需含 @ohos/hvigor/bin/hvigor.js')
  console.error('  # hvigor shim 造法（hvigor 包不在 node_modules 布局下时）：')
  console.error('  #   mkdir -p <shim>/@ohos')
  console.error('  #   ln -s /opt/deveco-studio/tools/hvigor/hvigor <shim>/@ohos/hvigor')
  console.error('  #   ln -s /opt/deveco-studio/tools/hvigor/hvigor-ohos-plugin <shim>/@ohos/hvigor-ohos-plugin')
  console.error('  # 也可用 --sdk / --hvigor 直接传目录')
  console.error('  # --product-tree 的缺省值：sdk=' + DEFAULT_SDK_DIR + '，hvigor=' + DEFAULT_HVIGOR_DIR)
  console.error('  # 缺任一项即 exit 2，绝不判绿（提交门禁 fail-closed）')
}

function judgeReachReport(payload) {
  if (payload === null || typeof payload !== 'object') {
    return { pass: false, reasons: ['探针报告不是 JSON 对象'], detail: '探针报告不是 JSON 对象' }
  }
  const reasons = []
  if (payload.arktsErrors !== 0) reasons.push('arktsErrors=' + String(payload.arktsErrors))
  if (payload.hvigorExitCode !== 0) {
    reasons.push('hvigorExitCode=' + String(payload.hvigorExitCode) + '（构建未成功：arktsErrors=0 单独不能证明可达）')
  }
  if (payload.spawnError !== null && payload.spawnError !== undefined) reasons.push('spawnError=' + String(payload.spawnError))
  const missingCount = Array.isArray(payload.missing) ? payload.missing.length : '?'
  const detail =
    'arktsErrors=' + String(payload.arktsErrors) +
    ' warn=' + String(payload.warnArktsErrors === undefined ? '?' : payload.warnArktsErrors) +
    ' probeModules=' + String(payload.probeModules === undefined ? '?' : payload.probeModules) +
    ' totalEts=' + String(payload.totalEts === undefined ? '?' : payload.totalEts) +
    ' injectedFiles=' + String(payload.injectedFiles === undefined ? '?' : payload.injectedFiles) +
    ' missing=' + String(missingCount) +
    ' hvigorExitCode=' + String(payload.hvigorExitCode === undefined ? '?' : payload.hvigorExitCode)
  return { pass: reasons.length === 0, reasons, detail }
}

function errorSample(payload, count) {
  if (payload === null || typeof payload !== 'object' || !Array.isArray(payload.errors)) return ''
  return payload.errors
    .slice(0, count)
    .map((error) => {
      if (error === null || typeof error !== 'object') return String(error)
      const where = error.file === undefined || error.file === '?' ? '' : ' @ ' + error.file + ':' + error.line + ':' + error.col
      return String(error.message) + where
    })
    .join(' | ')
}

function listEtsFiles(root) {
  const files = []
  const walk = (dir) => {
    for (const name of readdirSync(dir).sort()) {
      const full = join(dir, name)
      const stats = statSync(full)
      if (stats.isDirectory()) walk(full)
      else if (name.endsWith('.ets')) files.push(full)
    }
  }
  walk(root)
  return files
}

function copyProject(from, to, withOhModules) {
  cpSync(from, to, {
    recursive: true,
    verbatimSymlinks: true,
    filter: (source) => {
      const name = basename(source)
      if (name === 'oh_modules' || name === 'node_modules') return withOhModules
      return COPY_SKIP.has(name) === false
    },
  })
}

// 逐项拷贝并套用 COPY_SKIP。为什么不用 cpSync：派生副本就放在 harmony/.tmp-work 里，
// 即「目标在源内部」，cpSync 会直接 ERR_FS_CP_EINVAL；这里自己走目录树，跳过 .tmp-work 即可。
function copyTreeInto(from, to, withOhModules) {
  mkdirSync(to, { recursive: true })
  for (const name of readdirSync(from)) {
    if (COPY_SKIP.has(name)) continue
    if ((name === 'oh_modules' || name === 'node_modules') && !withOhModules) continue
    const source = join(from, name)
    const target = join(to, name)
    const stats = lstatSync(source)
    if (stats.isSymbolicLink()) {
      symlinkSync(readlinkSync(source), target)
      continue
    }
    if (stats.isDirectory()) {
      copyTreeInto(source, target, withOhModules)
      continue
    }
    copyFileSync(source, target)
  }
}

function runReachCase(item, context) {
  const steps = []
  if (!existsSync(item.storeOnly)) {
    steps.push({ step: 'adapt', status: 'FAIL', detail: '无 src/store-only/，无法产出 .ets' })
    return { id: item.id, pass: false, steps }
  }

  const caseRoot = join(context.tmpRoot, item.id)
  const etsDir = join(caseRoot, 'ets')
  mkdirSync(etsDir, { recursive: true })
  const adaptResult = exec(
    CLI_BIN,
    ['adapt-arkts', '--src', item.storeOnly, '--out', etsDir, '--ets', '--fail-on-residual', '--json'],
    { cwd: HARMONY_DIR, timeoutMs: context.probeTimeoutMs },
  )
  if (adaptResult.error !== '' || adaptResult.exitCode !== 0) {
    steps.push({
      step: 'adapt',
      status: 'FAIL',
      detail:
        (adaptResult.error !== '' ? '未能完成：' + adaptResult.error : '退出码=' + adaptResult.exitCode) +
        '；stderr=' + (firstLines(adaptResult.stderr, 3) || '<空>'),
    })
    return { id: item.id, pass: false, steps }
  }
  steps.push({ step: 'adapt', status: 'PASS', detail: 'exit 0' })

  const projectCopy = join(caseRoot, 'project')
  copyProject(HARMONY_DIR, projectCopy, context.withOhModules)
  const etsRoot = join(projectCopy, 'entry', 'src', 'main', 'ets')
  const injected = []
  for (const file of listEtsFiles(etsDir)) {
    const dest = join(etsRoot, 'legacy', item.id, relative(etsDir, file))
    mkdirSync(dirname(dest), { recursive: true })
    copyFileSync(file, dest)
    injected.push(relative(etsRoot, dest))
  }
  if (injected.length === 0) {
    steps.push({ step: 'inject', status: 'FAIL', detail: 'adapt 产物里没有 .ets' })
    return { id: item.id, pass: false, steps }
  }
  steps.push({ step: 'inject', status: 'PASS', detail: injected.join(',') })

  const reportPath = join(caseRoot, 'reach.json')
  const probeArgs = ['--project', projectCopy, '--sdk', context.sdkDir, '--hvigor', context.hvigorDir, '--json', '--report', reportPath]
  if (context.withOhModules) probeArgs.push('--include-oh-modules')
  if (context.keep) probeArgs.push('--keep')
  const probeResult = exec(CLI_BIN, ['reachability-probe', ...probeArgs], { cwd: HARMONY_DIR, timeoutMs: context.probeTimeoutMs })

  if (probeResult.error !== '') {
    steps.push({
      step: 'probe',
      status: 'FAIL',
      detail:
        '探针未能完成：' + probeResult.error +
        (probeResult.timedOut ? '（超时 ' + context.probeTimeoutMs + 'ms）' : '') +
        '；stderr=' + (firstLines(probeResult.stderr, 5) || '<空>'),
    })
    return { id: item.id, pass: false, steps }
  }

  let payload = null
  try {
    payload = JSON.parse(probeResult.stdout)
  } catch (error) {
    steps.push({
      step: 'probe',
      status: 'FAIL',
      detail:
        '解析不到探针的 JSON（退出码=' + probeResult.exitCode + '）；前几行=' +
        (firstLines(probeResult.stdout, 5) || '<空>') + '；stderr=' + (firstLines(probeResult.stderr, 5) || '<空>'),
    })
    return { id: item.id, pass: false, steps }
  }

  const verdict = judgeReachReport(payload)
  const samples = errorSample(payload, 3)
  steps.push({
    step: 'probe',
    status: verdict.pass ? 'PASS' : 'FAIL',
    detail: verdict.pass ? verdict.detail : verdict.reasons.join(' ') + '；' + verdict.detail + (samples === '' ? '' : '；前 3 条 ' + samples),
    report: reportPath,
  })
  return { id: item.id, pass: steps.every((step) => step.status !== 'FAIL'), steps }
}

function printErrorsToStderr(payload, count) {
  const errors = payload !== null && typeof payload === 'object' && Array.isArray(payload.errors) ? payload.errors : []
  for (const error of errors.slice(0, count)) {
    if (error === null || typeof error !== 'object') {
      console.error('  ' + String(error))
      continue
    }
    const where =
      error.file === undefined || error.file === null || error.file === '?'
        ? ''
        : ' @ ' + String(error.file) + ':' + String(error.line) + ':' + String(error.col)
    const rule = error.rule === undefined || error.rule === null || error.rule === '?' ? '' : ' [' + String(error.rule) + ']'
    console.error('  ' + String(error.message) + rule + where)
  }
  if (errors.length > count) console.error('  …还有 ' + (errors.length - count) + ' 条，完整列表见报告 JSON')
}

// 把 build-profile.json5 文本里的 "signingConfigs" 值整块删掉。
// 用括号配平扫描而不是 JSON5 parse：该文件带注释与尾逗号，且我们只需要删一个键。
function stripSigningConfigsText(text) {
  const key = text.indexOf('"signingConfigs"')
  if (key < 0) return { text, removed: false }
  const colon = text.indexOf(':', key)
  if (colon < 0) return { text, removed: false }
  let cursor = colon + 1
  while (cursor < text.length && /\s/.test(text[cursor])) cursor += 1
  const open = text[cursor]
  if (open !== '[' && open !== '{') return { text, removed: false }
  const stack = []
  let inString = false
  let quote = ''
  let end = -1
  for (let index = cursor; index < text.length; index++) {
    const ch = text[index]
    if (inString) {
      if (ch === '\\') { index += 1; continue }
      if (ch === quote) inString = false
      continue
    }
    if (ch === '"' || ch === "'") { inString = true; quote = ch; continue }
    if (ch === '{') { stack.push('}'); continue }
    if (ch === '[') { stack.push(']'); continue }
    if (ch === '}' || ch === ']') {
      const expected = stack.pop()
      if (expected !== ch) return { text, removed: false }
      if (stack.length === 0) { end = index; break }
    }
  }
  if (end < 0) return { text, removed: false }
  let start = key
  let stop = end + 1
  let after = stop
  while (after < text.length && /[ \t]/.test(text[after])) after += 1
  if (text[after] === ',') {
    stop = after + 1
  } else {
    let before = start - 1
    while (before >= 0 && /[ \t]/.test(text[before])) before -= 1
    if (text[before] === ',') start = before
  }
  return { text: text.slice(0, start) + text.slice(stop), removed: true }
}

// --product-tree 的派生副本：把 harmony/ 拷到 harmony/.tmp-work/reach-stage/project，
// 默认在**副本**里去掉 app.signingConfigs（本地未提交的签名配置会让 hvigor 的 profile 校验失败，
// 与可达性无关；原文件一个字不动）。返回 signing 字段供报告显式记录，绝不静默。
function stageProductTree(options) {
  const stageRoot = join(HARMONY_DIR, '.tmp-work', 'reach-stage')
  const project = join(stageRoot, 'project')
  rmSync(stageRoot, { recursive: true, force: true })
  mkdirSync(stageRoot, { recursive: true })
  copyTreeInto(HARMONY_DIR, project, options.withOhModules)
  let signing = 'as-is'
  let note = ''
  if (options.stripSigning) {
    const profilePath = join(project, 'build-profile.json5')
    if (!existsSync(profilePath)) return { ok: false, error: '派生副本缺 build-profile.json5：' + profilePath }
    const original = readFileSync(profilePath, 'utf8')
    const stripped = stripSigningConfigsText(original)
    if (!stripped.removed) {
      return { ok: false, error: '派生副本里找不到可剥离的 "signingConfigs"（拒绝静默放行）：' + profilePath }
    }
    writeFileSync(profilePath, stripped.text, 'utf8')
    signing = 'stripped-in-copy'
    note = '已在派生副本剥离 signingConfigs（源 harmony/build-profile.json5 未改）'
  }
  return { ok: true, stageRoot, project, signing, note }
}

function runProductTree(options) {
  const startedAt = Date.now()
  const reportPath = options.reportPath === null ? DEFAULT_REPORT_PATH : resolve(options.reportPath)
  const prerequisites = resolvePrerequisites(options, true)
  if (prerequisites.problems.length > 0) {
    printPrerequisiteHelp(prerequisites)
    console.error('  # 本次是 --product-tree（提交门禁）：缺前置即判红，不降级、不跳过')
    return EXIT_USAGE
  }
  mkdirSync(dirname(reportPath), { recursive: true })
  if (!options.json) process.stderr.write('gate-harmony-reach: 整棵产品树全量可达编译中（冷跑约 33–60s）…\n')

  const staged = stageProductTree(options)
  if (!staged.ok) {
    console.error('gate-harmony-reach: FAIL —— ' + staged.error)
    return EXIT_USAGE
  }
  if (!options.json) process.stderr.write('gate-harmony-reach: 派生副本 ' + staged.project + '（signing=' + staged.signing + '）\n')

  const probeArgs = [
    '--project', staged.project,
    '--sdk', prerequisites.sdkDir,
    '--hvigor', prerequisites.hvigorDir,
    '--json',
    '--report', reportPath,
  ]
  if (options.withOhModules) probeArgs.push('--include-oh-modules')
  if (options.keep) probeArgs.push('--keep')
  const probeResult = exec(CLI_BIN, ['reachability-probe', ...probeArgs], { cwd: HARMONY_DIR, timeoutMs: options.probeTimeoutMs })
  const durationMs = Date.now() - startedAt
  let stagingKept = false
  if (options.keep) {
    stagingKept = true
  } else {
    rmSync(staged.stageRoot, { recursive: true, force: true })
  }

  let payload = null
  let parseError = ''
  if (probeResult.error !== '') {
    parseError = '探针未能完成：' + probeResult.error + (probeResult.timedOut ? '（超时 ' + options.probeTimeoutMs + 'ms）' : '')
  } else {
    try {
      payload = JSON.parse(probeResult.stdout)
    } catch (error) {
      parseError = '解析不到探针的 JSON（退出码=' + String(probeResult.exitCode) + '）：' + error.message
    }
  }
  const verdict = parseError === ''
    ? judgeReachReport(payload)
    : { pass: false, reasons: [parseError], detail: '没有可用的探针报告' }
  const errorCount = payload !== null && typeof payload === 'object' && Array.isArray(payload.errors) ? payload.errors.length : 0

  if (!verdict.pass) {
    console.error('gate-harmony-reach: FAIL —— ' + verdict.reasons.join('；'))
    console.error('  判据: ' + verdict.detail)
    console.error('  报告: ' + reportPath)
    if (errorCount > 0) {
      console.error('  errors[] 前 ' + Math.min(10, errorCount) + ' 条（共 ' + errorCount + ' 条）：')
      printErrorsToStderr(payload, 10)
    } else {
      console.error('  stdout 前几行: ' + (firstLines(probeResult.stdout, 3) || '<空>'))
      console.error('  stderr 前几行: ' + (firstLines(probeResult.stderr, 3) || '<空>'))
    }
  }

  const report = {
    schemaVersion: 1,
    gate: 'harmony-reach',
    mode: 'product-tree',
    repo: REPO_ROOT,
    sourceProject: HARMONY_DIR,
    project: staged.project,
    signing: staged.signing,
    signingNote: staged.note,
    staging: { root: staged.stageRoot, kept: stagingKept },
    sdk: prerequisites.sdkDir,
    hvigor: prerequisites.hvigorDir,
    reportPath,
    judge: 'arktsErrors === 0 && hvigorExitCode === 0 && spawnError === null',
    pass: verdict.pass,
    reasons: verdict.reasons,
    detail: verdict.detail,
    errorCount,
    errorSample: errorSample(payload, 10),
    durationMs,
  }
  if (options.json) {
    console.log(JSON.stringify(report, null, 2))
  } else {
    console.log('gate-harmony-reach（product-tree · 整棵产品树）')
    console.log('  工程:   ' + staged.project + '（源 ' + HARMONY_DIR + '）')
    console.log('  signing: ' + staged.signing + (staged.note === '' ? '' : '（' + staged.note + '）'))
    console.log('  sdk:    ' + prerequisites.sdkDir)
    console.log('  hvigor: ' + prerequisites.hvigorDir)
    console.log('  报告:   ' + reportPath)
    console.log('  判据:   ' + verdict.detail)
    console.log('  结论:   ' + (verdict.pass ? 'PASS' : 'FAIL ' + verdict.reasons.join(' ')))
    console.log('  耗时:   ' + durationMs + 'ms')
  }
  return verdict.pass ? EXIT_OK : EXIT_FAIL
}

function runProbeJson(file, options) {
  const target = resolve(file)
  if (!existsSync(target)) return failUsage('--probe-json 文件不存在：' + target)
  let payload
  try {
    payload = JSON.parse(readFileSync(target, 'utf8'))
  } catch (error) {
    console.error('gate-harmony-reach: 解析不到探针 JSON：' + target + '（' + error.message + '）')
    return EXIT_FAIL
  }
  const verdict = judgeReachReport(payload)
  const report = {
    schemaVersion: 1,
    gate: 'harmony-reach',
    mode: 'probe-json',
    source: target,
    pass: verdict.pass,
    reasons: verdict.reasons,
    detail: verdict.detail,
    errorSample: errorSample(payload, 5),
  }
  if (options.json) console.log(JSON.stringify(report, null, 2))
  else {
    console.log('gate-harmony-reach（probe-json 复核）')
    console.log('  来源: ' + target)
    console.log('  判据: ' + verdict.detail)
    console.log('  结论: ' + (verdict.pass ? 'PASS' : 'FAIL ' + verdict.reasons.join(' ')))
    if (report.errorSample !== '') console.log('  前几条错误: ' + report.errorSample)
  }
  return verdict.pass ? EXIT_OK : EXIT_FAIL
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
  if (options.probeJson !== null) return runProbeJson(options.probeJson, options)

  if (!existsSync(HARMONY_DIR)) return failUsage('工程目录不存在：' + HARMONY_DIR)
  if (CLI_BIN === null)
    return failUsage(
      '找不到全局 CLI apk2hap（解析顺序 APK2HAP_BIN → ~/.local/bin/apk2hap → PATH；候选：' +
        CLI_CANDIDATES.join(', ') + ')',
    )

  if (options.productTree) return runProductTree(options)

  const prerequisites = resolvePrerequisites(options)
  if (prerequisites.problems.length > 0) {
    printPrerequisiteHelp(prerequisites)
    return EXIT_USAGE
  }

  const inventory = discoverCases()
  let selected
  if (options.caseId !== null) {
    const hit = inventory.find((item) => item.id === options.caseId)
    if (hit === undefined) {
      return failUsage('找不到 case ' + JSON.stringify(options.caseId) + '（可用：' + inventory.map((item) => item.id).join(', ') + '）')
    }
    selected = [hit]
  } else {
    selected = inventory.filter((item) => existsSync(item.storeOnly))
  }
  if (selected.length === 0) return failUsage('没有可测的 case（需要 cases/<id>/src/store-only/）')

  const notes = []
  if (selected.length > 1) notes.push('全量 ' + selected.length + ' 个 case，每个 case 一次 hvigor 构建，小时级；release 前可按 --case 逐切片跑')
  const missingStore = inventory.filter((item) => !existsSync(item.storeOnly)).map((item) => item.id)
  if (missingStore.length > 0) notes.push('无 src/store-only/ 而跳过（不在本次判定范围）：' + missingStore.join(', '))

  const startedAt = Date.now()
  const tmpRoot = join(tmpdir(), 'gate-harmony-reach-' + process.pid)
  mkdirSync(tmpRoot, { recursive: true })
  const context = {
    sdkDir: prerequisites.sdkDir,
    hvigorDir: prerequisites.hvigorDir,
    probeTimeoutMs: options.probeTimeoutMs,
    withOhModules: options.withOhModules,
    keep: options.keep,
    tmpRoot,
  }
  const cases = []
  try {
    for (let index = 0; index < selected.length; index++) {
      if (!options.json) process.stderr.write('[' + (index + 1) + '/' + selected.length + '] ' + selected[index].id + ' 构建中 …\n')
      const result = runReachCase(selected[index], context)
      cases.push(result)
      if (!options.json) process.stderr.write('[' + (index + 1) + '/' + selected.length + '] ' + (result.pass ? 'PASS' : 'FAIL') + ' ' + result.id + '\n')
    }
  } finally {
    if (!options.keep) rmSync(tmpRoot, { recursive: true, force: true })
  }

  const failed = cases.filter((item) => !item.pass)
  const report = {
    schemaVersion: 1,
    gate: 'harmony-reach',
    mode: 'build',
    repo: REPO_ROOT,
    sdk: prerequisites.sdkDir,
    hvigor: prerequisites.hvigorDir,
    judge: 'arktsErrors === 0 && hvigorExitCode === 0 && spawnError === null',
    pass: failed.length === 0,
    counts: { pass: cases.length - failed.length, fail: failed.length },
    notes,
    tmpRoot: options.keep ? tmpRoot : null,
    cases,
    durationMs: Date.now() - startedAt,
  }

  if (options.json) {
    console.log(JSON.stringify(report, null, 2))
  } else {
    console.log('gate-harmony-reach')
    console.log('  sdk: ' + report.sdk)
    console.log('  hvigor: ' + report.hvigor)
    for (const note of notes) console.log('  注意: ' + note)
    for (const item of cases) {
      console.log('  ' + (item.pass ? 'PASS ' : 'FAIL ') + item.id)
      for (const step of item.steps) {
        console.log('       - ' + step.step + ' ' + step.status + ': ' + step.detail)
      }
    }
    console.log('结果: ' + (report.pass ? 'PASS' : 'FAIL') + '（PASS ' + report.counts.pass + ' / FAIL ' + report.counts.fail + '）  耗时 ' + report.durationMs + 'ms')
  }
  return report.pass ? EXIT_OK : EXIT_FAIL
}

process.exitCode = main()
