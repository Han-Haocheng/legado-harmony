#!/usr/bin/env node
/**
 * select-tests —— 按「变更文件 + 直接依赖」选测试，给 gate-harmony-slice --changed / test-tier.sh 用。
 *
 * 用法：
 *   node scripts/select-tests.mjs [--base <git ref>] [--files <a,b,c>] [--json] [--help]
 *
 *   --base <ref>   与哪个 ref 比：
 *                  缺省 → 读 UPSTREAM.lock 的 commit，比「上游 Android 仓」自该提交以来的改动（跨仓比对；
 *                        上游根由 APK2HAP_UPSTREAM_ROOT 定位，未设置时取 lock 的 localPath，
 *                        再缺省 /mnt/d/Project/legado-with-MD3；目录不存在一律显式报错退 2）；
 *                  给本仓有效 ref（分支名/提交号）→ 比本仓历史（git diff --name-only <ref>）；
 *                  给上游仓有效 ref → 比上游仓。
 *   --files <list> 干跑注入：不读 git，直接把给定路径当变更集（逗号或换行分隔）。清单里的路径
 *                  既可以是本仓相对路径，也可以是上游仓相对路径（scripts/upstream-changed.sh 的输出）。
 *   --verify-upstream  自检：把全部 cases/<id>/case.json 的 upstream.paths 按当前上游根解析一遍，
 *                  报告能解析出多少个、缺哪些（不选测试；缺项时 exit 1）。
 *   --json         stdout 只输出 JSON（默认即 JSON；保留开关便于将来加人读模式）
 *
 * 输出（stdout，单个 JSON）：
 *   {
 *     changed: [<路径>...],          // 原始变更集（本仓相对 + 上游相对并存；reason 里分两视图列）
 *     cases:   [<受影响 case id>...],
 *     reach:   bool,                 // 产品树可达编译是否需要跑
 *     device:  bool,                 // 设备点检是否需要跑
 *     reason:  { base, mode, cases, reach, device, upstream, views, notes }
 *   }
 *
 * 判定规则（2026-11-29 独立仓口径：本仓 = 鸿蒙仓，上游 Android 源码是外部依赖）：
 *   1) 受影响 case（三选一命中即选）：
 *      a. 每个 cases/<id>/case.json 的 upstream.paths 与变更文件求交。两边都归一到
 *         「上游仓相对路径」：case.json 里写的历史绝对路径（/mnt/d/Project/legado-with-MD3/...）
 *         按 APK2HAP_UPSTREAM_ROOT 重定位后剥前缀；相对路径原样使用。绝对路径存在即直接用（兜底）。
 *      b. 变更文件落在 cases/<id>/**；
 *      c. agents/test-map.json 里「产品文件 → case id」的映射命中（已接入产品的 4 处）。
 *   2) reach=true：变更含 entry/src/main/ets/** 或 build-profile.json5 或 entry/oh-package.json5。
 *   3) device=true：变更含 ui/**、pages/**、data/**、view/**（按路径段匹配），或最近一次
 *      commit 标题匹配 feat|fix(harmony/ui 或 feat|fix(harmony/data。
 *
 * 「本仓未提交改动」始终并入变更集（git status --porcelain，含未跟踪文件展开）：
 *   --base 只决定「已提交部分」的对比基线，工作区改动不需要基线也应该被选中。
 *
 * 退出码：0 正常（含「无任何受影响项」）；2 参数/前置错误（base 不存在、上游根缺失、lock 缺字段）。
 * 只读：不写任何文件、不做 git 写操作。
 */
import { spawnSync } from 'node:child_process'
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
// 独立仓：脚本在 <repo>/scripts 下，仓根 = HERE/..
const REPO_ROOT = resolve(HERE, '..')
const CASES_DIR = join(REPO_ROOT, 'cases')
const TEST_MAP = join(REPO_ROOT, 'agents', 'test-map.json')
const LOCK_PATH = join(REPO_ROOT, 'UPSTREAM.lock')
// APK2HAP_UPSTREAM_ROOT 未设置时的缺省上游根（也是 case.json 历史绝对路径的前缀）
const DEFAULT_UPSTREAM_ROOT = '/mnt/d/Project/legado-with-MD3'
import { EXIT_OK, EXIT_USAGE } from './_cli.mjs';
// 与切片选择无关的本仓目录（scratch / case 产物 / 本地兼容链接）
const SKIP_PREFIXES = ['.tmp-work/', 'out/', '.agents/']

