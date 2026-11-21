#!/usr/bin/env node
// WIP(暂停): 61 契约已生成到 .refs/ui-contracts/ 且字段数校验 61/61 通过；隔离探针发现枚举常量表(Record 字面量)与上游 object 常量解析两处 ArkTS 报错 / 下一步：enum 常量表改 class+static readonly、修 upstreamObjectConsts，再重跑隔离探针并与基线 diff
/**
 * check-ui-contract.mjs — 逐契约比对「上游 data class 字段数 = 生成物字段数」。
 *
 * 为了能真正独立校验，这里不用 analyze-ui-contract 的 tokenizer，改用最小正则扫描：
 *   上游：data class 主构造参数个数 / sealed interface 各子类型参数个数 / enum 成员个数
 *   生成物：export class 字段行 / export interface 字段行（减掉判别字段 kind）/ *Map 常量表条目
 *
 * 用法：node harmony/scripts/ui/check-ui-contract.mjs [--root <repo>] [--out <dir>] [--json] [--verbose]
 * 退出码：0 = 全部对齐；1 = 有差异；2 = 用法/前置缺失。
 */
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative, resolve, sep } from 'node:path';

const ROOT_DEFAULT = process.cwd();

function walk(dir, filter, out) {
  const acc = out || [];
  if (!existsSync(dir)) return acc;
  for (const name of readdirSync(dir)) {
    const abs = join(dir, name);
    let st;
    try { st = statSync(abs); } catch { continue; }
    if (st.isDirectory()) walk(abs, filter, acc);
    else if (filter(abs)) acc.push(abs);
  }
  return acc;
}

function posix(p) { return p.split(sep).join('/'); }

function matchParen(text, start) {
  let depth = 0, inStr = false;
  for (let i = start; i < text.length; i++) {
    const c = text[i];
    if (c === '"' && text[i - 1] !== '\\') inStr = !inStr;
    if (inStr) continue;
    if (c === '(') depth++;
    else if (c === ')') { depth--; if (depth === 0) return i; }
  }
  return -1;
}

function matchBrace(text, start) {
  let depth = 0, inStr = false;
  for (let i = start; i < text.length; i++) {
    const c = text[i];
    if (c === '"' && text[i - 1] !== '\\') inStr = !inStr;
    if (inStr) continue;
    if (c === '(' || c === '[') { /* 括号内可能含括号 */ }
    if (c === '{') depth++;
    else if (c === '}') { depth--; if (depth === 0) return i; }
  }
  return -1;
}

function splitTop(text) {
  const out = [];
  let depth = 0, start = 0, inStr = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === '"' && text[i - 1] !== '\\') { inStr = !inStr; continue; }
    if (inStr) continue;
    if (c === '(' || c === '[' || c === '{' || c === '<') depth++;
    else if (c === ')' || c === ']' || c === '}' || c === '>') { if (depth > 0) depth--; }
    else if (c === ',' && depth === 0) { out.push(text.slice(start, i)); start = i + 1; }
  }
  out.push(text.slice(start));
  return out;
}

/** 括号深度图（忽略字符串与注释） */
function depthMap(src) {
  const d = new Int32Array(src.length + 2);
  let depth = 0, inStr = false, inLine = false, inBlock = false;
  for (let i = 0; i < src.length; i++) {
    d[i] = depth;
    const c = src[i], n = src[i + 1];
    if (inLine) { if (c === '\n') inLine = false; continue; }
    if (inBlock) { if (c === '*' && n === '/') { inBlock = false; i++; } continue; }
    if (inStr) { if (c === '\\') i++; else if (c === '"') inStr = false; continue; }
    if (c === '"') { inStr = true; continue; }
    if (c === '/' && n === '/') { inLine = true; continue; }
    if (c === '/' && n === '*') { inBlock = true; i++; continue; }
    if (c === '{' || c === '(' || c === '[') depth++;
    else if (c === '}' || c === ')' || c === ']') depth--;
  }
  d[src.length] = depth;
  return d;
}

function paramNames(text) {
  const names = [];
  for (const s of splitTop(text)) {
    const t = s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\n/g, ' ').trim();
    if (!t) continue;
    const m = /(?:^|[\s(])(?:val|var)\s+([A-Za-z_$][\w$]*)\s*:/.exec(t);
    if (m) names.push(m[1]);
  }
  return names;
}

function countParams(text) {
  return paramNames(text).length;
}

function stripComments(text) {
  return text
    .replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, ' '))
    .replace(/\/\/[^\n]*/g, (m) => ' '.repeat(m.length));
}

