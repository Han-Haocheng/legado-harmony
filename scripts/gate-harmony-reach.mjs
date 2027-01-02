#!/usr/bin/env node
/**
 * gate-harmony-reach —— 产品接入可达性门禁（release 阶段，默认 enabled=false）
 *
 * 用法：
 *   node scripts/gate-harmony-reach.mjs [--product-tree] [--report <file>]
 *        [--case <id>] [--json] [--keep]
 *        [--sdk <dir>] [--hvigor <dir>] [--without-oh-modules] [--timeout <ms>]
 *        [--probe-json <file>] [--help]
 *
 * 为什么必须用 reachability-probe（口径见 AGENTS.md §4.2）：
 *   lint-arkts 对「没被任何页面 import 的孤儿 .ets」是 fail-open —— 实测同一文件
 *   lint 0 ERROR / reach 27 ERROR（facts/product-integration-pilot.md §2.2）。
 *   因此本门禁只认 reachability-probe，判据是输出 JSON 的 arktsErrors === 0；
 *   不看 rules 分桶是否为空（未具名错误 rule="?" 不进分桶会假绿），也不看 lint。
 *
 * 每个 case 的流程（产物全部落 os.tmpdir()，不改仓库）：
 *   1) adapt  —— node cli/adapt-arkts.ts --src cases/<id>/src/store-only --out <tmp>/ets --ets
 *   2) 复制   —— 把产品树（本仓根）复制成 <tmp>/project（跳过 build/.hvigor/oh_modules/refs 等）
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
 *      产品树交给探针跑一次全量可达编译（冷跑 33–60s）。判据：arktsErrors === 0 且
 *      hvigorExitCode === 0 才 exit 0，否则 exit 1；报告落
 *      .tmp-work/gates/reach.json（.tmp-work 已 gitignore，不入库），
 *      失败时把 errors[] 前 10 条打到 stderr。前置缺省与 scripts/build.sh **同源**
 *      （唯一实现 scripts/_deveco-toolchain.sh，#333）：cmdline-tools/hvigor 优先 + DEVECO_SDK_HOME，
 *      其次 HVIGOR_HOME / <repo>/.ohos-tools/node_modules；可用 --sdk/--hvigor 或环境变量覆盖。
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
// 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..；产品树根就是仓根基身。
const REPO_ROOT = resolve(HERE, '..')
const HARMONY_DIR = REPO_ROOT
const CASES_DIR = join(REPO_ROOT, 'cases')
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
// --product-tree 的缺省前置：与 scripts/build.sh **同源**（唯一实现 scripts/_deveco-toolchain.sh，#333）。
// 不再写死本机路径：resolver 与 build.sh 读同一份顺序（cmdline-tools/hvigor 优先 + DEVECO_SDK_HOME、
// 其次 HVIGOR_HOME / .ohos-tools），并由 resolver 统一把 hvigor shim 建在 <repo>/.tmp-work/hvigor-shim。
const TOOLCHAIN_RESOLVER = join(HARMONY_DIR, 'scripts', '_deveco-toolchain.sh')
// 探针 JSON 报告落盘位置：.tmp-work/ 已 gitignore，不入库
const DEFAULT_REPORT_PATH = join(HARMONY_DIR, '.tmp-work', 'gates', 'reach.json')
// 复制工程时跳过的构建产物/依赖目录；默认保留 oh_modules/node_modules（见文件头实测记录），
// --without-oh-modules 时它们也跳过。
// refs/ 是入仓的冷证据（与编译无关），不进派生副本，否则每次 --product-tree 白拷一遍。
// .agents/ 是 gitignored 的本地兼容链接 + worktrees（含多树 out/*.hap），不参与产品编译/staging。
const COPY_SKIP = new Set(['.git', '.hvigor', '.cxx', '.preview', 'build', 'dist', '.tmp-work', 'refs', '.agents'])

import { EXIT_OK, EXIT_FAIL, EXIT_USAGE } from './_cli.mjs';

const USAGE = [
  '用法：',
  '  node scripts/gate-harmony-reach.mjs [--product-tree] [--report <file>]',
  '       [--case <id>] [--json] [--keep]',
  '       [--sdk <dir>] [--hvigor <dir>] [--without-oh-modules] [--timeout <ms>]',
  '       [--probe-json <file>] [--help]',
  '',
  '  --product-tree       整棵产品树跑一次全量可达编译（不注入 case；冷跑 33–60s）',
  '  --report <file>      --product-tree 的探针 JSON 落盘路径（默认 .tmp-work/gates/reach.json）',
  '  --case <id>          只查一个 case；缺省查全部带 src/store-only/ 的 case（小时级）',
  '  --json               stdout 只输出汇总 JSON（进度与告警走 stderr）',
  '  --keep               保留临时工程副本与探针 workDir（排查用，结束不删）',
  '  --no-strip-signing   不给探针传 --strip-signing（默认传：探针在临时副本里剥离 signingConfigs，报告记 signing）',
  '  --sdk <dir>          覆盖 OHOS_BASE_SDK_HOME',
  '  --hvigor <dir>       覆盖 HVIGOR_HOME',
  '  --without-oh-modules 精简副本：不复制 oh_modules/node_modules，也不给探针 --include-oh-modules',
  '  --timeout <ms>       单 case 探针超时，默认 1800000',
  '  --probe-json <file>  不构建：读取已保存的探针 JSON 只重做判定',
  '  --help, -h           显示本帮助',
  '',
  '判据：reach JSON 的 arktsErrors === 0（且 hvigorExitCode === 0、spawnError 为空）。',
  '      不看 rules 分桶，也不用 lint-arkts。',
  '前置（--product-tree）：与 scripts/build.sh 同源，由 scripts/_deveco-toolchain.sh 解析',
  '      （cmdline-tools/hvigor 优先 + DEVECO_SDK_HOME=/opt/deveco-sdk，其次 HVIGOR_HOME/.ohos-tools）；',
  '      可用 --sdk/--hvigor 覆盖；缺任一 exit 2（fail-closed，不判绿）。',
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

// 与 scripts/build.sh 同源的工具链解析（#333）：调唯一实现 scripts/_deveco-toolchain.sh --print。
// resolver 会顺带建好 cmdline-tools 所需的 @ohos/ 软链壳（<repo>/.tmp-work/hvigor-shim）并把
// HVIGOR_HOME 指到它；因此本门禁不再自己造 shim，也不再写死默认路径。
function resolveSharedToolchain() {
  const result = exec('bash', [TOOLCHAIN_RESOLVER, '--print'], { cwd: HARMONY_DIR, timeoutMs: 60000 })
  if (result.error !== '' || result.exitCode !== 0) {
    return {
      ok: false,
      error:
        '工具链解析脚本未成功：bash ' + TOOLCHAIN_RESOLVER + ' --print，rc=' + String(result.exitCode) +
        (result.error === '' ? '' : '，' + result.error) +
        '；stderr=' + (firstLines(result.stderr, 3) || '<空>'),
    }
  }
  const values = {}
  for (const raw of result.stdout.split('\n')) {
    const match = /^([A-Z_]+)=(.*)$/.exec(raw.trim())
    if (match !== null) values[match[1]] = match[2]
  }
  // DEVECO_SDK_HOME 是 hms kits（@kit.UIDesignKit 等）的路由键；resolver 走 cmdline-tools 时默认 /opt/deveco-sdk。
  if ((values.DEVECO_SDK_HOME ?? '') !== '' && (process.env.DEVECO_SDK_HOME ?? '') === '') {
    process.env.DEVECO_SDK_HOME = values.DEVECO_SDK_HOME
  }
  return { ok: true, sdkHome: values.SDK_HOME ?? '', hvigorHome: values.HVIGOR_HOME ?? '' }
}

function resolvePrerequisites(options, useDefaults) {
  // --product-tree 是提交门禁：缺省走与 build.sh 同源的 resolver；缺任一仍然 fail-closed（exit 2）
  const problems = []
  let sdkFallback = ''
  let hvigorFallback = ''
  if (useDefaults === true) {
    const shared = resolveSharedToolchain()
    if (shared.ok !== true) problems.push(shared.error)
    sdkFallback = shared.sdkHome ?? ''
    hvigorFallback = shared.hvigorHome ?? ''
  }
  const sdkDir = options.sdk === null ? process.env[ENV_SDK] || sdkFallback : resolve(options.sdk)
  // hvigor 的覆盖口径与 build.sh 同序：cmdline-tools（resolver 归一后的 HVIGOR_HOME）优先于 HVIGOR_HOME env。
  const hvigorDir = options.hvigor === null
    ? (hvigorFallback !== '' ? hvigorFallback : process.env[ENV_HVIGOR] || '')
    : resolve(options.hvigor)
  if (sdkDir === '') problems.push(ENV_SDK + ' 未设置，且 scripts/_deveco-toolchain.sh 未解析到 SDK')
  else if (!existsSync(join(sdkDir, SDK_VERSION, 'ets'))) problems.push('SDK=' + sdkDir + ' 下缺少 ' + SDK_VERSION + '/ets')
  if (hvigorDir === '') problems.push(ENV_HVIGOR + ' 未设置，且 scripts/_deveco-toolchain.sh 未解析到 hvigor')
  else if (!existsSync(join(hvigorDir, '@ohos', 'hvigor', 'bin', 'hvigor.js'))) {
    problems.push('hvigor=' + hvigorDir + ' 下缺少 @ohos/hvigor/bin/hvigor.js')
  }
  return { sdkDir, hvigorDir, problems }
}

function printPrerequisiteHelp(prerequisites) {
  console.error('gate-harmony-reach: 前置环境不具备（fail-closed，不做任何判定）')
  for (const problem of prerequisites.problems) console.error('  - ' + problem)
  console.error('')
  console.error('--product-tree 的缺省前置与 scripts/build.sh 同源（#333），唯一实现 = scripts/_deveco-toolchain.sh：')
  console.error('  bash ' + TOOLCHAIN_RESOLVER + ' --print    # 打印 SDK_HOME / HVIGOR_HOME / DEVECO_SDK_HOME')
  console.error('  （cmdline-tools/hvigor 优先 + DEVECO_SDK_HOME=/opt/deveco-sdk，其次 HVIGOR_HOME/.ohos-tools/node_modules）')
  console.error('  SDK 需含 ' + SDK_VERSION + '/ets；hvigor 需含 @ohos/hvigor/bin/hvigor.js（resolver 会建好 @ohos/ 软链壳）')
  console.error('  也可用 --sdk / --hvigor 直接传目录；缺任一项即 exit 2，绝不判绿（提交门禁 fail-closed）')
}

// 判据口径（issue #511 B0 收口）：oh_modules 里的**第三方包源码**单列。
// 为什么：探针把可达图里的文件全部当**项目文件**注入（injectedFiles），于是 flutter_ohos 包内的
// Any.ets / TextInputChannel.ets 也按项目规则报 ERROR（arkts-limited-esobj，实测 2 条）；
// 同两个文件在本机真实 hvigor 构建里是 WARN（scripts/build.sh 的 3905 条 warn 里）。
// 为让判据与构建口径一致，阻塞只算**产品树文件**的错误，依赖包错误单列 dependencyArktsErrors（照常打印）。
function isDependencyFile(row) {
  // 严格按路径：只认 **oh_modules/.ohpm 解析面**内的文件（第三方包源码的唯一落点）。
  // 其余任何路径——含产品树 entry/src、cmp/、lib/——一律进阻塞计数 arktsErrors，不因名字像依赖而豁免。
  const file = String(row !== null && typeof row === 'object' && row.file ? row.file : '')
  return file.includes('/oh_modules/.ohpm/')
}

function judgeReachReport(payload) {
  if (payload === null || typeof payload !== 'object') {
    return { pass: false, reasons: ['探针报告不是 JSON 对象'], detail: '探针报告不是 JSON 对象' }
  }
  const reasons = []
  const errorRows = Array.isArray(payload.errors) ? payload.errors : []
  const dependencyRows = errorRows.filter(isDependencyFile)
  const productRows = errorRows.filter((row) => !isDependencyFile(row))
  const blockingErrors = payload.arktsErrors === 0 ? 0 : (errorRows.length > 0 ? productRows.length : payload.arktsErrors)
  if (blockingErrors !== 0) {
    reasons.push('arktsErrors=' + String(blockingErrors)
      + (dependencyRows.length > 0 ? '（另有依赖包 ' + String(dependencyRows.length) + ' 条已单列）' : ''))
  }
  if (payload.hvigorExitCode !== 0) {
    reasons.push('hvigorExitCode=' + String(payload.hvigorExitCode) + '（构建未成功：arktsErrors=0 单独不能证明可达）')
  }
  if (payload.spawnError !== null && payload.spawnError !== undefined) reasons.push('spawnError=' + String(payload.spawnError))
  const missingCount = Array.isArray(payload.missing) ? payload.missing.length : '?'
  const detail =
    'arktsErrors=' + String(blockingErrors) + ' dependencyArktsErrors=' + String(dependencyRows.length) +
    ' warn=' + String(payload.warnArktsErrors === undefined ? '?' : payload.warnArktsErrors) +
    ' probeModules=' + String(payload.probeModules === undefined ? '?' : payload.probeModules) +
    ' totalEts=' + String(payload.totalEts === undefined ? '?' : payload.totalEts) +
    ' injectedFiles=' + String(payload.injectedFiles === undefined ? '?' : payload.injectedFiles) +
    ' missing=' + String(missingCount) +
    ' hvigorExitCode=' + String(payload.hvigorExitCode === undefined ? '?' : payload.hvigorExitCode)
  // 三个字段独立可审计：arktsErrors（阻塞，仅产品树）/ dependencyArktsErrors（单列，不阻塞）/ arktsErrorsRaw（探针原始计数）
  return {
    pass: reasons.length === 0,
    reasons,
    detail,
    arktsErrors: blockingErrors,
    dependencyArktsErrors: dependencyRows.length,
    arktsErrorsRaw: payload.arktsErrors,
  }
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

// 逐项拷贝并套用 COPY_SKIP。为什么不用 cpSync：派生副本就放在 .tmp-work 里，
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

// --product-tree 的派生副本：把产品树（仓根）拷到 .tmp-work/reach-stage/project（按 COPY_SKIP 跳过
// .git/.hvigor/build/refs 等）。签名剥离**不再由本门禁手写 JSON5 文本改写**：探针自带 --strip-signing，
// 在它自己的 tempdir 副本里剥离（源 build-profile.json5 一个字不动），signing 以探针报告 JSON 为准。
// Flutter 派生副本的 overrides 对齐（issue #511 B0 收口，2026-12-16）。
// 实测根因：副本 oh_modules 里的 flutter 包是按**插件注入的绝对 spec** 装的（副本内
//   oh_modules/.ohpm/lock.json5 记的是 @ohos/flutter_ohos = file:/mnt/.../engine/ohos-arm64/flutter_embedding_debug.har），
// 而产品树仓根 oh-package.json5 的静态 overrides 是**仓内相对**值；副本被探针二次搬到
// /tmp/arkts-probe-N 之后两边 spec 不一致，normalized OhmUrl（build-profile 的 useNormalizedOHMUrl=true）
// 映射不到这些包 → 941 条 Failed to resolve OhmUrl + hvigorExitCode=255。
// 修法：副本里把 overrides 的值换成**锁文件里那次安装用的同一个 spec**，让映射与已装目录名里的
// 来源哈希一致；产品树一个字不改（本函数只在派生副本里跑）。
// 只对齐 har 形态的两个键（@ohos/flutter_ohos / flutter_native_*）：@ohos/flutter_module 是
// 目录形态依赖，像 @cpf-kmp-cmp/compose 一样被 hvigor 就地取用，不受此限。
function alignFlutterOverridesWithLock(project) {
  const lockFile = join(project, 'oh_modules', '.ohpm', 'lock.json5')
  const rootPackage = join(project, 'oh-package.json5')
  if (!existsSync(lockFile) || !existsSync(rootPackage)) return 0
  let lock = null
  try { lock = JSON.parse(readFileSync(lockFile, 'utf8')) } catch (error) { return 0 }
  const overrides = lock !== null && typeof lock.overrides === 'object' && lock.overrides !== null ? lock.overrides : null
  if (overrides === null) return 0
  let text = readFileSync(rootPackage, 'utf8')
  let replaced = 0
  for (const key of Object.keys(overrides)) {
    if (!/@ohos\/flutter_ohos|flutter_native/i.test(key)) continue
    const value = overrides[key]
    if (typeof value !== 'string' || value.length === 0) continue
    const pattern = new RegExp('"' + key.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '": "([^"]*)"')
    if (!pattern.test(text)) continue
    text = text.replace(pattern, '"' + key + '": "' + value + '"')
    replaced += 1
  }
  if (replaced > 0) writeFileSync(rootPackage, text)
  return replaced
}

// Flutter 派生副本的插件解析面（issue #511 B0 收口，2026-12-16）。
// 实测根因：探针的临时工程不带 node_modules → flutter-hvigor-plugin 不在场 →
// flutterPlugins() 返回空数组、injectFlutterModules() 直接 return；于是副本里 flutter 依赖
// 既没有 entry 依赖注入，也没有与实际安装 spec 一致的 overrides → 941 条 Failed to resolve OhmUrl
// （再往下一步还会看到 Cannot find module '@ohos/flutter_ohos' 与 FlutterAbility 基类解析失败的级联）。
// 修法：给派生副本一条**等效路径**把插件指进来（仓内 include_flutter.ts 认 FLUTTER_HVIGOR_PLUGIN
// 环境变量，不锚 node_modules 软链，符合 AGENTS.md §7「不锚绝对路径软链」）。
// 路径与 scripts/_flutter-toolchain.sh 同源：<工具链>/flutter_flutter/packages/flutter_tools/hvigor。
// 派生副本的 Flutter 运行时环境（issue #511 B0 收口）：插件在场后 hvigor 会真的跑 ohpm install，
// 而 ohpm 只认 HOME（本机 $HOME/.ohpm 是 EROFS → 实测副本构建报 `An unexpected error occurred
// in the system. / ohpm install failed.`）；内嵌的 FlutterTask 还要 OHOS_SDK_HOME 指向合法 SDK 根。
// 这组环境与 scripts/_flutter-toolchain.sh **同源**：这里 spawn 一次该脚本拿 `env -0`，
// 再灌进本进程 env（探针子进程继承），不再在 gate 里抄第二套默认值。
function applyFlutterRuntimeEnv() {
  const script = join(HARMONY_DIR, 'scripts', '_flutter-toolchain.sh')
  if (!existsSync(script)) return 0
  const res = spawnSync('bash', ['-c', 'REPO_ROOT="$1"; source "$2"; flutter_resolve_toolchain && env -0', 'legado', HARMONY_DIR, script], { encoding: 'buffer', maxBuffer: 8 * 1024 * 1024 })
  if (res.status !== 0 || res.stdout === null || res.stdout === undefined) return 0
  let applied = 0
  const chunks = res.stdout.toString('utf8').split('\u0000')
  for (const entry of chunks) {
    if (entry.length === 0) continue
    const eq = entry.indexOf('=')
    if (eq <= 0) continue
    const key = entry.slice(0, eq)
    const value = entry.slice(eq + 1)
    if (process.env[key] !== value) {
      process.env[key] = value
      applied += 1
    }
  }
  return applied
}

function resolveFlutterPluginDir() {
  const root = process.env.FLUTTER_OH_ROOT || join(HARMONY_DIR, '.tmp-work', 'flutter-oh')
  const dir = join(root, 'flutter_flutter', 'packages', 'flutter_tools', 'hvigor')
  return existsSync(join(dir, 'index.ts')) ? dir : null
}

function stageProductTree(options) {
  const stageRoot = join(HARMONY_DIR, '.tmp-work', 'reach-stage')
  const project = join(stageRoot, 'project')
  rmSync(stageRoot, { recursive: true, force: true })
  mkdirSync(stageRoot, { recursive: true })
  copyTreeInto(HARMONY_DIR, project, options.withOhModules)
  const alignedFlutterOverrides = existsSync(join(HARMONY_DIR, 'flutter_module', '.ohos', 'flutter_module'))
    ? alignFlutterOverridesWithLock(project) : 0
  return { ok: true, stageRoot, project, alignedFlutterOverrides }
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
  if (!options.json) process.stderr.write('gate-harmony-reach: 派生副本 ' + staged.project + '（signing 由探针处理）\n')

  const probeArgs = [
    '--project', staged.project,
    '--sdk', prerequisites.sdkDir,
    '--hvigor', prerequisites.hvigorDir,
    '--json',
    '--report', reportPath,
  ]
  if (options.withOhModules) probeArgs.push('--include-oh-modules')
  if (options.keep) probeArgs.push('--keep')
  // 必须与探针同传：只删本脚本的文本剥离而不传这个 flag，未提交的 signingConfigs 会让 hvigor 报
  // Invalid profile value，被计成 arktsErrors=1（假红）。
  if (options.stripSigning) probeArgs.push('--strip-signing')
  // 派生副本的插件解析面：子进程（探针）继承本进程 env，include_flutter.ts 会据此加载插件
  if (existsSync(join(HARMONY_DIR, 'flutter_module', '.ohos', 'flutter_module'))) {
    applyFlutterRuntimeEnv()
    const pluginDir = resolveFlutterPluginDir()
    if (pluginDir !== null) {
      process.env.FLUTTER_HVIGOR_PLUGIN = pluginDir
      if (!options.json) process.stderr.write('gate-harmony-reach: Flutter 插件解析面 ' + pluginDir + '\n')
    } else if (!options.json) {
      process.stderr.write('gate-harmony-reach: 未找到 flutter-hvigor-plugin（Flutter 依赖可能解析失败）\n')
    }
  }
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

  // 探针报告的 signing 字段（{stripped, reason?}）；本门禁不再自记剥离结果。
  const signing = payload !== null && typeof payload === 'object' && payload.signing !== undefined ? payload.signing : null
  const report = {
    schemaVersion: 1,
    gate: 'harmony-reach',
    mode: 'product-tree',
    repo: REPO_ROOT,
    sourceProject: HARMONY_DIR,
    project: staged.project,
    signing,
    staging: { root: staged.stageRoot, kept: stagingKept },
    sdk: prerequisites.sdkDir,
    hvigor: prerequisites.hvigorDir,
    reportPath,
    judge: '产品树 arktsErrors === 0 && hvigorExitCode === 0 && spawnError === null（oh_modules/.ohpm 解析面内的错误单列 dependencyArktsErrors，不阻塞）',
    arktsErrors: verdict.arktsErrors,
    dependencyArktsErrors: verdict.dependencyArktsErrors,
    arktsErrorsRaw: verdict.arktsErrorsRaw,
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
    console.log('  signing: ' + JSON.stringify(signing))
    console.log('  sdk:    ' + prerequisites.sdkDir)
    console.log('  hvigor: ' + prerequisites.hvigorDir)
    console.log('  报告:   ' + reportPath)
    console.log('  判据:   ' + verdict.detail)
    console.log('  错误:   arktsErrors(产品树)=' + String(verdict.arktsErrors) + '  dependencyArktsErrors(依赖包)=' + String(verdict.dependencyArktsErrors) + '  原始=' + String(verdict.arktsErrorsRaw))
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
    arktsErrors: verdict.arktsErrors,
    dependencyArktsErrors: verdict.dependencyArktsErrors,
    arktsErrorsRaw: verdict.arktsErrorsRaw,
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
