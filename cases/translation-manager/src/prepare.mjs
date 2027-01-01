#!/usr/bin/env node
// cases/translation-manager/src/prepare.mjs —— model 批 M-4（#651，会话/翻译/调度小件）translation-manager 准备：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = TranslationManager.kt + TranslationChapterState.kt + TranslationCacheGateway.kt +
//      TranslationCache.kt（UPSTREAM.lock pin commit 的 git blob 读取）就位到 ${refs}/translation-manager/closure；
//      边界 stub 只经 manual-extractions 内联注入，闭包自身干净；
//   3) 把产品 TranslationManager.ets / TranslationChapterState.ets 按原目录树转成 .ts 放进
//      cases/translation-manager/.tmp/tree（只改 import 后缀、接口类型导入与纯值 enum 展开；@kit.CoreFileKit
//      改写为本案重放替身 __replay__/CoreFileKit.ts），供 src/scenarios.ts 跑产品真身。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(translation-manager): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/model/translation/TranslationManager.ets', '82d0dc11b7e42538dabd3097d34ca70b554247a4d5780004e6e77c4d180b312d'],
    ['entry/src/main/ets/model/translation/TranslationChapterState.ets', 'bc0e84323d2906f11db3e3774cf2df8e28b929f4eb11d276b63c9e996347fa26'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：4 文件，全部按 pin commit 的 git blob 读取。
const ENTRIES = [
  'app/src/main/java/io/legado/app/model/translation/TranslationManager.kt',
  'app/src/main/java/io/legado/app/model/translation/TranslationChapterState.kt',
  'app/src/main/java/io/legado/app/domain/gateway/TranslationCacheGateway.kt',
  'app/src/main/java/io/legado/app/data/entities/TranslationCache.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'translation-manager/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/translation-manager/closure')) {
  fail('闭包路径不在 refs 下或不含 translation-manager/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/translation-manager/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/model/translation/TranslationManager.ets',
  'entry/src/main/ets/model/translation/TranslationChapterState.ets',
];
const TYPE_ONLY = new Set(['Book', 'BookChapter']);
const fsStub = resolve(tree, '__replay__/CoreFileKit.ts');
mkdirSync(dirname(fsStub), { recursive: true });
writeFileSync(fsStub, [
  '// 本案重放替身：@kit.CoreFileKit 的 fileIo 面（仅 accessSync / readTextSync）。',
  'export const fakeFiles: Map<string, string> = new Map<string, string>();',
  'export const fileIo = {',
  '  accessSync(path: string): boolean {',
  '    return fakeFiles.has(path);',
  '  },',
  '  readTextSync(path: string): string {',
  '    const text: string | undefined = fakeFiles.get(path);',
  '    return text === undefined ? \'\' : text;',
  '  },',
  '};',
  '',
].join('\n'), 'utf8');
const REWRITES = new Map([['@kit.CoreFileKit', fsStub]]);
/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象 + 同名字面量联合类型 */
function deEnum(text) {
  return text.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq < 0) return null;
        const key = line.slice(0, eq).trim();
        let value = line.slice(eq + 1).trim().replace(/,$/, '');
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name
      + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
function resolvedSpec(spec, fileAbs) {
  const rewritten = REWRITES.get(spec);
  if (rewritten !== undefined) {
    let rel = relative(dirname(fileAbs), rewritten).split(sep).join('/');
    if (!rel.startsWith('.')) rel = './' + rel;
    return rel;
  }
  if (spec.endsWith('.ets')) return spec.replace(/\.ets$/, '.ts');
  if (spec.startsWith('.')) return spec.endsWith('.ts') ? spec : spec + '.ts';
  return spec;
}
function toRunnable(text, fileAbs) {
  const swapped = text.replace(/^import \{([^}]+)\} from '([^']+)';$/gm, (line, names, spec) => {
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => TYPE_ONLY.has(n));
    const values = list.filter((n) => !TYPE_ONLY.has(n));
    const next = resolvedSpec(spec, fileAbs);
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    return parts.join('\n');
  });
  return deEnum(swapped);
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8'), to), 'utf8');
  written.push(to);
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 2,
  tree,
  treeFiles: written.length,
}) + '\n');
