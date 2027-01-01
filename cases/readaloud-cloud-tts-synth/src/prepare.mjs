#!/usr/bin/env node
// cases/readaloud-cloud-tts-synth/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：help/readaloud/cloud/CloudTtsAudioSynthesizer.ets（批 8）+ 复用批 7 的 cloud 族与依赖模型。
// 替身：@kit.ArkTS util（TextEncoder/TextDecoder/UUID）、@kit.CryptoArchitectureKit（SHA256/HMAC）、
//   @kit.CoreFileKit fileIo 内存文件表（README 证据边界）；HTTP 面由 scenarios 注入 fakeResponses 内存客户端。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsAudioSynthesizer.ets', '591073f6dd4ee6789ccdd9b9e25555aae0e79a9ec471f58f58df6f8b425cb65f'],
  ['entry/src/main/ets/help/readaloud/cloud/AlibabaCloudTtsProvider.ets', 'ff09782697c5cf131e1674348df6911095bc4ed92a5f6a77f830b28124b05e69'],
  ['entry/src/main/ets/help/readaloud/cloud/AwsPollyCloudTtsProvider.ets', '4968cbca47d31cd82bfe0da53d87af9702f91374ba76ec52b8c0067343dfb651'],
  ['entry/src/main/ets/help/readaloud/cloud/AzureSpeechCloudTtsProvider.ets', 'f202874371d1df18a36df01883a547dd93d181024dbc9925f2b8eaf132bc03cc'],
  ['entry/src/main/ets/help/readaloud/cloud/CharacterPerformanceInstructionBuilder.ets', 'f31f42ac84df92e9764277362fc4769070088a765fa835986296c05ff023785f'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsEmotionMapper.ets', '3ff724dba8c9d6d4519b0b1f518176d7787ba42585b62aa2c97a7d7b30232192'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsProvider.ets', '9f1798894ebf34084b3d60eb028aa5853db8372003fb447c668888ea75b64277'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsProviderRegistry.ets', '72c0cc4ce8cfa4820fad6845e586a8e4037bd3ec266e296c1039e5f9ee1227ab'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsRoleInstructionMapper.ets', '75cfdf5472edb2995bedb0232a4304dbce4541fa057043c89c5f7534144bed44'],
  ['entry/src/main/ets/help/readaloud/cloud/GeminiCloudTtsProvider.ets', '74e992841e48c61ddafdf878ad4056beaac72b1d9f556b2618672c43fd821423'],
  ['entry/src/main/ets/help/readaloud/cloud/MimoCloudTtsProvider.ets', 'd7eff8a1fb9bc6f94744f2fd5a954201403de755d0b22d5b19a53384727b34f7'],
  ['entry/src/main/ets/help/readaloud/cloud/OpenAiCloudTtsProvider.ets', '2f2c0b9579b114e0e5576f45aa31647eb0341e00bbdb17b29435f47af12dcec1'],
  ['entry/src/main/ets/help/readaloud/cloud/VolcengineCloudTtsProvider.ets', '6aca95db9f91f3d1ae53a6f7e3d3e09081ab2e1ad2a9ac15ca983a45f5a27e0f'],
  ['entry/src/main/ets/domain/model/readaloud/CloudTtsModels.ets', 'a52dce47a5b545b34f1cf7c759979468f01a97b53ec0a84d24a813338b3054a1'],
  ['entry/src/main/ets/domain/model/readaloud/CloudTtsVoiceConfig.ets', 'fdbb06ef3bb5ec343ce0c9214d346cec76fe12cae3e175c39ab2e99e4d40bd7e'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechEmotion.ets', 'f4696e74cc916fd0ba6fd825ae228f053a13cabc47668dc168051d68936753e8'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', 'd4532bf0411767d1ecd3bd687a4f61154838de2cee3f7320f400d87ea0c77158'],
  ['entry/src/main/ets/domain/gateway/CloudTtsEngineGateway.ets', '0c70d3dce8ecfa53caefce9e40a7ce47e384a40251d003bf552b08266f16fc9f'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', '286abcf4a230d31e95459a6f925dfc8a7beaaacd07f89b812f7188169d5b478d'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', '12f130890ff17dd660e335137a0e25355fda1c24e9ab75957a82aa3d1d7f4c2e'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', '084d5f57c07e46a56cb16eb8eb78bf52f37ca5b20b24fbc20f23d7adf9a165a4'],
];
const COPY_SET = PRODUCT_PIN_SHA.map((pin) => [pin[0], pin[0].replace(/\.ets$/, '.ts')]);

function fail(message) {
  process.stderr.write('prepare(readaloud-cloud-tts-synth): ' + message + '\n');
  process.exit(2);
}
function sha256(text) {
  return createHash('sha256').update(text, 'utf8').digest('hex');
}

for (const pin of PRODUCT_PIN_SHA) {
  const from = join(REPO, pin[0]);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pin[0]);
  const got = sha256(readFileSync(from, 'utf8'));
  if (got !== pin[1]) fail('产品钉漂移: ' + pin[0] + ' got=' + got);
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

