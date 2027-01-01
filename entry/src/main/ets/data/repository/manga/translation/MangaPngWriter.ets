/**
 * MangaPngWriter —— 上游 data/repository/manga/translation/MangaPngWriter.kt（66 行）逐项复刻。
 *
 * 判类：C 混合（纯字节层已落地 / 像素与流式压缩 #550 同族后补齐）
 *  - 纯计算 = PNG 的字节层：CRC-32（java.util.zip.CRC32 口径）、chunk 组帧（length + type + data + crc）、
 *    IHDR、以及 ARGB int -> RGBA 行字节（含 filter 字节）。全部真实现并已对拍。
 *  - 流式 deflate（#557 补齐）：上游 DeflaterOutputStream（默认 512B 缓冲、zlib 封装）→
 *    本端 zlib.createZip() + deflateInit2(DEFLATED, windowBits=15, memLevel=8, DEFAULT_STRATEGY,
 *    DEFAULT_COMPRESSION) —— 与 java.util.zip 默认参数同口径（zlib 封装头 0x78 0x9C、缺省压缩级）。
 *    每个 deflate 产出的 ≤512B 块逐块组 IDAT chunk（上游 sink write 每 512B 块 chunk 一次，同粒度）。
 *  - 像素读取（#557 补齐）：复用 domain/reader/MangaPixelBuffer.ets（#549 像素能力层 canonical，
 *    Android 8 参 getPixels 签名含区域裁剪与异常文案）。append 按上游逐行 getPixels(pixels,0,width,0,y,width,1)。
 *
 * 上游设计前提（保留，不能改成整页缓冲）：「Encodes a tall page row by row.
 * No full-page bitmap or RGBA buffer is allocated.」——逐行读、逐块 deflate、逐块 IDAT。
 *
 * 形态差异：
 * - java.io.OutputStream / DataOutputStream -> fs.Stream（fileIo.Stream）。
 * - : Closeable -> 保留 close() 方法（ArkTS 无 Closeable 接口）。
 * - DeflaterOutputStream（同步）-> zlib.Zip deflate 族（Promise）：append/close 变 async——
 *   上游调用点 MangaTranslationRepository.encodeTranslated 本就是 suspend，平台内部差异。
 * - deflate 引擎初始化异步：构造同步写签名 + IHDR（上游同位），Zip 实例惰性建在首次 append/close
 *   （ ArkTS 构造不能 await；对上游可观测行为无差：首个 append 前本就只有 sig+IHDR 落盘）。
 *
 * 静默数值差异（不报错只会计错，审计先看这里）：
 *  1. row[p] = (color shr 16) 取 ARGB 通道序（R、G、B、A）；A 用 ushr 24。
 *  2. 每行首字节 filter 类型 0；宽度按 width * 4 + 1。
 *  3. IHDR 固定 8, 6, 0, 0, 0。
 *  4. chunk CRC 覆盖 type + data；长度是 data 字节数。
 *  5. append 的 require：count > 0 硬条件，0 行也非法。
 *  6. close() 先 require(rows == height)（消息 "Incomplete translated image"）再 finish + IEND，
 *     finally 关流（含 deflateEnd）。
 */
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { mangaPixelBufferFromPixelMapSync, mangaPixelBufferGetPixels } from '../../../../domain/reader/MangaPixelBuffer';

