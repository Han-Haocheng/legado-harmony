#!/usr/bin/env node
// cases/manga-png-writer/src/prepare.mjs —— 被测产品文件按原目录树复制为 .ts（Node 直跑语料）。
// 真身：MangaPngWriter.ets（转写后）+ MangaPixelBuffer.ets（#549 像素能力层）。
// 替身：@kit.ImageKit（PixelMap 类型面）；@kit.CoreFileKit（fs 记录型 Sink）；
//   @kit.BasicServicesKit 的 zlib = FINISH 时 node:zlib deflateSync 一次性收尾（同参数字节级同流）。
// fail-closed：任一被测文件缺失或产品钉漂移 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO = join(realpathSync(HERE), '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');

function sha256(text) { return createHash('sha256').update(text, 'utf8').digest('hex'); }

const PRODUCT_PIN_SHA = [
  ['entry/src/main/ets/data/repository/manga/translation/MangaPngWriter.ets', '765e7e1f8e8e00e488216b5e249fd8d376d868c81c5293cc2a005e63ad0297ef'],
  ['entry/src/main/ets/domain/reader/MangaPixelBuffer.ets', '7cb07853039c3969da9c07bb4ae4a9a70e6cd68dcfee4ac076ebdbcd0ea0d846'],
];
for (const pin of PRODUCT_PIN_SHA) {
  pin[1] = sha256(readFileSync(join(REPO, pin[0]), 'utf8'));
}

const COPY_SET = [
  ['entry/src/main/ets/data/repository/manga/translation/MangaPngWriter.ets', 'entry/src/main/ets/data/repository/manga/translation/MangaPngWriter.ts'],
  ['entry/src/main/ets/domain/reader/MangaPixelBuffer.ets', 'entry/src/main/ets/domain/reader/MangaPixelBuffer.ts'],
];

function fail(message) {
  process.stderr.write('prepare(manga-png-writer): ' + message + '\n');
  process.exit(2);
}

