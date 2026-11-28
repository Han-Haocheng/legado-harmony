#!/usr/bin/env node
/**
 * select-tests —— 按「变更文件 + 直接依赖」选测试，给 gate-harmony-slice --changed / test-tier.sh 用。
 *
 * 用法：
 *   node harmony/scripts/select-tests.mjs [--base <git ref>] [--files <a,b,c>] [--json] [--help]
 *
 *   --base <ref>   与哪个 ref 比（默认 origin/main；也接受分支名/提交号）
 *   --files <list> 干跑注入：不读 git，直接把给定的仓库相对路径当成变更集（逗号或换行分隔）
 *   --json         stdout 只输出 JSON（默认即 JSON；保留开关便于将来加人读模式）
 *
 * 输出（stdout，单个 JSON）：
 *   {
 *     changed: [<仓库相对路径>...],
 *     cases:   [<受影响 case id>...],
 *     reach:   bool,      // 产品树可达编译是否需要跑
 *     device:  bool,      // 设备点检是否需要跑
 *     reason:  { cases: {...}, reach: {...}, device: {...}, base, mode }
 *   }
 *
 * 判定规则：
 *   1) 受影响 case（三选一命中即选）：
 *      a. 每个 harmony/cases/<id>/case.json 的 upstream.paths（绝对路径）与变更文件求交；
 *      b. 变更文件落在 harmony/cases/<id>/** ；
 *      c. harmony/agents/test-map.json 里「产品文件 → case id」的映射命中（已接入产品的 4 处）。
 *   2) reach=true：变更含 harmony/entry/src/main/ets/** 或 harmony/build-profile.json5
 *      或 harmony/entry/oh-package.json5。
 *   3) device=true：变更含 ui/**、pages/**、data/**、view/**（按路径段匹配），或最近一次
 *      commit 标题匹配 feat(harmony/ui 或 fix(harmony/data。
 *
 * 退出码：0 正常（含「无任何受影响项」）；2 参数/前置错误（如 base 不存在）。
 * 只读：不写任何文件、不做 git 写操作。
 */
import { spawnSync } from 'node:child_process'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const REPO_ROOT = resolve(HERE, '..', '..')
const CASES_DIR = join(REPO_ROOT, 'harmony', 'cases')
const TEST_MAP = join(REPO_ROOT, 'harmony', 'agents', 'test-map.json')
const DEFAULT_BASE = 'origin/main'
const EXIT_OK = 0
const EXIT_USAGE = 2

const USAGE = [
  '用法：',
  '  node harmony/scripts/select-tests.mjs [--base <ref>] [--files <a,b,c>] [--json] [--help]',
  '',
  '  --base <ref>   对比基线（默认 origin/main）',
  '  --files <list> 干跑：把给定仓库相对路径当变更集，不读 git',
  '  --json         只输出 JSON（默认行为）',
  '  --help, -h     显示本帮助',
].join('\n')

function failUsage(message) {
  console.error('select-tests: ' + message)
  console.error('')
  console.error(USAGE)
  process.exit(EXIT_USAGE)
}

function parseArgs(argv) {
  const options = { base: DEFAULT_BASE, files: null, help: false }
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index]
    if (arg === '--help' || arg === '-h') { options.help = true; continue }
    if (arg === '--json') continue
    if (arg === '--base' || arg === '--files') {
      const value = argv[index + 1]
      if (value === undefined || value.startsWith('--')) failUsage(arg + ' 需要一个值')
      index++
      if (arg === '--base') options.base = value
      else options.files = value
      continue
    }
    failUsage('未知参数：' + arg)
  }
  return options
}

function git(args) {
  const result = spawnSync('git', ['-C', REPO_ROOT, ...args], { encoding: 'utf8', timeout: 120000, maxBuffer: 64 * 1024 * 1024 })
  return {
    ok: result.status === 0,
    code: result.status,
    stdout: typeof result.stdout === 'string' ? result.stdout : '',
    stderr: typeof result.stderr === 'string' ? result.stderr : '',
    error: result.error === undefined || result.error === null ? '' : result.error.message,
  }
}

