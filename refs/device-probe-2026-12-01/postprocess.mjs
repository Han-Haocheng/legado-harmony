#!/usr/bin/env node
/**
 * postprocess.mjs —— 把 DeviceSelfCheck 的 DSC 日志压成 A–H 判定表
 *
 * 用法：node .tmp-work/device-probe/postprocess.mjs [dsc.log]
 *      缺省读 .tmp-work/device-probe/dsc.log；也接受 stdin（-）。
 *
 * 口径：结论只由日志里的读数决定；读数不足以决定时一律判「无法判定」，不猜。
 *   真      —— 探针显式给出与假设一致的读数
 *   假      —— 探针显式给出与假设冲突的读数
 *   无法判定 —— 探针抛异常 / 缺行 / 读数只够记录不够判定
 *   缺该条  —— 日志里根本没有该 ID（构建不含该代码、或自检中途崩了）
 */

import fs from 'node:fs';

const path = process.argv[2] || '.tmp-work/device-probe/dsc.log';
let raw = '';
if (path === '-') {
  raw = fs.readFileSync(0, 'utf8');
} else {
  if (!fs.existsSync(path)) {
    console.error('找不到日志: ' + path);
    process.exit(2);
  }
  raw = fs.readFileSync(path, 'utf8');
}

// 行内可能带 hilog 前缀（"12-01 00:08:54.399 27971 27971 I A00000/DSC: DSC|A|..."），统一裁到 DSC| 起点
const dsc = [];
for (const line of raw.split('\n')) {
  const i = line.indexOf('DSC|');
  if (i >= 0) dsc.push(line.slice(i).trim());
}

const byId = new Map();
for (const l of dsc) {
  const id = l.split('|')[1] || '?';
  if (!byId.has(id)) byId.set(id, []);
  byId.get(id).push(l);
}

const has = (id) => byId.has(id);
const linesOf = (id) => byId.get(id) || [];
const find = (id, needle) => linesOf(id).find((l) => l.includes(needle)) || '';
const findV = (id) => find(id, '|VERDICT|');
const exceptionOf = (id) => linesOf(id).find((l) => l.includes('|EXCEPTION|')) || '';
const after = (line, needle) => {
  const i = line.indexOf(needle);
  return i < 0 ? '' : line.slice(i + needle.length);
};
const grab = (line, re) => {
  const m = line.match(re);
  return m ? m[1] : '';
};
// 免正则取值：取 key 之后到下一个空格之前的片段
const val = (line, key) => {
  const i = line.indexOf(key);
  if (i < 0) return '';
  return line.slice(i + key.length).split(' ')[0];
};

function missing(id) {
  return { verdict: '缺该条', key: '日志里没有该 ID 的 ' + id + ' 行' };
}
function exceptionVerdict(id) {
  const e = exceptionOf(id);
  return { verdict: '无法判定', key: '探针抛异常: ' + after(e, '|EXCEPTION|') };
}

function judgeA() {
  if (!has('A')) return missing('A');
  const v = findV('A');
  const bytes = find('A', 'before=');
  const key = bytes
    ? 'before=' + val(bytes, 'before=') + ' afterAsync=' + val(bytes, 'afterAsync=') +
      ' afterSync=' + val(bytes, 'afterSync=')
    : '';
  if (!v) return exceptionOf('A') ? exceptionVerdict('A') : { verdict: '无法判定', key: '没有 A 的 VERDICT 行' };
  if (v.includes('true:drawColor')) return { verdict: '真', key: key || v };
  if (v.includes('false:')) return { verdict: '假', key: (key + ' ' + after(v, '|VERDICT|')).trim() };
  return { verdict: '无法判定', key: after(v, '|VERDICT|') };
}

function judgeA2() {
  if (!has('A2')) return missing('A2');
  const v = findV('A2');
  if (!v) return exceptionOf('A2') ? exceptionVerdict('A2') : { verdict: '无法判定', key: '没有 A2 的 VERDICT 行' };
  const px = find('A2', 'in(');
  const key = px ? 'in=' + grab(px, /in\([^)]*\)=([0-9a-f-]+)/) + ' out=' + grab(px, /out\([^)]*\)=([0-9a-f-]+)/) : '';
  if (v.includes('true:矩形区域正确')) return { verdict: '真', key: key || v };
  if (v.includes('false')) return { verdict: '假', key: (key + ' ' + after(v, '|VERDICT|')).trim() };
  return { verdict: '无法判定', key: after(v, '|VERDICT|') };
}

