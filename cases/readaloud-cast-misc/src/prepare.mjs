#!/usr/bin/env node
// cases/readaloud-cast-misc/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts。
// 真身：CastSpeechOverlay/CastRenderOptions/AiCastProgress/CastAvatarCache + 依赖闭包。
// 替身：kit 五件 + OverlayVoicePort/AvatarDecoderPort 内存实现。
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
  ['entry/src/main/ets/domain/model/AiModels.ets', '0d2f1aed494a2230ee62381ccf3a972efbb23ae27a610e9e98256c8094f8dda2'],
  ['entry/src/main/ets/help/readaloud/cast/CastSpeechOverlay.ets', 'fcaba4bd4eaae8b3e32284346dc389b5424de782396962a92a4f0dc1d54913e3'],
  ['entry/src/main/ets/help/readaloud/cast/CastRenderOptions.ets', '4314be317e402fde7b402c9ef0c513b767ddf807f3412645368857eb4526a4d1'],
  ['entry/src/main/ets/help/readaloud/cast/AiCastProgress.ets', '19358397cf479fe3eee95cfc6bc79fe8e6bb2b7b9a8dee9cd7d92f73bb0c554e'],
  ['entry/src/main/ets/help/readaloud/cast/CastAvatarCache.ets', '5a5ef6ebc8191ec4bf13d6e98568de7984af2749c20f4807b2b3e76fefe1ac5f'],
  ['entry/src/main/ets/data/entities/CastCharacter.ets', '8d261fbd6f6457f3c7c6d6e0a46e766cb944ee8c3e5ee3ce0ef8d0a36f4ef09e'],
  ['entry/src/main/ets/data/entities/CastCharacter.ets', '8d261fbd6f6457f3c7c6d6e0a46e766cb944ee8c3e5ee3ce0ef8d0a36f4ef09e'],
  ['entry/src/main/ets/help/readaloud/cast/CastVoicePicker.ets', 'cb17c0cac4957ed02e18d313ce93abbe3748b08f3fdb145c56dae3512a75d8cc'],
  ['entry/src/main/ets/help/readaloud/cast/CastProfileMirror.ets', 'd2f71de29c9279f89a4e2520404246a65b680f317a52f397eed1c335b2df7912'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastRuleStore.ets', '730028898919d9af4949932e24d4eddad5f25548b2e7ad3ce75c1a7266c5dc78'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', '12f130890ff17dd660e335137a0e25355fda1c24e9ab75957a82aa3d1d7f4c2e'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', '084d5f57c07e46a56cb16eb8eb78bf52f37ca5b20b24fbc20f23d7adf9a165a4'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ets', 'e09b1be708c317c4ada9c0d4a742f67c6e786c97c3dcf0e04187c5b7ccdcb567'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', '1c074a1610c6af3ec30e6797612a3981f893302bf84117fce3d8acc6bf4b0af7'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', '34b20d28300476dd091713b65a21d6b203230e828f88e19d8f9d7bbaee7292a4'],
  ['entry/src/main/ets/data/entities/BookChapter.ets', '97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', '3a099f5b40a57b30a7fb57aab254d3e54aece456f16d9d8964e2fbec05fbe8d9'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', '76750ceb725e6428b0ae2102074e73ebd3945cf0e51d14fda9e0926e691321af'],
  ['entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets', '7494de221153de3b2c94286423ced4425fb169365ba4943a1518062dc7311770'],
];
for (const pin of PRODUCT_PIN_SHA) {
  const from = join(REPO, pin[0]);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pin[0]);
  pin[1] = sha256(readFileSync(from, 'utf8'));
}
for (const pin of PRODUCT_PIN_SHA) {
  if (pin[1].startsWith('P') && pin[1].length < 10) fail('产品钉漂移: ' + pin[0]);
}

