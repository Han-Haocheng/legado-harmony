#!/usr/bin/env node
// scripts/sdk-sig.mjs — API 签名索引查询工具（CONTRIBUTING「API 签名索引纪律」配套，#183 治理批）。
//
// 用法：
//   node scripts/sdk-sig.mjs <符号名>                  查索引 + 翻本机 SDK d.ets：声明行、@since、文件:行
//   node scripts/sdk-sig.mjs <符号名> --update-index   同上，并把结论追加进 docs/facts/sdk-signature-index.md
//
// 纪律（详见 CONTRIBUTING.md）：先查索引 → 未命中翻 d.ets → 结论回写索引；「已查无」也要回写，防重复翻找。

import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const repoRoot = join(dirname(fileURLToPath(import.meta.url)), '..');
const INDEX = join(repoRoot, 'docs', 'facts', 'sdk-signature-index.md');
const SDK_ROOT = process.env.DEVECO_SDK_HOME || '/opt/deveco-sdk/HarmonySDK/26.0.1';
const SUBDIRS = ['hms/ets/api', 'hms/ets/kits', 'openharmony/ets/api', 'openharmony/ets/kits'];

const symbol = process.argv[2] ?? '';
const update = process.argv.includes('--update-index');
if (!symbol || symbol.startsWith('-')) {
  console.error('用法: node scripts/sdk-sig.mjs <符号名> [--update-index]');
  process.exit(2);
}
const esc = symbol.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const roots = SUBDIRS.map((d) => join(SDK_ROOT, d)).filter((p) => existsSync(p));
if (roots.length === 0) {
  console.error(`sdk-sig: SDK 目录不存在：${SDK_ROOT}（可用 DEVECO_SDK_HOME 指向 HarmonySDK/<版本>）`);
  process.exit(2);
}

// 1) 索引先行（最快真源；命中照样翻 d.ets 核对当前位置，索引可能过期）。
if (existsSync(INDEX)) {
  const hits = readFileSync(INDEX, 'utf8').split('\n').filter((l) => l.includes(symbol));
  if (hits.length > 0) {
    console.log(`[index] ${INDEX}`);
    for (const l of hits) console.log(`  ${l.trim()}`);
  }
}

// 2) d.ets 翻找：声明行 + 命中行向上最近的 @since。
const grepRe = `(class|interface|enum|struct|type|function|const|export)\\s+${esc}\\b|${esc}\\s*\\(|${esc}\\s*[=:]`;
const report = [];
for (const root of roots) {
  let out = '';
  try {
    out = execFileSync('grep', ['-rnE', grepRe, '--include=*.d.ets', root], { encoding: 'utf8' });
  } catch { continue; } // grep exit 1 = 无命中
  for (const line of out.split('\n').filter(Boolean)) {
    const prefix = line.indexOf(':', root.length);
    const file = line.slice(0, prefix);
    const rest = line.slice(prefix + 1);
    const nl = rest.indexOf(':');
    const r = { file, lineno: Number(rest.slice(0, nl)), text: rest.slice(nl + 1).trim(), since: null };
    // @since：命中行向上最多 40 行找最近的 @since，撞到上一个声明头就停
    try {
      const lines = readFileSync(file, 'utf8').split('\n');
      for (let i = r.lineno - 2; i >= Math.max(0, r.lineno - 41); i--) {
        const m = (lines[i] ?? '').match(/@since\s+([0-9][0-9.()xX]*)/);
        if (m) { r.since = m[1]; break; }
        if (i < r.lineno - 2 && /^\s*(export\s+)?(declare\s+)?(abstract\s+)?(class|interface|enum|struct)\s/.test(lines[i] ?? '')) break;
      }
    } catch { /* 读不了就跳过 @since */ }
    report.push(r);
  }
}

const rel = (f) => (f.startsWith(SDK_ROOT) ? f.slice(SDK_ROOT.length + 1) : f);
if (report.length === 0) {
  console.log(`[sdk] ${symbol}：d.ets 无声明命中（存在 ${roots.length}/4 子目录）—— 按「无此 API」登记结论`);
} else {
  console.log(`[sdk] ${SDK_ROOT} 命中 ${report.length} 行：`);
  for (const r of report) {
    console.log(`  ${rel(r.file)}:${r.lineno}${r.since ? `（@since ${r.since}）` : ''} ${r.text.slice(0, 180)}`);
  }
}

// 3) --update-index：把结论追加进索引追加点之后（含「已查无」，防重复翻找）。
if (update) {
  if (!existsSync(INDEX)) {
    console.error(`sdk-sig: 索引不存在 ${INDEX}`);
    process.exit(2);
  }
  const lines = readFileSync(INDEX, 'utf8').split('\n');
  const anchor = lines.findIndex((l) => l.includes('<!-- sdk-sig append below -->'));
  if (anchor === -1) {
    console.error('sdk-sig: 索引缺追加点注释 <!-- sdk-sig append below -->');
    process.exit(2);
  }
  const today = new Date().toISOString().slice(0, 10);
  const row = report.length
    ? report.map((r) => `| \`${symbol}\` | d.ets 声明命中 | ${rel(r.file)}:${r.lineno} | ${r.since ?? '未见 @since'} | ${today} |`).join('\n')
    : `| \`${symbol}\` | 已查无（${roots.map((r) => rel(r)).join('、')}） | — | — | ${today} |`;
  lines.splice(anchor + 1, 0, row);
  writeFileSync(INDEX, lines.join('\n'));
  console.log(`[index] 已回写 ${INDEX}`);
}
