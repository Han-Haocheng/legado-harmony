// cases/manga-png-writer/src/scenarios.ts —— stages[1]：9 场景重放（PNG 字节级结构断言）。
import { deflateSync } from 'node:zlib';
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = join(fileURLToPath(import.meta.url), '..');
const REPO = join(HERE, '..', '..', '..');
const TREE = join(HERE, '..', '.tmp', 'tree');
type Scenario = { scenario: string; pages: { text: string }[] };

interface Chunk { type: string; data: Uint8Array; }

/** 从字节流解析 PNG chunk 序列（签名之后）：length + type + data + crc。 */
function parseChunks(bytes: Uint8Array): { sigOk: boolean; chunks: Chunk[] } {
  const sig = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  let sigOk = bytes.length >= 8 && sig.every((b, i) => bytes[i] === b);
  const chunks: Chunk[] = [];
  let at = 8;
  while (at + 8 <= bytes.length) {
    const len = (bytes[at] << 24) | (bytes[at + 1] << 16) | (bytes[at + 2] << 8) | bytes[at + 3];
    const type = String.fromCharCode(bytes[at + 4], bytes[at + 5], bytes[at + 6], bytes[at + 7]);
    const data = bytes.slice(at + 8, at + 8 + len);
    if (data.length !== len) { sigOk = false; break; }
    chunks.push({ type, data });
    at += 8 + len + 4;
  }
  return { sigOk, chunks };
}

function idatBytes(chunks: Chunk[]): Uint8Array {
  const parts = chunks.filter((c) => c.type === 'IDAT').map((c) => c.data);
  const total = parts.reduce((n, p) => n + p.length, 0);
  const out = new Uint8Array(total);
  let at = 0;
  for (const p of parts) { out.set(p, at); at += p.length; }
  return out;
}

/** 造一个 ARGB int 数组（Android getPixels 口径：0xAARRGGBB）。 */
function argb(r: number, g: number, b: number): number {
  return ((255 << 24) | (r << 16) | (g << 8) | b) | 0;
}

function fakePixelMap(size: { width: number; height: number }, colors: number[]): never {
  const bytes = new Uint8Array(size.width * size.height * 4);
  for (let i = 0; i < size.width * size.height && i < colors.length; i++) {
    const c = colors[i] | 0;
    bytes[i * 4] = (c >> 16) & 0xff;
    bytes[i * 4 + 1] = (c >> 8) & 0xff;
    bytes[i * 4 + 2] = c & 0xff;
    bytes[i * 4 + 3] = (c >>> 24) & 0xff;
  }
  return {
    getImageInfoSync: () => ({ size, pixelFormat: 3, alphaType: 3 }),
    getBytesNumberPerRow: () => size.width * 4,
    getPixelBytesNumber: () => bytes.length,
    readPixelsToBufferSync: (dst: ArrayBuffer) => new Uint8Array(dst).set(bytes),
  } as never;
}