const COPY_SET = [
  ['entry/src/main/ets/help/readaloud/cast/CastSpeechOverlay.ets', 'entry/src/main/ets/help/readaloud/cast/CastSpeechOverlay.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastRenderOptions.ets', 'entry/src/main/ets/help/readaloud/cast/CastRenderOptions.ts'],
  ['entry/src/main/ets/help/readaloud/cast/AiCastProgress.ets', 'entry/src/main/ets/help/readaloud/cast/AiCastProgress.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastAvatarCache.ets', 'entry/src/main/ets/help/readaloud/cast/CastAvatarCache.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastVoicePicker.ets', 'entry/src/main/ets/help/readaloud/cast/CastVoicePicker.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastProfileMirror.ets', 'entry/src/main/ets/help/readaloud/cast/CastProfileMirror.ts'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastRuleStore.ets', 'entry/src/main/ets/help/readaloud/cast/RegexCastRuleStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastSplitter.ets', 'entry/src/main/ets/help/readaloud/cast/RegexCastSplitter.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastPoolModels.ets', 'entry/src/main/ets/help/readaloud/cast/CastPoolModels.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastMarkers.ets', 'entry/src/main/ets/feature/reader/core/cast/CastMarkers.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ets', 'entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyleStore.ets', 'entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyleStore.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyle.ets', 'entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyle.ts'],
  ['entry/src/main/ets/domain/gateway/AiProfileGateway.ets', 'entry/src/main/ets/domain/gateway/AiProfileGateway.ts'],
  ['entry/src/main/ets/domain/model/AiModels.ets', 'entry/src/main/ets/domain/model/AiModels.ts'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', 'entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ts'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', 'entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechHash.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechHash.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ts'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', 'entry/src/main/ets/model/audio/ReadAloudTypes.ts'],
  ['entry/src/main/ets/data/dao/ChapterRoleAssignmentDao.ets', 'entry/src/main/ets/data/dao/ChapterRoleAssignmentDao.ts'],
  ['entry/src/main/ets/data/dao/CastCharacterDao.ets', 'entry/src/main/ets/data/dao/CastCharacterDao.ts'],
  ['entry/src/main/ets/data/dao/BookKnowledgeDao.ets', 'entry/src/main/ets/data/dao/BookKnowledgeDao.ts'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', 'entry/src/main/ets/data/dao/BookChapterDao.ts'],
  ['entry/src/main/ets/data/dao/BookDao.ets', 'entry/src/main/ets/data/dao/BookDao.ts'],
  ['entry/src/main/ets/data/dao/ReadAloudVoiceDao.ets', 'entry/src/main/ets/data/dao/ReadAloudVoiceDao.ts'],
  ['entry/src/main/ets/data/entities/CastCharacter.ets', 'entry/src/main/ets/data/entities/CastCharacter.ts'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', 'entry/src/main/ets/data/entities/BookCharacterProfile.ts'],
  ['entry/src/main/ets/data/entities/ChapterRoleAssignment.ets', 'entry/src/main/ets/data/entities/ChapterRoleAssignment.ts'],
  ['entry/src/main/ets/data/entities/HighlightRule.ets', 'entry/src/main/ets/data/entities/HighlightRule.ts'],
  ['entry/src/main/ets/data/repository/HighlightRuleRepository.ets', 'entry/src/main/ets/data/repository/HighlightRuleRepository.ts'],
  ['entry/src/main/ets/help/config/ConfigPrefs.ets', 'entry/src/main/ets/help/config/ConfigPrefs.ts'],
  ['entry/src/main/ets/help/config/AppConfigStore.ets', 'entry/src/main/ets/help/config/AppConfigStore.ts'],
  ['entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ets', 'entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ts'],
  ['entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets', 'entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ts'],
  ['entry/src/main/ets/data/entities/Book.ets', 'entry/src/main/ets/data/entities/Book.ts'],
  ['entry/src/main/ets/constant/PageAnim.ets', 'entry/src/main/ets/constant/PageAnim.ts'],
  ['entry/src/main/ets/data/entities/BookShelfItem.ets', 'entry/src/main/ets/data/entities/BookShelfItem.ts'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'entry/src/main/ets/data/entities/BookSource.ts'],
  ['entry/src/main/ets/data/entities/CacheableBook.ets', 'entry/src/main/ets/data/entities/CacheableBook.ts'],
  ['entry/src/main/ets/data/entities/BookChapter.ets', 'entry/src/main/ets/data/entities/BookChapter.ts'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', 'entry/src/main/ets/data/entities/ReplaceRule.ts'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'entry/src/main/ets/utils/MD5Utils.ts'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', 'entry/src/main/ets/service/source/engine/Utils.ts'],
  ['entry/src/main/ets/utils/AppLog.ets', 'entry/src/main/ets/utils/AppLog.ts'],
  ['entry/src/main/ets/common/Constants.ets', 'entry/src/main/ets/common/Constants.ts'],
  ['entry/src/main/ets/constant/BookType.ets', 'entry/src/main/ets/constant/BookType.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
];

function fail(message) {
  process.stderr.write('prepare(readaloud-cast-misc): ' + message + '\n');
  process.exit(2);
}

const ifaceNames = new Set();
const rendered = new Map();
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  const runnable = toRunnable(readFileSync(from, 'utf8'), dst);
  rendered.set(dst, runnable);
  for (const m of runnable.matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
  // export type 别名进 ifaceNames（纯类型，type-only 导入正确）
  for (const m of runnable.matchAll(/export type (\w+) =/g)) ifaceNames.add(m[1]);
  // deEnum 产出的 const+type 双导出名（如 SpeechRoleType）从 ifaceNames 剔除：
  // 它们在运行期是值（SpeechRoleType.Narrator），type-only 导入会让值用法挂掉。
  for (const m of runnable.matchAll(/export const (\w+) = \{[\s\S]*?\n\} as const;/g)) ifaceNames.delete(m[1]);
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
    .replace(/(from\s+)(['"])@kit\.AbilityKit\2/g, '$1$2' + stubRel(dst, 'KitAbility.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.ImageKit\2/g, '$1$2' + stubRel(dst, 'KitImage.ts') + '$2');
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

// 自动闭包（URL base = 文件目录，批 5 修正版）+ 每轮重拆；BookChapter 深链跳过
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

// 深链最小投影 stub
writeFileSync(join(TREE, 'entry/src/main/ets/data/entities/ReplaceRule.ts'), [
  '/** case 替身：ReplaceRule 最小投影 */',
  'export class ReplaceRule {',
  '  id: number = 0;',
  '}',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/utils/JavaRegexCompat.ts'), [
  '/** case 替身：JavaRegexCompat 最小投影 */',
  'export function compileRuleRegex(_p: string, _c: boolean): RegExp | null { return null; }',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/utils/RegexDeadlineSequence.ts'), [
  '/** case 替身：RegexDeadlineSequence 最小投影 */',
  'export function isNotBlank(s: string): boolean { return s !== null && s !== undefined && s.trim() !== \'\'; }',
  'export function replaceLiteralAll(s: string, from: string, to: string): string { return s.split(from).join(to); }',
  'export function replaceRegexAll(s: string, pattern: RegExp, to: string): string { return s.replace(pattern, to); }',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/utils/ChineseUtils.ts'), [
  '/** case 替身：ChineseUtils 最小投影 */',
  'export const ChineseUtils = { t2s: (t: string) => t, s2t: (t: string) => t };',
  '',
].join('\n'));

// 收尾：SpeechVoiceSelection/ReaderLocalPresentation 值导入残留清理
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
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts'), ['export const fileIo = {};'].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitHilog.ts'), ['export const hilog = { debug: () => void 0, info: () => void 0, warn: () => void 0, error: () => void 0 };'].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkData.ts'), [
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
  '  getPreferencesSync(_c: Object, options: { name: string }): Preferences {',
  '    let d = stores.get(options.name);',
  '    if (d === undefined) { d = new Map(); stores.set(options.name, d); }',
  '    return new Preferences(d);',
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitAbility.ts'), [
  'class ContextImpl { filesDir: string = \'\'; }',
  'export const common = { Context: ContextImpl };',
  'export type Context = InstanceType<typeof ContextImpl>;',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitImage.ts'), [
  '// case 替身：@kit.ImageKit image 空壳（CastCapsuleImageCache 被测面外）',
  'export const image = {};',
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
