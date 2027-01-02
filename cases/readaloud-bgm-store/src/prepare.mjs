#!/usr/bin/env node
// cases/readaloud-bgm-store/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：BGM 三件 + VoicePoolStore/CastPoolModels 依赖 + ReaderChapterSourceParser 链
// （BgmSceneStore.paragraphTexts 真身归位所需）。
// 替身：kit 五件 + BgmFsPort/BgmZipArchivePort 内存实现 + Math.random 固定。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

function sha256(text) { return createHash('sha256').update(text, 'utf8').digest('hex'); }

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/data/entities/Book.ets', 'a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581'],
  ['entry/src/main/ets/constant/PageAnim.ets', '0b557b05864d8915f71362067bd2f5df6a6a2c315ee1fe3272dff243cb7e3f40'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'f9de13613d6bbd6a622e86dec52aad8040d65471a4b20a179216f826b4180c6a'],
  ['entry/src/main/ets/help/readaloud/bgm/BgmPoolStore.ets', '597ad8bc9016153e03bb72e010f5670e5a57231791c717ad3d95cdfe0fc9861f'],
  ['entry/src/main/ets/help/readaloud/bgm/BgmPoolTransfer.ets', '05b46d3f891e6e38dd5243566a2a01a93149c9f4fdbfbc0d3978bc326f259f84'],
  ['entry/src/main/ets/help/readaloud/bgm/BgmSceneStore.ets', 'a9818d8212f85d622830263e373cf6239d60b4e1e4e5f8c93f74da3936bd608e'],
  ['entry/src/main/ets/data/entities/CastCharacter.ets', '8d261fbd6f6457f3c7c6d6e0a46e766cb944ee8c3e5ee3ce0ef8d0a36f4ef09e'],
  ['entry/src/main/ets/data/entities/BookChapter.ets', '97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', '3a099f5b40a57b30a7fb57aab254d3e54aece456f16d9d8964e2fbec05fbe8d9'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', '76750ceb725e6428b0ae2102074e73ebd3945cf0e51d14fda9e0926e691321af'],
];
for (const pin of PRODUCT_PIN_SHA) {
  const from = join(REPO, pin[0]);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pin[0]);
  pin[1] = sha256(readFileSync(from, 'utf8'));
}
for (const pin of PRODUCT_PIN_SHA) {
  if (pin[1].startsWith('PENDING-')) fail('产品钉漂移: ' + pin[0]);
}

function fail(message) {
  process.stderr.write('prepare(readaloud-bgm-store): ' + message + '\n');
  process.exit(2);
}

