#!/usr/bin/env node
// cases/_shared/runner.mjs —— case 私有 run.mjs 的 shared 收敛引擎（no-dup 批次 6，Refs #115）。
// 用法：node cases/_shared/runner.mjs --case <id> [--golden]；plan = cases/<id>/replay-plan.json。
// 语义与各 case 原 run.mjs 成功路径逐字节等价（stdout 一致）；失败路径 stderr 截断统一为 900。
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, isAbsolute, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const args = process.argv.slice(2);
const ci = args.indexOf('--case');
const caseId = ci >= 0 ? args[ci + 1] : undefined;
if (!caseId) { process.stderr.write('用法: node cases/_shared/runner.mjs --case <id>\n'); process.exit(2); }
const CASES_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const REPO_ROOT = resolve(CASES_ROOT, '..');
const planPath = join(CASES_ROOT, caseId, 'replay-plan.json');
if (!existsSync(planPath)) { process.stderr.write('plan 缺失: ' + planPath + '\n'); process.exit(1); }
const plan = JSON.parse(readFileSync(planPath, 'utf8'));
const OUT = join(REPO_ROOT, plan.out);
for (const f of plan.files) {
  const src = isAbsolute(f.src) ? f.src : join(REPO_ROOT, f.src);
  if (!existsSync(src)) { process.stderr.write('产品文件缺失: ' + src + '\n'); process.exit(1); }
}
rmSync(OUT, { recursive: true, force: true });
mkdirSync(OUT, { recursive: true });
for (const f of plan.files) {
  let text = readFileSync(join(REPO_ROOT, f.src), 'utf8');
  for (const [from, to] of f.replaces ?? []) text = text.replace(from, to);
  writeFileSync(join(OUT, f.out), text);
}
for (const c of plan.extraCopies ?? []) cpSync(join(REPO_ROOT, c.src), join(OUT, c.out));
const child = spawnSync(process.execPath, [...(plan.nodeArgs ?? []), join(OUT, plan.entry)], { cwd: REPO_ROOT, encoding: 'utf8' });
if (child.status !== 0) {
  process.stderr.write('replay 失败: ' + String(child.stderr || '').slice(0, 900) + '\n');
  process.exit(1);
}
process.stdout.write(String(child.stdout || '').trim() + '\n');
