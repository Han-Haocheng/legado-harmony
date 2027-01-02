#!/usr/bin/env node
// cases/help-h6-direct-upload/src/prepare.mjs —— help 批 H6（DirectLinkUpload）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 DirectLinkUpload.kt + 依赖 exception/NoStackTraceException.kt，
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h6-direct-upload/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：产品真身（DirectLinkUpload / NoStackTraceException）+ 同形边界替身
//      （ArkTs.util / AnalyzeRule / ACache / FileUtils / ZipUtils / DirectLinkUploadTransport）。
// fail-closed：产品钉漂移 / pin blob 读不到 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'help-h6-direct-upload';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/help/DirectLinkUpload.ets', '3913575e4edae6ac529a3d7ed3e6faa0fd93703955d5c1eeb82b56ba98d759a5'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/DirectLinkUpload.kt',
  'app/src/main/java/io/legado/app/exception/NoStackTraceException.kt',
];

const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of UPSTREAM_FILES) {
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

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
function toRunnable(text) {
  return text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
}
const DIRECT_LINK_REWRITES = [
  ["'@kit.ArkTS'", "'../__stubs/ArkTs.ts'"],
  ["'../model/analyzeRule/AnalyzeRule.ts'", "'../__stubs/AnalyzeRule.ts'"],
  ["'../utils/ACache.ts'", "'../__stubs/ACache.ts'"],
  ["'../utils/FileUtils.ts'", "'../__stubs/FileUtils.ts'"],
  ["'../utils/ZipUtils.ts'", "'../__stubs/ZipUtils.ts'"],
  ["'./DirectLinkUploadTransport.ts'", "'../__stubs/DirectLinkUploadTransport.ts'"],
];
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  let text = toRunnable(readFileSync(from, 'utf8'));
  if (rel === 'entry/src/main/ets/help/DirectLinkUpload.ets') {
    for (const [find, replace] of DIRECT_LINK_REWRITES) {
      if (!text.includes(find)) fail('DirectLinkUpload.ets 找不到待替换 import：' + find);
      text = text.split(find).join(replace);
    }
  }
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, text, 'utf8');
}