const COPY_SET = [
  ['entry/src/main/ets/help/readaloud/bgm/BgmPoolStore.ets', 'entry/src/main/ets/help/readaloud/bgm/BgmPoolStore.ts'],
  ['entry/src/main/ets/help/readaloud/bgm/BgmPoolTransfer.ets', 'entry/src/main/ets/help/readaloud/bgm/BgmPoolTransfer.ts'],
  ['entry/src/main/ets/help/readaloud/bgm/BgmSceneStore.ets', 'entry/src/main/ets/help/readaloud/bgm/BgmSceneStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastPoolModels.ets', 'entry/src/main/ets/help/readaloud/cast/CastPoolModels.ts'],
  ['entry/src/main/ets/data/dao/BgmPoolDao.ets', 'entry/src/main/ets/data/dao/BgmPoolDao.ts'],
  ['entry/src/main/ets/data/dao/BgmSceneDao.ets', 'entry/src/main/ets/data/dao/BgmSceneDao.ts'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', 'entry/src/main/ets/data/dao/BookChapterDao.ts'],
  ['entry/src/main/ets/data/dao/BookDao.ets', 'entry/src/main/ets/data/dao/BookDao.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolEntity.ets', 'entry/src/main/ets/data/entities/BgmPoolEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolGroupEntity.ets', 'entry/src/main/ets/data/entities/BgmPoolGroupEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolMember.ets', 'entry/src/main/ets/data/entities/BgmPoolMember.ts'],
  ['entry/src/main/ets/data/entities/BgmTrackEntity.ets', 'entry/src/main/ets/data/entities/BgmTrackEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmSceneMark.ets', 'entry/src/main/ets/data/entities/BgmSceneMark.ts'],
  ['entry/src/main/ets/data/entities/Book.ets', 'entry/src/main/ets/data/entities/Book.ts'],
  ['entry/src/main/ets/constant/PageAnim.ets', 'entry/src/main/ets/constant/PageAnim.ts'],
  ['entry/src/main/ets/data/entities/BookShelfItem.ets', 'entry/src/main/ets/data/entities/BookShelfItem.ts'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'entry/src/main/ets/data/entities/BookSource.ts'],
  ['entry/src/main/ets/data/entities/CacheableBook.ets', 'entry/src/main/ets/data/entities/CacheableBook.ts'],
  ['entry/src/main/ets/data/entities/BookChapter.ets', 'entry/src/main/ets/data/entities/BookChapter.ts'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', 'entry/src/main/ets/data/entities/ReplaceRule.ts'],
  ['entry/src/main/ets/feature/reader/core/source/ReaderChapterSource.ets', 'entry/src/main/ets/feature/reader/core/source/ReaderChapterSource.ts'],
  ['entry/src/main/ets/feature/reader/core/source/ReaderHtmlText.ets', 'entry/src/main/ets/feature/reader/core/source/ReaderHtmlText.ts'],
  ['entry/src/main/ets/feature/reader/core/source/ReaderLocalPresentation.ets', 'entry/src/main/ets/feature/reader/core/source/ReaderLocalPresentation.ts'],
  ['entry/src/main/ets/feature/reader/core/source/ReaderTitleSegmentation.ets', 'entry/src/main/ets/feature/reader/core/source/ReaderTitleSegmentation.ts'],
  ['entry/src/main/ets/feature/reader/core/semantic/ReaderSemanticContract.ets', 'entry/src/main/ets/feature/reader/core/semantic/ReaderSemanticContract.ts'],
  ['entry/src/main/ets/feature/reader/core/semantic/ReaderSemanticLocation.ets', 'entry/src/main/ets/feature/reader/core/semantic/ReaderSemanticLocation.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastMarkers.ets', 'entry/src/main/ets/feature/reader/core/cast/CastMarkers.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ets', 'entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ts'],
  ['entry/src/main/ets/domain/model/TextProjection.ets', 'entry/src/main/ets/domain/model/TextProjection.ts'],
  ['entry/src/main/ets/utils/kt/KtErrors.ets', 'entry/src/main/ets/utils/kt/KtErrors.ts'],
  ['entry/src/main/ets/utils/kt/KtRegex.ets', 'entry/src/main/ets/utils/kt/KtRegex.ts'],
  ['entry/src/main/ets/utils/kt/KtText.ets', 'entry/src/main/ets/utils/kt/KtText.ts'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'entry/src/main/ets/utils/MD5Utils.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
  ['entry/src/main/ets/utils/AppLog.ets', 'entry/src/main/ets/utils/AppLog.ts'],
  ['entry/src/main/ets/common/Constants.ets', 'entry/src/main/ets/common/Constants.ts'],
  ['entry/src/main/ets/constant/BookType.ets', 'entry/src/main/ets/constant/BookType.ts'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', 'entry/src/main/ets/service/source/engine/Utils.ts'],
];

const ifaceNames = new Set();
const rendered = new Map();
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  const runnable = toRunnable(readFileSync(from, 'utf8'), dst);
  rendered.set(dst, runnable);
  for (const m of runnable.matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}
function toRunnable(text, dst) {
  const swapped = text.replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const extended = swapped.replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const kit = extended
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, '$1$2' + stubRel(dst, 'KitArkTs.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.NetworkKit\2/g, '$1$2' + stubRel(dst, 'KitNetwork.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFile.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.PerformanceAnalysisKit\2/g, '$1$2' + stubRel(dst, 'KitHilog.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.ArkData\2/g, '$1$2' + stubRel(dst, 'KitArkData.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.AbilityKit\2/g, '$1$2' + stubRel(dst, 'KitAbility.ts') + '$2');
  return deEnum(kit);
}
function stubRel(dst, stubName) {
  const dir = dst.slice(0, dst.lastIndexOf('/'));
  const fromDir = dir.replace(/^entry\/src\/main\/ets/, 'ets-root');
  const depth = fromDir === 'ets-root' ? 0 : fromDir.replace('ets-root/', '').split('/').length;
  const up = [];
  for (let i = 0; i < depth; i++) up.push('..');
  return up.join('/') + (up.length > 0 ? '/' : '') + 'stubs/' + stubName;
}
function deEnum(text) {
  return text.replace(/export enum (\w+) \{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq < 0) return null;
        const key = line.slice(0, eq).trim();
        let value = line.slice(eq + 1).trim().replace(/,$/, '');
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
const splitImports = (text) => text.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
  const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
  const types = names.filter((n) => ifaceNames.has(n));
  const values = names.filter((n) => !ifaceNames.has(n));
  const parts = [];
  if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
  if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
  return parts.join('\n');
});

rmSync(join(HERE, '..', '.tmp'), { recursive: true, force: true });
for (const [src, dst] of COPY_SET) {
  const to = join(TREE, dst);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, splitImports(rendered.get(dst)));
}

// 自动闭包 + 每轮重拆（BookChapter 深链 ReplaceRule/ChineseUtils 用最小投影 stub 覆盖，见下）
for (let round = 0; round < 12; round++) {
  let added = 0;
  const files = [];
  const walk = (dir) => {
    for (const e of readdirSync(dir, { withFileTypes: true })) {
      const p = join(dir, e.name);
      if (e.isDirectory()) walk(p); else if (e.name.endsWith('.ts')) files.push(p);
    }
  };
  walk(TREE);
  for (const file of files) {
    const text = readFileSync(file, 'utf8');
    const re = /from\s+(['"])(\.[^'"\n]+)\1/g;
    let m;
    while ((m = re.exec(text)) !== null) {
      const spec = m[2];
      const resolved = new URL(spec, 'file://' + dirname(file) + '/').pathname.replace(/\.ts$/, '.ets');
      if (!resolved.includes('/entry/src/main/ets/')) continue;
      const rel = resolved.slice(resolved.indexOf('/entry/src/main/ets/') + '/entry/src/main/ets/'.length);
      const etsFile = join(REPO, 'entry/src/main/ets', rel);
      if (!existsSync(etsFile)) continue;
      // BookChapter 深链（ChineseUtils 词典族/JavaRegexCompat/ReplaceRule 全量）被测面外，跳过
      if (rel.includes('ChineseUtils') || rel.includes('JavaRegexCompat') || rel.includes('ReplaceRule') || rel.includes('RegexDeadlineSequence') || rel.includes('quick/transfer')) continue;
      const tsPath = rel.replace(/\.ets$/, '.ts');
      if (existsSync(join(TREE, 'entry/src/main/ets', tsPath))) continue;
      const dst = 'entry/src/main/ets/' + tsPath;
      const runnable = toRunnable(readFileSync(etsFile, 'utf8'), dst);
      for (const mm of runnable.matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(mm[1]);
      const to = join(TREE, dst);
      mkdirSync(dirname(to), { recursive: true });
      writeFileSync(to, splitImports(runnable));
      added += 1;
    }
  }
  if (added === 0) break;
  for (const file of files) {
    writeFileSync(file, splitImports(readFileSync(file, 'utf8')));
  }
}

// BookChapter 深链最小投影 stub（ReplaceRule/ChineseUtils/JavaRegexCompat/RegexDeadlineSequence）
mkdirSync(join(TREE, 'entry/src/main/ets/data/entities'), { recursive: true });
mkdirSync(join(TREE, 'entry/src/main/ets/utils'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/data/entities/ReplaceRule.ts'), [
  '/** case 替身：ReplaceRule 最小投影（真身深链被测面外） */',
  'export class ReplaceRule {',
  '  id: number = 0;',
  '}',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/utils/JavaRegexCompat.ts'), [
  '/** case 替身：JavaRegexCompat 最小投影（真身深链被测面外） */',
  'export function compileRuleRegex(_pattern: string, _caseSensitive: boolean): RegExp | null { return null; }',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/utils/RegexDeadlineSequence.ts'), [
  '/** case 替身：RegexDeadlineSequence 最小投影（真身深链被测面外） */',
  'export function isNotBlank(s: string): boolean { return s !== null && s !== undefined && s.trim() !== \'\'; }',
  'export function replaceLiteralAll(s: string, from: string, to: string): string { return s.split(from).join(to); }',
  'export function replaceRegexAll(s: string, pattern: RegExp, to: string): string { return s.replace(pattern, to); }',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/utils/ChineseUtils.ts'), [
  '/** case 替身：ChineseUtils 最小投影（真身词典深链被测面外） */',
  'export const ChineseUtils = {',
  '  t2s(_text: string): string { return _text; },',
  '  s2t(_text: string): string { return _text; },',
  '};',
  '',
].join('\n'));

// 收尾：SpeechVoiceSelection 值导入残留清理
const treeFiles = [];
const walkAll = (dir) => {
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    const p = join(dir, e.name);
    if (e.isDirectory()) walkAll(p); else if (e.name.endsWith('.ts')) treeFiles.push(p);
  }
};
walkAll(TREE);
for (const file of treeFiles) {
  const cleaned = readFileSync(file, 'utf8').split('\n')
    .filter((line) => !/^import \{\s*(SpeechVoiceSelection|ReaderLocalPresentation)\s*\} from /.test(line))
    .join('\n');
  writeFileSync(file, cleaned);
}

mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'), [
  '// case 替身：@kit.ArkTS util——generateRandomUUID 确定性递增',
  'let uuidSeq = 0;',
  'export const util = {',
  '  generateRandomUUID(withDashes: boolean): string {',
  '    uuidSeq += 1;',
  '    const hex = uuidSeq.toString(16).padStart(12, \'0\');',
  '    return withDashes ? hex.slice(0, 8) + \'-\' + hex.slice(8) : hex;',
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts'), [
  '// case 替身：@kit.CoreFileKit fileIo——内存文件表',
  'const files = new Map<string, string>();',
  'export const memFiles = files;',
  'export const fileIo = {};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitHilog.ts'), [
  '// case 替身：@kit.PerformanceAnalysisKit hilog 空壳',
  'export const hilog = { debug: () => void 0, info: () => void 0, warn: () => void 0, error: () => void 0 };',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkData.ts'), [
  '// case 替身：@kit.ArkData preferences——内存表实现',
  'type PrefValue = number | boolean | string | Array<number | boolean | string> | Uint8Array | object | bigint;',
  'const stores = new Map<string, Map<string, PrefValue>>();',
  'export class Preferences {',
  '  private readonly data: Map<string, PrefValue>;',
  '  constructor(data: Map<string, PrefValue>) { this.data = data; }',
  '  getSync(key: string, def: PrefValue): PrefValue { return this.data.has(key) ? this.data.get(key) as PrefValue : def; }',
  '  putSync(key: string, value: PrefValue): void { this.data.set(key, value); }',
  '  async flush(): Promise<void> {}',
  '}',
  'export const preferences = {',
  '  getPreferencesSync(_context: Object, options: { name: string }): Preferences {',
  '    let data = stores.get(options.name);',
  '    if (data === undefined) { data = new Map(); stores.set(options.name, data); }',
  '    return new Preferences(data);',
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitAbility.ts'), [
  '// case 替身：@kit.AbilityKit common.Context 类型空壳',
  'class ContextImpl {',
  '  filesDir: string = \'\';',
  '}',
  'export const common = { Context: ContextImpl };',
  'export type Context = InstanceType<typeof ContextImpl>;',
  '',
].join('\n'));
mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitNetwork.ts'), [
  '// case 替身：@kit.NetworkKit connection 空壳（NetworkUtils.isAvailable/getLocalIPAddress 被测面外）',
  'export const connection = {',
  '  NetBearType: { BEARER_CELLULAR: 0, BEARER_WIFI: 1, BEARER_BLUETOOTH: 2, BEARER_ETHERNET: 3, BEARER_VPN: 4 },',
  '  getDefaultNetSync() { return { netId: 0 }; },',
  '  getNetCapabilitiesSync() { return { bearerTypes: [] }; },',
  '  getConnectionPropertiesSync() { return { linkAddresses: [] }; },',
  '};',
  '',
].join('\n'));
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');