function judgeB() {
  if (!has('B')) return missing('B');
  const v = findV('B');
  if (!v) return exceptionOf('B') ? exceptionVerdict('B') : { verdict: '无法判定', key: '没有 B 的 VERDICT 行' };
  const geo = find('B', 'rowBytes=');
  const diff = find('B', 'readBackDiff=');
  const key = [
    geo ? 'rowBytes=' + grab(geo, /rowBytes=(\d+)/) + ' w*4=' + grab(geo, /w\*4=(\d+)/) +
      ' pixelBytes=' + grab(geo, /pixelBytes=(\d+)/) : '',
    diff ? 'readDiff=' + grab(diff, /readBackDiff=(\d+)/) + ' writeDiff=' + grab(diff, /writeBackDiff=(\d+)/) : ''
  ].filter(Boolean).join(' ');
  if (v.includes('roundtrip=true')) return { verdict: '真', key: key + ' ' + after(v, '|VERDICT|') };
  if (v.includes('roundtrip=false')) return { verdict: '假', key: key + ' ' + after(v, '|VERDICT|') };
  return { verdict: '无法判定', key: after(v, '|VERDICT|') };
}

function judgeB2() {
  if (!has('B2')) return missing('B2');
  const l = linesOf('B2')[0];
  const rb = Number(grab(l, /rowBytes=(\d+)/));
  const pb = Number(grab(l, /pixelBytes=(\d+)/));
  if (!rb || !pb) return { verdict: '无法判定', key: l };
  const ok = rb === 4 && pb === 8;
  return { verdict: ok ? '真' : '假', key: 'w=1 rowBytes=' + rb + ' pixelBytes=' + pb + '（期望 4 / 8）' };
}

function judgeC() {
  if (!has('C')) return missing('C');
  const r = find('C', 'RGBA_8888 write=');
  const b = find('C', 'BGRA_8888 write=');
  const cap = find('C', 'capabilityFromPixelMap');
  const v = findV('C');
  const key = [
    'RGBA读回=' + (grab(r, /read=([0-9a-f-]+)/) || 'NA'),
    'BGRA读回=' + (grab(b, /read=([0-9a-f-]+)/) || 'NA'),
    '能力层ARGB=' + (grab(cap, /ARGB=(0x[0-9a-f]+)/) || 'NA')
  ].join(' ');
  if (v.includes('rgba内存序=R,G,B,A')) return { verdict: '真', key: key + '（与能力层假设一致）' };
  if (v) return { verdict: '假', key: key + ' ' + after(v, '|VERDICT|') };
  return exceptionOf('C') ? exceptionVerdict('C') : { verdict: '无法判定', key: key };
}

function judgeD() {
  if (!has('D')) return missing('D');
  const v = findV('D');
  const raw1 = find('D', 'create ARGB_8888 ok') || find('D', 'create ARGB_8888 EXCEPTION');
  const conv = find('D', 'rgba-red -> ARGB_8888') || find('D', 'convert ARGB_8888 EXCEPTION');
  const key = [
    raw1 ? '直建:' + after(raw1, '|D|') : '',
    conv ? '转换:' + after(conv, '|D|') : ''
  ].filter(Boolean).join('  ');
  if (!v) return { verdict: '无法判定', key: key || '没有 D 的 VERDICT 行' };
  const body = after(v, '|VERDICT|');
  if (body.includes('A在首字节')) return { verdict: '真', key: key };
  if (body.includes('与RGBA同序')) return { verdict: '假', key: key + ' → 拒绝过严' };
  return { verdict: '无法判定', key: key + ' → ' + body };
}

function judgeE() {
  if (!has('E')) return missing('E');
  const v = findV('E');
  if (!v) return exceptionOf('E') ? exceptionVerdict('E') : { verdict: '无法判定', key: '没有 E 的 VERDICT 行' };
  const mono = v.includes('jpegQualityMonotonic=true');
  const lossless = v.includes('pngLossless=true');
  const unjudged = v.includes('pngLossless=unjudged');
  const sizes = find('E', 'jpeg92=');
  const key = sizes
    ? 'jpeg92=' + grab(sizes, /jpeg92=(\d+)/) + ' jpeg80=' + grab(sizes, /jpeg80=(\d+)/) +
      ' jpeg65=' + grab(sizes, /jpeg65=(\d+)/) + ' png=' + grab(find('E', 'png='), /png=(\d+)/) +
      ' pngDiff=' + (grab(find('E', 'pngDecode diff='), /diff=(-?\d+)/) || 'NA')
    : '';
  if (mono && lossless) return { verdict: '真', key };
  if (!mono) return { verdict: '假', key: key + '（质量单调性不成立）' };
  if (unjudged) return { verdict: '无法判定', key: key + '（PNG 解码没跑成）' };
  return { verdict: '假', key: key + '（PNG 非无损）' };
}

