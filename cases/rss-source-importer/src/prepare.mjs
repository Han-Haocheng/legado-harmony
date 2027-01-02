#!/usr/bin/env node
// cases/rss-source-importer/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：RssSourceImporter + RssSourceJson（canonical 解析面）+ RssSource 实体 + NoStackTraceException 载体 Models + RssSourceDao 契约。
// 替身：@kit.AbilityKit/@kit.CoreFileKit/@kit.ArkTS kit 空壳；help/http 五件套按 API 面替身
//   （HttpHelper.okHttpClient / newCallResponseBody / text / decompressed / RequestBuilder / UA_NAME，
//   由 scenarios 注入假响应，断言 URL/UA 请求面）；wrong_format 资源按名替身（返回资源名同文案）。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

// 产品文件钉（check-case-pin-drift --changed 判据；产品再改必须重跑本 case 并刷新钉值）
const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/data/repository/RssSourceImporter.ets', '0f19608371ae63c1903eeda24517096e9a6076710bb35836cb5321dfe6611816'],
  ['entry/src/main/ets/service/localBook/import/Models.ets', 'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
  ['entry/src/main/ets/data/entities/RssSource.ets', 'adee434d929d696b3fdcf03167b5ba42daad877869e3bd85e81794872f1ac110'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/data/repository/RssSourceJson.ets', '9705fa4c9e6ed74b4f051b3d326b428c7e9ce23cd068231264ad96936b1f88d4'],
];
function sha256(text) {
  return createHash('sha256').update(text, 'utf8').digest('hex');
}

const COPY_SET = [
  ['entry/src/main/ets/data/repository/RssSourceImporter.ets', 'entry/src/main/ets/data/repository/RssSourceImporter.ts'],
  ['entry/src/main/ets/data/repository/RssSourceJson.ets', 'entry/src/main/ets/data/repository/RssSourceJson.ts'],
  ['entry/src/main/ets/data/entities/RssSource.ets', 'entry/src/main/ets/data/entities/RssSource.ts'],
  ['entry/src/main/ets/data/dao/RssSourceDao.ets', 'entry/src/main/ets/data/dao/RssSourceDao.ts'],
  ['entry/src/main/ets/service/localBook/import/Models.ets', 'entry/src/main/ets/service/localBook/import/Models.ts'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', 'entry/src/main/ets/exception/NoStackTraceException.ts'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'entry/src/main/ets/utils/StringExtensions.ts'],
  ['entry/src/main/ets/utils/Charsets.ets', 'entry/src/main/ets/utils/Charsets.ts'],
  ['entry/src/main/ets/utils/kt/KtText.ets', 'entry/src/main/ets/utils/kt/KtText.ts'],
];

function fail(message) {
  process.stderr.write('prepare(rss-source-importer): ' + message + '\n');
  process.exit(2);
}

for (const [pinPath, want] of PRODUCT_PIN_SHA) {
  const from = join(REPO, pinPath);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pinPath);
  const got = sha256(readFileSync(from, 'utf8'));
  if (got !== want) fail('产品钉漂移: ' + pinPath);
}

// 第一遍：读源 + 收集 export interface 名（实体/DAO 契约只作类型面，import type 擦除）
const rendered = new Map();
const ifaceNames = new Set();
for (const [src, dst] of COPY_SET) {
  const from = join(REPO, src);
  if (!existsSync(from)) fail('被测文件缺失: ' + src);
  rendered.set(dst, toRunnable(readFileSync(from, 'utf8'), dst));
  for (const m of rendered.get(dst).matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}
function toRunnable(text, dst) {
  // 顺序：先按「原始文本」替换 kit 与本地 http 模块（扩展名还是 .ets），再做 .ets→.ts 与相对补全。
  const swapped0 = text
    .replace(/(from\s+)(['"])@kit\.AbilityKit\2/g, '$1$2' + stubRel(dst, 'KitAbility.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFile.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, '$1$2' + stubRel(dst, 'KitArkTs.ts') + '$2')
    // 本地 http 面按 API 替身（scenarios 注入假响应）
    .replace(/from\s+(['"])[^'"]*help\/http\/OkHttpUtils(\.ets)?\1/g, 'from ' + JSON.stringify(stubRel(dst, 'HttpStub.ts')))
    .replace(/from\s+(['"])[^'"]*help\/http\/HttpHelper(\.ets)?\1/g, 'from ' + JSON.stringify(stubRel(dst, 'HttpStub.ts')))
    .replace(/from\s+(['"])[^'"]*help\/http\/Request(\.ets)?\1/g, 'from ' + JSON.stringify(stubRel(dst, 'HttpStub.ts')))
    .replace(/from\s+(['"])[^'"]*help\/http\/HttpClientInterceptors(\.ets)?\1/g, 'from ' + JSON.stringify(stubRel(dst, 'HttpStub.ts')));
  const swapped = swapped0
    .replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q)
    // 被测文件 import 无扩展名（ArkTS 风格）：相对路径补 .ts；stub 已带 .ts 不重复补（[^'"]+? 懒惰到引号前止）
    .replace(/(from\s+)(['"])(\.\.?\/[^'"]+?)(?<!\.ts)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  return deEnum(swapped);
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
// 第二遍：拆 import——绑定名落在接口集里的移进 import type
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
// 实体/契约替身：只给未复制的类型面写
mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitAbility.ts'), [
  '// case 替身：@kit.AbilityKit（common.UIAbilityContext 类型面 + resourceManager 按名取文案替身）',
  'export class ResourceManagerStub {',
  '  getStringByNameSync(name: string): string { return "格式错误(" + name + ")"; }',
  '}',
  'export class UIAbilityContext {',
  '  resourceManager: ResourceManagerStub = new ResourceManagerStub();',
  '}',
  'export const common = { UIAbilityContext };',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts'), [
  '// case 替身：@kit.CoreFileKit fileIo.readTextSync（scenarios 通过文件表注入内容）',
  'export const fileTable = new Map<string, string>();',
  'export const fileIo = {',
  "  readTextSync(p: string): string { if (!fileTable.has(p)) throw new Error('ENOENT ' + p); return fileTable.get(p) ?? ''; },",
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'), '// case 替身：@kit.ArkTS 空壳\nexport const util: Record<string, Object> = {};\n');
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/HttpStub.ts'), [
  '// case 替身：help/http API 面（HttpHelper.okHttpClient / newCallResponseBody / text / decompressed / RequestBuilder / UA_NAME）',
  '// scenarios 注入 fakeResponses 表：url → {status, jsonText, uaHeader}，记录请求的 url 与 UA 头',
  'export const httpLog: Array<Record<string, string>> = [];',
  'export const fakeResponses = new Map<string, { status: number; body: string }>();',
  'export const UA_NAME: string = \'User-Agent\';',
  'export class RequestBuilder {',
  '  urlValue: string = \'\';',
  '  headers = new Map<string, string>();',
  '  method: string = \'GET\';',
  '  url(u: string): void { this.urlValue = u; }',
  '  get(): void { this.method = \'GET\'; }',
  '  addHeader(k: string, v: string): void { this.headers.set(k, v); }',
  '}',
  'export class HttpHelper {',
  '  static okHttpClient(): object { return { stub: true }; }',
  '}',
  'export class ResponseBody {',
  '  bodyText: string;',
  '  constructor(t: string) { this.bodyText = t; }',
  '}',
  'export async function newCallResponseBody(_client: object, _retry: number, build: (b: RequestBuilder) => void): Promise<ResponseBody> {',
  '  const b = new RequestBuilder();',
  '  build(b);',
  '  httpLog.push({ url: b.urlValue, ua: b.headers.get(UA_NAME) ?? \'\' });',
  '  const hit = fakeResponses.get(b.urlValue);',
  '  if (hit === undefined) throw new Error("no fake response for " + b.urlValue);',
  '  return new ResponseBody(hit.body);',
  '}',
  'export function text(body: ResponseBody, _encode: string | null): string { return body.bodyText; }',
  'export function decompressed(body: ResponseBody): ResponseBody { return body; }',
  '',
].join('\n'));
// SourceHelp 边界替身：issue #759 后 RssSourceImporter.save 委托 SourceHelp.insertRssSource（与 Kotlin harness 的 SourceHelp stub 同语义：记录 insert 顺序）
mkdirSync(join(TREE, 'entry/src/main/ets/help/source'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/help/source/SourceHelp.ts'), [
  '// case 替身：SourceHelp.insertRssSource（记录落库顺序）',
  'export const sourceHelpLog: string[] = [];',
  'export class SourceHelp {',
  '  static async insertRssSource(sources: any[]): Promise<void> {',
  '    for (const s of sources) sourceHelpLog.push(s.sourceUrl);',
  '  }',
  '}',
  '',
].join('\n'));
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