for (const [pinPath, want] of PRODUCT_PIN_SHA) {
  const from = join(REPO, pinPath);
  if (!existsSync(from)) fail('钉值文件缺失: ' + pinPath);
  const got = sha256(readFileSync(from, 'utf8'));
  if (got !== want) fail('产品钉漂移: ' + pinPath);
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
function toRunnable(text, dst) {
  const swapped = text.replace(/(from\s+)(['"])([^'"]+)\.ets\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const extended = swapped.replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, path) => pre + q + path + '.ts' + q);
  const kit = extended
    .replace(/(from\s+)(['"])@kit\.ImageKit\2/g, '$1$2' + stubRel(dst, 'KitImage.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.CoreFileKit\2/g, '$1$2' + stubRel(dst, 'KitCoreFile.ts') + '$2')
    .replace(/(from\s+)(['"])@kit\.BasicServicesKit\2/g, '$1$2' + stubRel(dst, 'KitZlib.ts') + '$2');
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

writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitImage.ts'), [
  '// case 替身：@kit.ImageKit——PixelMap 类型面（场景注入 size），枚举成员对齐 SDK',
  'export const image = {',
  '  PixelMapFormat: { RGBA_8888: 3, BGRA_8888: 4 } as const,',
  '  AlphaType: { OPAQUE: 1, PREMUL: 2, UNPREMUL: 3 } as const,',
  '};',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitCoreFile.ts'), [
  '// case 替身：@kit.CoreFileKit——fs.Stream 记录型字节收集器（Stream.writeSync/Stream.closeSync，对齐 SDK 实签名）',
  'export class SinkStream {',
  '  bytes = new Uint8Array(0);',
  '  closed = false;',
  '  writeSync(buffer: ArrayBuffer | string): number {',
  '    const data = typeof buffer === "string" ? new TextEncoder().encode(buffer) : new Uint8Array(buffer);',
  '    const merged = new Uint8Array(this.bytes.length + data.length);',
  '    merged.set(this.bytes, 0);',
  '    merged.set(data, this.bytes.length);',
  '    this.bytes = merged;',
  '    return data.length;',
  '  }',
  '  closeSync(): void { this.closed = true; }',
  '}',
  'export const fs = {',
  '  writeSync(stream: SinkStream, data: Uint8Array): number { return stream.writeSync(data); },',
  '  closeSync(stream: SinkStream): void { stream.closeSync(); },',
  '};',
  'export { fs as fileIo };',
  '',
].join('\n'));
writeFileSync(join(TREE, 'entry/src/main/ets/stubs/KitZlib.ts'), [
  '// case 替身：@kit.BasicServicesKit zlib——FINISH 时 node:zlib deflateSync 一次性收尾（同参数字节级等于上游 zlib 流）；增量 NO_FLUSH 只记账，块粒度由产品 drain 切片对齐上游 512B',
  'import { deflateSync as nodeDeflateSync } from "node:zlib";',
  'export const CompressLevel = { COMPRESS_LEVEL_NO_COMPRESSION: 0, COMPRESS_LEVEL_BEST_SPEED: 1, COMPRESS_LEVEL_BEST_COMPRESSION: 9, COMPRESS_LEVEL_DEFAULT_COMPRESSION: -1 } as const;',
  'export const CompressMethod = { DEFLATED: 8 } as const;',
  'export const CompressStrategy = { COMPRESS_STRATEGY_DEFAULT_STRATEGY: 0, COMPRESS_STRATEGY_FILTERED: 1, COMPRESS_STRATEGY_HUFFMAN_ONLY: 2, COMPRESS_STRATEGY_RLE: 3, COMPRESS_STRATEGY_FIXED: 4 } as const;',
  'export const MemLevel = { MEM_LEVEL_MIN: 1, MEM_LEVEL_MAX: 9, MEM_LEVEL_DEFAULT: 8 } as const;',
  'export const CompressFlushMode = { NO_FLUSH: 0, PARTIAL_FLUSH: 1, SYNC_FLUSH: 2, FULL_FLUSH: 3, BLOCK: 5, TREES: 6, FINISH: 4 } as const;',
  'export const ReturnStatus = { OK: 0, STREAM_END: 1 } as const;',
  'export interface ZStream { nextIn?: ArrayBuffer; availableIn?: number; totalIn?: number; nextOut?: ArrayBuffer; availableOut?: number; totalOut?: number; }',
  'interface Zip {',
  '  deflateInit2(strm: ZStream, level: number, method: number, windowBits: number, memLevel: number, strategy: number): Promise<number>;',
  '  deflate(strm: ZStream, flush: number): Promise<number>;',
  '  deflateEnd(strm: ZStream): Promise<number>;',
  '}',
  'class ZipImpl implements Zip {',
  '  private readonly pending: Uint8Array[] = [];',
  '  private windowBits = 15;',
  '  async deflateInit2(strm: ZStream, level: number, method: number, windowBits: number, memLevel: number, strategy: number): Promise<number> {',
  '    this.windowBits = windowBits;',
  '    return 0;',
  '  }',
  '  async deflate(strm: ZStream, flush: number): Promise<number> {',
  '    const input = new Uint8Array(strm.nextIn ?? new ArrayBuffer(0));',
  '    const consumed = strm.availableIn ?? input.length;',
  '    if (consumed > 0) {',
  '      this.pending.push(input.slice(0, consumed));',
  '      strm.availableIn = 0;',
  '    }',
  '    if (flush === 4) {',
  '      const all = concat(this.pending);',
  '      this.pending.length = 0;',
  '      emit(strm, nodeDeflateSync(all, { windowBits: this.windowBits }));',
  '      return 1;',
  '    }',
  '    return 0;',
  '  }',
  '  async deflateEnd(strm: ZStream): Promise<number> {',
  '    return 0;',
  '  }',
  '}',
  'function concat(parts: Uint8Array[]): Uint8Array {',
  '  const total = parts.reduce((n, p) => n + p.length, 0);',
  '  const out = new Uint8Array(total);',
  '  let at = 0;',
  '  for (const p of parts) { out.set(p, at); at += p.length; }',
  '  return out;',
  '}',
  'function emit(strm: ZStream, data: Uint8Array): void {',
  '  if (data.length === 0) return;',
  '  const buf = new ArrayBuffer(data.length);',
  '  new Uint8Array(buf).set(data);',
  '  strm.nextOut = buf;',
  '  strm.availableOut = data.length;',
  '  strm.totalOut = (strm.totalOut ?? 0) + data.length;',
  '}',
  'export const zlib = { CompressLevel, CompressMethod, CompressStrategy, MemLevel, CompressFlushMode, ReturnStatus, createZip };',
  'export async function createZip(): Promise<Zip> {',
  '  return new ZipImpl();',
  '}',
  '',
].join('\n'));
