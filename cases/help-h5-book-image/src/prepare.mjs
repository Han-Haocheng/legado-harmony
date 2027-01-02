#!/usr/bin/env node
// cases/help-h5-book-image/src/prepare.mjs —— help 批 H5（BookImageFileStore）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 BookImageFileStore.kt，从 pin commit 用 git show 读 blob，
//      就位到 ${refs}/help-h5-book-image/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：@kit.CoreFileKit 换成本地 node:fs 垫片（fileIo 同步面）。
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
const CASE_ID = 'help-h5-book-image';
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
  ['entry/src/main/ets/help/book/BookImageFileStore.ets', 'fdc4783a3dcb21b704186c57b1ae18c9bcc45109baefe6fa84ac7380e7d8b676'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/book/BookImageFileStore.kt',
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
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  out = out.replace(/'@kit\.CoreFileKit'/g, "'../../kit/CoreFileKit.ts'");
  return out;
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
}

const STUBS = new Map();
STUBS.set('entry/src/main/ets/kit/CoreFileKit.ts', [
  "import * as nodefs from 'node:fs';",
  '// case 替身：@kit.CoreFileKit 的 fileIo 同步面 → node:fs（仅覆盖 BookImageFileStore 用到的方法）',
  'export const fileIo = {',
  '  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, READ_WRITE: 2, CREATE: 64, TRUNC: 512, APPEND: 1024 },',
  '  accessSync(path: string): void { nodefs.accessSync(path); },',
  '  statSync(target: string | number): { isFile: () => boolean; isDirectory: () => boolean; size: number; mtime: number } {',
  '    const s = nodefs.statSync(target as string);',
  '    return { isFile: (): boolean => s.isFile(), isDirectory: (): boolean => s.isDirectory(), size: s.size, mtime: Math.floor(s.mtimeMs / 1000) };',
  '  },',
  '  mkdirSync(path: string, recursion: boolean = false): void { nodefs.mkdirSync(path, { recursive: recursion }); },',
  '  listFileSync(path: string): string[] { return nodefs.readdirSync(path) as string[]; },',
  "  readTextSync(path: string, _options?: Object): string { return nodefs.readFileSync(path, 'utf8'); },",
  '  openSync(path: string, mode: number): { fd: number } {',
  '    const READ_WRITE = 2, CREATE = 64, TRUNC = 512, APPEND = 1024;',
  "    let flags: string = 'r';",
  '    if ((mode & (CREATE | TRUNC | APPEND)) !== 0) {',
  "      if ((mode & APPEND) !== 0) flags = 'a';",
  "      else if ((mode & READ_WRITE) !== 0) flags = (mode & TRUNC) !== 0 ? 'w+' : 'a+';",
  "      else flags = 'w';",
  '    } else if ((mode & READ_WRITE) !== 0) {',
  "      flags = 'r+';",
  '    }',
  '    return { fd: nodefs.openSync(path, flags) };',
  '  },',
  '  writeSync(fd: number, data: string | ArrayBuffer | Uint8Array): number {',
  "    if (typeof data === 'string') return nodefs.writeSync(fd, data);",
  '    if (data instanceof ArrayBuffer) return nodefs.writeSync(fd, Buffer.from(data));',
  '    return nodefs.writeSync(fd, data);',
  '  },',
  '  readSync(fd: number, buffer: ArrayBuffer, options?: { offset?: number; length?: number }): number {',
  "    const out = Buffer.alloc((options && options.length !== undefined) ? options.length : buffer.byteLength);",
  '    const got = nodefs.readSync(fd, out, 0, out.length, (options && options.offset !== undefined) ? options.offset : null);',
  '    Buffer.from(buffer).set(out.subarray(0, got));',
  '    return got;',
  '  },',
  '  closeSync(file: { fd: number }): void { nodefs.closeSync(file.fd); },',
  '  unlinkSync(path: string): void { nodefs.unlinkSync(path); },',
  '  rmdirSync(path: string): void { nodefs.rmdirSync(path); },',
  '  fsyncSync(fd: number): void { nodefs.fsyncSync(fd); },',
  '  renameSync(oldPath: string, newPath: string): void { nodefs.renameSync(oldPath, newPath); },',
  '  utimes(path: string, mtime: number): void { const t = new Date(mtime); nodefs.utimesSync(path, t, t); },',
  '};',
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