/** 向 fs.Stream 写一段字节：Stream.writeSync 只吃 ArrayBuffer（fs.writeSync 只吃 fd）。 */
function mangaPngWrite(stream: fs.Stream, bytes: Uint8Array): void {
  stream.writeSync(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
}

/** PNG 文件签名（上游 byteArrayOf(-119, 80, 78, 71, 13, 10, 26, 10)）。 */
export const MANGA_PNG_SIGNATURE: number[] = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

/** DeflaterOutputStream 默认内部缓冲 512 字节：IDAT chunk 的产出粒度（上游每块 chunk 一次）。 */
const MANGA_PNG_DEFLATE_CHUNK: number = 512;

/** zlib 封装流的 windowBits（PNG IDAT = zlib 流，等价 DeflaterOutputStream nowrap=false）。 */
const MANGA_PNG_WINDOW_BITS: number = 15;

/** CRC-32 查表（反射多项式 0xEDB88320，与 java.util.zip.CRC32 同一张表）。 */
function mangaPngCrcTable(): number[] {
  const table: number[] = [];
  for (let index = 0; index < 256; index++) {
    let value: number = index;
    for (let bit = 0; bit < 8; bit++) {
      value = (value & 1) === 1 ? ((value >>> 1) ^ 0xedb88320) : (value >>> 1);
    }
    table.push(value >>> 0);
  }
  return table;
}

const MANGA_PNG_CRC_TABLE: number[] = mangaPngCrcTable();

/**
 * 上游 java.util.zip.CRC32().apply { update(tag); update(data) }.value.toInt()：
 * 一次 update 覆盖整段字节与分段 update 等价（chunk 里就是 type ++ data）。
 * 返回值是 32 位无符号值（上游 writeInt 只写低 32 位）。
 */
export function mangaPngCrc32(bytes: Uint8Array): number {
  let crc: number = 0xffffffff;
  for (let index = 0; index < bytes.length; index++) {
    crc = (crc >>> 8) ^ MANGA_PNG_CRC_TABLE[(crc ^ bytes[index]) & 0xff];
  }
  return (crc ^ 0xffffffff) >>> 0;
}

/** DataOutputStream.writeInt：大端 32 位。 */
function mangaPngWriteInt32(target: Uint8Array, offset: number, value: number): void {
  target[offset] = (value >>> 24) & 0xff;
  target[offset + 1] = (value >>> 16) & 0xff;
  target[offset + 2] = (value >>> 8) & 0xff;
  target[offset + 3] = value & 0xff;
}

/** 上游 type.toByteArray(Charsets.US_ASCII)：非 ASCII 直接抛错而不是静默截断。 */
function mangaPngTypeBytes(type: string): Uint8Array {
  const bytes = new Uint8Array(type.length);
  for (let index = 0; index < type.length; index++) {
    const code: number = type.charCodeAt(index);
    if (code > 0x7f) {
      throw new Error('PNG chunk type must be ASCII: ' + type);
    }
    bytes[index] = code;
  }
  return bytes;
}

/** 上游 private fun chunk(type, data)：length(4, 大端) + type(4) + data + crc(4, 大端)。 */
export function mangaPngChunk(type: string, data: Uint8Array): Uint8Array {
  const tag: Uint8Array = mangaPngTypeBytes(type);
  const crcInput = new Uint8Array(tag.length + data.length);
  crcInput.set(tag, 0);
  crcInput.set(data, tag.length);
  const crc: number = mangaPngCrc32(crcInput);
  const chunk = new Uint8Array(4 + tag.length + data.length + 4);
  mangaPngWriteInt32(chunk, 0, data.length);
  chunk.set(tag, 4);
  chunk.set(data, 4 + tag.length);
  mangaPngWriteInt32(chunk, 4 + tag.length + data.length, crc);
  return chunk;
}

/** 上游构造里的 IHDR：返回含 length/type/crc 的完整 chunk。 */
export function mangaPngIhdr(width: number, height: number): Uint8Array {
  const header = new Uint8Array(13);
  mangaPngWriteInt32(header, 0, width);
  mangaPngWriteInt32(header, 4, height);
  header[8] = 8;
  header[9] = 6;
  header[10] = 0;
  header[11] = 0;
  header[12] = 0;
  return mangaPngChunk('IHDR', header);
}

/**
 * 上游 append() 里的逐像素展开：row[p] = (color shr 16) 起四字节，p = x * 4 + 1
 * （p = 0 是 filter 字节 0 = None）。输入是 Bitmap.getPixels 的 ARGB_8888 int。
 */
export function mangaPngRgbaRow(colors: number[], width: number): Uint8Array {
  const row = new Uint8Array(width * 4 + 1);
  for (let x = 0; x < width; x++) {
    const color: number = colors[x];
    const p: number = x * 4 + 1;
    row[p] = (color >> 16) & 0xff;
    row[p + 1] = (color >> 8) & 0xff;
    row[p + 2] = color & 0xff;
    row[p + 3] = (color >>> 24) & 0xff;
  }
  return row;
}

/** 上游 internal class MangaPngWriter(output: OutputStream, width: Int, height: Int) : Closeable。 */
export class MangaPngWriter {
  /** 上游 private val out = DataOutputStream(output) 的等价物。 */
  private readonly output: fs.Stream;
  readonly width: number;
  readonly height: number;
  private rows: number = 0;
  /** 流式 deflate 状态（#557）：上游 DeflaterOutputStream 的等价物，惰性建（构造不能 await）。 */
  private zip: zlib.Zip | null = null;
  private strm: zlib.ZStream | null = null;
  private drainedOut: number = 0;
  private closed: boolean = false;

  /**
   * 上游 init：写 8 字节签名、chunk('IHDR', header)，并创建 DeflaterOutputStream。
   * Zip 引擎惰性建（#557）：首个 append/close 前对下游可观测的只有 sig + IHDR，与上游同位。
   */
  constructor(output: fs.Stream, width: number, height: number) {
    this.output = output;
    this.width = width;
    this.height = height;
    const sig = new Uint8Array(MANGA_PNG_SIGNATURE);
    mangaPngWrite(this.output, sig);
    mangaPngWrite(this.output, mangaPngIhdr(width, height));
  }

  /**
   * 惰性建流式 deflate 引擎（上游 init 里创建 DeflaterOutputStream 的等价位）：
   * zlib 封装 + 默认压缩级 = java.util.zip.DeflaterOutputStream 无参缺省口径。
   */
  private async ensureDeflate(): Promise<void> {
    if (this.zip !== null) {
      return;
    }
    const zip = await zlib.createZip();
    const strm: zlib.ZStream = { nextOut: new ArrayBuffer(MANGA_PNG_DEFLATE_CHUNK), availableOut: MANGA_PNG_DEFLATE_CHUNK };
    const status = await zip.deflateInit2(strm, zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
      zlib.CompressMethod.DEFLATED, MANGA_PNG_WINDOW_BITS, zlib.MemLevel.MEM_LEVEL_DEFAULT,
      zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY);
    if (status !== zlib.ReturnStatus.OK) {
      throw new Error('MangaPngWriter deflateInit2 failed: ' + status.toString());
    }
    this.zip = zip;
    this.strm = strm;
  }

  /**
   * 喂一段未压缩字节给流式 deflate，产出按 ≤512B 块逐块组 IDAT（上游 sink 的 write 粒度）：
   * NO_FLUSH 保持上游 DeflaterOutputStream.write 的默认压缩行为；输出缓冲被 deflate 报满时
   * 先排空再续压（同一 ZStream 复用， drainedOut 记账增量）。
   */
  private async deflateChunk(data: Uint8Array): Promise<void> {
    await this.ensureDeflate();
    const zip: zlib.Zip = this.zip as zlib.Zip;
    const strm: zlib.ZStream = this.strm as zlib.ZStream;
    strm.nextIn = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
    strm.availableIn = data.length;
    let status: zlib.ReturnStatus = await zip.deflate(strm, zlib.CompressFlushMode.NO_FLUSH);
    await this.drain(strm);
    while (strm.availableIn > 0) {
      status = await zip.deflate(strm, zlib.CompressFlushMode.NO_FLUSH);
      await this.drain(strm);
    }
    if (status !== zlib.ReturnStatus.OK) {
      throw new Error('MangaPngWriter deflate failed: ' + status.toString());
    }
  }

  /** 排空 deflate 输出缓冲：按 ≤512B 增量逐块组 IDAT（上游 DeflaterOutputStream 512B 缓冲粒度）。 */
  private async drain(strm: zlib.ZStream): Promise<void> {
    let produced: number = strm.totalOut !== undefined ? strm.totalOut - this.drainedOut : 0;
    if (produced <= 0) {
      return;
    }
    const buf = new Uint8Array(strm.nextOut as ArrayBuffer);
    let offset: number = 0;
    while (produced > 0) {
      const take: number = Math.min(produced, MANGA_PNG_DEFLATE_CHUNK);
      const slice = buf.slice(offset, offset + take);
      mangaPngWrite(this.output, mangaPngChunk('IDAT', slice));
      offset += take;
      produced -= take;
    }
    this.drainedOut += offset;
    strm.nextOut = new ArrayBuffer(MANGA_PNG_DEFLATE_CHUNK);
    strm.availableOut = MANGA_PNG_DEFLATE_CHUNK;
  }

  /**
   * 上游 fun append(bitmap, start, count)：逐行 getPixels -> RGBA 行 -> compressed.write，行数累加。
   * 像素读取复用 MangaPixelBuffer（#549）：fromPixelMapSync 整块进 ARGB int 缓冲（含 PREMUL 反预乘，
    * Android getPixels 口径），再按 8 参 GetPixels 取行（offset/stride/裁剪语义同 Android）。
   */
  async append(bitmap: image.PixelMap, start: number, count: number): Promise<void> {
    if (bitmap.getImageInfoSync().size.width !== this.width
      || start < 0 || count <= 0 || start + count > bitmap.getImageInfoSync().size.height
      || this.rows + count > this.height) {
      throw new Error('Invalid PNG tile ' + bitmap.getImageInfoSync().size.width.toString() + 'x'
        + bitmap.getImageInfoSync().size.height.toString() + ': start=' + start.toString()
        + ' count=' + count.toString() + ' written=' + this.rows.toString()
        + ' output=' + this.width.toString() + 'x' + this.height.toString());
    }
    const buffer = mangaPixelBufferFromPixelMapSync(bitmap);
    const pixels: number[] = new Array<number>(this.width);
    for (let y = start; y < start + count; y++) {
      mangaPixelBufferGetPixels(buffer, pixels, 0, this.width, 0, y, this.width, 1);
      const row: Uint8Array = mangaPngRgbaRow(pixels, this.width);
      await this.deflateChunk(row);
    }
    this.rows += count;
  }

  /**
   * 上游 override fun close()：require(rows == height) -> compressed.finish() -> IEND，finally 关流。
   * finish = deflate(FINISH) 循环排空到流结束；deflateEnd 释放引擎（finally 里，与上游 compressed.close 同位）。
   */
  async close(): Promise<void> {
    if (this.closed) {
      return;
    }
    this.closed = true;
    try {
      if (this.rows !== this.height) {
        throw new Error('Incomplete translated image');
      }
      await this.ensureDeflate();
      const zip: zlib.Zip = this.zip as zlib.Zip;
      const strm: zlib.ZStream = this.strm as zlib.ZStream;
      strm.nextIn = new ArrayBuffer(0);
      strm.availableIn = 0;
      let finished = false;
      while (!finished) {
        const status: zlib.ReturnStatus = await zip.deflate(strm, zlib.CompressFlushMode.FINISH);
        await this.drain(strm);
        if (status === zlib.ReturnStatus.STREAM_END) {
          finished = true;
        }
      }
      mangaPngWrite(this.output, mangaPngChunk('IEND', new Uint8Array(0)));
      await zip.deflateEnd(strm);
    } finally {
      this.zip = null;
      this.strm = null;
      this.output.closeSync();
    }
  }
}
