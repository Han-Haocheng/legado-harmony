#!/usr/bin/env node
// 由 tools/html-entities.json（tools/ExportEntities.java 的产物）生成 ts/HtmlEntities.ts。
// 只做确定性序列化：ASCII 源码、\\uXXXX 转义、按实体名排序；不做任何手抄。
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const raw = JSON.parse(readFileSync(join(here, 'html-entities.json'), 'utf8'));
const jar = raw.commonsTextJar;
const jarHash = createHash('sha256').update(readFileSync(jar)).digest('hex');

function tsString(value) {
  let out = '"';
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    const ch = value[i];
    if (ch === '"') out += '\\"';
    else if (ch === '\\') out += '\\\\';
    else if (code === 0x0a) out += '\\n';
    else if (code === 0x0d) out += '\\r';
    else if (code === 0x09) out += '\\t';
    else if (code < 0x20 || code > 0x7e) out += '\\u' + code.toString(16).padStart(4, '0');
    else out += ch;
  }
  return out + '"';
}

function emitTable(name, source, rows, doc) {
  const lines = [];
  lines.push('/** ' + doc + ' */');
  lines.push('export const ' + name + ': ReadonlyArray<HtmlEntityEntry> = [');
  for (const [entity, text] of rows) {
    lines.push('  { entity: ' + tsString(entity) + ', text: ' + tsString(text) + ' },');
  }
  lines.push('];');
  return lines.join('\n');
}

const header = [
  '// 由 tools/gen-html-entities.mjs 从 commons-text 1.15.0 程序化生成，禁止手改。',
  '// 数据源：' + jar,
  '//         sha256 ' + jarHash,
  '// 导出方法：反射读取 StringEscapeUtils.UNESCAPE_HTML4 的 AggregateTranslator，',
  '//   实测装配顺序为 LookupTranslator(BASIC_UNESCAPE, 4 条) →',
  '//   LookupTranslator(ISO8859_1_UNESCAPE, 96 条) → LookupTranslator(HTML40_EXTENDED_UNESCAPE, 152 条) →',
  '//   NumericEntityUnescaper()（默认 semiColonRequired）。共 252 条命名实体，数值实体单独实现。',
  '// 注意：UNESCAPE_HTML4 不含 &apos;（APOS_UNESCAPE 是 ESCAPE_HTML4/XML 用的），与 commons-text 实测一致。',
  '',
  'export interface HtmlEntityEntry {',
  '  readonly entity: string;',
  '  readonly text: string;',
  '}',
  '',
].join('\n');

const parts = [header];
parts.push(emitTable('BASIC_UNESCAPE', 'EntityArrays.BASIC_UNESCAPE', raw.BASIC_UNESCAPE, 'UNESCAPE_HTML4 第 1 段（4 条）。'));
parts.push('');
parts.push(emitTable('ISO8859_1_UNESCAPE', 'EntityArrays.ISO8859_1_UNESCAPE', raw.ISO8859_1_UNESCAPE, 'UNESCAPE_HTML4 第 2 段（96 条）。'));
parts.push('');
parts.push(emitTable('HTML40_EXTENDED_UNESCAPE', 'EntityArrays.HTML40_EXTENDED_UNESCAPE', raw.HTML40_EXTENDED_UNESCAPE, 'UNESCAPE_HTML4 第 3 段（152 条）。'));
parts.push('');

const ts = join(here, '..', 'ts', 'HtmlEntities.ts');
writeFileSync(ts, parts.join('\n'), 'utf8');
const count = raw.BASIC_UNESCAPE.length + raw.ISO8859_1_UNESCAPE.length + raw.HTML40_EXTENDED_UNESCAPE.length;
console.log('HtmlEntities.ts: ' + count + ' named entities (basic ' + raw.BASIC_UNESCAPE.length + ', iso ' + raw.ISO8859_1_UNESCAPE.length + ', html40 ' + raw.HTML40_EXTENDED_UNESCAPE.length + '), jar sha256 ' + jarHash);
