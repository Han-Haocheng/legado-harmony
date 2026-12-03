#!/usr/bin/env node
/**
 * scripts/check-commit-facts.mjs - 提交信息事实格式校验器（facts schema v1）
 *
 * 只判「格式与必填」，不判「事实是否真实」——真实性由 Fact 里的 cmd 复算负责。
 * 入参: --file <msgfile> / --commit <sha> / --range <rev>，可组合、可重复。
 * 默认 warn 档 exit 0；--strict 时只要有违规就 exit 1；用法/环境错 exit 2。
 * 口径与反例见 docs/commit-facts.md。
 */

import { execFileSync } from 'node:child_process'
import { readFileSync } from 'node:fs'

const RS = '\u001e'
const FS = '\u001f'
const MAX_BYTES = 300
const KINDS = ['golden', 'fidelity', 'reach', 'build', 'gate', 'device', 'runner', 'coverage', 'pin', 'decision']
const VERDICTS = ['PASS', 'FAIL', 'NO_ITEMS', 'SKIP', 'RED']
const FIELDS = ['v', 'kind', 'id', 'verdict', 'items', 'tree', 'at', 'cmd', 'ref', 'unverified', 'note']

const USAGE = [
  'usage:',
  '  node scripts/check-commit-facts.mjs --file <msgfile> [--strict] [--json]',
  '  node scripts/check-commit-facts.mjs --commit <sha> [--strict] [--json]',
  '  node scripts/check-commit-facts.mjs --range <rev> [-C <repo>] [--strict] [--json]',
  '',
  'checks: JSON 可解析 / v==1 / kind 与 verdict 在枚举内 / id tree at 必填 /',
  '        kind!=decision 时 cmd 必填 / 单行 <= ' + MAX_BYTES + ' 字节 / at 形如 YYYY-MM-DD /',
  '        tree 是 7-40 位小写 hex / Fact 行必须在最后一个纯 trailer 块内（git 抽得到）',
  '',
  'exit: 0 = 通过或 warn 档有违规；1 = --strict 且有违规；2 = 用法或 git 错误',
].join('\n')

let JSON_OUT = false

function fatal(msg) {
  if (JSON_OUT) process.stdout.write(JSON.stringify({ schema: 1, ok: false, error: msg }) + '\n')
  else process.stderr.write('check-commit-facts: ' + msg + '\n')
  process.exit(2)
}

function git(repo, args) {
  try {
    return execFileSync('git', ['-C', repo, ...args], { encoding: 'utf8', maxBuffer: 256 * 1024 * 1024, stdio: ['ignore', 'pipe', 'pipe'] })
  } catch (e) {
    const stderr = e && e.stderr ? String(e.stderr).trim() : ''
    fatal('git ' + args[0] + ': ' + (stderr || (e && e.message) || 'git 调用失败'))
  }
  return ''
}

function isText(v) {
  return typeof v === 'string' && v.trim() !== ''
}

function isCount(v) {
  return typeof v === 'number' && Number.isInteger(v) && v >= 0
}

function countGitTrailers(text) {
  try {
    const out = execFileSync('git', ['interpret-trailers', '--parse'], {
      encoding: 'utf8',
      input: text,
      maxBuffer: 32 * 1024 * 1024,
    })
    return out.split('\n').filter((l) => /^Fact:/.test(l)).length
  } catch (e) {
    return null
  }
}

