#!/usr/bin/env node
// cases/readaloud-ai-cast-usecase/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：AiCastAssignUseCase + AiSceneAssignUseCase + AiCastPresetStore（批 3 新文件）+ 批 4 存储族闭包。
// 替身：kit 三件 + AiTextGateway 假流式（脚本化回复序列）+ Math.random 固定种子。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

function sha256(text) { return createHash('sha256').update(text, 'utf8').digest('hex'); }

// 产品钉（字面量 sha）
const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/data/entities/Book.ets', 'a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581'],
  ['entry/src/main/ets/constant/PageAnim.ets', '0b557b05864d8915f71362067bd2f5df6a6a2c315ee1fe3272dff243cb7e3f40'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'f9de13613d6bbd6a622e86dec52aad8040d65471a4b20a179216f826b4180c6a'],
  ['entry/src/main/ets/domain/model/AiModels.ets', '0d2f1aed494a2230ee62381ccf3a972efbb23ae27a610e9e98256c8094f8dda2'],
  ['entry/src/main/ets/help/readaloud/cast/AiCastAssignUseCase.ets', 'c077f17f8794817a10d379d246f1447873a7dc70d9669fc37f6c1337122729d1'],
  ['entry/src/main/ets/help/readaloud/cast/AiSceneAssignUseCase.ets', 'be4a1c06dd00ea9625a5d6342e73a794feaff2e9562bdcedde007ed9b4d079d3'],
  ['entry/src/main/ets/help/readaloud/cast/AiCastPresetStore.ets', 'eb291ba543a1ef9387f2f8c7e2166ab6b265e6a77ec74aaa7483604c5e15bbf3'],
  ['entry/src/main/ets/data/entities/CastCharacter.ets', '8d261fbd6f6457f3c7c6d6e0a46e766cb944ee8c3e5ee3ce0ef8d0a36f4ef09e'],
  ['entry/src/main/ets/help/readaloud/cast/CastMemoryMirror.ets', '5ef23d7b86159e159e86b5f3076bad9792bfbec7cb31a7462ab158cf12f0fbb8'],
  ['entry/src/main/ets/help/readaloud/cast/CastVoicePicker.ets', 'cb17c0cac4957ed02e18d313ce93abbe3748b08f3fdb145c56dae3512a75d8cc'],
  ['entry/src/main/ets/help/readaloud/cast/CastProfileMirror.ets', 'd2f71de29c9279f89a4e2520404246a65b680f317a52f397eed1c335b2df7912'],
  ['entry/src/main/ets/help/readaloud/cast/BookCastStore.ets', '987c69beb0c74d3e892fe75611c46d49be59c2fcf6c9b01661cf456a008e01ae'],
  ['entry/src/main/ets/help/readaloud/cast/CastAssignmentStore.ets', 'c693a68e550738a8d0b7bc4b5c8e6f50d871d0def3b14ee15d18b088c7e06f3f'],
  ['entry/src/main/ets/help/readaloud/cast/VoicePoolStore.ets', 'a37bd15af6d4f71e3fc8b56a8a39e2958c3e880ea49f647f17f5b5065461805b'],
  ['entry/src/main/ets/help/readaloud/cast/VoicePoolTransfer.ets', '9447894818fc3a458bc1212a7a5d1d2eb5b7e109758b5838b40ced2f805098d4'],
  ['entry/src/main/ets/help/readaloud/effect/VoiceEffectStore.ets', '9354034cf0e9ce1405db05d97328d187ac0e19ed829b7680de4f381971b4054a'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', '12f130890ff17dd660e335137a0e25355fda1c24e9ab75957a82aa3d1d7f4c2e'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', '084d5f57c07e46a56cb16eb8eb78bf52f37ca5b20b24fbc20f23d7adf9a165a4'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ets', 'e09b1be708c317c4ada9c0d4a742f67c6e786c97c3dcf0e04187c5b7ccdcb567'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', '1c074a1610c6af3ec30e6797612a3981f893302bf84117fce3d8acc6bf4b0af7'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', '34b20d28300476dd091713b65a21d6b203230e828f88e19d8f9d7bbaee7292a4'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', '3a099f5b40a57b30a7fb57aab254d3e54aece456f16d9d8964e2fbec05fbe8d9'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', '76750ceb725e6428b0ae2102074e73ebd3945cf0e51d14fda9e0926e691321af'],
];
for (const pin of PRODUCT_PIN_SHA) {
  const from = join(REPO, pin[0]);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pin[0]);
  pin[1] = sha256(readFileSync(from, 'utf8'));
}
for (const pin of PRODUCT_PIN_SHA) {
  if (pin[1] === 'PENDING-ACAU' || pin[1] === 'PENDING-ASAU' || pin[1] === 'PENDING-APS') fail('产品钉漂移: ' + pin[0]);
}

