#!/usr/bin/env node
// cases/b3-repoimpl-wave1/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：4 个 cache 族 Impl + port 契约 + gateway + DAO + 实体 + 领域模型 + help/utils 依赖。
// 替身：@kit.CoreFileKit = 内存文件系统（fileIo 同步面）；@kit.PerformanceAnalysisKit/@kit.ArkTS = 空壳。
// fail-closed：任一被测文件缺失 exit 2。
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const COPY_SET = [
  ['entry/src/main/ets/data/repository/BookCacheCleanupRepository.ets', 'entry/src/main/ets/data/repository/BookCacheCleanupRepository.ts'],
  ['entry/src/main/ets/data/repository/BookCacheCleanupRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookCacheCleanupRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookCacheManageRepository.ets', 'entry/src/main/ets/data/repository/BookCacheManageRepository.ts'],
  ['entry/src/main/ets/data/repository/BookCacheManageRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookCacheManageRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookContentProcessRepository.ets', 'entry/src/main/ets/data/repository/BookContentProcessRepository.ts'],
  ['entry/src/main/ets/data/repository/BookContentProcessRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookContentProcessRepositoryImpl.ts'],
  ['entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ets', 'entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ts'],
  ['entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ets', 'entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ts'],
  ['entry/src/main/ets/domain/gateway/BookCacheCleanupGateway.ets', 'entry/src/main/ets/domain/gateway/BookCacheCleanupGateway.ts'],
  ['entry/src/main/ets/domain/gateway/BookCacheMaintenanceGateway.ets', 'entry/src/main/ets/domain/gateway/BookCacheMaintenanceGateway.ts'],
  ['entry/src/main/ets/domain/gateway/BookContentProcessGateway.ets', 'entry/src/main/ets/domain/gateway/BookContentProcessGateway.ts'],
  ['entry/src/main/ets/data/dao/BookDao.ets', 'entry/src/main/ets/data/dao/BookDao.ts'],
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', 'entry/src/main/ets/data/dao/BookChapterDao.ts'],
  ['entry/src/main/ets/data/dao/BookGroupDao.ets', 'entry/src/main/ets/data/dao/BookGroupDao.ts'],
  ['entry/src/main/ets/data/dao/BookContentProcessDao.ets', 'entry/src/main/ets/data/dao/BookContentProcessDao.ts'],
  ['entry/src/main/ets/common/Constants.ets', 'entry/src/main/ets/common/Constants.ts'],
  ['entry/src/main/ets/constant/BookType.ets', 'entry/src/main/ets/constant/BookType.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
  ['entry/src/main/ets/utils/StringUtils.ets', 'entry/src/main/ets/utils/StringUtils.ts'],
  ['entry/src/main/ets/utils/EncoderUtils.ets', 'entry/src/main/ets/utils/EncoderUtils.ts'],
  ['entry/src/main/ets/help/http/Zlib.ets', 'entry/src/main/ets/help/http/Zlib.ts'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'entry/src/main/ets/utils/MD5Utils.ts'],
  ['entry/src/main/ets/data/dao/HighlightTagRuleDao.ets', 'entry/src/main/ets/data/dao/HighlightTagRuleDao.ts'],
  ['entry/src/main/ets/data/dao/HighlightRuleDao.ets', 'entry/src/main/ets/data/dao/HighlightRuleDao.ts'],
  ['entry/src/main/ets/data/dao/TagGroupRuleDao.ets', 'entry/src/main/ets/data/dao/TagGroupRuleDao.ts'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets', 'entry/src/main/ets/utils/JavaRegexCompat.ts'],
  ['entry/src/main/ets/utils/kt/KtRegex.ets', 'entry/src/main/ets/utils/kt/KtRegex.ts'],
  ['entry/src/main/ets/data/model/BookChapterCacheInfo.ets', 'entry/src/main/ets/data/model/BookChapterCacheInfo.ts'],
  ['entry/src/main/ets/domain/model/CacheMaintenanceRules.ets', 'entry/src/main/ets/domain/model/CacheMaintenanceRules.ts'],
  ['entry/src/main/ets/domain/model/CacheMaintenanceIssue.ets', 'entry/src/main/ets/domain/model/CacheMaintenanceIssue.ts'],
  ['entry/src/main/ets/help/book/BookExtensions.ets', 'entry/src/main/ets/help/book/BookExtensions.ts'],
  ['entry/src/main/ets/utils/ConvertExtensions.ets', 'entry/src/main/ets/utils/ConvertExtensions.ts'],
  ['entry/src/main/ets/utils/FileUtils.ets', 'entry/src/main/ets/utils/FileUtils.ts'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'entry/src/main/ets/utils/MD5Utils.ts'],
  ['entry/src/main/ets/utils/AppLog.ets', 'entry/src/main/ets/utils/AppLog.ts'],
  ['entry/src/main/ets/service/localBook/Utils.ets', 'entry/src/main/ets/service/localBook/Utils.ts'],
  ['entry/src/main/ets/service/localBook/import/Models.ets', 'entry/src/main/ets/service/localBook/import/Models.ts'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', 'entry/src/main/ets/exception/NoStackTraceException.ts'],
  ['entry/src/main/ets/service/localBook/import/Utils.ets', 'entry/src/main/ets/service/localBook/import/Utils.ts'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', 'entry/src/main/ets/service/source/engine/Utils.ts'],
];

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

/** import 后缀 .ets → .ts；无扩展名相对导入补 .ts；@kit → 替身；enum 展开 */
function stubRel(dst, stubName) {
  // dst 形如 entry/src/main/ets/<sub>/<File>.ts；stubs 固定在 entry/src/main/ets/stubs/<stubName>
  const dir = dst.slice(0, dst.lastIndexOf('/'));
  const fromDir = dir.replace(/^entry\/src\/main\/ets/, 'ets-root');
  const depth = fromDir === 'ets-root' ? 0 : fromDir.replace('ets-root/', '').split('/').length;
  const up = [];
  for (let i = 0; i < depth; i++) up.push('..');
  return up.join('/') + (up.length > 0 ? '/' : '') + 'stubs/' + stubName;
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

function fail(message) {
  process.stderr.write('prepare(b3-repoimpl-wave1): ' + message + '\n');
  process.exit(2);
}

// #459 钉形①（2026-12-16 #340 补）：本 case 把 BookExtensions.ets 复制成产品真身依赖，但此前没有 sha 钉
// （check-case-pin-drift --changed 报 dep-unpinned）。补钉后产品文件变更即 fail-closed 退 2，强制复跑本 case；
// 判据主源 = scripts/check-case-pin-drift.mjs 头部（本处只给钉值数据，不另立判据）。
assertProductPins({
  selfRoot: REPO,
  caseDir: join(HERE, '..'),
  fail,
  pins: [
  ['entry/src/main/ets/data/dao/BookChapterDao.ets', '76750ceb725e6428b0ae2102074e73ebd3945cf0e51d14fda9e0926e691321af'],
    ['entry/src/main/ets/data/repository/BookContentProcessRepositoryImpl.ets', '4339a1658708ad44d922375b01fc81a696dbed833b52ce37e798bc364aa35e98'],
    ['entry/src/main/ets/help/book/BookExtensions.ets',
     '97f82f722476e920b4c507f58ece3f4b1548b6e5c9824690d1af610580e19ace'],
    ['entry/src/main/ets/utils/ConvertExtensions.ets',
     'e7ec1c451295b1575a5dcf24428f977609d7df54195af8467e116f59d9978417'],
    ['entry/src/main/ets/service/source/engine/Utils.ets',
     '3a099f5b40a57b30a7fb57aab254d3e54aece456f16d9d8964e2fbec05fbe8d9'],
    ['entry/src/main/ets/service/localBook/import/Utils.ets',
     'ff3e4a65939addedf35a3288db68ba8b9652692d837dd2b1fecc4cc8e9b9777d'],
    ['entry/src/main/ets/service/localBook/Utils.ets',
     '093fcdde9b38273a12424e4a8014cf1c7980ce412bdf77a7ae5802c6cbede8b8'],
    ['entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ets',
     'c420c9691b3506783617fa757d956ed5be962138cdbfee26d42aa0b632501701'],
    ['entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ets',
     '4306e53a533028082f4443db30c2c76c907815a7d3273f98d3d40b77b6906d06'],
    ['entry/src/main/ets/service/localBook/import/Models.ets',
     'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
    ['entry/src/main/ets/exception/NoStackTraceException.ets',
     '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
    ['entry/src/main/ets/utils/StringUtils.ets',
     'c4032ffb3918d77a0e6449de5e7091c80de506775c4c64a5746fd3e5d5e77973'],
    ['entry/src/main/ets/utils/EncoderUtils.ets',
     'b48b281ee4d778c311bd069e6bb8c57ea1d19318a3ed452c3698c414d5fbadaf'],
    ['entry/src/main/ets/help/http/Zlib.ets',
     'ecf2a978f29e6cb5a8cd4bdce2f4d6463e18035716163b8792841623c7ebaf15'],
  ],
});

// 第一遍：读源 + 收集 export interface 名（strip-types 擦接口 → import 它们必须写 import type）
const rendered = new Map();
const ifaceNames = new Set();
const TYPE_ONLY = new Set(['Book', 'BookGroup', 'BookChapter', 'BookContentProcess', 'BookChapterCacheInfo', 'TagGroupRule', 'HighlightTagRule', 'HighlightRule', 'ReplaceRule']);
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  rendered.set(dst, toRunnable(readFileSync(from, 'utf8'), dst));
  for (const m of rendered.get(dst).matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}
// 第二遍：拆 import——绑定名落在接口集里的移进 import type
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
// 替身：内存文件系统（fileIo 同步面）+ 空壳 kit——真身 fileIo 调用跑在内存 FS 上（README 证据边界）
mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFileKit.ts'), [
  "// case 替身：@kit.CoreFileKit 内存文件系统（fileIo 同步面子集；README 证据边界）",
  "// 可证范围：listFile/stat/readText/writeText/unlink/rmdir/mkdir/rename 的路径语义与真身一致；",
  "// 失效范围：fd 语义简化（writeSync 直接落内存）、权限位与并发语义不在本 case 证明内。",
  "const files = new Map<string, string>();",
  "const fdMap = new Map<number, string>();",
  "let fdSeq = 0;",
  "const dirs = new Set<string>();",
  "function norm(p: string): string { return p; }",
  "export const OpenMode = { READ_ONLY: 1, WRITE_ONLY: 2, READ_WRITE: 3, CREATE: 4, TRUNC: 8 };",
  "export const fileIo = {",
  "  accessSync(p: string): void { if (!files.has(norm(p)) && !dirs.has(norm(p))) throw new Error('ENOENT ' + p); },",
  "  listFileSync(p: string): string[] {",
  "    const prefix = norm(p).endsWith('/') ? norm(p) : norm(p) + '/';",
  "    const names: string[] = [];",
  "    for (const k of files.keys()) if (k.startsWith(prefix)) names.push(k.slice(prefix.length).split('/')[0]);",
  "    for (const d of dirs) if (d.startsWith(prefix)) names.push(d.slice(prefix.length).split('/')[0]);",
  "    return [...new Set(names)];",
  "  },",
  "  statSync(p: string): { isDirectory: () => boolean; isFile: () => boolean; size: number } {",
  "    if (files.has(norm(p))) return { isDirectory: () => false, isFile: () => true, size: (files.get(norm(p)) ?? '').length };",
  "    if (dirs.has(norm(p))) return { isDirectory: () => true, isFile: () => false, size: 0 };",
  "    throw new Error('ENOENT ' + p);",
  "  },",
  "  readTextSync(p: string, _opts?: Record<string, Object>): string {",
  "    if (!files.has(norm(p))) throw new Error('ENOENT ' + p);",
  "    return files.get(norm(p)) ?? '';",
  "  },",
  "  mkdirSync(p: string, recursive?: boolean): void {",
  "    let cur = norm(p);",
  "    for (const part of cur.split('/')) if (part !== '') dirs.add(cur.slice(0, cur.indexOf(part) + part.length));",
  "    if (recursive !== true && dirs.has(cur)) throw new Error('EEXIST ' + p);",
  "  },",
  "  unlinkSync(p: string): void { if (!files.delete(norm(p))) throw new Error('ENOENT ' + p); },",
  "  rmdirSync(p: string): void {",
  "    const prefix = norm(p) + '/';",
  "    for (const k of [...files.keys()]) if (k.startsWith(prefix)) files.delete(k);",
  "    for (const d of [...dirs]) if (d === norm(p) || d.startsWith(prefix)) dirs.delete(d);",
  "    if (dirs.has(norm(p)) && !dirs.delete(norm(p))) throw new Error('ENOENT ' + p);",
  "  },",
  "  renameSync(from: string, to: string): void {",
  "    if (!files.has(norm(from))) throw new Error('ENOENT ' + from);",
  "    files.set(norm(to), files.get(norm(from)) ?? '');",
  "    files.delete(norm(from));",
  "  },",
  "  copyFileSync(from: string, to: string): void {",
  "    if (!files.has(norm(from))) throw new Error('ENOENT ' + from);",
  "    files.set(norm(to), files.get(norm(from)) ?? '');",
  "  },",
  "  openSync(p: string, _mode: number): { fd: number } {",
  "    if (!files.has(norm(p))) files.set(norm(p), '');",
  "    fdSeq += 1;",
  "    fdMap.set(fdSeq, norm(p));",
  "    return { fd: fdSeq };",
  "  },",
  "  writeSync(fd: number, content: string): void {",
  "    const target = fdMap.get(fd);",
  "    if (target === undefined) throw new Error('EBADF');",
  "    files.set(target, String(content));",
  "  },",
  "  closeSync(fd: number): void { fdMap.delete(fd); },",
  "};",
  "",
].join('\n'));
mkdirSync(join(TREE, 'entry/src/main/ets/help/book'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/help/book/ContentProcessor.ts'), [
  '// case 替身：ContentProcessor.invalidateSemanticContent（本 case 的 BookContentProcessRepositoryImpl 失效侧写；',
  '// 修订号表/真实缓存由 cases/bookhelp-content s04 与 ContentProcessor 本体覆盖，本处只承接三处调用）。',
  'export class ContentProcessor {',
  '  static invalidateSemanticContent(_bookUrl: string, _chapterIndex: number | null = null): void {}',
  '}',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitHilog.ts'), '// case 替身：hilog 空壳（Logger 只在异常路径打日志）\nexport const hilog = { debug: () => void 0, info: () => void 0, warn: () => void 0, error: () => void 0 };\n');
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'), '// case 替身：@kit.ArkTS 空壳\nexport const util: Record<string, Object> = {};\n');
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
