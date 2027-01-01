// cases/readaloud-http-tts-catalog/src/scenarios.ts —— stages[1]：9 场景重放（HttpTtsCatalogParser 目录解析）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

type Page = { text: string };
type Scenario = { scenario: string; pages: Page[] };

const ets = 'file://' + TREE + '/entry/src/main/ets';
const PARSER = (await import(ets + '/help/readaloud/speech/HttpTtsCatalogParser.ts')).HttpTtsCatalogParser;

function dump(d: any): string {
  const speakers = d.speakers.map((s: any) => s.speakerName + '|' + s.toneID + '|' + JSON.stringify(s.tags));
  const emotions = d.emotions.map((e: any) => e.emotionName + '|' + e.emotionTag);
  return 'S[' + speakers.join(',') + '] E[' + emotions.join(',') + '] empty=' + d.isEmpty;
}
function dumpList(list: any[]): string {
  return list.length + ':' + list.map((d: any) => dump(d)).join(' ; ');
}
function errText(e: any): string {
  return 'ERROR ' + (e instanceof Error ? e.message : String(e));
}
function thrown(fn: () => any): string {
  try { return 'RET ' + dump(fn()); } catch (e) { return errText(e); }
}

function main(): void {
  const out: Scenario[] = [];
  const push = (scenario: string, pages: string[]): void => {
    out.push({ scenario, pages: pages.map((text) => ({ text })) });
  };

  // 01 平铺 speakers + tags 过滤（非标量/空白丢弃，数字/布尔按 Gson asString 保留）
  {
    const src = JSON.stringify({
      speakersJson: JSON.stringify([
        { speakerName: '晓晓', toneID: 'zh-CN-XiaoxiaoNeural', tags: ['女声', '  ', 5, true, null, { a: 1 }, ['x']] },
        { speakerName: '云希', toneID: 'zh-CN-YunxiNeural' },
      ]),
    });
    push('01 平铺 speakers + tags 过滤', [dump(PARSER.parse(src))]);
  }

  // 02 分组 speakers 的拼接顺序（平铺在前、分组在后）+ 组内坏条目跳过
  {
    const src = JSON.stringify({
      speakersJson: JSON.stringify([
        { groupName: '女声', items: [
          { speakerName: '甲', toneID: 't1' },
          { speakerName: '乙', toneID: 't2' },
          'bad',
          { speakerName: '缺tone' },
        ] },
        { speakerName: '丙', toneID: 't3' },
        { speakerName: '丁', toneID: 't4', tags: ['x'] },
      ]),
    });
    push('02 分组 speakers 拼接顺序', [dump(PARSER.parse(src))]);
  }

  // 03 字段别名与空串回落（speakerName/name, toneID/toneId/tone_id, emotionName/name, emotionTag/tag/value）
  {
    const src = JSON.stringify({
      speakersJson: JSON.stringify([
        { name: 'AliasName', toneID: 'a1' },
        { speakerName: '   ', name: 'Fallback', toneId: 'a2' },
        { speakerName: 'ToneUnderscore', tone_id: 'a3' },
        { speakerName: 'BadFirstAlias', toneID: '', toneId: 'a4' },
        { name: 'OnlyName' },
        { toneID: 'OnlyTone' },
      ]),
      emotionsJson: JSON.stringify([
        { name: '开心', tag: 'happy' },
        { emotionName: '悲伤', value: 'sad' },
        { emotionName: '  ', name: '愤怒', emotionTag: 'angry' },
        { emotionName: '缺tag' },
      ]),
    });
    push('03 字段别名与空串回落', [dump(PARSER.parse(src))]);
  }

  // 04 去重（distinctBy toneID / emotionTag，保留首次出现）
  {
    const src = JSON.stringify({
      speakersJson: JSON.stringify([
        { speakerName: '平1', toneID: 'dup', tags: ['first'] },
        { speakerName: '平2', toneID: 'k2' },
        { items: [
          { speakerName: '分1', toneID: 'dup', tags: ['group'] },
          { speakerName: '分2', toneID: 'k2' },
          { speakerName: '分3', toneID: 'k3' },
        ] },
        { speakerName: '平3', toneID: 'k3' },
      ]),
      emotionsJson: JSON.stringify([
        { emotionName: 'E1', emotionTag: 'tag1' },
        { items: [
          { emotionName: 'E2', emotionTag: 'tag1' },
          { emotionName: 'E3', emotionTag: 'tag2' },
        ] },
        { emotionName: 'E4', emotionTag: 'tag2' },
      ]),
    });
    push('04 去重保留首次出现', [dump(PARSER.parse(src))]);
  }

  // 05 elements 单对象/非数组形态（单对象包一层；primitive 与空白目录字段当空）
  {
    const d1 = PARSER.parse(JSON.stringify({
      speakersJson: JSON.stringify({ speakerName: '单对象', toneID: 's1' }),
      emotionsJson: JSON.stringify({ emotionName: '单情绪', emotionTag: 'e1' }),
    }));
    const d2 = PARSER.parse(JSON.stringify({ speakersJson: '123', emotionsJson: 'true' }));
    const d3 = PARSER.parse(JSON.stringify({ speakersJson: '   ', emotionsJson: '[]' }));
    const d4 = PARSER.parse(JSON.stringify({ speakersJson: JSON.stringify({ groupName: 'g' }) }));
    push('05 elements 单对象与非数组形态', [dump(d1), dump(d2), dump(d3), dump(d4)]);
  }

  // 06 缺字段/非标量字段/坏 JSON 回退为空草稿
  {
    const inputs = [
      '{}',
      '{"speakersJson":"not json","emotionsJson":"{bad"}',
      '{"speakersJson":{"a":1},"emotionsJson":[1,2]}',
      '[]',
      'null',
      '"str"',
      '{bad',
      '',
    ];
    push('06 缺字段与非标量坏 JSON 回退', inputs.map((src) => thrown(() => PARSER.parse(src))));
  }

  // 07 parseList 数组：逐元素同序，非对象元素给空草稿
  {
    const arr = [
      { speakersJson: JSON.stringify([{ speakerName: 'A', toneID: 'tA' }]), emotionsJson: '[]' },
      'bad',
      123,
      null,
      { emotionsJson: JSON.stringify([{ emotionName: '喜', emotionTag: 'joy' }]) },
    ];
    push('07 parseList 数组同序与非对象元素', [dumpList(PARSER.parseList(JSON.stringify(arr)))]);
  }

  // 08 parseList 非数组退化（单对象/JSON null/primitive/坏 JSON）
  {
    const obj = JSON.stringify({ speakersJson: JSON.stringify([{ speakerName: 'O', toneID: 'o1' }]) });
    const pages = [
      'obj ' + dumpList(PARSER.parseList(obj)),
      'null ' + dumpList(PARSER.parseList('null')),
      'num ' + dumpList(PARSER.parseList('123')),
      'str ' + dumpList(PARSER.parseList('""')),
      'bad ' + dumpList(PARSER.parseList('not json')),
      'blank ' + dumpList(PARSER.parseList('')),
      'empty ' + dumpList(PARSER.parseList('[]')),
      'prims ' + dumpList(PARSER.parseList('[1,2]')),
    ];
    push('08 parseList 非数组退化与边界', pages);
  }

  // 09 源里 json `null` 与顶层对象缺目录字段
  {
    const d1 = PARSER.parse(JSON.stringify({ speakersJson: 'null', emotionsJson: 'null' }));
    const d2 = PARTS_SENTINEL_NULL(PARSER.parse(JSON.stringify({ speakersJson: JSON.stringify([
      { speakerName: 'X', toneID: 'x1', tags: [] },
      { speakerName: 'X2', toneID: 'x1', tags: ['dup'] },
    ]) })));
    push('09 null 字段与重复 speaker', [dump(d1), dump(d2)]);
  }

  const target = join(REPO, 'out', 'case', 'readaloud-http-tts-catalog', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'readaloud-http-tts-catalog'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, pages: out.reduce((n, s) => n + s.pages.length, 0), target }) + '\n');
}

function PARTS_SENTINEL_NULL(value: any): any { return value; }

main();