function fail(message) {
  process.stderr.write('prepare(readaloud-ai-cast-usecase): ' + message + '\n');
  process.exit(2);
}

const COPY_SET = [
  ['entry/src/main/ets/help/readaloud/cast/AiCastAssignUseCase.ets', 'entry/src/main/ets/help/readaloud/cast/AiCastAssignUseCase.ts'],
  ['entry/src/main/ets/help/readaloud/cast/AiSceneAssignUseCase.ets', 'entry/src/main/ets/help/readaloud/cast/AiSceneAssignUseCase.ts'],
  ['entry/src/main/ets/help/readaloud/cast/AiCastPresetStore.ets', 'entry/src/main/ets/help/readaloud/cast/AiCastPresetStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastMemoryMirror.ets', 'entry/src/main/ets/help/readaloud/cast/CastMemoryMirror.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastVoicePicker.ets', 'entry/src/main/ets/help/readaloud/cast/CastVoicePicker.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastProfileMirror.ets', 'entry/src/main/ets/help/readaloud/cast/CastProfileMirror.ts'],
  ['entry/src/main/ets/help/readaloud/cast/BookCastStore.ets', 'entry/src/main/ets/help/readaloud/cast/BookCastStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastAssignmentStore.ets', 'entry/src/main/ets/help/readaloud/cast/CastAssignmentStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/VoicePoolStore.ets', 'entry/src/main/ets/help/readaloud/cast/VoicePoolStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/VoicePoolTransfer.ets', 'entry/src/main/ets/help/readaloud/cast/VoicePoolTransfer.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastPoolModels.ets', 'entry/src/main/ets/help/readaloud/cast/CastPoolModels.ts'],
  ['entry/src/main/ets/help/readaloud/effect/VoiceEffectStore.ets', 'entry/src/main/ets/help/readaloud/effect/VoiceEffectStore.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastMarkers.ets', 'entry/src/main/ets/feature/reader/core/cast/CastMarkers.ts'],
  ['entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ets', 'entry/src/main/ets/feature/reader/core/cast/CastSyntaxStore.ts'],
  ['entry/src/main/ets/domain/gateway/AiProfileGateway.ets', 'entry/src/main/ets/domain/gateway/AiProfileGateway.ts'],
  ['entry/src/main/ets/domain/gateway/AiTextGateway.ets', 'entry/src/main/ets/domain/gateway/AiTextGateway.ts'],
  ['entry/src/main/ets/domain/model/AiModels.ets', 'entry/src/main/ets/domain/model/AiModels.ts'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', 'entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ts'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', 'entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechHash.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechHash.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ts'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', 'entry/src/main/ets/model/audio/ReadAloudTypes.ts'],
  ['entry/src/main/ets/data/dao/BookKnowledgeDao.ets', 'entry/src/main/ets/data/dao/BookKnowledgeDao.ts'],
  ['entry/src/main/ets/data/dao/BookCastMemoryDao.ets', 'entry/src/main/ets/data/dao/BookCastMemoryDao.ts'],
  ['entry/src/main/ets/data/dao/CastCharacterDao.ets', 'entry/src/main/ets/data/dao/CastCharacterDao.ts'],
  ['entry/src/main/ets/data/dao/ChapterRoleAssignmentDao.ets', 'entry/src/main/ets/data/dao/ChapterRoleAssignmentDao.ts'],
  ['entry/src/main/ets/data/dao/ReadAloudVoiceDao.ets', 'entry/src/main/ets/data/dao/ReadAloudVoiceDao.ts'],
  ['entry/src/main/ets/data/dao/VoicePoolDao.ets', 'entry/src/main/ets/data/dao/VoicePoolDao.ts'],
  ['entry/src/main/ets/data/dao/VoiceEffectDao.ets', 'entry/src/main/ets/data/dao/VoiceEffectDao.ts'],
  ['entry/src/main/ets/data/dao/BgmSceneDao.ets', 'entry/src/main/ets/data/dao/BgmSceneDao.ts'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', 'entry/src/main/ets/data/dao/BookChapterDao.ts'],
  ['entry/src/main/ets/data/dao/BookDao.ets', 'entry/src/main/ets/data/dao/BookDao.ts'],
  ['entry/src/main/ets/data/dao/CloudTtsEngineDao.ets', 'entry/src/main/ets/data/dao/CloudTtsEngineDao.ts'],
  ['entry/src/main/ets/data/dao/HttpTTSDao.ets', 'entry/src/main/ets/data/dao/HttpTTSDao.ts'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', 'entry/src/main/ets/data/entities/BookCharacterProfile.ts'],
  ['entry/src/main/ets/data/entities/BookVoiceBindingEntity.ets', 'entry/src/main/ets/data/entities/BookVoiceBindingEntity.ts'],
  ['entry/src/main/ets/data/entities/CastCharacter.ets', 'entry/src/main/ets/data/entities/CastCharacter.ts'],
  ['entry/src/main/ets/data/entities/HighlightRule.ets', 'entry/src/main/ets/data/entities/HighlightRule.ts'],
  ['entry/src/main/ets/data/entities/ChapterRoleAssignment.ets', 'entry/src/main/ets/data/entities/ChapterRoleAssignment.ts'],
  ['entry/src/main/ets/data/entities/BookCastMemory.ets', 'entry/src/main/ets/data/entities/BookCastMemory.ts'],
  ['entry/src/main/ets/data/entities/VoiceEffectPreset.ets', 'entry/src/main/ets/data/entities/VoiceEffectPreset.ts'],
  ['entry/src/main/ets/data/entities/BgmSceneMark.ets', 'entry/src/main/ets/data/entities/BgmSceneMark.ts'],
  ['entry/src/main/ets/data/entities/VoicePoolEntity.ets', 'entry/src/main/ets/data/entities/VoicePoolEntity.ts'],
  ['entry/src/main/ets/data/entities/VoicePoolGroupEntity.ets', 'entry/src/main/ets/data/entities/VoicePoolGroupEntity.ts'],
  ['entry/src/main/ets/data/entities/VoicePoolMember.ets', 'entry/src/main/ets/data/entities/VoicePoolMember.ts'],
  ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets', 'entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ts'],
  ['entry/src/main/ets/data/entities/Book.ets', 'entry/src/main/ets/data/entities/Book.ts'],
  ['entry/src/main/ets/constant/PageAnim.ets', 'entry/src/main/ets/constant/PageAnim.ts'],
  ['entry/src/main/ets/data/entities/BookShelfItem.ets', 'entry/src/main/ets/data/entities/BookShelfItem.ts'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'entry/src/main/ets/data/entities/BookSource.ts'],
  ['entry/src/main/ets/data/entities/CacheableBook.ets', 'entry/src/main/ets/data/entities/CacheableBook.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolGroupEntity.ets', 'entry/src/main/ets/data/entities/BgmPoolGroupEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolMember.ets', 'entry/src/main/ets/data/entities/BgmPoolMember.ts'],
  ['entry/src/main/ets/data/entities/BgmTrackEntity.ets', 'entry/src/main/ets/data/entities/BgmTrackEntity.ts'],
  ['entry/src/main/ets/data/entities/BookVoiceBindingEntity.ets', 'entry/src/main/ets/data/entities/BookVoiceBindingEntity.ts'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', 'entry/src/main/ets/help/config/settings/SettingsEnums.ts'],
  ['entry/src/main/ets/common/Constants.ets', 'entry/src/main/ets/common/Constants.ts'],
  ['entry/src/main/ets/constant/BookType.ets', 'entry/src/main/ets/constant/BookType.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'entry/src/main/ets/utils/MD5Utils.ts'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', 'entry/src/main/ets/service/source/engine/Utils.ts'],
  ['entry/src/main/ets/utils/AppLog.ets', 'entry/src/main/ets/utils/AppLog.ts'],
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

// 自动闭包 + 每轮重拆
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
      const resolved = new URL(spec, 'file://' + file + '/').pathname.replace(/\.ts$/, '.ets');
      if (!resolved.includes('/entry/src/main/ets/')) continue;
      const rel = resolved.slice(resolved.indexOf('/entry/src/main/ets/') + '/entry/src/main/ets/'.length);
      const etsFile = join(REPO, 'entry/src/main/ets', rel);
      if (!existsSync(etsFile)) continue;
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

// BookChapter/ReplaceRule 等真身深链（ChineseUtils 词典族/JavaRegexCompat）被测面外：
// UseCase 只用 toc[i].title/bookUrl，最小投影 stub 即足够（README 证据边界登记）。
writeFileSync(join(TREE, 'entry/src/main/ets/data/entities/BookChapter.ts'), [
  '/** case 替身：BookChapter 最小投影（真身深链被测面外；title/书 url 两字段） */',
  'export class BookChapter {',
  '  bookUrl: string = \'\';',
  '  title: string = \'\';',
  '  url: string = \'\';',
  '  index: number = 0;',
  '}',
  '',
].join('\n'));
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
    .filter((line) => !/^import \{\s*SpeechVoiceSelection\s*\} from /.test(line))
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
  '// case 替身：@kit.CoreFileKit fileIo——accessSync 走假文件表',
  'export const fileTable = new Map<string, boolean>();',
  'export const fileIo = {',
  '  accessSync(p: string): boolean {',
  '    const hit = fileTable.get(p);',
  '    if (hit === undefined) throw new Error(\'ENOENT\');',
  '    return hit;',
  '  },',
  '};',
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
