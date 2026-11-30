/**
 * MangaPngWriter —— 上游 data/repository/manga/translation/MangaPngWriter.kt（66 行）逐项复刻。
 *
 * 判类：**C 混合**（纯字节层已落地 / 像素与流式压缩只留签名）
 *  - 纯计算 = PNG 的**字节层**：CRC-32（java.util.zip.CRC32 口径）、chunk 组帧（length + type + data + crc）、
 *    IHDR、以及 ARGB int -> RGBA 行字节（含 filter 字节）。这些全部真实现并已对拍。
 *  - 像素/流 = 类 MangaPngWriter 本身：input 是 Bitmap 像素、output 是流式 deflate。ArkTS 侧两样都缺等价物，
 *    只留签名 + 依赖清单。
 *
 * 上游设计前提（必须保留，不能改成整页缓冲）：注释明写「Encodes a tall page row by row.
 * No full-page bitmap or RGBA buffer is allocated.」——所以不能退化成「收齐全部行 -> 一次性 zlib.compress」；
 * 那会改变内存契约，属于自证替身。
 *
 * 形态差异：
 * - java.io.OutputStream / DataOutputStream -> fs.Stream（fileIo.Stream，同步写入可用）。
 * - : Closeable -> 保留 close() 方法（ArkTS 无 Closeable 接口）。
 * - ByteArrayOutputStream + DataOutputStream 拼 IHDR -> Uint8Array 直接大端写（字节序逐字节一致）。
 * - java.util.zip.CRC32 -> mangaPngCrc32（本文件真实现：反射多项式 0xEDB88320、初值 0xFFFFFFFF、末尾取反）。
 *
 * 静默数值差异（不报错只会计错，审计先看这里）：
 *  1. row[p] = (color shr 16).toByte() 取的是 **ARGB** 通道序（R、G、B、A），不是 RGBA 像素内存序；
 *     A 用 ushr 24（无符号右移），写成 shr 24 在负色值上会得到 0xFF。
 *  2. 每行首字节是 **filter 类型 0**（ByteArray 默认 0），宽度按 width * 4 + 1 算；漏掉这 1 字节 PNG 直接坏。
 *  3. IHDR 固定 8, 6, 0, 0, 0：位深 8、颜色类型 6（RGBA）、压缩 0、滤波 0、隔行 0。
 *  4. chunk 的 CRC 覆盖 **type + data**（不含长度字段），长度是 data 的字节数（不含 type）。
 *  5. require(bitmap.width == width && start >= 0 && count > 0 && start + count <= bitmap.height && rows + count <= height)：
 *     count > 0 是硬条件（0 行也算非法），别把 0 放行。
 *  6. close() 先 require(rows == height) 再 finish + IEND：行数不足时必须抛错（上游消息 "Incomplete translated image"），
 *     不能静默补 IEND 产出一个截断的 PNG。
 *
 * TODO(像素层)：类 MangaPngWriter 的三个成员缺 2 样能力，缺任何一样都只能写自证替身，故只留签名：
 *   ① Bitmap 像素读取：image.PixelMap 无 getPixels；需 readPixelsToBuffer 取缓冲并按 PixelMap 的像素格式
 *      （BGRA_8888 / RGBA_8888）重排 —— 格式判错会红蓝互换，且不会报错
 *   ② 流式 deflate：@ohos.zlib 只提供一次性 compress（整块 ArrayBuffer 进、出），没有 DeflaterOutputStream；
 *      整页缓冲违反上游「不分配整页缓冲」前提（见上）
 *   ③ 与 ① ② 配套的行循环：append(bitmap, start, count) 的逐行 getPixels -> mangaPngRgbaRow -> compressed.write
 *   已在切片判定里标为像素通道，不在这里写半截替身。
 */
import { image } from '@kit.ImageKit';
import { fileIo as fs } from '@kit.CoreFileKit';

/** PNG 文件签名（上游 byteArrayOf(-119, 80, 78, 71, 13, 10, 26, 10)）。 */
export const MANGA_PNG_SIGNATURE: number[] = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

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

/** 上游 type.toByteArray(Charsets.US_ASCII)：只接受 ASCII 常量名，非 ASCII 直接抛错而不是静默截断。 */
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

/**
 * 上游构造里的 IHDR：writeInt(width); writeInt(height); write(byteArrayOf(8, 6, 0, 0, 0)) 后整段交给 chunk('IHDR')。
 * 返回的是**含 length/type/crc 的完整 chunk**（上游 chunk() 的产物），不是 13 字节裸 IHDR。
 */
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
 * 上游 append() 里的逐像素展开：row[p] = (color shr 16).toByte() 起四字节，p = x * 4 + 1
 * （p = 0 是 filter 字节，ByteArray 默认 0 = None）。输入是 Bitmap.getPixels 的 ARGB_8888 int。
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

  /**
   * 上游 init：写 8 字节签名、chunk('IHDR', header)，并创建 DeflaterOutputStream（其 write 逐块产出 IDAT）。
   * TODO(像素层)：没有流式 deflate（依赖 ②）就产不出 IDAT，构造不出可用的写入器；这里不写半截文件头。
   */
  constructor(output: fs.Stream, width: number, height: number) {
    this.output = output;
    this.width = width;
    this.height = height;
    throw new Error('TODO: MangaPngWriter 构造要写 PNG 签名 + IHDR 并创建 DeflaterOutputStream，'
      + '缺流式 deflate（见本文件 TODO(像素层) ②）');
  }

  /**
   * 上游 fun append(bitmap, start, count)：逐行 getPixels -> RGBA 行 -> compressed.write，行数累加到 rows。
   * TODO(像素层)：依赖 ①（PixelMap 读像素 + 格式重排）与 ②（流式 deflate）；纯字节部分已由
   * mangaPngRgbaRow（行展开）与 mangaPngChunk（IDAT 组帧）真实现，可直接复用。
   */
  append(bitmap: image.PixelMap, start: number, count: number): void {
    throw new Error('TODO: MangaPngWriter.append 依赖 PixelMap 读像素 + 流式 deflate（见 TODO(像素层) ① ②）');
  }

  /**
   * 上游 override fun close()：require(rows == height) -> compressed.finish() -> chunk('IEND', byteArrayOf())，
   * finally 关流。TODO(像素层)：依赖 ②（finish 属于流式 deflate）。
   */
  close(): void {
    throw new Error('TODO: MangaPngWriter.close 依赖流式 deflate 的 finish（见 TODO(像素层) ②）；'
      + '行数校验消息应为 "Incomplete translated image"');
  }
}
