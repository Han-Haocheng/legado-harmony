#!/usr/bin/env node
/**
 * sync-case-refs —— 把入仓的 refs/ 里各 lane 的 case 闭包按**文件清单**同步进热 refs 目录（fail-closed）。
 *
 * 为什么不是「目录存在就跳过」：2026-11-28 实测热 refs 里有 9 个 case 的 closure-min 只剩
 * Main.kt（闭包不完整），旧逻辑只看目录在不在，于是永久跳过 → 9 条 case 的 golden 阶段必红
 * （gen-golden 报「39 处未解析引用 / 15 个符号」）。这里改成逐文件比对（相对路径 + size + sha256），
 * 缺谁补谁；源本身不全（除 Main.* 外没有任何源码）时必须显式报错并 exit 1，不许静默放行。
 *
 * 用法：
 *   node scripts/sync-case-refs.mjs [--refs <热refs>] [--source <源refs>]
 *                                     [--cases <id,id>] [--check] [--json] [--help]
 *   --refs    目标热 refs（默认 <repo>/.tmp-work/refs）
 *   --source  源 refs（默认入仓的 <repo>/refs）
 *   --cases   只处理这些 case（缺省=源里出现过的全部）
 *   --check   只报告差异不写盘
 *
 * 退出码：0 全部完整或已补齐；1 存在 closure incomplete（缺文件/源只有 Main.*）；2 参数错误。
 */
import { createHash } from 'node:crypto'
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, statSync } from 'node:fs'
import { dirname, isAbsolute, join, relative, resolve, sep } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
// 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = HERE/..；冷 refs 入仓在 refs/。
const REPO_ROOT = resolve(HERE, '..')
const DEFAULT_TARGET = join(REPO_ROOT, '.tmp-work', 'refs')
const DEFAULT_SOURCE = join(REPO_ROOT, 'refs')
const HARNESS_NAMES = new Set(['Main.kt', 'Main.java'])

function parseArgs(argv) {
  const options = { refs: DEFAULT_TARGET, source: DEFAULT_SOURCE, cases: null, check: false, json: false, help: false }
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i]
    if (arg === '--help' || arg === '-h') { options.help = true; continue }
    if (arg === '--json') { options.json = true; continue }
    if (arg === '--check') { options.check = true; continue }
    if (['--refs', '--source', '--cases'].includes(arg)) {
      const value = argv[i + 1]
      if (value === undefined || value.startsWith('--')) { console.error('sync-case-refs: ' + arg + ' 需要一个值'); process.exit(2) }
      i++
      if (arg === '--refs') options.refs = resolve(value)
      else if (arg === '--source') options.source = resolve(value)
      else options.cases = value.split(',').map((item) => item.trim()).filter((item) => item !== '')
      continue
    }
    console.error('sync-case-refs: 未知参数 ' + arg)
    process.exit(2)
  }
  return options
}

function sha256File(file) {
  return createHash('sha256').update(readFileSync(file)).digest('hex')
}

function listFiles(root) {
  const out = []
  let rels = []
  try { rels = readdirSync(root, { recursive: true }) } catch (error) { return out }
  for (const rel of rels.map(String).sort()) {
    const abs = join(root, rel)
    let stats
    try { stats = statSync(abs) } catch (error) { continue }
    if (!stats.isFile()) continue
    out.push({ rel: rel.split(sep).join('/'), abs, size: stats.size })
  }
  return out
}

function isUpstreamSource(name) {
  const base = name.split('/').pop()
  if (HARNESS_NAMES.has(base)) return false
  if (name.split('/').includes('stubs')) return false
  return true
}

/** 源里该 case 的闭包目录：<source>/<lane>/<case>/closure*。 */
function findSourceClosures(sourceRoot, caseId, wantedLanes) {
  const found = []
  let lanes = []
  try { lanes = readdirSync(sourceRoot, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name).sort() } catch (error) { return found }
  for (const lane of lanes) {
    if (wantedLanes !== null && !wantedLanes.has(lane)) continue
    const caseDir = join(sourceRoot, lane, caseId)
    if (!existsSync(caseDir)) continue
    let entries = []
    try { entries = readdirSync(caseDir, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name).sort() } catch (error) { continue }
    for (const entry of entries) {
      if (!/^closure/.test(entry)) continue
      const dir = join(caseDir, entry)
      const files = listFiles(dir)
      const upstream = files.filter((file) => isUpstreamSource(file.rel))
      found.push({ lane, closureName: entry, dir, files, upstreamCount: upstream.length })
    }
  }
  return found
}

