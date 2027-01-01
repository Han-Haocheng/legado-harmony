#!/usr/bin/env node
// cases/txt-toc-rule-selector/src/scenarios.ts —— stages[1]
// 8 场景重放（产品 .ets 的 .ts 副本，经 prepare.mjs 落到 .tmp/tree）。
// 页文本格式与 src/Main.kt（golden harness）逐字节一致；判据与证据边界见 README.md。
import { createHash } from 'node:crypto';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
const ETS = TREE + '/entry/src/main/ets';

type Page = { text: string };
type Scenario = { scenario: string; pages: Page[] };

/** 与 src/Main.kt 的 esc 逐字节同义（JSON 字符串字面量：转义 \ " \n \r \t 与 <0x20 控制字符） */
function esc(s: string | null): string {
  if (s === null) return 'null';
  let out = '"';
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c === 92) out += '\\\\';
    else if (c === 34) out += '\\"';
    else if (c === 10) out += '\\n';
    else if (c === 13) out += '\\r';
    else if (c === 9) out += '\\t';
    else if (c < 32) out += '\\u' + c.toString(16).padStart(4, '0');
    else out += s.charAt(i);
  }
  return out + '"';
}

function sha256(s: string): string {
  return createHash('sha256').update(s, 'utf8').digest('hex');
}

const RULE_CH = '^第[零一二三四五六七八九十百千万0-9]+[章节回卷集部篇].*$';
const RULE_LOOSE = '^第.章.*$';
const RULE_INVALID = '第[';
const RULE_EMPTY = '';