function validateMessage(entry) {
  const lines = entry.text.split(/\r?\n/)
  const found = []
  lines.forEach((line, idx) => {
    if (/^Fact:/.test(line)) found.push({ idx: idx, line: line })
  })

  const violations = []
  const warnings = []
  const add = (code, lineNo, message) => violations.push({ code: code, line: lineNo, message: message })

  found.forEach((item, n) => {
    const lineNo = item.idx + 1
    const raw = item.line
    const bytes = Buffer.byteLength(raw, 'utf8')
    if (bytes > MAX_BYTES) {
      add('line-too-long', lineNo, 'Fact 行 ' + bytes + ' 字节 > ' + MAX_BYTES + '（长读数写进正文的 Evidence: 段，trailer 只放引用）')
    }
    const value = raw.slice(raw.indexOf(':') + 1).trim()
    let json = null
    try {
      json = JSON.parse(value)
    } catch (e) {
      add('json-parse', lineNo, 'Fact #' + (n + 1) + ' JSON 解析失败: ' + String((e && e.message) || e))
      return
    }
    if (json === null || typeof json !== 'object' || Array.isArray(json)) {
      add('json-shape', lineNo, 'Fact #' + (n + 1) + ' 顶层必须是 JSON 对象')
      return
    }
    if (json.v !== 1) {
      add('v-invalid', lineNo, 'Fact #' + (n + 1) + ' v=' + JSON.stringify(json.v) + '（必须等于数字 1）')
    }
    if (!KINDS.includes(json.kind)) {
      add('kind-invalid', lineNo, 'Fact #' + (n + 1) + ' kind=' + JSON.stringify(json.kind) + ' 不在枚举内: ' + KINDS.join('|'))
    }
    if (!VERDICTS.includes(json.verdict)) {
      add('verdict-invalid', lineNo, 'Fact #' + (n + 1) + ' verdict=' + JSON.stringify(json.verdict) + ' 不在枚举内: ' + VERDICTS.join('|'))
    }
    for (const f of ['id', 'tree', 'at']) {
      if (!isText(json[f])) add('missing-field', lineNo, 'Fact #' + (n + 1) + ' 缺必填字段 ' + f)
    }
    if (json.kind !== 'decision' && !isText(json.cmd)) {
      add('missing-cmd', lineNo, 'Fact #' + (n + 1) + ' kind=' + JSON.stringify(json.kind) + ' 时 cmd 必填（只有 kind=decision 可以为空）')
    }
    if (isText(json.at) && !/^\d{4}-\d{2}-\d{2}$/.test(json.at)) {
      add('at-format', lineNo, 'Fact #' + (n + 1) + ' at=' + JSON.stringify(json.at) + ' 必须形如 YYYY-MM-DD')
    } else if (isText(json.at)) {
      const d = new Date(json.at + 'T00:00:00Z')
      if (Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== json.at) {
        add('at-format', lineNo, 'Fact #' + (n + 1) + ' at=' + JSON.stringify(json.at) + ' 不是合法日期')
      }
    }
    if (isText(json.tree) && !/^[0-9a-f]{7,40}$/.test(json.tree)) {
      add('tree-format', lineNo, 'Fact #' + (n + 1) + ' tree=' + JSON.stringify(json.tree) + ' 必须是 7-40 位小写 hex 短 sha')
    }
    if (json.items !== undefined) {
      const it = json.items
      if (it === null || typeof it !== 'object' || Array.isArray(it)) {
        add('items-invalid', lineNo, 'Fact #' + (n + 1) + ' items 必须是对象 {total,pass,fail}')
      } else {
        for (const k of ['total', 'pass', 'fail']) {
          if (!isCount(it[k])) add('items-invalid', lineNo, 'Fact #' + (n + 1) + ' items.' + k + ' 必须是非负整数')
        }
      }
    }
    if (json.unverified !== undefined) {
      if (!Array.isArray(json.unverified) || json.unverified.some((x) => typeof x !== 'string' || x.trim() === '')) {
        add('field-type', lineNo, 'Fact #' + (n + 1) + ' unverified 必须是非空字符串数组')
      }
    }
    if (json.ref !== undefined && !isText(json.ref)) {
      add('field-type', lineNo, 'Fact #' + (n + 1) + ' ref 必须是非空字符串')
    }
    if (json.note !== undefined && typeof json.note !== 'string') {
      add('field-type', lineNo, 'Fact #' + (n + 1) + ' note 必须是字符串')
    }
    for (const k of Object.keys(json)) {
      if (!FIELDS.includes(k)) warnings.push({ code: 'unknown-field', line: lineNo, message: 'Fact #' + (n + 1) + ' 含 schema v1 之外的字段 ' + k })
    }
  })

  if (found.length > 0) {
    const parsed = countGitTrailers(entry.text)
    if (parsed === null) {
      warnings.push({ code: 'trailer-oracle-unavailable', line: 0, message: 'git interpret-trailers 不可用，跳过「Fact 是否在 trailer 块内」检查' })
    } else if (parsed < found.length) {
      add(
        'fact-outside-trailer-block',
        0,
        'git 只抽出 ' + parsed + '/' + found.length + ' 条 Fact：Fact 块必须是提交信息最后一个段落（第一段是标题，不算 trailer；Evidence: 等正文要放在 Fact 块之前；Fact 行之间不能有空行）',
      )
    }
  }

  return { factLines: found.length, violations: violations, warnings: warnings }
}

