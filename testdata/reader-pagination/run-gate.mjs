#!/usr/bin/env node
/**
 * 门禁：漂移检查 -> 重放 -> 与 golden 逐页比对 -> 打印 N/N。
 * 退出码：0 全绿；1 有页不一致；2 夹具/环境问题（signature、镜像缺失等）。
 */
import { spawnSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

const dir = import.meta.dirname;
function run(cmd, args, capture = true) {
  const r = spawnSync(cmd, args, { cwd: dir, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
  const out = (r.stdout ?? '') + '';
  const err = (r.stderr ?? '') + '';
  if (r.status !== 0) {
    if (capture) console.error(out.trim());
    console.error(err.trim());
    process.exit(r.status === 1 ? 1 : 2);
  }
  return out;
}

console.log('[1/3] 漂移检查（ts/ vs 生产 feature/reader/core）');
// 必须走 run()：裸 spawnSync 只取 .stdout、不判 .status，会把 check-drift 的
// rc=1 与走 stderr 的 DRIFT FAIL 吞掉，门禁假绿（#421）。run() 非零即退出（1=红 / 2=夹具），
// 并把 check-drift 的 stderr 打到 stderr。
console.log(run(process.execPath, ['check-drift.mjs']).trim());

console.log('[2/3] 重放 16 个场景');
const actual = run(process.execPath, ['replay.ts']);
writeFileSync(join(dir, 'actual.json'), actual);

console.log('[3/3] 与 golden 比对');
const report = JSON.parse(run(process.execPath, ['compare.mjs', 'golden.json', 'actual.json']));
const goldenPages = JSON.parse(readFileSync(join(dir, 'golden.json'), 'utf8'))
  .reduce((n, s) => n + s.pageCount, 0);
const failed = report.totalPages - report.samePages;
console.log('READER-PAGINATION golden=' + goldenPages + ' pages=' + report.totalPages +
  ' pass=' + report.samePages + ' fail=' + failed +
  ' scenarios=' + report.sameScenarios + '/' + report.totalScenarios +
  ' fidelity=' + report.pageFidelityPct + '%');
if (failed > 0) {
  for (const d of report.details) {
    if (d.samePages !== Math.max(d.expectedPages, d.actualPages) || !d.pageCountMatch) {
      console.log('  FAIL ' + d.scenario + ' expectedPages=' + d.expectedPages +
        ' actualPages=' + d.actualPages + ' samePages=' + d.samePages);
      for (const f of d.firstDiffs ?? []) {
        console.log('    page ' + f.page + ' expected=' + JSON.stringify(f.expected) + ' actual=' + JSON.stringify(f.actual));
      }
    }
  }
  process.exit(1);
}
console.log('GREEN');
