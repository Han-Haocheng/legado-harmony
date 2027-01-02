#!/usr/bin/env node
// cases/b3-repoimpl-wave2/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：3 个 Impl + port 契约 + gateway + DAO + 领域模型 + help/config + help/book 依赖。
// 替身：@kit.CoreFileKit = 内存文件系统；@kit.PerformanceAnalysisKit/@kit.ArkTS = 空壳。
// fail-closed：任一被测文件缺失 exit 2。
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const COPY_SET = [
  ['entry/src/main/ets/data/repository/BookGroupMutationRepository.ets', 'entry/src/main/ets/data/repository/BookGroupMutationRepository.ts'],
  ['entry/src/main/ets/data/repository/BookGroupMutationRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookGroupMutationRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookImportRepository.ets', 'entry/src/main/ets/data/repository/BookImportRepository.ts'],
  ['entry/src/main/ets/data/repository/BookImportRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookImportRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookExportSettingsRepository.ets', 'entry/src/main/ets/data/repository/BookExportSettingsRepository.ts'],
  ['entry/src/main/ets/data/repository/BookExportSettingsRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookExportSettingsRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/TagGroupRuleApplier.ets', 'entry/src/main/ets/data/repository/TagGroupRuleApplier.ts'],
  ['entry/src/main/ets/domain/gateway/BookGroupMutationGateway.ets', 'entry/src/main/ets/domain/gateway/BookGroupMutationGateway.ts'],
  ['entry/src/main/ets/domain/gateway/BookExportSettingsGateway.ets', 'entry/src/main/ets/domain/gateway/BookExportSettingsGateway.ts'],
  ['entry/src/main/ets/domain/model/BookGroupMutation.ets', 'entry/src/main/ets/domain/model/BookGroupMutation.ts'],
  ['entry/src/main/ets/data/dao/BookDao.ets', 'entry/src/main/ets/data/dao/BookDao.ts'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', 'entry/src/main/ets/data/dao/BookChapterDao.ts'],
  ['entry/src/main/ets/data/dao/BookGroupDao.ets', 'entry/src/main/ets/data/dao/BookGroupDao.ts'],
  ['entry/src/main/ets/data/dao/TagGroupRuleDao.ets', 'entry/src/main/ets/data/dao/TagGroupRuleDao.ts'],
  ['entry/src/main/ets/data/BookGroupDaoImpl.ets', 'entry/src/main/ets/data/BookGroupDaoImpl.ts'],
  ['entry/src/main/ets/data/TagGroupRuleDaoImpl.ets', 'entry/src/main/ets/data/TagGroupRuleDaoImpl.ts'],
  ['entry/src/main/ets/help/book/BookExtensions.ets', 'entry/src/main/ets/help/book/BookExtensions.ts'],
  ['entry/src/main/ets/utils/ConvertExtensions.ets', 'entry/src/main/ets/utils/ConvertExtensions.ts'],
  ['entry/src/main/ets/help/config/AppConfigStore.ets', 'entry/src/main/ets/help/config/AppConfigStore.ts'],
  ['entry/src/main/ets/help/config/ConfigPrefs.ets', 'entry/src/main/ets/help/config/ConfigPrefs.ts'],
  ['entry/src/main/ets/help/config/SettingsWriter.ets', 'entry/src/main/ets/help/config/SettingsWriter.ts'],
  ['entry/src/main/ets/help/config/settings/BookExportSettings.ets', 'entry/src/main/ets/help/config/settings/BookExportSettings.ts'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', 'entry/src/main/ets/help/config/settings/SettingsEnums.ts'],
  ['entry/src/main/ets/constant/PreferKey.ets', 'entry/src/main/ets/constant/PreferKey.ts'],
  ['entry/src/main/ets/constant/BookType.ets', 'entry/src/main/ets/constant/BookType.ts'],
  ['entry/src/main/ets/constant/PageAnim.ets', 'entry/src/main/ets/constant/PageAnim.ts'],
  ['entry/src/main/ets/common/Constants.ets', 'entry/src/main/ets/common/Constants.ts'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'entry/src/main/ets/utils/MD5Utils.ts'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets', 'entry/src/main/ets/utils/JavaRegexCompat.ts'],
  ['entry/src/main/ets/utils/kt/KtRegex.ets', 'entry/src/main/ets/utils/kt/KtRegex.ts'],
  ['entry/src/main/ets/service/localBook/import/Models.ets', 'entry/src/main/ets/service/localBook/import/Models.ts'],
  ['entry/src/main/ets/service/localBook/import/Utils.ets', 'entry/src/main/ets/service/localBook/import/Utils.ts'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', 'entry/src/main/ets/service/source/engine/Utils.ts'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', 'entry/src/main/ets/data/entities/ReplaceRule.ts'],
  ['entry/src/main/ets/utils/RegexDeadlineSequence.ets', 'entry/src/main/ets/utils/RegexDeadlineSequence.ts'],
  ['entry/src/main/ets/exception/RegexTimeoutException.ets', 'entry/src/main/ets/exception/RegexTimeoutException.ts'],
  ['entry/src/main/ets/utils/AppLog.ets', 'entry/src/main/ets/utils/AppLog.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
  ['entry/src/main/ets/utils/StringUtils.ets', 'entry/src/main/ets/utils/StringUtils.ts'],
  ['entry/src/main/ets/utils/EncoderUtils.ets', 'entry/src/main/ets/utils/EncoderUtils.ts'],
  ['entry/src/main/ets/help/http/Zlib.ets', 'entry/src/main/ets/help/http/Zlib.ts'],
  ['entry/src/main/ets/data/model/BookChapterCacheInfo.ets', 'entry/src/main/ets/data/model/BookChapterCacheInfo.ts'],
  ['entry/src/main/ets/data/entities/Book.ets', 'entry/src/main/ets/data/entities/Book.ts'],
  ['entry/src/main/ets/data/entities/BookGroup.ets', 'entry/src/main/ets/data/entities/BookGroup.ts'],
  ['entry/src/main/ets/data/entities/TagGroupRule.ets', 'entry/src/main/ets/data/entities/TagGroupRule.ts'],
];

function fail(message) {
  process.stderr.write('prepare(b3-repoimpl-wave2): ' + message + '\n');
  process.exit(2);
}

// 产品文件钉（#459 钉形①；判据主源 scripts/check-case-pin-drift.mjs 头部）——本处只提供数据，
// 断言实现只有一份 = scripts/case-product-pin.mjs#assertProductPins（AGENTS.md §5.1；#541 的内联 sha256 循环已并回此处）。
// 产品再改必须复跑本 case 并刷新钉值；#340 追加 BookExtensions.ets（本 case 复制它作产品真身依赖）。
assertProductPins({
  selfRoot: REPO,
  caseDir: join(HERE, '..'),
  fail,
  pins: [
    ['entry/src/main/ets/data/repository/BookGroupMutationRepository.ets',
     '2ff43e6c8e9ea5ace7da8bc775fa747b75088cac7698b4bb9957ea2e26993745'],
    ['entry/src/main/ets/data/repository/BookGroupMutationRepositoryImpl.ets',
     '9517b42c079e9b80563aa75f5f07f084c003690b29ad27f393050b55b88d4f6f'],
    ['entry/src/main/ets/help/book/BookExtensions.ets',
     '97f82f722476e920b4c507f58ece3f4b1548b6e5c9824690d1af610580e19ace'],
    ['entry/src/main/ets/utils/ConvertExtensions.ets',
     'e7ec1c451295b1575a5dcf24428f977609d7df54195af8467e116f59d9978417'],
    ['entry/src/main/ets/service/source/engine/Utils.ets',
     '3a099f5b40a57b30a7fb57aab254d3e54aece456f16d9d8964e2fbec05fbe8d9'],
    ['entry/src/main/ets/service/localBook/import/Utils.ets',
     'ff3e4a65939addedf35a3288db68ba8b9652692d837dd2b1fecc4cc8e9b9777d'],
    ['entry/src/main/ets/help/book/BookHelp.ets',
     '65474dd06ec1f9ad5d79a5cfee7aa93c8ad93e264a0f041072becd1520123883'],
    ['entry/src/main/ets/data/dao/BookChapterDao.ets',
     '76750ceb725e6428b0ae2102074e73ebd3945cf0e51d14fda9e0926e691321af'],
    ['entry/src/main/ets/utils/StringUtils.ets',
     'c4032ffb3918d77a0e6449de5e7091c80de506775c4c64a5746fd3e5d5e77973'],
    ['entry/src/main/ets/utils/EncoderUtils.ets',
     'b48b281ee4d778c311bd069e6bb8c57ea1d19318a3ed452c3698c414d5fbadaf'],
    ['entry/src/main/ets/help/http/Zlib.ets',
     'ecf2a978f29e6cb5a8cd4bdce2f4d6463e18035716163b8792841623c7ebaf15'],
    ['entry/src/main/ets/data/entities/Book.ets',
     'a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581'],
    ['entry/src/main/ets/constant/PageAnim.ets',
     '0b557b05864d8915f71362067bd2f5df6a6a2c315ee1fe3272dff243cb7e3f40'],
    ['entry/src/main/ets/service/localBook/import/Models.ets',
     'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
  ],
});

// 第一遍：读源 + 收集 export interface 名 + 实体名（实体只作类型面，import type 擦除）
const rendered = new Map();
const ifaceNames = new Set();
const TYPE_ONLY = new Set(['BookChapter', 'ConfigValue', 'ConfigPrefStore']);
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  rendered.set(dst, toRunnable(readFileSync(from, 'utf8'), dst));
  for (const m of rendered.get(dst).matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}
function toRunnable(text, dst) {
  const swapped = text.replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const extended = swapped.replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const kit = extended
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFileKit.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.PerformanceAnalysisKit\2/g, '$1$2' + stubRel(dst, 'KitHilog.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, '$1$2' + stubRel(dst, 'KitArkTs.ts') + '$2');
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
/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象 */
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
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
// 第二遍：拆 import——绑定名落在接口集/实体集里的移进 import type
const splitImports = (text) => text.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
  const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
  const types = names.filter((n) => ifaceNames.has(n) || TYPE_ONLY.has(n));
  const values = names.filter((n) => !ifaceNames.has(n) && !TYPE_ONLY.has(n));
  const parts = [];
  if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
  if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
  return parts.join('\n');
});

rmSync(join(HERE, '..', '.tmp'), { recursive: true, force: true });
for (const [, dst] of COPY_SET) {
  const to = join(TREE, dst);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, splitImports(rendered.get(dst)));
}
// 实体类型面替身：只给未复制的实体写（已在 COPY_SET 的实体用真身，场景可构造实例）
mkdirSync(join(TREE, 'entry/src/main/ets/data/entities'), { recursive: true });
const copiedEntities = new Set(COPY_SET.filter(([src]) => src.includes('/data/entities/')).map(([src]) => src.split('/').pop().replace('.ets', '')));
for (const name of ['BookChapter']) {
  if (!copiedEntities.has(name)) {
    writeFileSync(join(TREE, 'entry/src/main/ets/data/entities/' + name + '.ts'), 'export type ' + name + ' = Record<string, unknown>;\n');
  }
}
// 替身：内存文件系统 + 空壳 kit（README 证据边界）
mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
// AppDatabase 事务替身（#541）：真身 AppDatabase.ets 依赖 @kit.AbilityKit/@kit.ArkData/@kit.BasicServicesKit，
// Node 语料无法承载，且真身的 withTransaction 是 RDB 同步句柄面（.beginTransaction/commit/rollBack），
// 故不复制真身，改为写一个同 API 面的替身文件：init/getStore 空转，withTransaction 语义与真身
// :363-381 同形（正常返回 commit / 抛错 rollBack 后重抛 / 嵌套复用外层），并挂 begin/commit/rollback
// 计数给 scenarios 断言「事务语义可断言」。
writeFileSync(join(TREE, 'entry/src/main/ets/data/AppDatabase.ts'), [
  '// case 替身：AppDatabase 事务面（#541）—— API 面对齐真身 data/AppDatabase.ets:344-381，',
  '// 非 RDB：不做任何 SQL，只承载事务语义与计数（README 证据边界）',
  'export class AppDatabase {',
  '  static beginCount = 0;',
  '  static commitCount = 0;',
  '  static rollbackCount = 0;',
  '  private static depth = 0;',
  '  static async init(): Promise<void> { return; }',
  '  static getStore(): object { return {}; }',
  '  static async withTransaction<T>(fn: () => Promise<T>): Promise<T> {',
  '    if (AppDatabase.depth > 0) { return fn(); }',
  '    AppDatabase.beginCount += 1;',
  '    AppDatabase.depth = 1;',
  '    try {',
  '      const result: T = await fn();',
  '      AppDatabase.commitCount += 1;',
  '      return result;',
  '    } catch (err) {',
  '      AppDatabase.rollbackCount += 1;',
  '      throw err as Error;',
  '    } finally {',
  '      AppDatabase.depth = 0;',
  '    }',
  '  }',
  '}',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFileKit.ts'), [
  '// case 替身：@kit.CoreFileKit 内存文件系统（fileIo 同步面子集；README 证据边界）',
  'const files = new Map<string, string>();',
  'const fdMap = new Map<number, string>();',
  'let fdSeq = 0;',
  'const dirs = new Set<string>();',
  'function norm(p: string): string { return p; }',
  'export const OpenMode = { READ_ONLY: 1, WRITE_ONLY: 2, READ_WRITE: 3, CREATE: 4, TRUNC: 8 };',
  'export const fileIo = {',
  "  accessSync(p: string): void { if (!files.has(norm(p)) && !dirs.has(norm(p))) throw new Error('ENOENT ' + p); },",
  '  listFileSync(p: string): string[] {',
  "    const prefix = norm(p).endsWith('/') ? norm(p) : norm(p) + '/';",
  '    const names: string[] = [];',
  "    for (const k of files.keys()) if (k.startsWith(prefix)) names.push(k.slice(prefix.length).split('/')[0]);",
  "    for (const d of dirs) if (d.startsWith(prefix)) names.push(d.slice(prefix.length).split('/')[0]);",
  '    return [...new Set(names)];',
  '  },',
  '  statSync(p: string): { isDirectory: () => boolean; isFile: () => boolean; size: number } {',
  "    if (files.has(norm(p))) return { isDirectory: () => false, isFile: () => true, size: (files.get(norm(p)) ?? '').length };",
  '    if (dirs.has(norm(p))) return { isDirectory: () => true, isFile: () => false, size: 0 };',
  "    throw new Error('ENOENT ' + p);",
  '  },',
  '  readTextSync(p: string, _opts?: Record<string, Object>): string {',
  "    if (!files.has(norm(p))) throw new Error('ENOENT ' + p);",
  "    return files.get(norm(p)) ?? '';",
  '  },',
  '  mkdirSync(p: string, recursive?: boolean): void {',
  '    let cur = norm(p);',
  "    for (const part of cur.split('/')) if (part !== '') dirs.add(cur.slice(0, cur.indexOf(part) + part.length));",
  "    if (recursive !== true && dirs.has(cur)) throw new Error('EEXIST ' + p);",
  '  },',
  "  unlinkSync(p: string): void { if (!files.delete(norm(p))) throw new Error('ENOENT ' + p); },",
  '  rmdirSync(p: string): void {',
  "    const prefix = norm(p) + '/';",
  '    for (const k of [...files.keys()]) if (k.startsWith(prefix)) files.delete(k);',
  '    for (const d of [...dirs]) if (d === norm(p) || d.startsWith(prefix)) dirs.delete(d);',
  "    if (dirs.has(norm(p)) && !dirs.delete(norm(p))) throw new Error('ENOENT ' + p);",
  '  },',
  '  renameSync(from: string, to: string): void {',
  "    if (!files.has(norm(from))) throw new Error('ENOENT ' + from);",
  "    files.set(norm(to), files.get(norm(from)) ?? '');",
  '    files.delete(norm(from));',
  '  },',
  '  copyFileSync(from: string, to: string): void {',
  "    if (!files.has(norm(from))) throw new Error('ENOENT ' + from);",
  "    files.set(norm(to), files.get(norm(from)) ?? '');",
  '  },',
  '  openSync(p: string, _mode: number): { fd: number } {',
  "    if (!files.has(norm(p))) files.set(norm(p), '');",
  '    fdSeq += 1;',
  '    fdMap.set(fdSeq, norm(p));',
  '    return { fd: fdSeq };',
  '  },',
  '  writeSync(fd: number, content: string): void {',
  '    const target = fdMap.get(fd);',
  "    if (target === undefined) throw new Error('EBADF');",
  '    files.set(target, String(content));',
  '  },',
  '  closeSync(fd: number): void { fdMap.delete(fd); },',
  '};',
  '',
].join('\n'));
mkdirSync(join(TREE, 'entry/src/main/ets/help/book'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/help/book/BookHelp.ts'), [
  '// case 替身：BookHelp.updateCacheFolder/clearCache 边界桩（本 case 不测 BookHelp 内容/图片缓存；',
  '// 真实实现与 golden 见 cases/bookhelp-content；findAndRebind 的缓存目录迁移不在本 case 断言内）。',
  'export class BookHelp {',
  '  static updateCacheFolder(_oldBook: any, _newBook: any): void {}',
  '  static clearCache(_book: any): void {}',
  '}',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitHilog.ts'), '// case 替身：hilog 空壳（Logger 只在异常路径打日志）\nexport const hilog = { debug: () => void 0, info: () => void 0, warn: () => void 0, error: () => void 0 };\n');
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'), '// case 替身：@kit.ArkTS 空壳\nexport const util: Record<string, Object> = {};\n');
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