function judgeF() {
  if (!has('F')) return missing('F');
  const v = findV('F');
  if (!v) return exceptionOf('F') ? exceptionVerdict('F') : { verdict: '无法判定', key: '没有 F 的 VERDICT 行' };
  const diff = find('F', 'diff LOWvsNONE=');
  const sample = find('F', 'sample(1,1)');
  const key = [
    diff ? 'LOWvsNONE=' + grab(diff, /LOWvsNONE=(\d+)/) + ' LOWvsMEDIUM=' + grab(diff, /LOWvsMEDIUM=(\d+)/) +
      ' LOWvsHIGH=' + grab(diff, /LOWvsHIGH=(\d+)/) : '',
    sample ? 'sample=' + after(sample, '|F|') : ''
  ].filter(Boolean).join(' ');
  if (v.includes('LOWneqHIGH=true')) return { verdict: '真', key: key + ' ' + after(v, '|VERDICT|') };
  if (v.includes('LOWneqHIGH=false')) return { verdict: '假', key: key + '（LOW 与 HIGH 输出完全相同）' };
  return { verdict: '无法判定', key };
}

function judgeG() {
  if (!has('G')) return missing('G');
  const rows = linesOf('G').filter((l) => l.includes('|G|size='));
  if (rows.length === 0) return { verdict: '无法判定', key: '没有 G 的读数行' };
  // 读数只能记录，能否与 MangaTextMeasurer 对齐需要参照实现对照，脚本不代判
  return {
    verdict: '无法判定',
    key: rows.length + ' 行读数已取（如 ' + after(rows[0], '|G|') + '），对齐需与 MangaDrawingFontMeasurer 同参对照'
  };
}

function judgeH() {
  if (!has('H')) return missing('H');
  const v = findV('H');
  const ctrl = find('H', 'block-ctrl');
  const rot = find('H', 'block-rot90');
  const key = [
    ctrl ? 'ctrl:' + after(ctrl, 'block-ctrl ') : '',
    rot ? 'rot90:' + after(rot, 'block-rot90 ') : ''
  ].filter(Boolean).join(' | ');
  if (!v) return exceptionOf('H') ? exceptionVerdict('H') : { verdict: '无法判定', key: key || '没有 H 的 VERDICT 行' };
  const body = after(v, '|VERDICT|');
  if (body.includes('顺时针')) return { verdict: '真', key: key + ' → ' + body };
  if (body.includes('逆时针')) return { verdict: '真', key: key + ' → ' + body };
  return { verdict: '无法判定', key: key + ' → ' + body };
}

const judges = [
  ['A', 'A  drawing.Canvas(PixelMap) 写入是否立即落到 PixelMap', judgeA],
  ['A2', 'A2 局部矩形区域是否正确', judgeA2],
  ['B', 'B  PixelMap ↔ buffer 往返（含 stride / pixelBytes 口径）', judgeB],
  ['B2', 'B2 窄图 rowBytes 量纲（w=1）', judgeB2],
  ['C', 'C  RGBA_8888 / BGRA_8888 实际字节序 + 能力层对照', judgeC],
  ['D', 'D  ARGB_8888 字节序（能力层拒绝是否正确）', judgeD],
  ['E', 'E  packToData：JPEG 质量单调 / PNG 无损', judgeE],
  ['F', 'F  PixelMap.scale + AntiAliasingLevel 档位是否生效', judgeF],
  ['G', 'G  measureText / TextBlob.bounds / getMetrics 读数', judgeG],
  ['H', 'H  rotate(90,cx,cy) 视觉方向', judgeH]
];

const rows = judges.map(([id, title, fn]) => {
  let r;
  try {
    r = fn();
  } catch (e) {
    r = { verdict: '无法判定', key: '判定器异常: ' + (e && e.message ? e.message : String(e)) };
  }
  return { id, title, verdict: r.verdict, key: r.key, raw: linesOf(id).slice(0, 5) };
});

const begin = linesOf('BEGIN')[0] || '';
const end = linesOf('END')[0] || '';
const tally = { 真: 0, 假: 0, 无法判定: 0, 缺该条: 0 };
for (const r of rows) tally[r.verdict] = (tally[r.verdict] || 0) + 1;

const out = [];
out.push('=== DeviceSelfCheck 判定表 ===');
out.push('源: ' + path + ' | DSC 行: ' + dsc.length + ' | BEGIN: ' + (begin ? '有' : '无') + ' | END: ' + (end ? after(end, '|END|') : '无(自检可能中途崩了)'));
out.push('');
out.push('| 条 | 结论 | 关键读数 |');
out.push('|---|---|---|');
for (const r of rows) out.push('| ' + r.id + ' | ' + r.verdict + ' | ' + (r.key || '').replace(/\|/g, '/') + ' |');
out.push('');
out.push('汇总: 真 ' + (tally['真'] || 0) + ' / 假 ' + (tally['假'] || 0) + ' / 无法判定 ' + (tally['无法判定'] || 0) + ' / 缺该条 ' + (tally['缺该条'] || 0));
out.push('');
out.push('=== 逐条原始行（每条 ≤5 行）===');
for (const r of rows) {
  out.push('--- ' + r.title);
  if (r.raw.length === 0) out.push('  (无)');
  for (const l of r.raw) out.push('  ' + l);
}
console.log(out.join('\n'));
