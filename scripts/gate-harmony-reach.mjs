#!/usr/bin/env node
/**
 * gate-harmony-reach —— 产品接入可达性门禁（release 阶段，默认 enabled=false）
 *
 * 用法：
 *   node harmony/scripts/gate-harmony-reach.mjs [--case <id>] [--json] [--keep]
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
 * 注意：单 case 一次 hvigor 构建是分钟级，全量是小时级；release 前建议按 --case 逐切片跑。
 * --probe-json 只重做判定、不构建（用于复核已保存的 reach 报告，或验证判定逻辑）。
 *
 * 退出码：0 = 全部通过；1 = 有 case 不过 / 探针报告解析不了；2 = 参数或前置环境缺失。
 */

import { spawnSync } from 'node:child_process'
import { copyFileSync, cpSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { basename, dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const REPO_ROOT = resolve(HERE, '..', '..')
const HARMONY_DIR = join(REPO_ROOT, 'harmony')
const TOOL_DIR = join(REPO_ROOT, 'tools', 'arkts-port')
const CASES_DIR = join(TOOL_DIR, 'cases')
const ADAPT_CLI = join(TOOL_DIR, 'cli', 'adapt-arkts.ts')
const PROBE_CLI = join(TOOL_DIR, 'cli', 'reachability-probe.ts')
const ENV_SDK = 'OHOS_BASE_SDK_HOME'
const ENV_HVIGOR = 'HVIGOR_HOME'
const SDK_VERSION = '26.0.0'
const PROBE_TIMEOUT_MS = 1800000
// 复制工程时跳过的构建产物/依赖目录；默认保留 oh_modules/node_modules（见文件头实测记录），
// --without-oh-modules 时它们也跳过。
const COPY_SKIP = new Set(['.git', '.hvigor', '.cxx', '.preview', 'build', 'dist'])

const EXIT_OK = 0
const EXIT_FAIL = 1
const EXIT_USAGE = 2

const USAGE = [
  '用法：',
  '  node harmony/scripts/gate-harmony-reach.mjs [--case <id>] [--json] [--keep]',
  '       [--sdk <dir>] [--hvigor <dir>] [--without-oh-modules] [--timeout <ms>]',
  '       [--probe-json <file>] [--help]',
  '',
  '  --case <id>          只查一个 case；缺省查全部带 src/store-only/ 的 case（小时级）',
  '  --json               stdout 只输出汇总 JSON（进度与告警走 stderr）',
  '  --keep               保留临时工程副本与探针 workDir（排查用，结束不删）',
  '  --sdk <dir>          覆盖 OHOS_BASE_SDK_HOME',
  '  --hvigor <dir>       覆盖 HVIGOR_HOME',
  '  --without-oh-modules 精简副本：不复制 oh_modules/node_modules，也不给探针 --include-oh-modules',
  '  --timeout <ms>       单 case 探针超时，默认 1800000',
  '  --probe-json <file>  不构建：读取已保存的探针 JSON 只重做判定',
  '  --help, -h           显示本帮助',
  '',
  '判据：reach JSON 的 arktsErrors === 0（且 hvigorExitCode === 0、spawnError 为空）。',
  '      不看 rules 分桶，也不用 lint-arkts。',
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
    caseId: null,
    json: false,
    keep: false,
    sdk: null,
    hvigor: null,
    withOhModules: true,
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
    if (arg === '--json') {
      options.json = true
      continue
    }
    if (arg === '--keep') {
      options.keep = true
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
    if (arg === '--case' || arg === '--sdk' || arg === '--hvigor' || arg === '--timeout' || arg === '--probe-json') {
      const value = argv[index + 1]
      if (value === undefined || value.startsWith('--')) throw new Error(arg + ' 需要一个值')
      index++
      if (arg === '--case') options.caseId = value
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

function resolvePrerequisites(options) {
  const sdkDir = options.sdk === null ? process.env[ENV_SDK] || '' : resolve(options.sdk)
  const hvigorDir = options.hvigor === null ? process.env[ENV_HVIGOR] || '' : resolve(options.hvigor)
  const problems = []
  if (sdkDir === '') problems.push(ENV_SDK + ' 未设置')
  else if (!existsSync(join(sdkDir, SDK_VERSION, 'ets'))) problems.push(ENV_SDK + '=' + sdkDir + ' 下缺少 ' + SDK_VERSION + '/ets')
  if (hvigorDir === '') problems.push(ENV_HVIGOR + ' 未设置')
  else if (!existsSync(join(hvigorDir, '@ohos', 'hvigor', 'bin', 'hvigor.js'))) {
    problems.push(ENV_HVIGOR + '=' + hvigorDir + ' 下缺少 @ohos/hvigor/bin/hvigor.js')
  }
  return { sdkDir, hvigorDir, problems }
}

function printPrerequisiteHelp(prerequisites) {
  console.error('gate-harmony-reach: 前置环境不具备（fail-closed，不判定任何 case）')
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
    filter: (source) => {
      const name = basename(source)
      if (name === 'oh_modules' || name === 'node_modules') return withOhModules
      return COPY_SKIP.has(name) === false
    },
  })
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
    process.execPath,
    [ADAPT_CLI, '--src', item.storeOnly, '--out', etsDir, '--ets', '--fail-on-residual', '--json'],
    { cwd: TOOL_DIR, timeoutMs: context.probeTimeoutMs },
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
  const probeResult = exec(process.execPath, [PROBE_CLI, ...probeArgs], { cwd: TOOL_DIR, timeoutMs: context.probeTimeoutMs })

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
  if (!existsSync(ADAPT_CLI)) return failUsage('缺少 cli/adapt-arkts.ts：' + ADAPT_CLI)
  if (!existsSync(PROBE_CLI)) return failUsage('缺少 cli/reachability-probe.ts：' + PROBE_CLI)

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
