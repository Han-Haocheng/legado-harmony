#!/usr/bin/env node
/**
 * scripts/fact.mjs - git 原生项目事实检索 CLI（facts schema v1）
 *
 * 唯一真源是 git 对象：事实写在提交信息的 Fact: trailer 里。本脚本
 *   - 不建索引、不写任何本地文件、不读工程内其它文件；
 *   - 每次调用都用 git log / git show 现读；
 *   - 零第三方依赖（只用 node 内置模块），不联网。
 *
 * 子命令：search / for / show。口径与反例见 docs/commit-facts.md。
 */

import { execFileSync } from 'node:child_process'

const RS = '\u001e'
const FS = '\u001f'
const KINDS = ['golden', 'fidelity', 'reach', 'build', 'gate', 'device', 'runner', 'coverage', 'pin', 'decision']
const VERDICTS = ['PASS', 'FAIL', 'NO_ITEMS', 'SKIP', 'RED']

const USAGE = [
  'usage:',
  '  node scripts/fact.mjs search [filters] [-C <repo>] [--json]',
  '  node scripts/fact.mjs for <path> [filters] [-C <repo>] [--json]',
  '  node scripts/fact.mjs show <sha> [-C <repo>] [--json]',
  '',
  'search/for filters:',
  '  --kind <k>       按 kind 过滤，可重复（OR）；枚举: ' + KINDS.join('|'),
  '  --verdict <v>    按 verdict 过滤，可重复（OR）；枚举: ' + VERDICTS.join('|'),
  '  --id <id>        按 id 精确过滤，可重复（OR）',
  '  --tree <sha>     tree 前缀匹配',
  '  --text <s>       Fact JSON 行内不区分大小写的子串匹配',
  '  --path <p>       只保留改过该路径的提交，可重复（for 用位置参数）',
  '  --since <date>   传给 git log --since',
  '  --rev <rev>      扫描范围起点，默认 HEAD',
  '  --limit <n>      最多输出 n 条事实，默认 0 = 不限',
  '',
  'common:',
  '  -C, --repo <dir> 在该目录读 git，默认当前目录',
  '  --json           输出 JSON（机读）',
  '  -h, --help       本帮助',
  '',
  '输出表格列: commit 短 sha / 日期(YYYY-MM-DD) / kind / id / verdict / 一句话(note 优先，否则 cmd)',
].join('\n')

function wantJson() {
  return process.argv.includes('--json')
}

function fail(msg) {
  if (wantJson()) {
    process.stdout.write(JSON.stringify({ schema: 1, ok: false, error: msg }) + '\n')
  } else {
    process.stderr.write('fact: ' + msg + '\n')
  }
  process.exit(2)
}

function git(repo, args, input) {
  try {
    return execFileSync('git', ['-C', repo, ...args], {
      encoding: 'utf8',
      maxBuffer: 256 * 1024 * 1024,
      input: input,
      stdio: [input === undefined ? 'ignore' : 'pipe', 'pipe', 'pipe'],
    })
  } catch (e) {
    const stderr = e && e.stderr ? String(e.stderr).trim() : ''
    fail('git ' + args[0] + ': ' + (stderr || (e && e.message) || 'git 调用失败'))
  }
  return ''
}

function pad(s, w) {
  const str = s === undefined || s === null ? '' : String(s)
  return str + ' '.repeat(Math.max(0, w - str.length))
}

function oneLine(row) {
  const s = typeof row.note === 'string' && row.note ? row.note : (typeof row.cmd === 'string' ? row.cmd : '')
  return s.length > 78 ? s.slice(0, 77) + '…' : s
}

function parseFact(value) {
  try {
    return { raw: value, json: JSON.parse(value), ok: true }
  } catch (e) {
    return { raw: value, json: null, ok: false, error: String((e && e.message) || e) }
  }
}

function parseRecords(text) {
  const out = []
  for (const chunk of text.split(RS)) {
    if (!chunk) continue
    const parts = chunk.split(FS)
    if (parts.length < 4) continue
    const values = parts.slice(3).join(FS).split('\n').map((s) => s.trim()).filter(Boolean)
    out.push({
      sha: parts[0].trim(),
      short: parts[1].trim(),
      date: parts[2].trim(),
      facts: values.map(parseFact),
    })
  }
  return out
}

function logRecords(repo, opts) {
  const args = [
    'log',
    '--no-color',
    '--format=' + RS + '%H' + FS + '%h' + FS + '%as' + FS + '%(trailers:key=Fact,valueonly)',
  ]
  if (opts.since) args.push('--since=' + opts.since)
  if (opts.rev) args.push(opts.rev)
  if (opts.paths && opts.paths.length) args.push('--', ...opts.paths)
  return parseRecords(git(repo, args))
}

