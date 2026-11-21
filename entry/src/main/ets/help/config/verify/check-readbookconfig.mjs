#!/usr/bin/env node
/**
 * 阅读排版配置默认值 / copy 覆盖检查（help/config/ReadBookConfig.ets）。
 *
 * 上游是 help/config/ReadBookConfig.kt 里的 data class Config（109 个构造参数）。
 * 鸿蒙端的 ReadBookConfig 是同构类（多出主题/字体模式等鸿蒙侧字段），本脚本检查：
 *
 *   1. 上游每个构造参数在我们这里有同名字段；
 *   2. 同名字段的默认值与上游逐项一致（这是最容易漂移的地方）；
 *   3. copyOf()（上游 copy()）覆盖全部字段，normalize()（JSON 载入）覆盖全部字段；
 *   4. 列出鸿蒙侧独有字段（信息项，不算失败）。
 *
 * 用法：node harmony/entry/src/main/ets/help/config/verify/check-readbookconfig.mjs
 * 退出码：0 全绿；1 有差异。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ETS = path.resolve(HERE, '../../..');
const REPO = path.resolve(ETS, '../../../../..');
const UPSTREAM = path.join(REPO, 'app/src/main/java/io/legado/app/help/config/ReadBookConfig.kt');
const OURS = path.join(ETS, 'help/config/ReadBookConfig.ets');
const TIP_TYPES = path.join(REPO, 'app/src/main/java/io/legado/app/constant/ReadTipType.kt');

const norm = (s) => s.replace(/\s+/g, ' ').trim();

/* ---- ReadTipType 常量表 ---- */
const tipTypes = {};
for (const m of fs.readFileSync(TIP_TYPES, 'utf8').matchAll(/const val\s+(\w+)\s*=\s*(\d+)/g)) {
  tipTypes['ReadTipType.' + m[1]] = Number(m[2]);
}

/* ---- 解析上游 data class Config(...) ---- */
const upstreamSrc = fs.readFileSync(UPSTREAM, 'utf8');
const startToken = 'data class Config(';
const start = upstreamSrc.indexOf(startToken);
if (start < 0) {
  console.error('上游找不到 data class Config(');
  process.exit(2);
}
let depth = 0;
let close = -1;
for (let i = start + startToken.length - 1; i < upstreamSrc.length; i++) {
  const c = upstreamSrc.charAt(i);
  if (c === '(') depth++;
  else if (c === ')') {
    depth--;
    if (depth === 0) { close = i; break; }
  }
}
const body = upstreamSrc.slice(start + startToken.length, close);
const upstreamParams = [];
for (const rawLine of body.split('\n')) {
  const line = rawLine.trim();
  if (!line.startsWith('val ') && !/^(private |public |internal )?val /.test(line)) continue;
  const m = line.match(/^(?:(?:private|public|internal)\s+)?val\s+(\w+)\s*:\s*([^=]+?)\s*=\s*(.+)$/);
  if (!m) continue;
  let defaultValue = m[3];
  const commentIndex = defaultValue.indexOf('//');
  if (commentIndex >= 0) {
    defaultValue = defaultValue.slice(0, commentIndex);
  }
  defaultValue = defaultValue.replace(/,\s*$/, '').trim();
  upstreamParams.push({ name: m[1], kotlinType: norm(m[2]), defaultText: defaultValue });
}

/** Kotlin 默认值 -> JS 值 */
function kotlinValue(text) {
  const t = text.trim();
  if (t.startsWith('"') && t.endsWith('"')) return t.slice(1, -1);
  if (t === 'true') return true;
  if (t === 'false') return false;
  if (t === 'null') return null;
  if (t === 'arrayListOf()') return [];
  if (t in tipTypes) return tipTypes[t];
  const num = t.match(/^(-?\d+(?:\.\d+)?)f?$/);
  if (num) return Number(num[1]);
  if (t.startsWith('UUID.randomUUID()')) return '<uuid>';
  const color = t.match(/^(0x[0-9A-Fa-f]+)\.toInt\(\)$/);
  if (color) {
    const n = BigInt(color[1]);
    return n > 0x7FFFFFFFn ? Number(n - 0x100000000n) : Number(n);
  }
  return '<unparsed:' + t + '>';
}