function main() {
  const options = parseArgs(process.argv.slice(2))
  if (options.help) {
    console.log('用法: node scripts/sync-case-refs.mjs [--refs <dir>] [--source <dir>] [--cases <a,b>] [--check] [--json]')
    return 0
  }
  if (!existsSync(options.source)) { console.error('sync-case-refs: 源 refs 不存在：' + options.source); return 2 }
  const cases = options.cases ?? applyCaseIds(options.source)
  const report = { target: options.refs, source: options.source, check: options.check, cases: [], incomplete: [] }
  for (const caseId of cases) {
    const closures = findSourceClosures(options.source, caseId, null)
    if (closures.length === 0) {
      report.incomplete.push({ case: caseId, reason: 'source-missing', detail: '源 refs 里没有 ' + caseId + ' 的 closure* 目录' })
      continue
    }
    for (const closure of closures) {
      const targetDir = join(options.refs, closure.lane, caseId, closure.closureName)
      const targetFiles = new Map(listFiles(targetDir).map((file) => [file.rel, file]))
      const copied = []
      const upToDate = []
      for (const file of closure.files) {
        const hit = targetFiles.get(file.rel)
        let same = false
        if (hit !== undefined) {
          if (hit.size === file.size) same = sha256File(hit.abs) === sha256File(file.abs)
        }
        if (same) { upToDate.push(file.rel); continue }
        if (!options.check) {
          mkdirSync(dirname(join(targetDir, file.rel)), { recursive: true })
          copyFileSync(file.abs, join(targetDir, file.rel))
        }
        copied.push(file.rel)
      }
      // 同步后再复核：源里每个文件都必须在目标里（copy 失败/源不全都会在这里被抓到）
      const after = new Map(listFiles(targetDir).map((file) => [file.rel, file]))
      const missing = options.check
        ? []
        : closure.files.filter((file) => !after.has(file.rel)).map((file) => file.rel)
      const sourceIncomplete = closure.upstreamCount === 0
      const entry = {
        case: caseId,
        lane: closure.lane,
        closure: closure.closureName,
        sourceFiles: closure.files.length,
        upstreamFiles: closure.upstreamCount,
        copied: copied.length,
        wouldCopy: options.check ? copied.length : 0,
        upToDate: upToDate.length,
        missing: missing.length,
      }
      report.cases.push(entry)
      if (sourceIncomplete) {
        report.incomplete.push({ case: caseId, lane: closure.lane, reason: 'source-only-harness', detail: 'closure incomplete: ' + caseId + ' missing ' + closure.files.length + ' files（源里只有 harness，' + closure.files.map((f) => f.rel).join(',') + '）' })
      } else if (missing.length > 0) {
        report.incomplete.push({ case: caseId, lane: closure.lane, reason: 'target-still-missing', detail: 'closure incomplete: ' + caseId + ' missing ' + missing.length + ' files（' + missing.slice(0, 5).join(',') + '）' })
      }
    }
  }
  for (const item of report.incomplete) console.error('sync-case-refs: ' + item.detail)
  if (options.json) console.log(JSON.stringify(report, null, 2))
  else {
    for (const entry of report.cases) console.log(entry.case + ' [' + entry.lane + '/' + entry.closure + '] src=' + entry.sourceFiles + ' upstream=' + entry.upstreamFiles + ' copied=' + entry.copied + ' upToDate=' + entry.upToDate + (entry.missing > 0 ? ' MISSING=' + entry.missing : ''))
    console.log('cases=' + report.cases.length + ' incomplete=' + report.incomplete.length + (options.check ? ' (check-only)' : ''))
  }
  return report.incomplete.length === 0 ? 0 : 1
}

function applyCaseIds(sourceRoot) {
  const ids = new Set()
  let lanes = []
  try { lanes = readdirSync(sourceRoot, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name) } catch (error) { return [] }
  for (const lane of lanes) {
    let entries = []
    try { entries = readdirSync(join(sourceRoot, lane), { withFileTypes: true }).filter((e) => e.isDirectory()) } catch (error) { continue }
    for (const entry of entries) {
      if (existsSync(join(sourceRoot, lane, entry.name))) ids.add(entry.name)
    }
  }
  return [...ids].sort()
}

process.exitCode = main()