/** 上游声明模型：只认文件顶层（braceDepth === 0）的声明 */
function upstreamModel(root) {
  const uiDir = join(root, 'app/src/main/java/io/legado/app/ui');
  const files = walk(uiDir, (p) => p.endsWith('Contract.kt')).sort();
  const out = [];
  for (const abs of files) {
    const rel = posix(relative(root, abs));
    const src = readFileSync(abs, 'utf8');
    const depth = depthMap(src);
    const plain = stripComments(src);
    const decls = [];
    const re = /^[ \t]*(?:(?:public|internal|private|abstract|open|data|sealed|enum|value|annotation)\s+)*(class|interface|object)\s+([A-Za-z_$][\w$]*)/gm;
    let m;
    while ((m = re.exec(src)) !== null) {
      const kw = m[1], name = m[2];
      const stopHead = (() => {
        let k = m.index;
        while (k < src.length && src[k] !== '{' && src[k] !== '(') k++;
        return Math.min(k, m.index + 160);
      })();
      const head = src.slice(m.index, stopHead);
      if (depth[m.index] !== 0) continue;            // 嵌套声明（sealed 成员）单独处理
      const isEnum = /\benum\s+class\b/.test(head);
      const isSealed = /\bsealed\s+interface\b/.test(head) || (kw === 'interface' && /\bsealed\b/.test(head));
      let i = m.index + m[0].length;
      while (i < src.length && /\s/.test(plain[i])) i++;
      if (plain[i] === '<') {
        let d = 0, j = i;
        for (; j < plain.length; j++) {
          if (plain[j] === '<') d++;
          else if (plain[j] === '>') { d--; if (d === 0) break; }
        }
        i = j + 1;
        while (i < src.length && /\s/.test(plain[i])) i++;
      }
      if (isEnum) {
        const b = plain.indexOf('{', i);
        const e = b < 0 ? -1 : matchBrace(plain, b);
        const body = b < 0 || e < 0 ? '' : stripComments(src.slice(b + 1, e));
        let n = 0;
        for (const seg of splitTop(body)) {
          const t = seg.trim();
          if (!t || t === ';') continue;
          if (/^[A-Za-z_$][\w$]*/.test(t)) n++;
        }
        decls.push({ kind: 'enum', name, entries: n });
        continue;
      }
      let params = null;
      if (plain[i] === '(') {
        const close = matchParen(plain, i);
        params = countParams(src.slice(i + 1, close));
        i = close + 1;
      }
      if (isSealed || kw === 'interface') {
        const b = plain.indexOf('{', i);
        const e = b < 0 ? -1 : matchBrace(plain, b);
        const body = b < 0 || e < 0 ? '' : plain.slice(b + 1, e);
        const bodyDepth = depthMap(body);
        const absProps = [];
        const pre = /[ \t]*(?:abstract\s+)?(?:override\s+)?val\s+([A-Za-z_$][\w$]*)\s*:/g;
        let p2;
        while ((p2 = pre.exec(body)) !== null) {
          if (bodyDepth[p2.index] === 0) absProps.push(p2[1]);
        }
        const cases = [];
        const cre = /[ \t]*(?:@\w+[^\n]*\n[ \t]*)*(?:data\s+)?(class|object)\s+([A-Za-z_$][\w$]*)/g;
        let c;
        while ((c = cre.exec(body)) !== null) {
          if (bodyDepth[c.index] !== 0) continue;
          const ckw = c[1], cname = c[2];
          let j = c.index + c[0].length;
          while (j < body.length && /\s/.test(body[j])) j++;
          if (ckw === 'class' && body[j] === '(') {
            const close = matchParen(body, j);
            const names = paramNames(body.slice(j + 1, close));
            cases.push({ name: cname, names, fields: names.length, kind: 'class' });
          } else {
            cases.push({ name: cname, names: [], fields: 0, kind: 'object' });
          }
        }
        decls.push({ kind: 'sealed', name, cases, absProps });
        continue;
      }
      decls.push({ kind: kw === 'object' ? 'object' : 'class', name, fields: params === null ? 0 : params });
    }
    out.push({ rel, abs, decls });
  }
  return out;
}