/* ---- 解析我们的字段 ---- */
const ourSrcFull = fs.readFileSync(OURS, 'utf8');
// 只扫 ReadBookConfig 类本体（同文件里还有 ReadHighlightRule，字段同为两空格缩进）
const classStart = ourSrcFull.indexOf('export class ReadBookConfig');
if (classStart < 0) {
  console.error('ReadBookConfig.ets 里找不到 export class ReadBookConfig');
  process.exit(2);
}
const ourSrc = ourSrcFull.slice(classStart);
const ourFields = [];
for (const rawLine of ourSrc.split('\n')) {
  if (!rawLine.startsWith('  ') || rawLine.startsWith('   ')) continue;
  const m = rawLine.match(/^ {2}(\w+)\s*:\s*[^=]+?=\s*(.+);$/);
  if (!m) continue;
  ourFields.push({ name: m[1], defaultText: m[2].trim() });
}
const ourFieldMap = {};
for (const f of ourFields) ourFieldMap[f.name] = f;

/** ArkTS 字面量 -> JS 值 */
function arktsValue(text) {
  const t = text.trim();
  if (t.startsWith("'") && t.endsWith("'")) return t.slice(1, -1);
  if (t === 'true') return true;
  if (t === 'false') return false;
  if (t === 'null') return null;
  if (t === '[]') return [];
  if (t in tipTypes) return tipTypes[t];
  if (/^-?\d+(\.\d+)?$/.test(t)) return Number(t);
  return '<unparsed:' + t + '>';
}

const problems = [];
let checked = 0;
for (const param of upstreamParams) {
  checked++;
  const ours = ourFieldMap[param.name];
  if (!ours) {
    problems.push(param.name + ': 我们的 ReadBookConfig 缺该字段（上游默认 '
      + JSON.stringify(kotlinValue(param.defaultText)) + '）');
    continue;
  }
  const expected = kotlinValue(param.defaultText);
  const actual = arktsValue(ours.defaultText);
  if (expected === '<uuid>') continue; // 上游 id 用随机 UUID，鸿蒙端用固定空串（见文件内注释）
  if (JSON.stringify(expected) !== JSON.stringify(actual)) {
    problems.push(param.name + ': 默认值 上游=' + JSON.stringify(expected)
      + ' 我们=' + JSON.stringify(actual));
  }
}

/* ---- copyOf / normalize 覆盖 ---- */
const copyBody = ourSrc.slice(ourSrc.indexOf('static copyOf(other: ReadBookConfig)'),
  ourSrc.indexOf('static normalize('));
const normalizeBody = ourSrc.slice(ourSrc.indexOf('static normalize('));
const copyCovered = new Set([...copyBody.matchAll(/(?:copy|config)\.(\w+) = other\.(\w+)/g)]
  .filter((m) => m[1] === m[2]).map((m) => m[1]));
const normalizeCovered = new Set([...normalizeBody.matchAll(/(?:config|c)\.(\w+)\s*=/g)].map((m) => m[1]));
for (const field of ourFields) {
  if (!copyCovered.has(field.name)) problems.push(field.name + ': copyOf() 没有拷贝该字段（上游 copy() 会保留）');
  if (!normalizeCovered.has(field.name)) problems.push(field.name + ': normalize() 没有装载该字段（旧 JSON 会丢值）');
}

const upstreamNames = new Set(upstreamParams.map((p) => p.name));
const extras = ourFields.filter((f) => !upstreamNames.has(f.name)).map((f) => f.name);

if (problems.length === 0) {
  console.log('ReadBookConfig 检查通过：上游 ' + checked + ' 个构造参数全部存在且默认值一致；'
    + 'copyOf/normalize 覆盖 ' + ourFields.length + ' 个字段；鸿蒙侧独有字段 ' + extras.length + ' 个。');
  if (extras.length) console.log('鸿蒙侧独有字段：' + extras.join(', '));
  process.exit(0);
}
console.log('ReadBookConfig 检查发现 ' + problems.length + ' 处差异：');
for (const problem of problems) console.log('  - ' + problem);
process.exit(1);