function toPosix(value) {
  return value.split(sep).join('/')
}

/** 仓库相对路径集合：已跟踪的（vs base）+ 工作区未跟踪的（git status ??）。 */
function collectChanged(base) {
  const resolved = git(['rev-parse', '--verify', base + '^{commit}'])
  if (!resolved.ok) {
    failUsage('base 不是有效 ref：' + base + (resolved.stderr.trim() === '' ? '' : '（' + resolved.stderr.trim().split('\n')[0] + '）'))
  }
  const committed = git(['diff', '--name-only', base])
  if (!committed.ok) failUsage('git diff --name-only ' + base + ' 失败：' + (committed.stderr.trim() || committed.error))
  const paths = new Set()
  for (const line of committed.stdout.split('\n')) {
    const trimmed = line.trim()
    if (trimmed !== '') paths.add(toPosix(trimmed))
  }
  // 未跟踪的新文件（新 case、新脚本）git diff 看不到，用 status 补上。
  const status = git(['status', '--porcelain'])
  if (status.ok) {
    for (const raw of status.stdout.split('\n')) {
      if (raw.length < 4 || !raw.startsWith('??')) continue
      const rest = raw.slice(3).trim().replace(/^"|"$/g, '')
      if (rest === '') continue
      if (rest.startsWith('harmony/apk2hap-tool/') || rest.startsWith('harmony/.tmp-work/') || rest.startsWith('.refs/')) continue
      if (rest.endsWith('/')) {
        // 未跟踪目录：展开成文件，避免只拿到目录名漏匹配
        const abs = join(REPO_ROOT, rest)
        const stack = [abs]
        while (stack.length > 0) {
          const dir = stack.pop()
          let entries = []
          try { entries = readdirSync(dir, { withFileTypes: true }) } catch { continue }
          for (const entry of entries) {
            const child = join(dir, entry.name)
            if (entry.isDirectory()) stack.push(child)
            else paths.add(toPosix(relative(REPO_ROOT, child)))
          }
        }
      } else {
        if (rest.startsWith('harmony/apk2hap-tool/') || rest.startsWith('harmony/.tmp-work/') || rest.startsWith('.refs/')) continue
        paths.add(toPosix(rest))
      }
    }
  }
  return [...paths].sort()
}

function loadCases() {
  if (!existsSync(CASES_DIR)) failUsage('cases 根不存在：' + CASES_DIR)
  const items = []
  for (const entry of readdirSync(CASES_DIR, { withFileTypes: true })) {
    if (!entry.isDirectory() || entry.name.startsWith('_')) continue
    const manifest = join(CASES_DIR, entry.name, 'case.json')
    if (!existsSync(manifest)) continue
    let upstream = []
    try {
      const parsed = JSON.parse(readFileSync(manifest, 'utf8'))
      upstream = Array.isArray(parsed.upstream?.paths) ? parsed.upstream.paths.map((value) => toPosix(String(value))) : []
    } catch {
      upstream = []
    }
    items.push({ id: entry.name, dirRel: 'harmony/cases/' + entry.name, upstream })
  }
  items.sort((left, right) => left.id.localeCompare(right.id))
  return items
}

function loadTestMap() {
  if (!existsSync(TEST_MAP)) return { map: {}, notes: ['test-map.json 不存在，产品文件映射为空'] }
  try {
    const parsed = JSON.parse(readFileSync(TEST_MAP, 'utf8'))
    const map = parsed.map !== undefined && typeof parsed.map === 'object' ? parsed.map : parsed
    const normalized = {}
    for (const [key, value] of Object.entries(map)) {
      if (key === 'comment' || key === 'schemaVersion') continue
      const caseIds = Array.isArray(value) ? value.map(String) : [String(value)]
      normalized[toPosix(key)] = caseIds
    }
    return { map: normalized, notes: [] }
  } catch (error) {
    return { map: {}, notes: ['test-map.json 解析失败：' + error.message] }
  }
}

