#!/usr/bin/env node
/**
 * _report.mjs —— 门禁脚本机读信封（唯一实现，只许从这里 import）
 *
 * 族：docs/facts/reuse-index.json 的 gateJsonEnvelope（canonical = 本文件，2026-12-15 #402 落地）。
 * 能力：机读输出 {pass, verdict} 与 exit code。
 *   - 固定字段：pass 布尔、verdict 结论词（默认 PASS/FAIL，调用方可给 DRIFT / NO_ITEMS / SKIP / RED 等）；
 *   - payload 原样透传：调用方的 scope / summary / findings 等字段一律不改名、不加壳。
 *
 * 为什么口径是「pass 字段 + verdict 字段同时出现」：本族此前用 /verdict/ + /JSON.stringify/ 的粗口径，
 * 把 6 个假阳算了进来（内部变量名 verdict / 脚本文件名撞词 / Fact 记录的 verdict 字段 / 族定义文本本身）。
 * 收紧后探测只认真正实现该信封的文件，见 check-no-dup.mjs 该族的 measure 与 reuse-index 的 detectNote。
 *
 * 用法：
 *   import { envelope, exitFor, emitJson } from './_report.mjs';
 *   const pass = findings.length === 0;
 *   const report = envelope(pass, pass ? 'PASS' : 'DRIFT', { summary: summary, findings: findings });
 *   if (args.json) { emitJson(report); process.exit(exitFor(pass)); }
 *
 * 退出码：本文件只给判定与序列化，不 terminate；exitFor(pass) = 0（通过）/ 1（判据不满足）。
 */
import { EXIT_FAIL, EXIT_OK } from './_cli.mjs';

/** 信封：固定 pass / verdict 两字段 + payload 原样透传。 */
export function envelope(pass, verdict, payload) {
  const head = {
    pass: pass === true,
    verdict: verdict || (pass === true ? 'PASS' : 'FAIL'),
  };
  return Object.assign(head, payload || {});
}

/** 结论 → 退出码（0 = 通过，1 = 判据不满足）。 */
export function exitFor(pass) {
  return pass === true ? EXIT_OK : EXIT_FAIL;
}

/** 序列化到 stdout：全仓唯一一处 JSON.stringify 出口。 */
export function emitJson(report, opts) {
  const pretty = !opts || opts.pretty !== false;
  process.stdout.write(JSON.stringify(report, null, pretty ? 2 : 0) + '\n');
}
