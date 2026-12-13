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

// ---- stage 协议（A2-F3：js-host 系 runner case 的 apk2hap case 对接）----
// legacy：无 --stage 参数时走下方「copy+replace+spawn entry」原路径，行为逐字节不变。
// stage：plan.caseStages = [{ name, cmd, expectExit? }]，cmd 里的 'apk2hap' token 解析为
// APK2HAP_BIN → ~/.local/bin/apk2hap → PATH；stage 通过 = exit === expectExit（默认 0）。
const wantJson = args.includes('--json');
const stageIdx = args.indexOf('--stage');
if (stageIdx >= 0) {
  const stageName = args[stageIdx + 1] ?? 'all';
  const caseStages = plan.caseStages ?? [];
  if (caseStages.length === 0) { process.stderr.write('plan 缺 caseStages（--stage 协议需要）\n'); process.exit(2); }
  const selected = stageName === 'all' ? caseStages : caseStages.filter((s) => s.name === stageName);
  if (selected.length === 0) { process.stderr.write('未知 stage: ' + stageName + '\n'); process.exit(2); }
  const home = process.env.HOME ?? '';
  const apk2hapBin = process.env.APK2HAP_BIN ?? (home ? home + '/.local/bin/apk2hap' : 'apk2hap');
  const results = [];
  let pass = true;
  for (const s of selected) {
    const expectExit = typeof s.expectExit === 'number' ? s.expectExit : 0;
    const argv = s.cmd.map((t) => (t === 'apk2hap' ? apk2hapBin : t));
    const res = spawnSync(argv[0], argv.slice(1), { cwd: REPO_ROOT, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
    const ok = res.status === expectExit;
    results.push({ name: s.name, ok, exit: res.status, expectExit });
    if (!ok) pass = false;
    if (!wantJson) {
      process.stdout.write('stage ' + s.name + ': ' + (ok ? 'PASS' : 'FAIL') + ' (exit=' + res.status + ' expect=' + expectExit + ')\n');
      if (!ok) process.stdout.write(String(res.stdout || '').slice(0, 600) + '\n' + String(res.stderr || '').slice(0, 400) + '\n');
    }
  }
  if (wantJson) process.stdout.write(JSON.stringify({ pass, stages: results, counts: { pass: results.filter((r) => r.ok).length, fail: results.filter((r) => !r.ok).length, skip: 0 } }) + '\n');
  process.exit(pass ? 0 : 1);
}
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
