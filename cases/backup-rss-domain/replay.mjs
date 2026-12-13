#!/usr/bin/env node
/**
 * cases/backup-rss-domain/run.mjs —— replay 阶段：真实被测函数体 Node 执行（PIPELINE 硬性规则 8）。
 * 从 Restore.ets 抽 RestoreDataParser.rssSources() 函数体，剥类型标注后跑 fixture，
 * 输出 actual.json（out/backup-rss-domain/）。被测物缺失时 exit 1（fail-closed）。
 */
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const RESTORE_ETS = join(REPO, 'entry/src/main/ets/help/storage/Restore.ets');
const SIG = 'static rssSources(text: string): RssSource[] {';
const text = readFileSync(RESTORE_ETS, 'utf8');
const begin = text.indexOf(SIG);
if (begin < 0) { process.stderr.write('FAIL Restore.ets 里找不到 ' + SIG + '\n'); process.exit(1); }
const bodyStart = begin + SIG.length;
const end = text.indexOf('\n  }', bodyStart);
if (end < 0) { process.stderr.write('FAIL 函数体未闭合\n'); process.exit(1); }
// 重放前纯文本剥除 const raw/list 两处类型标注与 as 断言，逻辑零改动（ETS 语义重放口径）
const body = text.slice(bodyStart, end)
  .replace(/const (raw|list): RssSource\[\] =/g, 'const $1 =')
  .replace(/ as RssSource\[\]/g, '');
const make = new Function('RssSource', 'return function rssSources(text) {' + body + '\n  };');
const fn = make(function RssSourceStub() {});
const fixture = [
  { sourceUrl: 'https://r1.example/feed', sourceName: '源一', sourceGroup: '科技', enabled: false },
  { sourceUrl: 'https://r2.example/feed' },
  { sourceUrl: 'https://r3.example/feed', sourceGroup: null, sortUrl: null },
  { sourceName: '无URL的行' },
  null,
];
let actual = null;
try { actual = fn(JSON.stringify(fixture.filter((x) => x !== null))); }
catch (err) { process.stderr.write('FAIL 执行被测函数体抛错：' + err.message + '\n'); process.exit(1); }
const outDir = join(REPO, 'out', 'backup-rss-domain');
mkdirSync(outDir, { recursive: true });
const payload = JSON.stringify({ rows: actual }, null, 2) + '\n';
// stdout 只输出 JSON：门禁 stage 的 stdoutFile 会把 stdout 原样落成 actual.json（不得混入人类可读行）
writeFileSync(join(outDir, 'actual.json'), payload);
process.stdout.write(payload);