function flatten(rec, fact) {
  const j = fact.json || {}
  const row = {
    sha: rec.sha,
    short: rec.short,
    date: rec.date,
    v: j.v,
    kind: j.kind,
    id: j.id,
    verdict: j.verdict,
    tree: j.tree,
    at: j.at,
    cmd: j.cmd,
    ref: j.ref,
    unverified: j.unverified,
    note: j.note,
    items: j.items,
  }
  if (!fact.ok) row.parseError = fact.error
  return row
}

function matches(row, filt) {
  if (filt.kinds.length && !filt.kinds.includes(row.kind)) return false
  if (filt.verdicts.length && !filt.verdicts.includes(row.verdict)) return false
  if (filt.ids.length && !filt.ids.includes(row.id)) return false
  if (filt.tree && !String(row.tree === undefined ? '' : row.tree).startsWith(filt.tree)) return false
  if (filt.text) {
    const hay = JSON.stringify(row).toLowerCase()
    if (!hay.includes(filt.text.toLowerCase())) return false
  }
  return true
}

function scan(args, paths) {
  const records = logRecords(args.repo, { rev: args.rev, paths: paths, since: args.since })
  const rows = []
  for (const rec of records) {
    for (const fact of rec.facts) {
      const row = flatten(rec, fact)
      if (matches(row, args)) rows.push(row)
    }
  }
  return args.limit > 0 ? rows.slice(0, args.limit) : rows
}

function printTable(rows) {
  const header = ['commit', 'date', 'kind', 'id', 'verdict', 'summary']
  const body = rows.map((r) => [
    r.short,
    r.date,
    r.kind === undefined ? '?' : String(r.kind),
    r.id === undefined ? '?' : String(r.id),
    r.verdict === undefined ? '?' : String(r.verdict),
    oneLine(r),
  ])
  const widths = header.map((h, i) => body.reduce((m, b) => Math.max(m, b[i].length), h.length))
  const render = (cells) => cells.map((c, i) => pad(c, widths[i])).join('  ').replace(/ +$/, '')
  console.log(render(header))
  for (const b of body) console.log(render(b))
  console.log('total: ' + rows.length + ' fact(s)')
}

function writeJson(obj) {
  process.stdout.write(JSON.stringify(obj, null, 2) + '\n')
}

function cmdSearch(args) {
  const rows = scan(args, args.paths)
  if (args.json) {
    writeJson({
      schema: 1,
      ok: true,
      command: 'search',
      source: 'git',
      filters: {
        kind: args.kinds,
        verdict: args.verdicts,
        id: args.ids,
        tree: args.tree || null,
        text: args.text || null,
        paths: args.paths,
        rev: args.rev,
        since: args.since || null,
      },
      count: rows.length,
      facts: rows,
    })
    return
  }
  printTable(rows)
}

function cmdFor(args) {
  const path = args.positionals[1]
  if (!path) fail('用法: node scripts/fact.mjs for <path> [--json]')
  if (path.startsWith('-')) fail('路径不能以 - 开头: ' + path)
  const rows = scan(args, [path])
  if (args.json) {
    writeJson({
      schema: 1,
      ok: true,
      command: 'for',
      source: 'git',
      path: path,
      count: rows.length,
      facts: rows,
    })
    return
  }
  console.log('path: ' + path)
  printTable(rows)
}

function extractEvidence(body) {
  const lines = body.split('\n')
  const start = lines.findIndex((l) => /^Evidence:\s*$/.test(l.trim()))
  if (start < 0) return ''
  let end = lines.length
  for (let i = start + 1; i < lines.length; i += 1) {
    if (/^Fact:/.test(lines[i])) {
      end = i
      break
    }
  }
  while (end > start + 1 && lines[end - 1].trim() === '') end -= 1
  let s = start + 1
  while (s < end && lines[s].trim() === '') s += 1
  return lines.slice(s, end).join('\n')
}

function printFact(f, idx) {
  const pick = (k) => (f[k] === undefined ? '?' : String(f[k]))
  console.log('  ' + idx + '. kind=' + pick('kind') + ' id=' + pick('id') + ' verdict=' + pick('verdict') +
    ' tree=' + pick('tree') + ' at=' + pick('at'))
  if (f.items !== undefined) console.log('     items: ' + JSON.stringify(f.items))
  if (f.cmd !== undefined && f.cmd !== '') console.log('     cmd: ' + f.cmd)
  if (f.ref !== undefined) console.log('     ref: ' + String(f.ref))
  if (f.unverified !== undefined) {
    const u = Array.isArray(f.unverified) ? f.unverified.join('; ') : String(f.unverified)
    console.log('     unverified: ' + u)
  }
  if (f.note !== undefined) console.log('     note: ' + String(f.note))
  if (f.parseError !== undefined) console.log('     parseError: ' + f.parseError)
}