async function main(): Promise<void> {
  const base = 'file://' + TREE + '/entry/src/main/ets/data/repository/manga/translation/';
  const IMPL = await import(base + 'MangaPngWriter.ts');
  const CORE = await import('file://' + TREE + '/entry/src/main/ets/stubs/KitCoreFile.ts');
  const out: Scenario[] = [];
  const W = 3; const H = 2;
  const pixels2 = [argb(255, 0, 0), argb(0, 255, 0), argb(0, 0, 255), argb(10, 20, 30), argb(40, 50, 60), argb(70, 80, 90)];
  const bigColors: number[] = Array.from({ length: 512 * 4 }, (_v, i) => (((255 << 24) | ((i % 256) << 16) | (((i + 1) % 256) << 8) | ((i + 2) % 256))) | 0);

  // 01 完整编码（2 行全写）→ 签名 + IHDR(3x2) + IDAT(zlib 流) + IEND，IDAT 解压回原始行字节
  {
    const sink = new CORE.SinkStream();
    const writer = new IMPL.MangaPngWriter(sink as never, W, H);
    await writer.append(fakePixelMap({ width: W, height: H }, pixels2), 0, H);
    await writer.close();
    const parsed = parseChunks(sink.bytes);
    const types = parsed.chunks.map((c) => c.type).join(',');
    const ihdr = parsed.chunks[0].data;
    const ihdrOk = ihdr[0] === 0 && ihdr[1] === 0 && ihdr[2] === 0 && ihdr[3] === 3 && ihdr[4] === 0 && ihdr[5] === 0 && ihdr[6] === 0 && ihdr[7] === 2 && ihdr[8] === 8 && ihdr[9] === 6 && ihdr[10] === 0 && ihdr[11] === 0 && ihdr[12] === 0;
    const idat = idatBytes(parsed.chunks);
    const expected = deflateSync(concatRows());
    const sigOk = parsed.sigOk;
    const iend = parsed.chunks[parsed.chunks.length - 1].type === 'IEND' && parsed.chunks[parsed.chunks.length - 1].data.length === 0;
    const sinkClosed = sink.closed;
    function concatRows(): Uint8Array {
      const rows = [IMPL.mangaPngRgbaRow(pixels2.slice(0, W), W), IMPL.mangaPngRgbaRow(pixels2.slice(W), W)];
      const total = rows.reduce((n, r) => n + r.length, 0);
      const buf = new Uint8Array(total);
      let at = 0;
      for (const r of rows) { buf.set(r, at); at += r.length; }
      return buf;
    }
    const idatOk = idat.length === expected.length && idat.every((b, i) => b === expected[i]);
    out.push({ scenario: '01 完整编码 chunk 序 + IDAT 字节级等价', pages: [
      { text: String(sigOk && types === 'IHDR,IDAT,IEND' && ihdrOk && iend && sinkClosed) },
      { text: String(idatOk) },
    ] });
  }

  // 02 分两次 append（行 0 单独、行 1 单独）→ 与一次 append 的 IDAT 字节一致（流式状态连续）
  {
    const sinkA = new CORE.SinkStream();
    const wA = new IMPL.MangaPngWriter(sinkA as never, W, H);
    await wA.append(fakePixelMap({ width: W, height: H }, pixels2), 0, 1);
    await wA.append(fakePixelMap({ width: W, height: H }, pixels2), 1, 1);
    await wA.close();
    const sinkB = new CORE.SinkStream();
    const wB = new IMPL.MangaPngWriter(sinkB as never, W, H);
    await wB.append(fakePixelMap({ width: W, height: H }, pixels2), 0, 2);
    await wB.close();
    const a = idatBytes(parseChunks(sinkA.bytes).chunks);
    const b = idatBytes(parseChunks(sinkB.bytes).chunks);
    const same = a.length === b.length && a.every((byte, i) => byte === b[i]);
    out.push({ scenario: '02 分次 append 与整段 append IDAT 一致', pages: [
      { text: String(same) },
    ] });
  }

  // 03 逐块 IDAT 粒度：每块 ≤512B（上游 DeflaterOutputStream 缓冲粒度）
  {
    const sink = new CORE.SinkStream();
    const writer = new IMPL.MangaPngWriter(sink as never, 512, 4);
    const big = fakePixelMap({ width: 512, height: 4 }, bigColors);
    await writer.append(big, 0, 4);
    await writer.close();
    const parsed = parseChunks(sink.bytes);
    const idats = parsed.chunks.filter((c) => c.type === 'IDAT');
    const allWithin = idats.every((c) => c.data.length <= 512);
    out.push({ scenario: '03 IDAT 逐块 ≤512B（上游粒度）', pages: [
      { text: String(idats.length >= 1 && allWithin) },
      { text: String(idats.length) },
    ] });
  }

  // 04 append 校验：宽度不符抛 Invalid PNG tile
  {
    const sink = new CORE.SinkStream();
    const writer = new IMPL.MangaPngWriter(sink as never, W, H);
    const r = await writer.append(fakePixelMap({ width: 9, height: H }, pixels2), 0, H).then(() => 'no-throw').catch((e: Error) => e.message.startsWith('Invalid PNG tile 9x2') ? 'tile-err' : 'other');
    out.push({ scenario: '04 append 宽度不符抛 Invalid tile', pages: [
      { text: String(r) },
    ] });
  }

  // 05 append 校验：count=0 非法（上游 require count > 0）
  {
    const sink = new CORE.SinkStream();
    const writer = new IMPL.MangaPngWriter(sink as never, W, H);
    const r = await writer.append(fakePixelMap({ width: W, height: H }, pixels2), 0, 0).then(() => 'no-throw').catch((e: Error) => 'count-err');
    out.push({ scenario: '05 append count=0 非法', pages: [
      { text: String(r) },
    ] });
  }

  // 06 close 行数不足 → Incomplete translated image（不产 IEND，流仍关闭）
  {
    const sink = new CORE.SinkStream();
    const writer = new IMPL.MangaPngWriter(sink as never, W, H);
    await writer.append(fakePixelMap({ width: W, height: H }, pixels2), 0, 1);
    const r = await writer.close().then(() => 'no-throw').catch((e: Error) => e.message);
    const parsed = parseChunks(sink.bytes);
    const noIend = !parsed.chunks.some((c) => c.type === 'IEND');
    out.push({ scenario: '06 close 行数不足抛 Incomplete', pages: [
      { text: String(r === 'Incomplete translated image' && noIend && sink.closed) },
    ] });
  }

  // 07 RGBA 行展开：ARGB 位序（R=shr16/G=shr8/B/A=ushr24）+ filter 字节 0
  {
    const row = IMPL.mangaPngRgbaRow([argb(16, 32, 48)], 1);
    out.push({ scenario: '07 RGBA 行展开位序', pages: [
      { text: String(row.length === 5 && row[0] === 0 && row[1] === 16 && row[2] === 32 && row[3] === 48 && row[4] === 255) },
    ] });
  }

  // 08 chunk 组帧：length/type/crc 覆盖面（CRC 只含 type+data）
  {
    const data = new Uint8Array([1, 2, 3]);
    const chunk = IMPL.mangaPngChunk('tESt', data);
    const lenOk = chunk[0] === 0 && chunk[1] === 0 && chunk[2] === 0 && chunk[3] === 3;
    const typeOk = String.fromCharCode(chunk[4], chunk[5], chunk[6], chunk[7]) === 'tESt';
    const crcOk = IMPL.mangaPngCrc32(new Uint8Array([0x74, 0x45, 0x53, 0x74, 1, 2, 3])) === (((chunk[11] << 24) | (chunk[12] << 16) | (chunk[13] << 8) | chunk[14]) >>> 0);
    out.push({ scenario: '08 chunk 组帧 length+type+crc', pages: [
      { text: String(lenOk && typeOk && crcOk) },
    ] });
  }

  // 09 IHDR 内容：宽高 + 8,6,0,0,0
  {
    const ihdr = IMPL.mangaPngIhdr(5, 7);
    const w = (ihdr[8] << 24) | (ihdr[9] << 16) | (ihdr[10] << 8) | ihdr[11];
    const h = (ihdr[12] << 24) | (ihdr[13] << 16) | (ihdr[14] << 8) | ihdr[15];
    out.push({ scenario: '09 IHDR 宽高与位深', pages: [
      { text: String(w === 5 && h === 7 && ihdr[16] === 8 && ihdr[17] === 6 && ihdr[18] === 0 && ihdr[19] === 0 && ihdr[20] === 0) },
    ] });
  }

  const target = join(REPO, 'out', 'case', 'manga-png-writer', 'actual.json');
  mkdirSync(join(REPO, 'out', 'case', 'manga-png-writer'), { recursive: true });
  writeFileSync(target, JSON.stringify(out, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: out.length, target }) + '\n');
}

await main();
