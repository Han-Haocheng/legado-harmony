#!/usr/bin/env node
// cases/misc-m5b2-export/src/prepare.mjs —— 其余逻辑根批 M-5b-2（#768，ExportBookService 纯逻辑子集+端口注入）准备阶段：
//   1) 上游闭包 = pin 2e2c63c3 的 service/ExportBookService.kt + constant/AppPattern.kt 真身
//      + 从 help/book/BookExtensions.kt 逐字抽取 getExportFileName 两个重载（635-707）生成的
//        BookExtensionsExport.kt + harness/Main.kt（从 pin commit 用 git show 读 blob，逐文件 sha256 断言）；
//   2) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   3) 产品重放树 cases/misc-m5b2-export/.tmp/tree：被测产品 .ets 与真实 .ets 依赖转成 .ts；
//      边界 import 映射到 .tmp/tree/entry/src/main/ets/__stubs/*（replay-stubs/ 拷贝）。
// fail-closed：产品钉漂移、pin commit 读不到或 sha 不符、被测文件缺失都 exit 2。
// --closure-only：只建上游闭包（迭代 Kotlin golden 用），不校验产品钉/不建重放树。
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'misc-m5b2-export';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const closureOnly = args.includes('--closure-only');
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';
const sha256 = (text) => createHash('sha256').update(text).digest('hex');

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/service/ExportBookService.kt', '8ba46cb568b8e603a2681f37a4db0cc5eab1eceee7bd8d31d25ea7b03771cab0'],
  ['app/src/main/java/io/legado/app/constant/AppPattern.kt', '71feafedd85c06c25ab8f879d7bd4277109185ee2b8862e9dd4096383ebb28e1'],
  ['app/src/main/java/io/legado/app/help/book/BookExtensions.kt', 'b81636f0b0f2545faef62c2fe24c2ea85bbb7f5894d6bb2081a619652cce2fc5'],
];

const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
assertUpstreamPin(UPSTREAM);
const blobs = {};
for (const [entry, want] of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const got = sha256(blob.stdout);
  if (got !== want) {
    fail('上游 blob sha 不符：' + entry + ' 期望 ' + want + ' 实际 ' + got);
  }
  blobs[entry] = blob.stdout;
}

// BookExtensions.kt 逐字抽取 getExportFileName 两个重载（635-707 行）+ 最小文件头（exportGateway 的 Koin 取用）。
const bookExtensionsLines = blobs['app/src/main/java/io/legado/app/help/book/BookExtensions.kt'].split('\n');
const sliceBody = bookExtensionsLines.slice(634, 707).join('\n');
const sliceHeader = [
  'package io.legado.app.help.book',
  '',
  'import io.legado.app.constant.AppLog',
  'import io.legado.app.data.entities.Book',
  'import io.legado.app.domain.gateway.BookExportSettingsGateway',
  'import io.legado.app.utils.normalizeFileName',
  'import com.script.buildScriptBindings',
  'import com.script.rhino.RhinoScriptEngine',
  '',
  'private val exportGateway: BookExportSettingsGateway',
  '    get() = org.koin.core.context.GlobalContext.get().get()',
  '',
].join('\n');
const sliceText = sliceHeader + '\n' + sliceBody + '\n';
const SLICE_SHA = '17e1cf6eba5425d8b2087cffb0e2d7e3af11e65473b472b73065969119304ff9';
if (sha256(sliceText) !== SLICE_SHA) {
  fail('BookExtensions getExportFileName 抽取片段 sha 不符（期望 ' + SLICE_SHA + ' 实际 ' + sha256(sliceText) + '）');
}

const seedFiles = new Map();
seedFiles.set('app/src/main/java/io/legado/app/service/ExportBookService.kt', blobs['app/src/main/java/io/legado/app/service/ExportBookService.kt']);
seedFiles.set('app/src/main/java/io/legado/app/constant/AppPattern.kt', blobs['app/src/main/java/io/legado/app/constant/AppPattern.kt']);
seedFiles.set('app/src/main/java/io/legado/app/help/book/BookExtensionsExport.kt', sliceText);

for (const [rel, text] of seedFiles) {
  const to = resolve(closure, rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, text, 'utf8');
}
const harnessSrc = resolve(CASE_DIR, 'harness/Main.kt');
if (!existsSync(harnessSrc)) fail('harness/Main.kt 缺失');
writeFileSync(resolve(closure, 'Main.kt'), readFileSync(harnessSrc, 'utf8'), 'utf8');

if (closureOnly) {
  process.stdout.write(JSON.stringify({ ok: true, closure, closureOnly: true }) + '\n');
  process.exit(0);
}

const PINS = [
  ['entry/src/main/ets/service/ExportBookService.ets', '498a5c9987b23176136355a71dc5dc5705c987cc783ce28acf2dcc7fab8c5465'],
  ['entry/src/main/ets/constant/AppPattern.ets', '555fee2b08637be35e9500e5c58a75ec30eefe93333ef5a238009ea3971a53a2'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });

