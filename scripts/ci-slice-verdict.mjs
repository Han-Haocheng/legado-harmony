#!/usr/bin/env node
// ci-slice-verdict.mjs —— 读 gate 的单 case 报告，按 fail-closed 判据给出 OK/BAD 一行。
// 用法：node scripts/ci-slice-verdict.mjs <report.json>
// 输出：OK ran=<n> pass=<n> fail=<n> skip=<n> steps=<n> bad=[] passFlag=true
import { readFileSync } from 'node:fs'

const file = process.argv[2]
let j
try {
  j = JSON.parse(readFileSync(file, 'utf8'))
} catch {
  console.log('NO_REPORT')
  process.exit(0)
}

const c = j.counts || {}
const fail = c.fail || 0
const skip = c.skip || 0
const ran = c.ran || 0
// 报告有两种记录形状：case 记录用 steps[]，旧版用 stages[]；两种都聚合，任何非 PASS 都算红。
const recs = j.cases || []
const steps = recs.flatMap((x) => x.steps || x.stages || [])
const bad = steps.filter((s) => s.status !== 'PASS').map((s) => s.status + '(' + (s.step || s.name) + ')')
const recOk = recs.every((x) => x.pass !== false && x.status !== 'FAIL')
const ok = j.pass === true && fail === 0 && skip === 0 && ran >= 1 && recOk && bad.length === 0
console.log(
  (ok ? 'OK' : 'BAD') +
    ' ran=' + ran +
    ' pass=' + (c.pass || 0) +
    ' fail=' + fail +
    ' skip=' + skip +
    ' steps=' + steps.length +
    ' bad=' + JSON.stringify(bad) +
    ' passFlag=' + j.pass,
)