/** 生成物：字段行 / 判别字段 / 常量表 */
function generatedModel(outRoot, relEts) {
  const abs = join(outRoot, relEts);
  if (!existsSync(abs)) return null;
  const src = readFileSync(abs, 'utf8');
  const classes = new Map();
  const interfaces = new Map();
  const enums = new Map();
  let m;
  const cre = /export class ([A-Za-z_$][\w$]*)[^\n{]*\{/g;
  while ((m = cre.exec(src)) !== null) {
    const b = src.indexOf('{', m.index);
    const e = matchBrace(src, b);
    const body = src.slice(b + 1, e);
    const fields = (body.match(/^[ \t]{2}[A-Za-z_$][\w$]*\??\s*:/gm) || []).length;
    classes.set(m[1], fields);
  }
  const ire = /export interface ([A-Za-z_$][\w$]*)[^\n{]*\{/g;
  while ((m = ire.exec(src)) !== null) {
    const b = src.indexOf('{', m.index);
    const e = matchBrace(src, b);
    const body = src.slice(b + 1, e);
    const all = (body.match(/^[ \t]{2}[A-Za-z_$][\w$]*\??\s*:/gm) || []).length;
    const kind = (body.match(/^[ \t]{2}kind\s*:/gm) || []).length;
    interfaces.set(m[1], { fields: all - kind, hasKind: kind === 1 });
  }
  const ere = /export const ([A-Za-z_$][\w$]*)Map: Record<string, [A-Za-z_$][\w$]*> = \{/g;
  while ((m = ere.exec(src)) !== null) {
    const b = src.indexOf('{', m.index);
    const e = matchBrace(src, b);
    const body = src.slice(b + 1, e);
    enums.set(m[1], (body.match(/^[ \t]{2}[A-Za-z_$][\w$]*\s*:/gm) || []).length);
  }
  return { classes, interfaces, enums, src };
}

function targetRel(contractRel) {
  const marker = 'io/legado/app/';
  const idx = contractRel.indexOf(marker);
  const tail = idx >= 0 ? contractRel.slice(idx + marker.length) : contractRel;
  return tail.replace(/\.kt$/, '.ets');
}

function parseArgs(argv) {
  const a = { root: ROOT_DEFAULT, out: '.refs/ui-contracts', json: false, verbose: false };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--root') a.root = argv[++i];
    else if (argv[i] === '--out') a.out = argv[++i];
    else if (argv[i] === '--json') a.json = true;
    else if (argv[i] === '--verbose') a.verbose = true;
  }
  return a;
}

export function runCheck(opts) {
  const root = resolve(opts.root || ROOT_DEFAULT);
  const outRoot = resolve(root, opts.out || '.refs/ui-contracts');
  const upstream = upstreamModel(root);
  const rows = [];
  const problems = [];
  let comparedFiles = 0, missingFiles = 0, checks = 0;

  for (const uf of upstream) {
    const relEts = targetRel(uf.rel);
    const gen = generatedModel(outRoot, relEts);
    const row = { source: uf.rel, target: relEts, status: 'ok', diffs: [] };
    if (!gen) {
      row.status = 'missing';
      missingFiles++;
      row.diffs.push('生成物缺失: ' + relEts);
      rows.push(row);
      problems.push(row);
      continue;
    }
    comparedFiles++;
    for (const d of uf.decls) {
      if (d.kind === 'class') {
        checks++;
        const got = gen.classes.get(d.name);
        if (got === undefined) {
          // 上游 class 未生成（可能是 object/其它形态）
          row.diffs.push(d.name + ': 生成物无对应 class（上游字段 ' + d.fields + '）');
          continue;
        }
        if (got !== d.fields) row.diffs.push(d.name + ': 上游 ' + d.fields + ' 字段，生成物 ' + got);
      } else if (d.kind === 'sealed') {
        for (const c of d.cases || []) {
          const iface = d.name + c.name;
          checks++;
          const got = gen.interfaces.get(iface);
          if (!got) { row.diffs.push(iface + ': 生成物无对应 interface'); continue; }
          const missingInherited = (d.absProps || []).filter((p) => !(c.names || []).includes(p));
          const expect = c.fields + (c.kind === 'class' ? missingInherited.length : 0);
          if (got.fields !== expect) row.diffs.push(iface + ': 上游 ' + c.fields + ' 参数 + ' + (c.kind === 'class' ? missingInherited.length : 0) + ' 继承属性 = ' + expect + '，生成物 ' + got.fields);
          if (!got.hasKind) row.diffs.push(iface + ': 缺 kind 判别字段');
        }
      } else if (d.kind === 'enum') {
        checks++;
        const got = gen.enums.get(d.name);
        if (got === undefined) { row.diffs.push(d.name + ': 生成物无 ' + d.name + 'Map 常量表'); continue; }
        if (got !== d.entries) row.diffs.push(d.name + ': 上游 ' + d.entries + ' 成员，生成物 ' + got);
      }
    }
    if (row.diffs.length) { row.status = 'mismatch'; problems.push(row); }
    rows.push(row);
  }

  return { root, outRoot, rows, problems, comparedFiles, missingFiles, checks, total: upstream.length };
}

const USAGE = 'node harmony/scripts/ui/check-ui-contract.mjs [--root <repo>] [--out <dir>] [--json] [--verbose]';
const isMain = (() => { try { return (process.argv[1] || '').endsWith('check-ui-contract.mjs'); } catch { return false; } })();

if (isMain) {
  const opts = parseArgs(process.argv.slice(2));
  if (process.argv.includes('-h') || process.argv.includes('--help')) { console.log(USAGE); process.exit(0); }
  const r = runCheck(opts);
  if (opts.json) { console.log(JSON.stringify(r, null, 2)); process.exit(r.problems.length ? 1 : 0); }
  for (const p of r.problems) {
    console.log('[' + p.status + '] ' + p.target);
    for (const d of p.diffs.slice(0, opts.verbose ? 999 : 6)) console.log('    ' + d);
    if (!opts.verbose && p.diffs.length > 6) console.log('    … 还有 ' + (p.diffs.length - 6) + ' 条');
  }
  const okFiles = r.comparedFiles - r.problems.filter((p) => p.status === 'mismatch').length;
  console.log('');
  console.log('契约文件: ' + r.total + '，已比对: ' + r.comparedFiles + '，缺失: ' + r.missingFiles);
  console.log('检查项（class/接口 case/enum）: ' + r.checks);
  console.log('对齐: ' + okFiles + '/' + r.comparedFiles + ' 契约完全一致，差异契约: ' + r.problems.filter((p) => p.status === 'mismatch').length);
  process.exit(r.problems.length ? 1 : 0);
}
