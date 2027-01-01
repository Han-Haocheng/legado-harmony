// 上游 app/src/main/java/io/legado/app/lib/mobi/utils/ByteBufferExtensions.kt（72 行）逐条转写。
//
// 形态差异（逐条，行为口吻与上游一致）：
//   1. Kotlin 扩展函数 ByteBuffer.xxx(...) -> ArkTS 导出函数 xxx(buffer, ...)，接收者在首参。
//   2. 上游同名重载在 ArkTS 合并为单函数 + 可选参数（与仓库既有口径一致，方法名保留）：
//        readByteArray(len) / readByteArray(offset, len) -> readByteArray(buffer, offset, len?)
//        readString(len) / readString(offset, len) / readString(offset, len, charset) ->
//          readString(buffer, offset, len?, charset?)
//        readUInt8(offset) / readUInt8() -> readUInt8(buffer, offset?)
//        readUInt32(offset) / readUInt32() -> readUInt32(buffer, offset?)
//   3. ByteArray -> Uint8Array；IntArray -> number[]；Long -> bigint。
//   4. 无 charset 的 readString 重载上游走 String(bytes)（平台默认字符集）；Android/JVM 默认是 UTF-8，
//      这里显式用 forName('UTF-8') 解码，并在 README 登记「默认字符集固定为 UTF-8」这一口径。

import { ByteBuffer } from './ByteBuffer';
import { CharsetCodec, forName } from '../../../utils/Charsets';
import { byteAnd, shortAnd } from './BitwiseExtensions';

const DEFAULT_CHARSET: CharsetCodec = forName('UTF-8');

/** 上游 readByteArray(offset, len) 与 readByteArray(len)。 */
export function readByteArray(buffer: ByteBuffer, offset: number, len?: number): Uint8Array {
  if (len === undefined) {
    const b: Uint8Array = new Uint8Array(offset);
    buffer.getBytes(b);
    return b;
  }
  buffer.position(offset);
  const b: Uint8Array = new Uint8Array(len);
  buffer.getBytes(b);
  return b;
}

/** 上游 readIntArray(offset, len)：大端 32 位有符号逐个读取。 */
export function readIntArray(buffer: ByteBuffer, offset: number, len: number): number[] {
  buffer.position(offset);
  const result: number[] = new Array<number>(len).fill(0);
  for (let i = 0; i < len; i++) {
    result[i] = buffer.getInt();
  }
  return result;
}

/** 上游 readUInt16Array(offset, len)：getShort() and 0xFFFF，结果 0..65535。 */
export function readUInt16Array(buffer: ByteBuffer, offset: number, len: number): number[] {
  buffer.position(offset);
  const result: number[] = new Array<number>(len).fill(0);
  for (let i = 0; i < len; i++) {
    result[i] = shortAnd(buffer.getShort(), 0xFFFF);
  }
  return result;
}

/** 上游 readString(len) / readString(offset, len) / readString(offset, len, charset)。 */
export function readString(buffer: ByteBuffer, offset: number, len?: number, charset?: CharsetCodec): string {
  if (len === undefined) {
    return DEFAULT_CHARSET.decode(readByteArray(buffer, offset));
  }
  const bytes: Uint8Array = readByteArray(buffer, offset, len);
  return (charset !== undefined ? charset : DEFAULT_CHARSET).decode(bytes);
}

/** 上游 readUInt8(offset) 与 readUInt8()：get() and 0xFF，结果 0..255。 */
export function readUInt8(buffer: ByteBuffer, offset?: number): number {
  if (offset !== undefined) {
    buffer.position(offset);
  }
  return byteAnd(buffer.get(), 0xFF);
}

/** 上游 readUInt16(offset)：getShort() and 0xFFFF，结果 0..65535。 */
export function readUInt16(buffer: ByteBuffer, offset: number): number {
  buffer.position(offset);
  return shortAnd(buffer.getShort(), 0xFFFF);
}

/** 上游 readUInt32(offset) 与 readUInt32()：getInt() 原样返回（可为负，即 Java Int 语义）。 */
export function readUInt32(buffer: ByteBuffer, offset?: number): number {
  if (offset !== undefined) {
    buffer.position(offset);
  }
  return buffer.getInt();
}

/** 上游 readUInt64(offset)：getLong() 原样返回（Java Long，bigint 承载）。 */
export function readUInt64(buffer: ByteBuffer, offset: number): bigint {
  buffer.position(offset);
  return buffer.getLong();
}
