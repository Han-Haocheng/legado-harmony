#!/usr/bin/env node
// cases/readaloud-cloud-tts/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：help/readaloud/cloud/**（CloudTtsProvider + 注册表 + 3 映射器 + 7 家提供商）+ 依赖模型。
// 替身：@kit.ArkTS util（TextEncoder/TextDecoder/UUID）与 @kit.CryptoArchitectureKit（SHA256/HMAC）按 API 面替身；
//   HTTP 面由 scenarios 注入 fakeResponses 内存客户端（沿 #555 rss-source-importer 惯例）。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/help/readaloud/cloud/AlibabaCloudTtsProvider.ets', 'ff09782697c5cf131e1674348df6911095bc4ed92a5f6a77f830b28124b05e69'],
  ['entry/src/main/ets/help/readaloud/cloud/AwsPollyCloudTtsProvider.ets', '4968cbca47d31cd82bfe0da53d87af9702f91374ba76ec52b8c0067343dfb651'],
  ['entry/src/main/ets/help/readaloud/cloud/AzureSpeechCloudTtsProvider.ets', 'f202874371d1df18a36df01883a547dd93d181024dbc9925f2b8eaf132bc03cc'],
  ['entry/src/main/ets/help/readaloud/cloud/CharacterPerformanceInstructionBuilder.ets', '561d2c924161544959a29944d41b2abe6d7ddcc21a7a86d8e2a883536642a9eb'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsEmotionMapper.ets', '96c8ddfeeca29fd5e979e9f8254328a69148482a31c41d5a2b55844ca2c30c6c'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsProvider.ets', '9f1798894ebf34084b3d60eb028aa5853db8372003fb447c668888ea75b64277'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsProviderRegistry.ets', '72c0cc4ce8cfa4820fad6845e586a8e4037bd3ec266e296c1039e5f9ee1227ab'],
  ['entry/src/main/ets/help/readaloud/cloud/CloudTtsRoleInstructionMapper.ets', 'c5958affc28f512c4beec114f9a37e7499a9dcd53d8c4c14866cc1e48010d70b'],
  ['entry/src/main/ets/help/readaloud/cloud/GeminiCloudTtsProvider.ets', '519202a396bab43bc643d5101b4f886f59dacef3d8de68b0f510499f76cd7f99'],
  ['entry/src/main/ets/help/readaloud/cloud/MimoCloudTtsProvider.ets', '0a40fb63118b71c15c316407a055e5bc1f858b31eb62573b327098ba6fefff07'],
  ['entry/src/main/ets/help/readaloud/cloud/OpenAiCloudTtsProvider.ets', 'ae22b77b46fa05eb8df1119ffcaf1d45f21a84796d9eb06298d6c2d70587607f'],
  ['entry/src/main/ets/help/readaloud/cloud/VolcengineCloudTtsProvider.ets', 'f07fe33d3bbae8e4d9c996b5824f2967b47b946436494213f5096a95698d3899'],
  ['entry/src/main/ets/domain/model/readaloud/CloudTtsModels.ets', 'a52dce47a5b545b34f1cf7c759979468f01a97b53ec0a84d24a813338b3054a1'],
  ['entry/src/main/ets/domain/model/readaloud/SpeechEmotion.ets', '5b8d172ef3301598a8a1b1dcea788a7a065ea673c0c8e8fc0be522653e2c3632'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', '0632ef6d3db11e6749a8a490d9233a9e1fe6cda8784c938c38c02b60edf19aa1'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', '286abcf4a230d31e95459a6f925dfc8a7beaaacd07f89b812f7188169d5b478d'],
];
const COPY_SET = PRODUCT_PIN_SHA.map((pin) => [pin[0], pin[0].replace(/\.ets$/, '.ts')]);

function fail(message) {
  process.stderr.write('prepare(readaloud-cloud-tts): ' + message + '\n');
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
    .replace(/(from\s+)(['"])@kit\.CryptoArchitectureKit\2/g, '$1$2' + stubRel(dst, 'KitCrypto.ts') + '$2');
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
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