function stubRel(dst, stubName) {
  const dir = dst.slice(0, dst.lastIndexOf('/'));
  const fromDir = dir.replace(/^entry\/src\/main\/ets/, 'ets-root');
  const depth = fromDir === 'ets-root' ? 0 : fromDir.replace('ets-root/', '').split('/').length;
  const up = [];
  for (let i = 0; i < depth; i++) up.push('..');
  return up.join('/') + (up.length > 0 ? '/' : '') + 'stubs/' + stubName;
}
function toRunnable(text, dst) {
  const swapped0 = text
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, '$1$2' + stubRel(dst, 'KitArkTs.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.CryptoArchitectureKit\2/g, '$1$2' + stubRel(dst, 'KitCrypto.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFile.ts') + '$2');
  const swapped = swapped0
    .replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q)
    .replace(/(from\s+)(['"])(\.\.?\/[^'"]+?)(?<!\.ts)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  return deEnum(swapped);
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
mkdirSync(join(TREE, 'entry/src/main/ets/stubs'), { recursive: true });
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitArkTs.ts'), [
  '// case 替身：@kit.ArkTS util 面（TextEncoder/TextDecoder/UUID 确定性递增）',
  'let uuidSeq = 0;',
  'class TextEncoderStub {',
  "  encodeInto(text: string): Uint8Array { return new Uint8Array(Buffer.from(text, 'utf8')); }",
  '}',
  'class TextDecoderStub {',
  "  decodeToString(bytes: Uint8Array): string { return Buffer.from(bytes).toString('utf8'); }",
  '}',
  'export const util = {',
  '  TextEncoder: TextEncoderStub,',
  '  TextDecoder: {',
  '    create(_encoding: string, _options?: Record<string, Object>): TextDecoderStub {',
  '      return new TextDecoderStub();',
  '    },',
  '  },',
  '  generateRandomUUID(withDashes: boolean): string {',
  '    uuidSeq += 1;',
  "    const tail = uuidSeq.toString(16).padStart(12, '0');",
  "    const raw = '00000000-0000-4000-8000-' + tail;",
  "    return withDashes ? raw : raw.replace(/-/g, '');",
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCrypto.ts'), [
  '// case 替身：@kit.CryptoArchitectureKit 用点子集（createMd/createSymKeyGenerator/createMac -> node:crypto）',
  "import { createHash, createHmac } from 'node:crypto';",
  'export const cryptoFramework = {',
  '  createMd(_algName: string): Record<string, Object> {',
  '    const chunks: Uint8Array[] = [];',
  '    return {',
  '      async update(input: { data: Uint8Array }): Promise<void> { chunks.push(input.data); },',
  '      async digest(): Promise<{ data: Uint8Array }> {',
  "        const hash = createHash('sha256');",
  '        for (const chunk of chunks) hash.update(chunk);',
  '        return { data: new Uint8Array(hash.digest()) };',
  '      },',
  '    };',
  '  },',
  '  createSymKeyGenerator(_algName: string): Record<string, Object> {',
  '    return {',
  '      async convertKey(input: { data: Uint8Array }): Promise<{ keyBytes: Uint8Array }> {',
  '        return { keyBytes: input.data };',
  '      },',
  '    };',
  '  },',
  '  createMac(_algName: string): Record<string, Object> {',
  '    let key: Uint8Array = new Uint8Array(0);',
  '    const chunks: Uint8Array[] = [];',
  '    return {',
  '      async init(symKey: { keyBytes: Uint8Array }): Promise<void> { key = symKey.keyBytes; },',
  '      async update(input: { data: Uint8Array }): Promise<void> { chunks.push(input.data); },',
  '      async doFinal(): Promise<{ data: Uint8Array }> {',
  "        const mac = createHmac('sha256', Buffer.from(key));",
  '        for (const chunk of chunks) mac.update(chunk);',
  '        return { data: new Uint8Array(mac.digest()) };',
  '      },',
  '    };',
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts'), [
  '// case 替身：@kit.CoreFileKit fileIo 同步面子集（内存文件表；README 证据边界）',
  'export const fileTable = new Map<string, Uint8Array>();',
  'export const dirTable = new Set<string>();',
  'let nextFd = 1;',
  'const openFiles = new Map<number, string>();',
  'export const fileIo = {',
  '  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, READ_WRITE: 2, CREATE: 64, TRUNC: 512, APPEND: 1024 },',
  '  mkdirSync(path: string, _recursive?: boolean): void {',
  "    if (dirTable.has(path)) throw new Error('EEXIST: ' + path);",
  '    dirTable.add(path);',
  '  },',
  '  openSync(path: string, _mode: number): { fd: number } {',
  '    if (!fileTable.has(path)) fileTable.set(path, new Uint8Array(0));',
  '    const fd = nextFd;',
  '    nextFd += 1;',
  '    openFiles.set(fd, path);',
  '    return { fd };',
  '  },',
  '  writeSync(fd: number, data: ArrayBuffer | string): number {',
  '    const path = openFiles.get(fd);',
  "    if (path === undefined) throw new Error('EBADF');",
  '    const bytes = typeof data === "string"',
  "      ? new Uint8Array(Buffer.from(data, 'utf8'))",
  '      : new Uint8Array(data);',
  '    fileTable.set(path, bytes);',
  '    return bytes.length;',
  '  },',
  '  closeSync(file: { fd: number } | number): void {',
  '    const fd = typeof file === "number" ? file : file.fd;',
  '    openFiles.delete(fd);',
  '  },',
  '  statSync(path: string): { size: number; isFile(): boolean } {',
  '    const bytes = fileTable.get(path);',
  "    if (bytes === undefined) throw new Error('ENOENT: ' + path);",
  '    return { size: bytes.length, isFile: () => true };',
  '  },',
  '};',
  '',
].join('\n'));
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
