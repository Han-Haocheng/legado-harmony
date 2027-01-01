#!/usr/bin/env node
// cases/readaloud-system-tts-synth/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：help/readaloud/playback/SystemTtsFileSynthesizer.ets + SystemTtsFilePlatform.ets（批 9 B 档）+ utils/AppLog.ets。
// 替身：@kit.CoreFileKit fileIo 内存文件表、@kit.ArkTS util UUID 确定性递增、@kit.PerformanceAnalysisKit hilog 空壳；
//   android.speech.tts（TextToSpeech/Voice/UtteranceProgressListener）由平台端口 SystemTtsFilePlatform 注入内存替身，
//   可证/失效范围见 README 证据边界（档 4）。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/help/readaloud/playback/SystemTtsFileSynthesizer.ets', '822548eade24ba8f3371adbcee8be5bcb46de72d2ab666859c6e9660ae7254dd'],
  ['entry/src/main/ets/help/readaloud/playback/SystemTtsFilePlatform.ets', '1d4e92c9518f17a6101adc1ca04a713ad41f1687f519029e1f18dd9518de61bb'],
  ['entry/src/main/ets/utils/AppLog.ets', '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
  ['entry/src/main/ets/utils/FileUtils.ets', '4b1628256768358017d7e78584c0013a728fb984d126220f119050366e12e6ec'],
];
const COPY_SET = PRODUCT_PIN_SHA.map((pin) => [pin[0], pin[0].replace(/\.ets$/, '.ts')]);

function fail(message) {
  process.stderr.write('prepare(readaloud-system-tts-synth): ' + message + '\n');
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
  const swapped = text
    .replace(/(from\s+)(['"])@kit\.ArkTS\2/g, '$1$2' + stubRel(dst, 'KitArkTs.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFile.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.PerformanceAnalysisKit\2/g, '$1$2' + stubRel(dst, 'KitHilog.ts') + '$2')
    .replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q)
    .replace(/(from\s+)(['"])(\.\.?\/[^'"]+?)(?<!\.ts)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  return deEnum(swapped);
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
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
const splitImports = (text) => text.replace(/import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"])/g, (m, bindings, fromPart) => {
  const names = bindings.replace(/\s+/g, ' ').split('\n').join('').split(',').map((s) => s.trim()).filter(Boolean);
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
  '// case 替身：@kit.ArkTS util 面（UUID 确定性递增；可重置，见 README 证据边界）',
  'export const uuidState = { seq: 0 };',
  'export const util = {',
  '  generateRandomUUID(withDashes: boolean): string {',
  '    uuidState.seq += 1;',
  "    const tail = uuidState.seq.toString(16).padStart(12, '0');",
  "    const raw = '00000000-0000-4000-8000-' + tail;",
  "    return withDashes ? raw : raw.replace(/-/g, '');",
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts'), [
  '// case 替身：@kit.CoreFileKit fileIo 同步面子集（内存文件表/目录表；README 证据边界）',
  'export const fileTable = new Map<string, Uint8Array>();',
  "export const dirTable = new Set<string>(['/']);",
  'export const fileIo = {',
  '  accessSync(path: string): boolean {',
  '    return fileTable.has(path) || dirTable.has(path);',
  '  },',
  '  mkdirSync(path: string, recursive?: boolean): void {',
  "    if (recursive === true) {",
  "      const parts = path.split('/').filter((p) => p.length > 0);",
  "      const rooted = path.startsWith('/');",
  "      let acc = '';",
  '      for (const p of parts) {',
  "        acc = rooted ? acc + '/' + p : (acc.length === 0 ? p : acc + '/' + p);",
  '        if (!dirTable.has(acc)) dirTable.add(acc);',
  '      }',
  '      return;',
  '    }',
  '    if (dirTable.has(path)) throw new Error(\'EEXIST: \' + path);',
  '    dirTable.add(path);',
  '  },',
  '  unlinkSync(path: string): void {',
  "    if (!fileTable.has(path)) throw new Error('ENOENT: ' + path);",
  '    fileTable.delete(path);',
  '  },',
  '  statSync(path: string): { size: number; isFile(): boolean } {',
  '    const bytes = fileTable.get(path);',
  '    if (bytes === undefined) throw new Error(\'ENOENT: \' + path);',
  "    return { size: bytes.length, isFile: () => true };",
  '  },',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitHilog.ts'), [
  '// case 替身：@kit.PerformanceAnalysisKit hilog 空壳（日志真身在 utils/AppLog.ets 环形缓冲）',
  'export const hilog = {',
  '  info(_domain: number, _tag: string, _format: string, ..._args: string[]): void {},',
  '  warn(_domain: number, _tag: string, _format: string, ..._args: string[]): void {},',
  '  error(_domain: number, _tag: string, _format: string, ..._args: string[]): void {},',
  '};',
  '',
].join('\n'));
process.stdout.write(JSON.stringify({ ok: true, copied: COPY_SET.length, tree: TREE }) + '\n');
