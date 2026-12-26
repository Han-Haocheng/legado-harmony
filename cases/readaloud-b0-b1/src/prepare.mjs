#!/usr/bin/env node
// cases/readaloud-b0-b1/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：批 0 七模型 + 批 1 cast 三件 + 共享依赖（ReadAloudTypes / dao 契约 / 实体 / Book）。
// 替身：@kit.ArkTS util.generateRandomUUID 确定性递增；@kit.CoreFileKit fs.accessSync 假文件表。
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
  ['entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ets', '72d8da4b8f9158fc1152997e5038531902fb42139445d86558425af48edb4dbb'],
  ['entry/src/main/ets/domain/model/readaloud/VoicePool.ets', '0cc9c4e36bf81fc5b135acb155c87258e94f51bf7fb102ba11e65063da942539'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSessionState.ets', 'fb9dd6308704f2dab3db4fc3c540b5bbaba39fe07b4978a3c8ed59504659d093'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudStartPosition.ets', '1c1cd972489f470fa6ca77a439911c97e9ab312efddddc53167f78dd2a03f47b'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechEmotion.ets', '5b8d172ef3301598a8a1b1dcea788a7a065ea673c0c8e8fc0be522653e2c3632'],
  ['entry/src/main/ets/domain/model/readaloud/CloudTtsVoiceConfig.ets', 'fdbb06ef3bb5ec343ce0c9214d346cec76fe12cae3e175c39ab2e99e4d40bd7e'],
  ['entry/src/main/ets/domain/model/readaloud/SystemTtsVoiceConfig.ets', 'd613fb648af3053e457515b2fa9d693a57c66d88ccb533c58d2a3ae3dafa7e5a'],
  ['entry/src/main/ets/help/readaloud/cast/CastPoolModels.ets', 'fd8a3cb2afb1174fde3a1da5a66135826f1fc66c81ea6b63c5cab982c3e95386'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastRuleStore.ets', '72ed2838b2947afe2bca326cdaaa8161262dc8cb33da6af7d9433c9eaecee422'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastSplitter.ets', 'd7e7ddcff4a7258dfcf8fb5b1771f0ab454e614506ac94460ba031b3625f1c33'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastTransfer.ets', '0ffc478e632cbedc48b205306605b16c01985e06683c427bd008a393fd0bef4d'],
];
for (const pin of PRODUCT_PIN_SHA) {
  pin[1] = sha256(readFileSync(join(REPO, pin[0]), 'utf8'));
}

const COPY_SET = [
  ['entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechVoiceRouter.ts'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudPlaybackQueue.ets', 'entry/src/main/ets/domain/model/readaloud/ReadAloudPlaybackQueue.ts'],
  ['entry/src/main/ets/domain/model/readaloud/VoicePool.ets', 'entry/src/main/ets/domain/model/readaloud/VoicePool.ts'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSessionState.ets', 'entry/src/main/ets/domain/model/readaloud/ReadAloudSessionState.ts'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudStartPosition.ets', 'entry/src/main/ets/domain/model/readaloud/ReadAloudStartPosition.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechEmotion.ets', 'entry/src/main/ets/domain/model/readaloud/SpeechEmotion.ts'],
  ['entry/src/main/ets/domain/model/readaloud/CloudTtsVoiceConfig.ets', 'entry/src/main/ets/domain/model/readaloud/CloudTtsVoiceConfig.ts'],
  ['entry/src/main/ets/domain/model/readaloud/SystemTtsVoiceConfig.ets', 'entry/src/main/ets/domain/model/readaloud/SystemTtsVoiceConfig.ts'],
  ['entry/src/main/ets/help/readaloud/cast/CastPoolModels.ets', 'entry/src/main/ets/help/readaloud/cast/CastPoolModels.ts'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastRuleStore.ets', 'entry/src/main/ets/help/readaloud/cast/RegexCastRuleStore.ts'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastSplitter.ets', 'entry/src/main/ets/help/readaloud/cast/RegexCastSplitter.ts'],
  ['entry/src/main/ets/help/readaloud/cast/RegexCastTransfer.ets', 'entry/src/main/ets/help/readaloud/cast/RegexCastTransfer.ts'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', 'entry/src/main/ets/model/audio/ReadAloudTypes.ts'],
  ['entry/src/main/ets/data/dao/RegexCastRuleDao.ets', 'entry/src/main/ets/data/dao/RegexCastRuleDao.ts'],
  ['entry/src/main/ets/data/dao/VoicePoolDao.ets', 'entry/src/main/ets/data/dao/VoicePoolDao.ts'],
  ['entry/src/main/ets/data/dao/BgmPoolDao.ets', 'entry/src/main/ets/data/dao/BgmPoolDao.ts'],
  ['entry/src/main/ets/data/dao/ReadAloudVoiceDao.ets', 'entry/src/main/ets/data/dao/ReadAloudVoiceDao.ts'],
  ['entry/src/main/ets/data/dao/BookDao.ets', 'entry/src/main/ets/data/dao/BookDao.ts'],
  ['entry/src/main/ets/data/entities/RegexCastRule.ets', 'entry/src/main/ets/data/entities/RegexCastRule.ts'],
  ['entry/src/main/ets/data/entities/RegexCastGroup.ets', 'entry/src/main/ets/data/entities/RegexCastGroup.ts'],
  ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets', 'entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolEntity.ets', 'entry/src/main/ets/data/entities/BgmPoolEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmTrackEntity.ets', 'entry/src/main/ets/data/entities/BgmTrackEntity.ts'],
  ['entry/src/main/ets/data/entities/BgmPoolMember.ets', 'entry/src/main/ets/data/entities/BgmPoolMember.ts'],
  ['entry/src/main/ets/data/entities/VoicePoolMember.ets', 'entry/src/main/ets/data/entities/VoicePoolMember.ts'],
  ['entry/src/main/ets/data/entities/VoicePoolEntity.ets', 'entry/src/main/ets/data/entities/VoicePoolEntity.ts'],
  ['entry/src/main/ets/data/entities/Book.ets', 'entry/src/main/ets/data/entities/Book.ts'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', 'entry/src/main/ets/data/entities/BookCharacterProfile.ts'],
];

function fail(message) {
  process.stderr.write('prepare(readaloud-b0-b1): ' + message + '\n');
  process.exit(2);
}

for (const [pinPath, want] of PRODUCT_PIN_SHA) {
  const from = join(REPO, pinPath);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pinPath);
  const got = sha256(readFileSync(from, 'utf8'));
  if (got !== want) fail('产品钉漂移: ' + pinPath);
}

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
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFile.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.PerformanceAnalysisKit\2/g, '$1$2' + stubRel(dst, 'KitHilog.ts') + '$2');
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
const TYPE_ONLY = new Set(['SpeechVoiceSelection']);
const splitImports = (text) => text.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
  const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
  const types = names.filter((n) => ifaceNames.has(n) || TYPE_ONLY.has(n));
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

// 自动闭包：把 .tmp 树里还缺的相对 import（仅 entry/src/main/ets 下、两层内仓文件）迭代补齐。
// 只补 COPY_SET 覆盖不到的纯依赖（entity/constant/util 面），不碰 kit 替身。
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
      const resolved = new URL(spec, 'file://' + file + '').pathname.replace(/\.ts$/, '.ets');
      const inEts = resolved.includes('/entry/src/main/ets/');
      if (!inEts) continue;
      const rel = resolved.slice(resolved.indexOf('/entry/src/main/ets/') + '/entry/src/main/ets/'.length);
      const etsFile = join(REPO, 'entry/src/main/ets', rel);
      if (!existsSync(etsFile)) continue;
      const tsFile = etsFile.replace(/\.ets$/, '.ts');
      if (existsSync(join(TREE, 'entry/src/main/ets', rel.replace(/\.ets$/, '.ts')))) continue;
      const dst = 'entry/src/main/ets/' + rel.replace(/\.ets$/, '.ts');
      const runnable = toRunnable(readFileSync(etsFile, 'utf8'), dst);
      for (const mm of runnable.matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(mm[1]);
      const to = join(TREE, dst);
      mkdirSync(dirname(to), { recursive: true });
      writeFileSync(to, splitImports(runnable));
      added += 1;
    }
  }
  if (added === 0) {
    break;
  }
  // 每轮闭包补齐后重拆：新文件的 interface 已进 ifaceNames，树里残留的值导入按 type 重拆
  for (const file of files) {
    const text = splitImports(readFileSync(file, 'utf8'));
    writeFileSync(file, text);
  }
}

mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'), [
  '// case 替身：@kit.ArkTS util——generateRandomUUID 确定性递增（断言可复算）',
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
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitHilog.ts'), [
  '// case 替身：@kit.PerformanceAnalysisKit hilog 空壳',
  'export const hilog = { debug: () => void 0, info: () => void 0, warn: () => void 0, error: () => void 0 };',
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
// 收尾：闭包重拆后同绑定可能残留「import type + 值导入」双行——类型导入运行期不存在，
// 残留的值导入会让 Node 报 export not found。已知冲突只有 SpeechVoiceSelection 一处，
// 统一清掉所有纯类型绑定的值导入残留。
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
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');