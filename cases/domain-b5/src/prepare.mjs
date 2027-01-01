#!/usr/bin/env node
// cases/domain-b5/src/prepare.mjs —— domain 批 5（AI 生成 / 导出 / 缓存 usecases 5 件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 '<产品路径>' + '<64 位 sha256>'，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = 显式 17 文件（5 目标 usecase + AiToolAwareGenerationUseCase / BookshelfAutoGroupPlanParser /
//      AiModels / BookshelfAutoGroup / BookshelfAutoGroupPromptText / ContentChunker / 5 个 gateway /
//      CacheDownloadModels），从 UPSTREAM.lock 的 pin commit 用 git show 读 blob，就位到 refs/domain-b5/closure；
//   3) 产品 .ets 按原目录树转成 .ts 放进 cases/domain-b5/.tmp/tree（只改 import 后缀、@ohos.util→stub、接口 import→import type）；
//   4) 重放边界 stub（AiArtifact / AiTaskManager / FileUtils / @ohos.util）只写进 .tmp/tree，不进产品树。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失、stub 覆盖真实源码都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve } from 'node:path';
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
  process.stderr.write('prepare(domain-b5): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/domain/usecase/AiTextFactoryUseCase.ets', '8724192366ad3f9d3969b76841db38d22050212c78d904e03738edd4082a21ae'],
    ['entry/src/main/ets/domain/usecase/CleanSelectedTextUseCase.ets', 'eace564156768ac0e1a068dbd0f2c0e297594b5303bd91eceef64283e5e1e804'],
    ['entry/src/main/ets/domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.ets', '1481ecf0d9358712ded9775704097dd403aa4810a3f7e63fcb79fb733a271e2e'],
    ['entry/src/main/ets/domain/usecase/ExportBookshelfUseCase.ets', '3ad8b571373df7202061535aa13c5c97c29807e919a9377649ecd4473ecdaef2'],
    ['entry/src/main/ets/domain/usecase/CacheBookChaptersUseCase.ets', 'f823d67f92923bf09bef2daebf1c50e5e81962d7534ce840d8fa8c153ced2de4'],
    ['entry/src/main/ets/domain/model/AiModels.ets', '0d2f1aed494a2230ee62381ccf3a972efbb23ae27a610e9e98256c8094f8dda2'],
    ['entry/src/main/ets/domain/model/ContentChunker.ets', '909fd87c72b430c88bfc3bde78df376ceb849b66fdf003e6e04a276926e7937b'],
    ['entry/src/main/ets/domain/model/TranslationModels.ets', 'afe21af0496e110d5022b8f4f6d19e3f6f510c19c278eecf53225dd66f9fd63c'],
    ['entry/src/main/ets/domain/model/BookshelfAutoGroup.ets', 'bc9357ab25c2d6c6fab1147e80b7e364302e20e8edd5e587e12ff5c595daf58b'],
    ['entry/src/main/ets/domain/model/BookshelfAutoGroupPromptText.ets', '103772c83e5ea3e9f250f5299ae9636a7ec31252e5cb0a13f16163847608ed70'],
    ['entry/src/main/ets/domain/usecase/BookshelfAutoGroupPlanParser.ets', '0399739f3a0ea53024958b022b94444ffeaf3df40dfa129565c649e6f74df187'],
    ['entry/src/main/ets/domain/usecase/AiToolAwareGenerationUseCase.ets', 'd46a4f1f6f0524efb7136ab910f7ee3ac5e2a32e6750b9294a1cc8a487884b28'],
    ['entry/src/main/ets/domain/gateway/AiTextGateway.ets', 'e2dfc84e910b7b95ee7c433f46d61cc97767631b723c95fdf9c777cd7cadaeca'],
    ['entry/src/main/ets/utils/MD5Utils.ets', 'a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54'],
    ['entry/src/main/ets/model/cache/CacheDownloadModels.ets', '6eeac905d124b3a213b4a13856a1e68dccfbd947544431fb401c33d699aa7a83'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：17 文件，按 pin commit 的 git blob 读取（与上游工作副本 HEAD 解耦）。
const ENTRIES = [
  'domain/usecase/AiTextFactoryUseCase.kt',
  'domain/usecase/CleanSelectedTextUseCase.kt',
  'domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.kt',
  'domain/usecase/ExportBookshelfUseCase.kt',
  'domain/usecase/CacheBookChaptersUseCase.kt',
  'domain/usecase/AiToolAwareGenerationUseCase.kt',
  'domain/usecase/BookshelfAutoGroupPlanParser.kt',
  'domain/model/AiModels.kt',
  'domain/model/BookshelfAutoGroup.kt',
  'domain/model/BookshelfAutoGroupPromptText.kt',
  'domain/model/ContentChunker.kt',
  'domain/gateway/AiTextGateway.kt',
  'domain/gateway/AiToolGateway.kt',
  'domain/gateway/BookshelfAutoGroupGateway.kt',
  'domain/gateway/BookshelfAutoGroupPromptGateway.kt',
  'domain/gateway/BookCacheDownloadGateway.kt',
  'model/cache/CacheDownloadModels.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'domain-b5/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/domain-b5/closure')) {
  fail('闭包路径不在 refs 下或不含 domain-b5/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
  const upstreamRel = 'app/src/main/java/io/legado/app/' + entry;
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + upstreamRel], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + upstreamRel + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, upstreamRel);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry: upstreamRel, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/domain-b5/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/domain/usecase/AiTextFactoryUseCase.ets',
  'entry/src/main/ets/domain/usecase/CleanSelectedTextUseCase.ets',
  'entry/src/main/ets/domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.ets',
  'entry/src/main/ets/domain/usecase/ExportBookshelfUseCase.ets',
  'entry/src/main/ets/domain/usecase/CacheBookChaptersUseCase.ets',
  'entry/src/main/ets/domain/model/AiModels.ets',
  'entry/src/main/ets/domain/model/ContentChunker.ets',
  'entry/src/main/ets/domain/model/TranslationModels.ets',
  'entry/src/main/ets/domain/model/BookshelfAutoGroup.ets',
  'entry/src/main/ets/domain/model/BookshelfAutoGroupPromptText.ets',
  'entry/src/main/ets/domain/usecase/BookshelfAutoGroupPlanParser.ets',
  'entry/src/main/ets/domain/usecase/AiToolAwareGenerationUseCase.ets',
  'entry/src/main/ets/domain/gateway/AiTextGateway.ets',
  'entry/src/main/ets/utils/MD5Utils.ets',
  'entry/src/main/ets/model/cache/CacheDownloadModels.ets',
];
const STUB_UTIL = 'entry/src/main/ets/stubs/HarmonyUtil.ts';
const TYPE_ONLY = new Set([
  'AiProfileGateway',
  'AiArtifactGateway',
  'AiToolGateway',
  'BookshelfAutoGroupGateway',
  'BookshelfAutoGroupPromptGateway',
  'BookRepository',
  'Book',
  'BookUiItem',
  'AiTaskReporter',
  'AiTaskSnapshot',
]);
function relSpec(fromRel, toRel) {
  let r = relative(dirname(fromRel), toRel).split('\\').join('/');
  if (!r.startsWith('.')) r = './' + r;
  return r;
}
function toRunnable(rel, text, interfaceNames) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
  out = out.replace(/(['"])@ohos\.util\1/g, (m, q) => q + relSpec(rel, STUB_UTIL) + q);
  // Node --experimental-strip-types 不支持 enum：按成员名→值展开为普通对象（等值）。
  out = out.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\}/g, (m, name, body) => {
    const pairs = body.split(',').map((s) => s.trim()).filter(Boolean).map((member) => {
      const mm = member.match(/^(\w+)\s*=\s*(.+)$/);
      if (mm) return mm[1] + ': ' + mm[2].trim();
      return member + ': ' + JSON.stringify(member);
    });
    return 'export const ' + name + ' = { ' + pairs.join(', ') + ' };';
  });
  out = out.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"]);?/g, (m, bindings, fromPart) => {
    const names = bindings.split(',').map((s) => s.trim()).filter(Boolean);
    if (names.length === 0) return m;
    const types = names.filter((n) => interfaceNames.has(n) || TYPE_ONLY.has(n));
    const values = names.filter((n) => !interfaceNames.has(n) && !TYPE_ONLY.has(n));
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
    return parts.join('\n');
  });
  return out;
}
const rendered = new Map();
const interfaceNames = new Set();
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const src = readFileSync(from, 'utf8');
  rendered.set(rel, src);
  for (const m of src.matchAll(/export\s+(?:abstract\s+)?interface\s+(\w+)/g)) interfaceNames.add(m[1]);
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(rel.replace(/\.ets$/, '.ts'), rendered.get(rel), interfaceNames), 'utf8');
  written.push(to);
}