const USAGE = [
  '用法：',
  '  node scripts/select-tests.mjs [--base <ref>] [--files <a,b,c>] [--json] [--help]',
  '',
  '  --base <ref>   对比基线。缺省读 UPSTREAM.lock 的 commit（比上游 Android 仓的改动）；',
  '                 给本仓 ref 时比本仓历史。上游根解析顺序：',
  '                 APK2HAP_UPSTREAM_ROOT > UPSTREAM.lock localPath > ' + DEFAULT_UPSTREAM_ROOT,
  '  --files <list> 干跑：把给定路径当变更集，不读 git（本仓相对或上游相对都可以）',
  '  --verify-upstream  自检全部 case.json 的 upstream.paths 能否按上游根解析（缺项 exit 1）',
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
  const options = { base: null, files: null, help: false, verifyUpstream: false }
  for (let index = 0; index < argv.length; index++) {
    const arg = argv[index]
    if (arg === '--help' || arg === '-h') { options.help = true; continue }
    if (arg === '--verify-upstream') { options.verifyUpstream = true; continue }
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

function gitAt(dir, args) {
  const result = spawnSync('git', ['-C', dir, ...args], { encoding: 'utf8', timeout: 180000, maxBuffer: 64 * 1024 * 1024 })
  return {
    ok: result.status === 0,
    code: result.status,
    stdout: typeof result.stdout === 'string' ? result.stdout : '',
    stderr: typeof result.stderr === 'string' ? result.stderr : '',
    error: result.error === undefined || result.error === null ? '' : result.error.message,
  }
}

function toPosix(value) {
  return String(value).split(sep).join('/')
}

function splitLines(text) {
  return String(text).split('\n').map((line) => line.trim()).filter((line) => line !== '')
}

/** 读 UPSTREAM.lock（key: value，忽略注释/空行）。缺 repo 或 commit 即报错。 */
function readLock() {
  if (!existsSync(LOCK_PATH)) return { ok: false, error: 'UPSTREAM.lock 不存在：' + LOCK_PATH }
  const values = {}
  for (const raw of readFileSync(LOCK_PATH, 'utf8').split('\n')) {
    const line = raw.trim()
    if (line === '' || line.startsWith('#')) continue
    const index = line.indexOf(':')
    if (index <= 0) continue
    values[line.slice(0, index).trim()] = line.slice(index + 1).trim()
  }
  if (values.repo === undefined || values.repo === '') return { ok: false, error: 'UPSTREAM.lock 缺 repo 字段：' + LOCK_PATH }
  if (values.commit === undefined || values.commit === '') return { ok: false, error: 'UPSTREAM.lock 缺 commit 字段：' + LOCK_PATH }
  return { ok: true, lock: values }
}

/** 上游根：APK2HAP_UPSTREAM_ROOT > lock 的 localPath > 缺省值；目录不存在一律显式报错。 */
function resolveUpstream(lock) {
  const fromEnv = process.env.APK2HAP_UPSTREAM_ROOT
  let root = ''
  let source = ''
  if (fromEnv !== undefined && fromEnv.trim() !== '') {
    root = fromEnv.trim()
    source = 'APK2HAP_UPSTREAM_ROOT'
  } else if (lock !== null && typeof lock.localPath === 'string' && lock.localPath !== '') {
    root = lock.localPath
    source = 'UPSTREAM.lock localPath'
  } else {
    root = DEFAULT_UPSTREAM_ROOT
    source = '缺省值'
  }
  const abs = resolve(root)
  if (!existsSync(abs)) {
    return {
      ok: false,
      error: '上游工作副本不存在：' + abs + '（来源 ' + source + '）。设置 APK2HAP_UPSTREAM_ROOT=<上游仓路径>，或修正 UPSTREAM.lock 的 localPath',
    }
  }
  return { ok: true, root: abs, source, lock }
}

/** 上游根前缀集合（都是 posix 绝对路径）：缺省值 + lock localPath + 实际解析结果。 */
function upstreamPrefixes(upstream) {
  const set = new Set([toPosix(resolve(DEFAULT_UPSTREAM_ROOT))])
  if (upstream !== null && upstream.ok) {
    set.add(toPosix(upstream.root))
    const localPath = upstream.lock === null ? undefined : upstream.lock.localPath
    if (typeof localPath === 'string' && localPath !== '') set.add(toPosix(resolve(localPath)))
  }
  return [...set]
}

/** 归一到「本仓相对路径」；绝对路径不在本仓下时返回 null。 */
function normalizeRepo(value) {
  const posix = toPosix(value)
  if (!isAbsolute(posix)) return posix
  const root = toPosix(REPO_ROOT)
  if (posix === root) return ''
  if (posix.startsWith(root + '/')) return posix.slice(root.length + 1)
  return null
}

/** 归一到「上游仓相对路径」；绝对路径不在任何已知上游根下时返回 null。 */
function normalizeUpstream(value, prefixes) {
  const posix = toPosix(value)
  if (!isAbsolute(posix)) return posix
  for (const prefix of prefixes) {
    if (posix === prefix) return ''
    if (posix.startsWith(prefix + '/')) return posix.slice(prefix.length + 1)
  }
  return null
}

/** 本仓工作区改动（已跟踪的修改/删除 + 未跟踪文件，未跟踪目录展开成文件）。 */
function collectRepoWorkingTree() {
  const status = gitAt(REPO_ROOT, ['status', '--porcelain'])
  const paths = new Set()
  if (!status.ok) return paths
  for (const raw of status.stdout.split('\n')) {
    if (raw.length < 4) continue
    const rest = raw.slice(3).trim().replace(/^"|"$/g, '')
    if (rest === '') continue
    if (SKIP_PREFIXES.some((prefix) => rest.startsWith(prefix))) continue
    if (raw.startsWith('??') && rest.endsWith('/')) {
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
      continue
    }
    paths.add(toPosix(rest))
  }
  return paths
}

/** 已提交部分：本仓 vs base。 */
function collectRepoDiff(base) {
  const resolved = gitAt(REPO_ROOT, ['rev-parse', '--verify', base + '^{commit}'])
  if (!resolved.ok) return { ok: false, error: 'base 不是本仓的有效 ref：' + base }
  const diff = gitAt(REPO_ROOT, ['diff', '--name-only', base])
  if (!diff.ok) return { ok: false, error: 'git diff --name-only ' + base + ' 失败：' + (diff.stderr.trim() || diff.error) }
  return { ok: true, paths: new Set(splitLines(diff.stdout).map(toPosix)) }
}

/** 已提交部分：上游仓 vs base（排除上游里的 harmony/ 子树——它已抽成本仓）。 */
function collectUpstreamDiff(root, base) {
  const resolved = gitAt(root, ['rev-parse', '--verify', base + '^{commit}'])
  if (!resolved.ok) return { ok: false, error: 'base 不是上游仓的有效 ref：' + base + '（上游根 ' + root + '）' }
  const diff = gitAt(root, ['diff', '--name-only', base, '--', '.'])
  if (!diff.ok) return { ok: false, error: 'git -C ' + root + ' diff --name-only ' + base + ' 失败：' + (diff.stderr.trim() || diff.error) }
  const paths = new Set()
  for (const path of splitLines(diff.stdout).map(toPosix)) {
    if (path === 'harmony' || path.startsWith('harmony/')) continue
    paths.add(path)
  }
  return { ok: true, paths }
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
      upstream = Array.isArray(parsed.upstream?.paths) ? parsed.upstream.paths.map((value) => String(value)) : []
    } catch {
      upstream = []
    }
    items.push({ id: entry.name, dirRel: 'cases/' + entry.name, upstream })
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

const REACH_FILES = ['build-profile.json5', 'entry/oh-package.json5']
const REACH_PREFIX = 'entry/src/main/ets/'
const DEVICE_SEGMENTS = ['ui', 'pages', 'data', 'view']
const DEVICE_COMMIT_PATTERN = /(feat|fix)\((harmony\/)?(ui|data)/

function lastCommitSubject() {
  const result = gitAt(REPO_ROOT, ['log', '-1', '--pretty=%s'])
  return result.ok ? result.stdout.trim() : ''
}

function main() {
  const options = parseArgs(process.argv.slice(2))
  if (options.help) { console.log(USAGE); return EXIT_OK }

  if (options.verifyUpstream) {
    const selfLock = readLock()
    const selfUpstream = resolveUpstream(selfLock.ok ? selfLock.lock : null)
    if (!selfUpstream.ok) { console.error('select-tests: ' + selfUpstream.error); return EXIT_USAGE }
    const selfPrefixes = upstreamPrefixes(selfUpstream)
    const selfItems = loadCases()
    const missing = []
    const counts = { viaUpstreamRoot: 0, viaAbsoluteFallback: 0 }
    let withPaths = 0
    let pathCount = 0
    for (const item of selfItems) {
      if (item.upstream.length === 0) continue
      withPaths++
      for (const value of item.upstream) {
        pathCount++
        const relativePath = normalizeUpstream(value, selfPrefixes)
        if (relativePath !== null && relativePath !== '' && existsSync(join(selfUpstream.root, relativePath))) {
          counts.viaUpstreamRoot++
          continue
        }
        // 绝对路径兜底：不在任何已知上游根下、但自身存在（如第三方源码目录）
        if (isAbsolute(toPosix(value)) && existsSync(toPosix(value))) {
          counts.viaAbsoluteFallback++
          continue
        }
        missing.push({ case: item.id, path: value, reason: relativePath === null || relativePath === '' ? 'not-under-upstream-root' : 'missing' })
      }
    }
    const report = {
      upstreamRoot: selfUpstream.root,
      rootSource: selfUpstream.source,
      cases: selfItems.length,
      casesWithUpstreamPaths: withPaths,
      upstreamPaths: pathCount,
      resolved: pathCount - missing.length,
      byResolution: counts,
      missing: missing.length,
      missingItems: missing.slice(0, 20),
    }
    console.log(JSON.stringify(report, null, 2))
    return missing.length === 0 ? EXIT_OK : 1
  }

  const lockResult = readLock()
  const lock = lockResult.ok ? lockResult.lock : null
  const upstream = resolveUpstream(lock)
  const prefixes = upstreamPrefixes(upstream)

  const notes = []
  // 变更集带来源标记：repo（本仓）/ upstream（上游仓）/ unknown（--files 注入的相对路径，两边都算）
  const collected = new Map()
  const addPath = (value, tag) => {
    const posix = toPosix(value)
    if (posix === '') return
    const tags = collected.get(posix)
    if (tags === undefined) collected.set(posix, new Set([tag]))
    else tags.add(tag)
  }
  let mode = 'git-diff'
  let baseLabel = null
  let baseScope = null

  if (options.files !== null) {
    mode = 'injected-files'
    for (const value of options.files.split(/[,\n]/).map((item) => item.trim()).filter((item) => item !== '')) {
      addPath(value, 'unknown')
    }
  } else {
    // 基线：本仓 ref → 本仓 diff；否则上游 ref/lock commit → 上游 diff。
    let repoBase = null
    let upstreamBase = null
    if (options.base !== null) {
      if (gitAt(REPO_ROOT, ['rev-parse', '--verify', options.base + '^{commit}']).ok) repoBase = options.base
      else if (upstream.ok && gitAt(upstream.root, ['rev-parse', '--verify', options.base + '^{commit}']).ok) upstreamBase = options.base
      else failUsage('base 既不是本仓的有效 ref，也不是上游仓的有效 ref：' + options.base + (upstream.ok ? '' : '（上游根不可用：' + upstream.error + '）'))
    } else if (lockResult.ok) {
      upstreamBase = lock.commit
    } else {
      failUsage(lockResult.error + '。--base 缺省从这里读；也可显式给 --base <本仓 ref>')
    }

    if (repoBase !== null) {
      const diff = collectRepoDiff(repoBase)
      if (!diff.ok) failUsage(diff.error)
      for (const path of diff.paths) addPath(path, 'repo')
      baseScope = 'repo'
      baseLabel = repoBase
    } else {
      if (!upstream.ok) failUsage(upstream.error + '（--base 缺省比上游仓，先修好上游根或用 --base <本仓 ref>）')
      const diff = collectUpstreamDiff(upstream.root, upstreamBase)
      if (!diff.ok) failUsage(diff.error)
      for (const path of diff.paths) addPath(path, 'upstream')
      baseScope = 'upstream'
      baseLabel = upstreamBase + '（UPSTREAM.lock/上游仓，已排除 harmony/）'
      notes.push('上游仓 ' + upstream.root + ' 相对 ' + upstreamBase.slice(0, 9) + ' 的改动 ' + diff.paths.size + ' 个文件')
    }

    // 本仓未提交改动始终并入（不需要基线）
    const working = collectRepoWorkingTree()
    for (const path of working) addPath(path, 'repo')
    if (working.size > 0) notes.push('本仓未提交改动 ' + working.size + ' 个文件')
  }

  const changed = [...collected.keys()].sort()
  // 两个视图按来源标记生成：本仓改动归本仓视图，上游改动归上游视图；
  // 只有 --files 注入的相对路径来源不明，两边都算（它们不会互相误命中：上游路径以 app/ modules/ 开头）。
  const repoView = []
  const upView = []
  const seenRepo = new Set()
  const seenUp = new Set()
  for (const [path, tags] of collected) {
    if (tags.has('repo') || tags.has('unknown')) {
      const normalized = normalizeRepo(path)
      if (normalized !== null && normalized !== '' && !seenRepo.has(normalized)) { seenRepo.add(normalized); repoView.push(normalized) }
    }
    if (tags.has('upstream') || tags.has('unknown')) {
      const normalized = normalizeUpstream(path, prefixes)
      if (normalized !== null && normalized !== '' && !seenUp.has(normalized)) { seenUp.add(normalized); upView.push(normalized) }
    }
  }
  repoView.sort()
  upView.sort()
  const repoSet = new Set(repoView)
  const upSet = new Set(upView)

  const items = loadCases()
  const { map: testMap, notes: mapNotes } = loadTestMap()

  const caseReasons = {}
  const selected = new Set()
  for (const item of items) {
    const hits = []
    for (const value of item.upstream) {
      const relativePath = normalizeUpstream(value, prefixes)
      if (relativePath === null || relativePath === '') continue
      if (upSet.has(relativePath)) {
        const absolute = isAbsolute(value) ? toPosix(value) : toPosix(join(upstream.ok ? upstream.root : DEFAULT_UPSTREAM_ROOT, value))
        hits.push({ kind: 'upstream', path: relativePath, abs: absolute, exists: existsSync(absolute) })
      }
    }
    for (const path of repoView) {
      if (path === item.dirRel || path.startsWith(item.dirRel + '/')) hits.push({ kind: 'case-dir', path })
    }
    for (const [productFile, caseIds] of Object.entries(testMap)) {
      if (!caseIds.includes(item.id)) continue
      const normalized = normalizeRepo(productFile)
      if (normalized !== null && repoSet.has(normalized)) hits.push({ kind: 'test-map', path: productFile })
    }
    if (hits.length > 0) {
      selected.add(item.id)
      caseReasons[item.id] = hits
    }
  }

  const reachHits = []
  for (const path of repoView) {
    if (REACH_FILES.includes(path) || path.startsWith(REACH_PREFIX)) reachHits.push(path)
  }
  const reach = reachHits.length > 0

  const deviceHits = []
  for (const path of repoView) {
    const segments = path.split('/')
    if (segments.some((segment) => DEVICE_SEGMENTS.includes(segment))) deviceHits.push({ kind: 'path', path })
  }
  // commit 标题只是启发式：只在本次变更碰了 cases/ 之外的东西时才采信，避免「只改 case README」
  // 被上一批 UI/data 的 commit 标题长期带成 device=true。
  const subject = lastCommitSubject()
  const nonCaseChanges = repoView.filter((path) => !path.startsWith('cases/'))
  const commitHit = nonCaseChanges.length > 0 && DEVICE_COMMIT_PATTERN.test(subject)
  if (commitHit) deviceHits.push({ kind: 'commit', subject, note: '仅在非 case-only 变更时采信' })
  const device = deviceHits.length > 0

  const reason = {
    base: baseLabel,
    baseScope,
    mode,
    cases: caseReasons,
    reach: { hit: reach, files: reachHits },
    device: { hit: device, files: deviceHits },
    upstream: upstream.ok
      ? { root: upstream.root, rootSource: upstream.source, commit: lock === null ? null : lock.commit, repo: lock === null ? null : lock.repo, files: upView.length }
      : { root: null, error: upstream.error },
    views: { repo: repoView.length, upstream: upView.length },
    notes: [
      ...mapNotes,
      ...notes,
      ...(upstream.ok || options.files !== null ? [] : ['上游根不可用，只按本仓改动判定：' + upstream.error]),
      ...(subject === '' ? [] : ['最近 commit 标题：' + subject]),
      ...(changed.length === 0 ? ['变更集为空（与 ' + (baseLabel === null ? '基线' : baseLabel) + ' 无差异）'] : []),
    ],
  }

  const output = { changed, cases: [...selected].sort(), reach, device, reason }
  console.log(JSON.stringify(output, null, 2))
  return EXIT_OK
}

process.exitCode = main()