/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象（成员顺序保留） */
function deEnum(text) {
  return text.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq > 0) {
          const key = line.slice(0, eq).trim();
          let value = line.slice(eq + 1).trim();
          if (value.startsWith("'") && value.endsWith("'")) value = JSON.stringify(value.slice(1, -1));
          return '  ' + key + ': ' + value + ',';
        }
        return '  ' + line + ': ' + JSON.stringify(line) + ',';
      });
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n};';
  });
}

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const ETS_PREFIX = 'entry/src/main/ets/';
const stubsDir = resolve(tree, ETS_PREFIX, '__stubs');
mkdirSync(stubsDir, { recursive: true });

// ---- 重放树：真实产品文件（相对 import 改 .ts、纯值 enum 展开） ----
const REWRITE_IMPORTS = new Map([
  ['constant/AppConst', '../__stubs/constants'],
  ['constant/EventBus', '../__stubs/constants'],
  ['constant/IntentAction', '../__stubs/constants'],
  ['constant/NotificationId', '../__stubs/constants'],
  ['data/entities/Book', '../__stubs/entities'],
  ['data/entities/BookChapter', '../__stubs/entities'],
  ['data/entities/ReplaceRule', '../__stubs/entities'],
  ['help/config/settings/BookExportSettings', '../__stubs/entities'],
  ['exception/NoStackTraceException', '../__stubs/entities'],
]);
const REAL_FILES = [
  'service/ExportBookService.ets',
  'constant/AppPattern.ets',
];

function rewriteImports(text, fileRel) {
  const fileDir = ETS_PREFIX + fileRel.substring(0, fileRel.lastIndexOf('/'));
  return text.replace(/(^|\n)(import\s+[\s\S]*?from\s+)(['"])([^'"]+)\3;/g, (full, lead, head, q, spec) => {
    if (/^import\s+type\s/.test(head)) return full;
    let target;
    if (spec.startsWith('.')) {
      const resolved = posixNormalize(joinPosix(fileDir, spec));
      if (!resolved.startsWith(ETS_PREFIX)) fail('相对 import 越出 ets 根: ' + spec + ' in ' + fileRel);
      const relEts = resolved.slice(ETS_PREFIX.length);
      const key = relEts.replace(/\.(ets|ts)$/, '');
      const mapped = REWRITE_IMPORTS.get(key);
      if (mapped !== undefined) {
        target = ETS_PREFIX + mapped.replace(/^\.\.\//, '') + '.ts';
      } else {
        target = ETS_PREFIX + key + '.ts';
      }
    } else {
      fail('未知 import specifier: ' + spec + ' in ' + fileRel);
    }
    let rel = posixRelative(fileDir, target);
    if (!rel.startsWith('.')) rel = './' + rel;
    return lead + head + q + rel + q + ';';
  });
}

function joinPosix(a, b) {
  const parts = (a + '/' + b).split('/');
  const out = [];
  for (const p of parts) {
    if (p === '' || p === '.') continue;
    if (p === '..') { out.pop(); continue; }
    out.push(p);
  }
  return out.join('/');
}

function posixNormalize(p) {
  return p;
}

function posixRelative(from, to) {
  const fromParts = from.split('/').filter((x) => x.length > 0);
  const toParts = to.split('/').filter((x) => x.length > 0);
  let i = 0;
  while (i < fromParts.length && i < toParts.length && fromParts[i] === toParts[i]) i++;
  const up = fromParts.length - i;
  const parts = [];
  for (let j = 0; j < up; j++) parts.push('..');
  for (let j = i; j < toParts.length; j++) parts.push(toParts[j]);
  return parts.join('/');
}

for (const rel of REAL_FILES) {
  const from = resolve(SELF_ROOT, ETS_PREFIX + rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  let text = readFileSync(from, 'utf8');
  text = rewriteImports(text, rel);
  const to = resolve(tree, ETS_PREFIX + rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, deEnum(text), 'utf8');
}

// ---- replay-stubs 拷贝到 __stubs ----
const replayDir = resolve(CASE_DIR, 'replay-stubs');
for (const name of readdirSync(replayDir)) {
  if (!name.endsWith('.ts')) continue;
  const raw = readFileSync(resolve(replayDir, name), 'utf8');
  const fixed = raw.replace(/from '(\.\/[^']+)'/g, (full, spec) => {
    return "from '" + (spec.endsWith('.ts') ? spec : spec + '.ts') + "'";
  });
  writeFileSync(resolve(stubsDir, name), fixed, 'utf8');
}

// 校验重放树被测文件确已生成（DEBUG 阶段定位）
for (const rel of REAL_FILES) {
  const target = resolve(tree, ETS_PREFIX + rel.replace(/\.ets$/, '.ts'));
  if (!existsSync(target)) fail('重放树未生成：' + target);
}

process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