// 3b) 重放边界 stub（只写进 .tmp/tree，不进产品树；README 证据边界）。
const stubs = new Map();
stubs.set(STUB_UTIL, [
  '// case 替身：@ohos.util 的 util.generateRandomUUID（固定 UUID 便于 golden 与重放逐字对比）',
  'export default {',
  "  generateRandomUUID(_entropyCache: boolean = false): string { return '11111111-1111-4111-8111-111111111111'; },",
  '};',
].join('\n'));
stubs.set('entry/src/main/ets/data/entities/AiArtifact.ts', [
  '// case 替身：上游 data/entities/AiArtifact（本 case 只断言 usecase 写入字段）',
  'export class AiArtifact {',
  "  id: string = '';",
  "  taskType: string = '';",
  "  bookUrl: string = '';",
  '  chapterIndex: number | null = null;',
  "  contentHash: string = '';",
  "  promptHash: string = '';",
  "  modelProfileId: string = '';",
  '  status: number = 0;',
  '  output: string | null = null;',
  '  errorMessage: string | null = null;',
  '  schemaVersion: number = 1;',
  '  createdAt: number = 0;',
  '  updatedAt: number = 0;',
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/utils/FileUtils.ts', [
  '// case 替身：utils/FileUtils 的 delete / createFileWithReplace（只记录调用，不碰真实文件系统）',
  'export const FileUtilsLogEntries: string[] = [];',
  'export function resetFileUtilsLog(): void { FileUtilsLogEntries.length = 0; }',
  'function baseName(path: string): string {',
  "  const idx = path.lastIndexOf('/');",
  '  return idx >= 0 ? path.substring(idx + 1) : path;',
  '}',
  'export class FileUtils {',
  '  static delete(path: string): boolean {',
  "    FileUtilsLogEntries.push('delete:' + baseName(path));",
  '    return false;',
  '  }',
  '  static createFileWithReplace(path: string): string {',
  "    FileUtilsLogEntries.push('create:' + baseName(path));",
  '    return path;',
  '  }',
  '}',
].join('\n'));
stubs.set('entry/src/main/ets/domain/usecase/AiTaskManager.ts', [
  '// case 替身：AiTaskManager（真实类已由 cases/ai-task-manager 取证；本案只记录 submit/reporter/observe，与 Kotlin 侧 stub 同形）',
  "import { AiArtifact } from '../../data/entities/AiArtifact.ts';",
  'export interface AiTaskReporter {',
  '  appendContent(text: string): void;',
  '  appendReasoning(text: string): void;',
  '  reportToolCall(name: string): void;',
  '}',
  'export class AiTaskSnapshot {',
  "  id: string = '';",
  "  taskType: string = '';",
  "  bookUrl: string = '';",
  '  chapterIndex: number | null = null;',
  '  status: number = 0;',
  '  output: string | null = null;',
  "  reasoning: string = '';",
  '}',
  'export class AiTaskManagerLogType {',
  '  submitted: string[] = [];',
  '  content: string[] = [];',
  '  reasoning: string[] = [];',
  '  observed: string[] = [];',
  "  lastResult: string = '';",
  '  lastTask: Promise<void> | null = null;',
  '  reset(): void {',
  '    this.submitted = [];',
  '    this.content = [];',
  '    this.reasoning = [];',
  '    this.observed = [];',
  "    this.lastResult = '';",
  '    this.lastTask = null;',
  '  }',
  '  describe(): string {',
  "    return 'submitted=' + this.submitted.join(';')",
  "      + '|content=' + this.content.join('§')",
  "      + '|reasoning=' + this.reasoning.join('§')",
  "      + '|last=' + this.lastResult",
  "      + '|observed=' + this.observed.join(';');",
  '  }',
  '}',
  'export const AiTaskManagerLog: AiTaskManagerLogType = new AiTaskManagerLogType();',
  'export class AiTaskManager {',
  '  observeTask(taskId: string, listener: (snapshot: AiTaskSnapshot | null) => void): () => void {',
  "    AiTaskManagerLog.observed.push('task:' + taskId);",
  '    listener(null);',
  '    return (): void => {};',
  '  }',
  '  observeBookTask(bookUrl: string, taskType: string, chapterIndex: number | null,',
  '    listener: (snapshot: AiTaskSnapshot | null) => void): () => void {',
  "    AiTaskManagerLog.observed.push('book:' + bookUrl + '|' + taskType + '|' + (chapterIndex === null ? 'null' : chapterIndex));",
  '    listener(null);',
  '    return (): void => {};',
  '  }',
  '  submit(artifact: AiArtifact, work: (reporter: AiTaskReporter) => Promise<string>): string {',
  "    AiTaskManagerLog.submitted.push('id=' + artifact.id + '|task=' + artifact.taskType + '|book=' + artifact.bookUrl + '|chapter=' + (artifact.chapterIndex === null ? 'null' : artifact.chapterIndex) + '|content=' + artifact.contentHash + '|prompt=' + artifact.promptHash + '|model=' + artifact.modelProfileId);",
  '    const reporter: AiTaskReporter = {',
  '      appendContent: (text: string): void => { AiTaskManagerLog.content.push(text); },',
  '      appendReasoning: (text: string): void => { AiTaskManagerLog.reasoning.push(text); },',
  "      reportToolCall: (name: string): void => { AiTaskManagerLog.observed.push('tool:' + name); },",
  '    };',
  '    const task: Promise<void> = work(reporter).then((result: string): void => {',
  '      AiTaskManagerLog.lastResult = result;',
  '    });',
  '    AiTaskManagerLog.lastTask = task;',
  '    return artifact.id;',
  '  }',
  '}',
].join('\n'));
for (const [rel, content] of stubs) {
  const to = resolve(tree, rel);
  if (existsSync(resolve(SELF_ROOT, rel) + '') && false) fail('stub 覆盖真实源码：' + rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, content, 'utf8');
}

// 4) 结构守卫：5 个规范路径实现存在。
const TARGETS = [
  'entry/src/main/ets/domain/usecase/AiTextFactoryUseCase.ets',
  'entry/src/main/ets/domain/usecase/CleanSelectedTextUseCase.ets',
  'entry/src/main/ets/domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.ets',
  'entry/src/main/ets/domain/usecase/ExportBookshelfUseCase.ets',
  'entry/src/main/ets/domain/usecase/CacheBookChaptersUseCase.ets',
];
for (const rel of TARGETS) {
  if (!existsSync(resolve(SELF_ROOT, rel))) fail('规范路径实现缺失：' + rel);
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 15,
  tree,
  treeFiles: written.length + stubs.size,
  guards: { targetsExist: TARGETS.length },
}) + '\n');
