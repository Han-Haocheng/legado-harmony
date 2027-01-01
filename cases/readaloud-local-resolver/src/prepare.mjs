#!/usr/bin/env node
// cases/readaloud-local-resolver/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：help/readaloud/resolve/LocalCharacterSpeakerResolver.ets（批 11）+ 依赖闭包
//       （model/audio/ReadAloudTypes、help/config/settings/SettingsEnums、
//        domain/usecase/ResolveLocalSpeakersUseCase、data/entities/BookCharacterProfile、
//        data/repository/ChapterSpeechRepository）。
// 替身：无平台替身（全为纯逻辑/纯数据文件）；JSON.parse 与 kotlin 口径映射见 README 证据边界。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/help/readaloud/resolve/LocalCharacterSpeakerResolver.ets', '954bf81d979366256da658d59bbb1490ed9e127dc89e02ed91da361ccd895022'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', '0632ef6d3db11e6749a8a490d9233a9e1fe6cda8784c938c38c02b60edf19aa1'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', '286abcf4a230d31e95459a6f925dfc8a7beaaacd07f89b812f7188169d5b478d'],
  ['entry/src/main/ets/domain/usecase/ResolveLocalSpeakersUseCase.ets', 'c831bee5adf9c28c5657ea6e4ac67ea4ae17a0ece910ad16bb3ebb9c7ccf0829'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', 'd4029917cd01c42a8d7c649b932eb122791cd5fdcace27e0ab2711fbf4cd663b'],
  ['entry/src/main/ets/data/repository/ChapterSpeechRepository.ets', '8d868f6edc1427cd08862cf9bfc8b61476cefd20f2ff87b13373ef7deabee5d2'],
];
const COPY_SET = PRODUCT_PIN_SHA.map((pin) => [pin[0], pin[0].replace(/\.ets$/, '.ts')]);

function fail(message) {
  process.stderr.write('prepare(readaloud-local-resolver): ' + message + '\n');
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
  const runnable = toRunnable(readFileSync(from, 'utf8'));
  rendered.set(dst, runnable);
  for (const m of runnable.matchAll(/export\s+interface\s+(\w+)/g)) ifaceNames.add(m[1]);
}

function toRunnable(text) {
  const swapped = text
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
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
