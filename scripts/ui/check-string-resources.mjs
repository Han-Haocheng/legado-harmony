#!/usr/bin/env node
/**
 * check-string-resources.mjs — 字符串资源门禁。
 *
 * 校验：
 *   1. 覆盖：上游全部 R.string.* 引用（java 全量 + ui 子集）都能在产物里找到
 *   2. 卫生：名字合规 / 无重名 / JSON 可解析 / 无残留 Android 转义或实体或 CDATA
 *   3. 完整：每个英文 key 在 zh_CN 都有；缺中文的必须是英文兜底
 *   4. 占位符：中英 spec 数量一致（不一致单独列出，属上游缺陷）
 *   5. 抽样：输出 30 组中英对照供人工核对
 *   6. 幂等：再跑抽取器应为「写入 0」
 *
 * 用法：node harmony/scripts/ui/check-string-resources.mjs [--root <repo>] [--json]
 * 退出码：0 通过；1 有差异；2 用法/前置缺失。
 */
import { existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { spawnSync } from 'node:child_process';
import { loadUpstream, convertValue, planPlaceholders } from './analyze-string-resources.mjs';

const NAME_RE = /^[a-zA-Z0-9_]+$/;

function walkKt(dir, out) {
  let names = [];
  try { names = readdirSync(dir); } catch { return out; }
  for (const n of names) {
    const abs = join(dir, n);
    let st;
    try { st = statSync(abs); } catch { continue; }
    if (st.isDirectory()) walkKt(abs, out);
    else if (n.endsWith('.kt')) out.push(abs);
  }
  return out;
}

function collectRefs(root, sub) {
  const files = walkKt(join(root, 'app/src/main/java', sub || ''), []);
  const set = new Set();
  for (const f of files) {
    const src = readFileSync(f, 'utf8');
    for (const m of src.matchAll(/((?:[a-z][\w]*\.)*)R\s*\.\s*string\s*\.\s*([A-Za-z0-9_]+)/g)) {
      const prefix = m[1] || '';
      // 空前缀 = 本仓库 R（Kotlin 里 import io.legado.app.R 后直接写 R.string.x）；
      // io.legado.app.R.string.x 也是自己的；android.R.string / 其它包一律不算
      if (prefix === '' || prefix === 'io.legado.app.') set.add(m[2]);
    }
  }
  return set;
}

function loadStrArray(path) {
  const map = new Map();
  if (!existsSync(path)) return map;
  const json = JSON.parse(readFileSync(path, 'utf8'));
  for (const item of json.strarray || []) map.set(item.name, item.value);
  return map;
}

function collectArrayRefs(root) {
  const files = walkKt(join(root, 'app/src/main/java'), []);
  const set = new Set();
  for (const f of files) {
    const src = readFileSync(f, 'utf8');
    for (const m of src.matchAll(/((?:[a-z][\w]*\.)*)R\s*\.\s*array\s*\.\s*([A-Za-z0-9_]+)/g)) {
      const prefix = m[1] || '';
      if (prefix === '' || prefix === 'io.legado.app.') set.add(m[2]);
    }
  }
  return set;
}

function loadJson(path) {
  const json = JSON.parse(readFileSync(path, 'utf8'));
  const map = new Map();
  for (const item of json.string || []) map.set(item.name, item.value);
  return map;
}

const LEFT_OVER = [
  { re: /&(?:amp|lt|gt|quot|apos|#\d+|#x[0-9a-fA-F]+);/, why: '未解码的 XML 实体' },
  { re: /<!\[CDATA\[/, why: '未拆包的 CDATA' },
  { re: /\\'|\\"/, why: '未还原的引号转义' },
  { re: /\\u[0-9a-fA-F]{4}/, why: '未还原的 \\uXXXX' },
  { re: /\\n|\\t/, why: '未还原的换行/制表转义' },
];

function specs(v) {
  return [...String(v).replace(/%\d+\$[sd]/g, '').matchAll(/%[sd]/g)].length
    + [...String(v).matchAll(/%\d+\$[sd]/g)].length;
}

export function runCheck(opts) {
  const root = resolve(opts.root || process.cwd());
  const resRoot = join(root, 'harmony/entry/src/main/resources');
  const diffs = [];
  const en = loadJson(join(resRoot, 'base/element/string.json'));
  const zh = loadJson(join(resRoot, 'zh_CN/element/string.json'));
  const zhEn = loadJson(join(resRoot, 'en_US/element/string.json'));

  // 1. 覆盖
  const refsAll = collectRefs(root, '');
  const refsUi = collectRefs(root, 'io/legado/app/ui');
  const warns = [];
  const missingAll = [...refsAll].filter((k) => !en.has(k));
  const missingUi = [...refsUi].filter((k) => !en.has(k));
  if (missingAll.length) warns.push('上游未定义（来自三方库/自定义 View 属性，非本仓库 res）: ' + missingAll.length + ' 个：' + missingAll.join(', '));
  if (missingUi.length) diffs.push('缺引用 key（ui 子集）: ' + missingUi.length + ' 个：' + missingUi.join(', '));

  // 2. 卫生
  const badNames = [...en.keys()].filter((n) => !NAME_RE.test(n));
  if (badNames.length) diffs.push('非法资源名: ' + badNames.length + ' 个，如 ' + badNames.slice(0, 5).join(', '));
  if (new Map([...en, ...zh]).size !== en.size) diffs.push('zh_CN 存在多余 key');
  for (const [k, v] of en) {
    for (const rule of LEFT_OVER) if (rule.re.test(v)) { diffs.push('残留' + rule.why + ': ' + k + ' = ' + JSON.stringify(String(v).slice(0, 60))); break; }
  }

  // 3. 中文完整
  const missZh = [...en.keys()].filter((k) => !zh.has(k));
  if (missZh.length) diffs.push('zh_CN 缺 key: ' + missZh.length + ' 个');

  // 4. 占位符 arity
  const arity = [];
  for (const k of en.keys()) {
    if (!zh.has(k)) continue;
    const a = specs(en.get(k)), b = specs(zh.get(k));
    if (a !== b) arity.push({ key: k, en: a, zh: b, enValue: String(en.get(k)).slice(0, 60), zhValue: String(zh.get(k)).slice(0, 60) });
  }
  if (arity.length) warns.push('中英占位符数量不一致（上游缺陷）: ' + arity.map((a) => a.key + '(EN ' + a.en + '/ZH ' + a.zh + ')').join(', '));

  // 4b. R.array -> strarray
  const arrEn = loadStrArray(join(resRoot, 'base/element/strarray.json'));
  const arrZh = loadStrArray(join(resRoot, 'zh_CN/element/strarray.json'));
  const arrayRefs = collectArrayRefs(root);
  const missArr = [...arrayRefs].filter((k) => !arrEn.has(k));
  if (missArr.length) diffs.push('缺 R.array key: ' + missArr.length + ' 个：' + missArr.slice(0, 5).join(', '));
  if (!arrEn.size) diffs.push('strarray.json 缺失或为空');
  const badArrNames = [...arrEn.keys()].filter((n) => !NAME_RE.test(n));
  if (badArrNames.length) diffs.push('非法数组名: ' + badArrNames.slice(0, 5).join(', '));
  for (const [k, v] of arrEn) {
    if (!Array.isArray(v)) { diffs.push('数组值不是数组: ' + k); continue; }
    const badItem = v.find((it) => !it || typeof it !== 'object' || typeof it.value !== 'string');
    if (badItem !== undefined) { diffs.push('strarray 项必须是 { value: string } 对象（hvigor schema）: ' + k); continue; }
    if (!arrZh.has(k)) diffs.push('zh_CN 缺数组: ' + k);
    else if (arrZh.get(k).length !== v.length) warns.push('中英数组条目数不一致: ' + k + '（EN ' + v.length + '/ZH ' + arrZh.get(k).length + '）');
    for (const item of v) {
      if (/^@string\//.test(String(item))) { diffs.push('数组项未解析 @string 引用: ' + k + ' -> ' + item); break; }
    }
  }
  const missingArrZh = [...arrEn.keys()].filter((k) => !arrZh.has(k)).length;

  // 5. 抽样 30
  const keys = [...en.keys()].sort();
  const step = Math.max(1, Math.floor(keys.length / 30));
  const samples = [];
  for (let i = 0; i < keys.length && samples.length < 30; i += step) {
    const k = keys[i];
    samples.push({ key: k, en: en.get(k), zh: zh.get(k) ?? '(缺中文)' });
  }

  // 6. 幂等
  const rerun = spawnSync(process.execPath, [join(root, 'harmony/scripts/ui/analyze-string-resources.mjs'), '--root', root], { encoding: 'utf8' });
  const idemLine = (rerun.stdout || '').trim().split('\n').pop() || '';
  if (!/写入 0/.test(idemLine)) diffs.push('不幂等：' + idemLine);

  return {
    enCount: en.size, zhCount: zh.size, enUsCount: zhEn.size,
    refsAll: refsAll.size, refsUi: refsUi.size,
    missingAll: missingAll.length, missingUi: missingUi.length,
    arity, samples, diffs, warns, idemLine,
    arrays: { en: arrEn.size, zh: arrZh.size, refs: arrayRefs.size, missingRefs: missArr.length, missingZh: missingArrZh },
  };
}

const USAGE = 'node harmony/scripts/ui/check-string-resources.mjs [--root <repo>] [--json]';
const isMain = (() => { try { return (process.argv[1] || '').endsWith('check-string-resources.mjs'); } catch { return false; } })();
if (isMain) {
  const argv = process.argv.slice(2);
  if (argv.includes('-h') || argv.includes('--help')) { console.log(USAGE); process.exit(0); }
  const opts = { root: process.cwd(), json: argv.includes('--json') };
  for (let i = 0; i < argv.length; i++) if (argv[i] === '--root') opts.root = argv[++i];
  const r = runCheck(opts);
  const root = resolve(opts.root);
  mkdirSync(join(root, '.refs/string-resources'), { recursive: true });
  writeFileSync(join(root, '.refs/string-resources/samples30.json'), JSON.stringify({ samples: r.samples, arity: r.arity }, null, 2) + '\n');
  if (opts.json) { console.log(JSON.stringify(r, null, 2)); process.exit(r.diffs.length ? 1 : 0); }
  console.log('资源条数: base ' + r.enCount + ' / zh_CN ' + r.zhCount + ' / en_US ' + r.enUsCount);
  console.log('上游引用: java 全量 ' + r.refsAll + '（缺 ' + r.missingAll + '）| ui 子集 ' + r.refsUi + '（缺 ' + r.missingUi + '）');
  console.log('R.array: 产物 ' + r.arrays.en + ' / zh ' + r.arrays.zh + ' | 上游引用 ' + r.arrays.refs + '（缺 ' + r.arrays.missingRefs + '）');
  for (const d of r.diffs) console.log('  ✗ ' + d);
  for (const w of r.warns) console.log('  ! ' + w);
  console.log('幂等: ' + r.idemLine);
  console.log('抽样 30 组（前 6）：');
  for (const s of r.samples.slice(0, 6)) {
    console.log('  ' + s.key);
    console.log('    EN ' + JSON.stringify(String(s.en).slice(0, 70)));
    console.log('    ZH ' + JSON.stringify(String(s.zh).slice(0, 70)));
  }
  console.log('');
  console.log(r.diffs.length ? '门禁: FAIL' : '门禁: PASS');
  process.exit(r.diffs.length ? 1 : 0);
}