async function main(): Promise<void> {
  const SEL: any = await import('file://' + ETS + '/model/localBook/TxtTocRuleSelector.ts');
  const TT: any = await import('file://' + ETS + '/data/entities/TxtTocRule.ts');
  const U: any = await import('file://' + ETS + '/service/localBook/Utils.ts');
  const DD: any = await import('file://' + ETS + '/help/DefaultData.ts');
  const TR: any = await import('file://' + ETS + '/data/entities/rule/TocRule.ts');

  const out: Scenario[] = [];

  const rule = (name: string, serial: number, pattern: string): any =>
    new TT.TxtTocRule(serial, name, pattern, '', null, serial, true);
  const chapterSample = (n: number): string => {
    let s = '';
    for (let i = 1; i <= n; i++) {
      s += '第' + i + '章 标题' + i + '\n';
      s += '正'.repeat(1500) + '\n';
    }
    return s;
  };
  const gapSample = (k: number): string => 'X' + 'a'.repeat(k) + 'X';
  const selPage = (best: any, invalid: string[]): string =>
    'sel|best=' + (best === null ? 'null' : best.name) +
    '|serial=' + (best === null ? -1 : best.serialNumber) +
    '|invalid=' + invalid.join(',');

  const ch1 = rule('ch1', 1, RULE_CH);
  const ch2 = rule('ch2', 2, RULE_CH);
  const loose1 = rule('loose1', 1, RULE_LOOSE);
  const loose2 = rule('loose2', 2, RULE_LOOSE);
  const invalid1 = rule('invalid1', 1, RULE_INVALID);
  const invalid2 = rule('invalid2', 2, RULE_INVALID);
  const empty1 = rule('empty1', 1, RULE_EMPTY);

  const sample3 = chapterSample(3);

  // s01 同分低序号胜
  const bestA = SEL.selectTxtTocRule([ch1, loose2], sample3);
  const bestB = SEL.selectTxtTocRule([loose1, ch2], sample3);
  out.push({
    scenario: 's01_same_score_low_serial_wins',
    pages: [{ text: selPage(bestA, []) }, { text: selPage(bestB, []) }],
  });

  // s02 无效正则跳过
  const invalidSeen: string[] = [];
  const bestC = SEL.selectTxtTocRule([invalid1, ch2], sample3, undefined, (r: any) => invalidSeen.push(r.name));
  const invalidOnly: string[] = [];
  const bestD = SEL.selectTxtTocRule([invalid1, invalid2], sample3, undefined, (r: any) => invalidOnly.push(r.name));
  out.push({
    scenario: 's02_invalid_pattern_skipped',
    pages: [{ text: selPage(bestC, invalidSeen) }, { text: selPage(bestD, invalidOnly) }],
  });

  // s03 minGap 边界
  const patternX = new U.KRegex('X', 'm');
  out.push({
    scenario: 's03_min_gap_boundary',
    pages: [
      { text: 'gap|k=5|minGap=5|num=' + SEL.countChapterLikeMatches(patternX, gapSample(5), 5) },
      { text: 'gap|k=6|minGap=5|num=' + SEL.countChapterLikeMatches(patternX, gapSample(6), 5) },
      { text: 'gap|k=5|minGap=4|num=' + SEL.countChapterLikeMatches(patternX, gapSample(5), 4) },
    ],
  });

  // s04 空正则
  const patternEmpty = new U.KRegex('', 'm');
  const numEmpty = SEL.countChapterLikeMatches(patternEmpty, sample3);
  const bestOnly = SEL.selectTxtTocRule([empty1], sample3);
  const bestPair = SEL.selectTxtTocRule([empty1, ch2], sample3);
  out.push({
    scenario: 's04_empty_pattern',
    pages: [
      { text: 'empty|num=' + numEmpty + '|best=' + (bestOnly === null ? 'null' : bestOnly.name) +
          '|serial=' + (bestOnly === null ? -1 : bestOnly.serialNumber) },
      { text: 'empty|num=' + numEmpty + '|best=' + (bestPair === null ? 'null' : bestPair.name) +
          '|serial=' + (bestPair === null ? -1 : bestPair.serialNumber) },
    ],
  });

  // s05 内置 27 条（产品 DefaultData.txtTocRules() 与上游资产逐条对拍）
  const rules: any[] = DD.DefaultData.txtTocRules();
  const rulePages: Page[] = rules.map((r: any, i: number) => ({
    text: 'toc|i=' + i + '|id=' + r.id + '|name=' + esc(r.name) +
      '|chSha=' + sha256(r.chapterRule) + '|serial=' + r.serialNumber + '|enable=' + r.enable,
  }));
  rulePages.push({
    text: 'toc|count=' + rules.length +
      '|namesSha=' + sha256(rules.map((r: any) => r.name).join('\n')) +
      '|chsSha=' + sha256(rules.map((r: any) => r.chapterRule).join('\n')),
  });
  out.push({ scenario: 's05_default_toc_rules_27', pages: rulePages });

  // s06 / s07 / s08 TocRule.parse 三景（TocRule 已拆到 data/entities/rule/TocRule.ets）
  const parsePage = (toc: any): string => {
    if (toc === null || toc === undefined) return 'parse|null';
    const values = [toc.preUpdateJs, toc.chapterList, toc.chapterName, toc.chapterUrl, toc.formatJs,
      toc.isVolume, toc.isVip, toc.isPay, toc.updateTime, toc.nextTocUrl];
    let nonNull = 0;
    for (const v of values) if (v !== null && v !== undefined) nonNull++;
    return 'parse|nonNull=' + nonNull +
      '|preUpdateJs=' + esc(toc.preUpdateJs ?? null) +
      '|chapterList=' + esc(toc.chapterList ?? null) +
      '|chapterName=' + esc(toc.chapterName ?? null) +
      '|chapterUrl=' + esc(toc.chapterUrl ?? null) +
      '|formatJs=' + esc(toc.formatJs ?? null) +
      '|isVolume=' + esc(toc.isVolume ?? null) +
      '|isVip=' + esc(toc.isVip ?? null) +
      '|isPay=' + esc(toc.isPay ?? null) +
      '|updateTime=' + esc(toc.updateTime ?? null) +
      '|nextTocUrl=' + esc(toc.nextTocUrl ?? null);
  };
  const objectText = '{"chapterName":"c1","chapterUrl":"u1","nextTocUrl":"n1"}';
  const primitiveInner = '{"chapterName":"c2","isVip":"vip"}';
  out.push({
    scenario: 's06_parse_object',
    pages: [{ text: parsePage(TR.TocRule.parse(objectText)) }],
  });
  out.push({
    scenario: 's07_parse_primitive',
    pages: [{ text: parsePage(TR.TocRule.parse(JSON.stringify(primitiveInner))) }],
  });
  out.push({
    scenario: 's08_parse_null',
    pages: [{ text: parsePage(TR.TocRule.parse(null)) }, { text: parsePage(TR.TocRule.parse('null')) }],
  });

  const target = join(REPO, 'out', 'case', 'txt-toc-rule-selector', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'txt-toc-rule-selector'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
