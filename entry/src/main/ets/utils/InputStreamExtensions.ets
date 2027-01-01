/**
 * 上游 utils/InputStreamExtensions.kt（25 行）1:1 落地：InputStream?.isJson() / InputStream?.contains(str)。
 *
 *   fun InputStream?.isJson(): Boolean
 *   fun InputStream?.contains(str: String): Boolean
 *
 * 平台边界（档 4 替身）：
 *  - java.io.InputStream → 本文件导出的结构化接口 InputStream（read / skip / available / close），
 *    由调用方提供实现；read(buf) 的 JVM 语义（返回读到的字节数或 -1、未填满的缓冲区尾部保留原值）
 *    由实现方遵守（替身可证范围）；Scanner.findWithinHorizon(str, 0) → 读尽剩余字节后按 UTF-8 解码再作正则查找。
 *  - Kotlin String.trim() 用 Char.isWhitespace（含 U+00A0/U+3000 等），不是 JS trim()，本文件按逐 code unit 判定。
 *  - (a + b).isJson() 是 StringExtensions.kt:42 的 String?.isJson 扩展；U3 插槽内先在本文件私有承载
 *    （原逻辑：trim 后 {..} 或 [..]），待 StringExtensions 迁移（U4）时收口到 canonical。
 */
import { forName } from './Charsets';

export interface InputStream {
  read(buffer: Uint8Array, offset?: number, length?: number): number;
  skip(n: number): number;
  available(): number;
  close(): void;
}

/** Kotlin Char.isWhitespace = Character.isWhitespace(c) || Character.isSpaceChar(c)。 */
function isKotlinWhitespace(code: number): boolean {
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) {
    return true;
  }
  if (code >= 0x1c && code <= 0x20) {
    return true;
  }
  if (code === 0xa0 || code === 0x1680) {
    return true;
  }
  if (code >= 0x2000 && code <= 0x200a) {
    return true;
  }
  if (code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f || code === 0x3000) {
    return true;
  }
  return false;
}

/** Kotlin String.trim()（Char.isWhitespace 规则）。 */
function kotlinTrim(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && isKotlinWhitespace(text.charCodeAt(start))) {
    start++;
  }
  while (start < end && isKotlinWhitespace(text.charCodeAt(end - 1))) {
    end--;
  }
  return text.substring(start, end);
}

/** 上游 StringExtensions.kt:42 String?.isJson()（暂由本文件私有承载，待 U4 收口）。 */
function stringIsJson(text: string | null): boolean {
  if (text === null) {
    return false;
  }
  const str: string = kotlinTrim(text);
  if (str.startsWith('{') && str.endsWith('}')) {
    return true;
  }
  if (str.startsWith('[') && str.endsWith(']')) {
    return true;
  }
  return false;
}

function utf8Decode(bytes: Uint8Array): string {
  return forName('UTF-8').decode(bytes);
}

/** 上游 InputStream?.isJson()：先读 128 字节、跳到尾部再读 128 字节，拼起来判 JSON。 */
export function isJson(input: InputStream | null): boolean {
  if (input === null) {
    return false;
  }
  try {
    const byteArray: Uint8Array = new Uint8Array(128);
    input.read(byteArray);
    const a: string = kotlinTrim(utf8Decode(byteArray));
    input.skip(input.available() - 128);
    input.read(byteArray);
    const b: string = kotlinTrim(utf8Decode(byteArray));
    return stringIsJson(a + b);
  } finally {
    input.close();
  }
}

function readAll(input: InputStream): Uint8Array {
  const chunks: Uint8Array[] = [];
  let total: number = 0;
  const buffer: Uint8Array = new Uint8Array(8192);
  while (true) {
    const n: number = input.read(buffer, 0, buffer.length);
    if (n < 0) {
      break;
    }
    if (n === 0) {
      continue;
    }
    const copy: Uint8Array = new Uint8Array(n);
    copy.set(buffer.subarray(0, n));
    chunks.push(copy);
    total += n;
  }
  const out: Uint8Array = new Uint8Array(total);
  let offset: number = 0;
  for (let i: number = 0; i < chunks.length; i++) {
    out.set(chunks[i], offset);
    offset += chunks[i].length;
  }
  return out;
}

/** 上游 InputStream?.contains(str)：Scanner.findWithinHorizon(str, 0)（无界正则查找）。 */
export function contains(input: InputStream | null, str: string): boolean {
  if (input === null) {
    return false;
  }
  try {
    const text: string = utf8Decode(readAll(input));
    return new RegExp(str).test(text);
  } finally {
    input.close();
  }
}