function cmdShow(args) {
  const rev = args.positionals[1]
  if (!rev) fail('用法: node scripts/fact.mjs show <sha> [--json]')
  if (rev.startsWith('-')) fail('版本名不能以 - 开头: ' + rev)
  const fmt = RS + '%H' + FS + '%h' + FS + '%as' + FS + '%s' + FS + '%B'
  const text = git(args.repo, ['log', '-1', '--no-color', '--format=' + fmt, rev])
  const chunk = text.split(RS)[1]
  if (!chunk) fail('找不到提交: ' + rev)
  const parts = chunk.split(FS)
  const sha = parts[0].trim()
  const short = parts[1].trim()
  const date = parts[2].trim()
  const subject = parts[3].trim()
  const body = parts.slice(4).join(FS)

  const trailerText = git(args.repo, ['log', '-1', '--no-color', '--format=%(trailers:key=Fact,valueonly)', rev])
  const trailerValues = trailerText.split('\n').map((s) => s.trim()).filter(Boolean)
  const facts = trailerValues.map(parseFact).map((f) => flatten({ sha: sha, short: short, date: date }, f))

  const rawValues = body.split('\n').filter((l) => /^Fact:/.test(l)).map((l) => l.slice(l.indexOf(':') + 1).trim())
  const unplaced = rawValues.filter((v) => !trailerValues.includes(v))
  const warnings = []
  if (rawValues.length !== trailerValues.length) {
    warnings.push('Fact 行 ' + rawValues.length + ' 条，git 只抽出 ' + trailerValues.length + ' 条：Fact 块必须是最后一个段落（第一段是标题，不算 trailer；Evidence: 等正文要放在 Fact 块之前；Fact 行之间不能有空行）')
  }
  const evidence = extractEvidence(body)

  if (args.json) {
    writeJson({
      schema: 1,
      ok: true,
      command: 'show',
      source: 'git',
      sha: sha,
      short: short,
      date: date,
      subject: subject,
      facts: facts,
      rawFactLines: rawValues.length,
      unplacedFactLines: unplaced,
      evidence: evidence,
      warnings: warnings,
      body: body,
    })
    return
  }

  console.log('commit ' + short + '  (' + date + ')')
  console.log('sha: ' + sha)
  console.log('subject: ' + subject)
  console.log('facts: ' + facts.length)
  facts.forEach((f, i) => printFact(f, i + 1))
  if (unplaced.length) {
    console.log('unplaced fact lines (不在最后一个段落，git 抽不到) ' + unplaced.length + ' 条:')
    unplaced.forEach((v) => console.log('  ' + v.slice(0, 120)))
  }
  warnings.forEach((w) => console.log('warning: ' + w))
  console.log('evidence:')
  if (!evidence) console.log('  (无)')
  else evidence.split('\n').forEach((l) => console.log('  ' + l))
}

function parseArgs(argv) {
  const out = {
    positionals: [],
    json: false,
    help: false,
    repo: process.cwd(),
    rev: 'HEAD',
    since: '',
    kinds: [],
    verdicts: [],
    ids: [],
    paths: [],
    text: '',
    tree: '',
    limit: 0,
  }
  let i = 0
  const value = (name) => {
    const v = argv[i + 1]
    if (v === undefined) fail('选项 ' + name + ' 缺参数')
    return v
  }
  while (i < argv.length) {
    const a = argv[i]
    if (a === '--json') { out.json = true; i += 1; continue }
    if (a === '-h' || a === '--help') { out.help = true; i += 1; continue }
    if (a === '-C' || a === '--repo') { out.repo = value(a); i += 2; continue }
    if (a === '--kind') { out.kinds.push(value(a)); i += 2; continue }
    if (a === '--verdict') { out.verdicts.push(value(a)); i += 2; continue }
    if (a === '--id') { out.ids.push(value(a)); i += 2; continue }
    if (a === '--path') { out.paths.push(value(a)); i += 2; continue }
    if (a === '--text') { out.text = value(a); i += 2; continue }
    if (a === '--tree') { out.tree = value(a); i += 2; continue }
    if (a === '--since') { out.since = value(a); i += 2; continue }
    if (a === '--rev') { out.rev = value(a); i += 2; continue }
    if (a === '--limit') { out.limit = Number(value(a)) || 0; i += 2; continue }
    if (a === '--') { out.positionals.push(...argv.slice(i + 1)); break }
    if (a.startsWith('-')) fail('未知选项: ' + a + '\n' + USAGE)
    out.positionals.push(a)
    i += 1
  }
  return out
}

function main() {
  const args = parseArgs(process.argv.slice(2))
  if (args.help) { process.stdout.write(USAGE + '\n'); return }
  const sub = args.positionals[0]
  if (!sub) fail(USAGE)
  for (const k of args.kinds) {
    if (!KINDS.includes(k)) fail('未知 kind: ' + k + '（枚举: ' + KINDS.join('|') + '）')
  }
  for (const v of args.verdicts) {
    if (!VERDICTS.includes(v)) fail('未知 verdict: ' + v + '（枚举: ' + VERDICTS.join('|') + '）')
  }
  if (sub === 'search') { cmdSearch(args); return }
  if (sub === 'for') { cmdFor(args); return }
  if (sub === 'show') { cmdShow(args); return }
  fail('未知子命令: ' + sub + '\n' + USAGE)
}

main()