function buildEntries(args) {
  const entries = []
  for (const f of args.files) {
    let text = ''
    try {
      text = readFileSync(f, 'utf8')
    } catch (e) {
      fatal('读不到 --file ' + f + ': ' + String((e && e.message) || e))
    }
    entries.push({ label: 'file:' + f, sha: null, text: text })
  }
  for (const rev of args.commits) {
    const sha = git(args.repo, ['rev-parse', '--verify', rev + '^{commit}']).trim()
    const text = git(args.repo, ['log', '-1', '--no-color', '--format=%B', rev])
    entries.push({ label: 'commit:' + sha.slice(0, 7), sha: sha, text: text })
  }
  for (const range of args.ranges) {
    const text = git(args.repo, ['log', '--no-color', '--format=' + RS + '%H' + FS + '%B', range])
    for (const chunk of text.split(RS)) {
      if (!chunk) continue
      const cut = chunk.indexOf(FS)
      if (cut < 0) continue
      const sha = chunk.slice(0, cut).trim()
      entries.push({ label: 'commit:' + sha.slice(0, 7), sha: sha, text: chunk.slice(cut + 1) })
    }
  }
  return entries
}

function parseArgs(argv) {
  const out = { files: [], commits: [], ranges: [], repo: process.cwd(), strict: false, json: false, help: false }
  let i = 0
  const value = (name) => {
    const v = argv[i + 1]
    if (v === undefined) fatal('选项 ' + name + ' 缺参数')
    return v
  }
  while (i < argv.length) {
    const a = argv[i]
    if (a === '--json') { out.json = true; i += 1; continue }
    if (a === '-h' || a === '--help') { out.help = true; i += 1; continue }
    if (a === '--strict') { out.strict = true; i += 1; continue }
    if (a === '-C' || a === '--repo') { out.repo = value(a); i += 2; continue }
    if (a === '--file') { out.files.push(value(a)); i += 2; continue }
    if (a === '--commit') { out.commits.push(value(a)); i += 2; continue }
    if (a === '--range') { out.ranges.push(value(a)); i += 2; continue }
    if (a === '--') { i = argv.length; continue }
    if (a.startsWith('-')) fatal('未知选项: ' + a + '\n' + USAGE)
    fatal('多余的参数: ' + a + '（提交用 --commit / --range，消息文件用 --file）')
  }
  return out
}

function main() {
  const args = parseArgs(process.argv.slice(2))
  JSON_OUT = args.json
  if (args.help) { process.stdout.write(USAGE + '\n'); return }
  if (!args.files.length && !args.commits.length && !args.ranges.length) {
    fatal('至少给一个入参: --file <msgfile> | --commit <sha> | --range <rev>')
  }
  const entries = buildEntries(args)
  const results = entries.map((e) => {
    const r = validateMessage(e)
    return { label: e.label, sha: e.sha, factLines: r.factLines, violations: r.violations, warnings: r.warnings }
  })
  const summary = {
    inputs: results.length,
    factLines: results.reduce((s, r) => s + r.factLines, 0),
    violations: results.reduce((s, r) => s + r.violations.length, 0),
    warnings: results.reduce((s, r) => s + r.warnings.length, 0),
    inputsWithoutFacts: results.filter((r) => r.factLines === 0).length,
    strict: args.strict,
  }
  const exitCode = summary.violations > 0 ? (args.strict ? 1 : 0) : 0

  if (args.json) {
    process.stdout.write(JSON.stringify({
      schema: 1,
      ok: summary.violations === 0,
      strict: args.strict,
      inputs: results,
      summary: Object.assign({}, summary, { exitCode: exitCode }),
    }, null, 2) + '\n')
    process.exit(exitCode)
  }

  console.log('check-commit-facts: ' + results.length + ' input(s), strict=' + args.strict)
  for (const r of results) {
    const head = '[' + r.label + '] ' + r.factLines + ' fact line(s): ' +
      (r.violations.length === 0 ? 'OK' : r.violations.length + ' violation(s)')
    console.log(head)
    for (const v of r.violations) {
      console.log('  ' + (v.line > 0 ? 'L' + v.line + ' ' : '') + v.code + '  ' + v.message)
    }
    for (const w of r.warnings) {
      console.log('  ' + (w.line > 0 ? 'L' + w.line + ' ' : '') + 'warn/' + w.code + '  ' + w.message)
    }
  }
  const verdict = summary.violations === 0 ? 'OK' : (args.strict ? 'FAIL' : 'WARN')
  console.log('summary: inputs=' + summary.inputs + ' factLines=' + summary.factLines +
    ' violations=' + summary.violations + ' warnings=' + summary.warnings +
    ' -> ' + verdict + ' (exit ' + exitCode + ')')
  process.exit(exitCode)
}

main()