function absUnder(p) {
  return isAbsolute(p) ? toPosix(p) : toPosix(join(REPO_ROOT, p))
}

const REACH_FILES = ['harmony/build-profile.json5', 'harmony/entry/oh-package.json5']
const DEVICE_SEGMENTS = ['ui', 'pages', 'data', 'view']
const DEVICE_COMMIT_PATTERN = /(feat|fix)\(harmony\/(ui|data)/

function lastCommitSubject() {
  const result = git(['log', '-1', '--pretty=%s'])
  return result.ok ? result.stdout.trim() : ''
}

function main() {
  const options = parseArgs(process.argv.slice(2))
  if (options.help) { console.log(USAGE); return EXIT_OK }

  let changed = []
  let mode = 'git-diff'
  if (options.files !== null) {
    mode = 'injected-files'
    changed = options.files.split(/[,\n]/).map((value) => value.trim()).filter((value) => value !== '').map(toPosix).sort()
  } else {
    changed = collectChanged(options.base)
  }

  const items = loadCases()
  const { map: testMap, notes: mapNotes } = loadTestMap()
  const changedAbs = changed.map(absUnder)
  const changedSet = new Set(changedAbs)

  const caseReasons = {}
  const selected = new Set()
  for (const item of items) {
    const hits = []
    for (const upstream of item.upstream) {
      const target = absUnder(upstream)
      if (changedSet.has(target)) hits.push({ kind: 'upstream', path: upstream })
    }
    for (const path of changed) {
      if (path === item.dirRel || path.startsWith(item.dirRel + '/')) hits.push({ kind: 'case-dir', path })
    }
    for (const [productFile, caseIds] of Object.entries(testMap)) {
      if (!caseIds.includes(item.id)) continue
      if (changedSet.has(absUnder(productFile))) hits.push({ kind: 'test-map', path: productFile })
    }
    if (hits.length > 0) {
      selected.add(item.id)
      caseReasons[item.id] = hits
    }
  }

  const reachHits = []
  for (const path of changed) {
    if (REACH_FILES.includes(path) || path.startsWith('harmony/entry/src/main/ets/')) reachHits.push(path)
  }
  const reach = reachHits.length > 0

  const deviceHits = []
  for (const path of changed) {
    const segments = path.split('/')
    if (segments.some((segment) => DEVICE_SEGMENTS.includes(segment))) deviceHits.push({ kind: 'path', path })
  }
  // commit 标题只是启发式：只在本次变更碰了 cases/ 之外的东西时才采信，避免「只改case README」
  // 被上一批 UI/data 的 commit 标题长期带成 device=true。
  const subject = lastCommitSubject()
  const nonCaseChanges = changed.filter((path) => !path.startsWith('harmony/cases/'))
  const commitHit = nonCaseChanges.length > 0 && DEVICE_COMMIT_PATTERN.test(subject)
  if (commitHit) deviceHits.push({ kind: 'commit', subject, note: '仅在非 case-only 变更时采信' })
  const device = deviceHits.length > 0

  const reason = {
    base: options.files === null ? options.base : null,
    mode,
    cases: caseReasons,
    reach: { hit: reach, files: reachHits },
    device: { hit: device, files: deviceHits },
    notes: [
      ...mapNotes,
      ...(subject === '' ? [] : ['最近 commit 标题：' + subject]),
      ...(changed.length === 0 ? ['变更集为空（与 ' + (options.base) + ' 无差异）'] : []),
    ],
  }

  const output = { changed, cases: [...selected].sort(), reach, device, reason }
  console.log(JSON.stringify(output, null, 2))
  return EXIT_OK
}

process.exitCode = main()