const STUBS = new Map();
STUBS.set('entry/src/main/ets/__stubs/ArkTs.ts', [
  '// case 替身：@kit.ArkTS 的 util.TextEncoder（UTF-8 编码）',
  'export const util = {',
  '  TextEncoder: class {',
  '    encodeInto(text: string): Uint8Array { return new TextEncoder().encode(text); }',
  '  },',
  '};',
].join('\n'));
STUBS.set('entry/src/main/ets/__stubs/AnalyzeRule.ts', [
  '// case 替身：AnalyzeRule 只保留 setContent / getString 的脚本化面（与 golden 侧 stub 同形）',
  'export const __ruleState = { lastContent: null as string | null, lastBaseUrl: null as string | null, lastRule: null as string | null, result: "" };',
  'export class AnalyzeRule {',
  '  setContent(content: Object | null, baseUrl: string | null = null): AnalyzeRule {',
  '    __ruleState.lastContent = content === null ? null : String(content);',
  '    __ruleState.lastBaseUrl = baseUrl;',
  '    return this;',
  '  }',
  '  getString(ruleStr: string | null): string {',
  '    __ruleState.lastRule = ruleStr;',
  '    return __ruleState.result;',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/__stubs/ACache.ts', [
  '// case 替身：ACache.getByDir 内存 map（上游 ACache.get(cacheDir=false) 的 filesDir/ACache 文件段）',
  'export const __cacheState: Map<string, string> = new Map();',
  'export const __cacheDirs: string[] = [];',
  'export class ACache {',
  '  constructor(dir: string) { void dir; }',
  '  static getByDir(dir: string): ACache { __cacheDirs.push(dir); return new ACache(dir); }',
  '  getAsString(key: string): string | null {',
  '    const v = __cacheState.get(key);',
  '    return v === undefined ? null : v;',
  '  }',
  '  put(key: string, value: string): void { __cacheState.set(key, value); }',
  '  remove(key: string): void { __cacheState.delete(key); }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/__stubs/FileUtils.ts', [
  '// case 替身：FileUtils.getPath + createFileWithReplace（与上游 FileUtils.getPath / File.createFileReplace 同形）',
  "import * as nodefs from 'node:fs';",
  'export const __fileUtilsState = { createCalls: [] as string[] };',
  'export class FileUtils {',
  '  static getPath(rootPath: string, subDirFiles: string[]): string {',
  '    let path: string = rootPath;',
  '    for (const part of subDirFiles) {',
  '      if (part.length === 0) continue;',
  "      if (!path.endsWith('/')) path += '/';",
  '      path += part;',
  '    }',
  '    return path;',
  '  }',
  '  static createFileWithReplace(filePath: string): string {',
  '    __fileUtilsState.createCalls.push(filePath);',
  "    const idx: number = filePath.lastIndexOf('/');",
  '    if (idx > 0) nodefs.mkdirSync(filePath.substring(0, idx), { recursive: true });',
  "    nodefs.writeFileSync(filePath, '');",
  '    return filePath;',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/__stubs/ZipUtils.ts', [
  '// case 替身：ZipUtils 返回确定性标记字节（真实压缩产物字节未对拍，与 golden 侧 stub 同形）',
  "import * as nodefs from 'node:fs';",
  'export const __zipState = { zipByteCalls: [] as string[], zipFileCalls: [] as string[] };',
  'export class ZipUtils {',
  '  static async zipByteArray(byteArray: Uint8Array, fileName: string): Promise<Uint8Array> {',
  "    const text: string = Buffer.from(byteArray).toString('utf8');",
  "    __zipState.zipByteCalls.push(fileName + '|' + text);",
  "    return new TextEncoder().encode('ZIP[' + fileName + ']' + text);",
  '  }',
  '  static async zipFile(srcFilePath: string, zipFilePath: string): Promise<boolean> {',
  "    const base: string = srcFilePath.substring(srcFilePath.lastIndexOf('/') + 1);",
  "    const zipBase: string = zipFilePath.substring(zipFilePath.lastIndexOf('/') + 1);",
  "    __zipState.zipFileCalls.push(base + '->' + zipBase);",
  "    const text: string = nodefs.readFileSync(srcFilePath, 'utf8');",
  "    nodefs.writeFileSync(zipFilePath, 'ZIPFILE[' + base + ']' + text);",
  '    return true;',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/__stubs/DirectLinkUploadTransport.ts', [
  '// case 替身：上传传输（上游 AnalyzeUrl.upload 的脚本化面）——记录参数并返回脚本化响应',
  "import * as nodefs from 'node:fs';",
  'export const __transportState = {',
  "  nextResponse: { body: '' as string | null, url: '' },",
  '  nextError: null as Error | null,',
  '  requestedUrls: [] as string[],',
  '  uploadedFileNames: [] as string[],',
  '  uploadedContentTypes: [] as string[],',
  '  uploadedFileKinds: [] as string[],',
  '  uploadedFileContents: [] as string[],',
  '};',
  'export class UploadLocalFile {',
  '  readonly path: string;',
  '  constructor(path: string) { this.path = path; }',
  '  get name(): string {',
  "    const i: number = this.path.lastIndexOf('/');",
  '    return i >= 0 ? this.path.substring(i + 1) : this.path;',
  '  }',
  '  delete(): void {',
  '    try { nodefs.unlinkSync(this.path); } catch (e) { }',
  '  }',
  '}',
  'export interface DirectLinkUploadTransport {',
  '  upload(url: string, fileName: string, file: Object, contentType: string): Promise<{ body: string | null; url(): string }>;',
  '}',
  'export class HttpDirectLinkUploadTransport implements DirectLinkUploadTransport {',
  '  async upload(url: string, fileName: string, file: Object, contentType: string): Promise<{ body: string | null; url(): string }> {',
  '    __transportState.requestedUrls.push(url);',
  '    __transportState.uploadedFileNames.push(fileName);',
  '    __transportState.uploadedContentTypes.push(contentType);',
  '    if (file instanceof UploadLocalFile) {',
  "      __transportState.uploadedFileKinds.push('file');",
  "      __transportState.uploadedFileContents.push(nodefs.readFileSync((file as UploadLocalFile).path, 'utf8'));",
  '    } else if (file instanceof Uint8Array) {',
  "      __transportState.uploadedFileKinds.push('bytes');",
  "      __transportState.uploadedFileContents.push(Buffer.from(file as Uint8Array).toString('utf8'));",
  '    } else if (typeof file === \'string\') {',
  "      __transportState.uploadedFileKinds.push('string');",
  '      __transportState.uploadedFileContents.push(file as string);',
  '    } else {',
  "      __transportState.uploadedFileKinds.push('other');",
  '      __transportState.uploadedFileContents.push(JSON.stringify(file));',
  '    }',
  '    if (__transportState.nextError !== null) throw __transportState.nextError;',
  '    const resp = __transportState.nextResponse;',
  '    return { body: resp.body, url: (): string => resp.url };',
  '  }',
  '}',
].join('\n'));
for (const [srel, content] of STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, content + '\n', 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + STUBS.size,
}) + '\n');
