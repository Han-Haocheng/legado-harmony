/**
 * 上游 utils/ImageUtils.kt（73 行）1:1 落地（B 档平台替身：evalJS/BaseSource/流 → 本地 source-scope 求值 + 结构化 InputStream）。
 *
 * 逐项对应：
 *  - ImageUtils.decode(src, bytes, isCover, source, book = null): ByteArray? → decodeBytes(...): Uint8Array | null
 *  - ImageUtils.decode(src, inputStream, isCover, source, book = null): InputStream? → decodeStream(...): InputStream | null
 *  - ImageUtils.skipDecode(source, isCover): Boolean
 *  - private getRuleJs(source, isCover)：BookSource → isCover ? coverDecodeJs : getContentRule().imageDecode；
 *    RssSource → coverDecodeJs；else → null。
 *
 * 平台边界（known-deviations 四档「平台替身」）：
 *  - java.io.ByteArrayInputStream / InputStream → 本文件 ByteArrayInputStream 类 + InputStreamExtensions.ets 的 InputStream 接口。
 *  - Kotlin ByteArray → Uint8Array；evalJS 返回 ByteArray（Rhino「as ByteArray」）→ 本地 JS 引擎数组（JsRuleEval
 *    把非字符串元素转成字符串）→ toByteArray 逐个 Number() & 0xFF；非数组按 ClassCastException 抛错被 runCatching 吞成 null。
 *  - BaseSource.evalJS(jsStr){ put("book", book); put("result", bytes); put("src", src) } →
 *    SourceScopeEvaluator.evalSourceJs(jsLib, getKey(), null, jsStr, extraJson)，extra bindings 为
 *    {sourceCtx:{name,sourceUrl,variable}, book, result, src}；source 实体按 JSON 投影（Book JSON.stringify）。
 *  - decode(inputStream)：上游把 InputStream 对象本身作为 result 绑定进 JS；本地 JS 绑定只能 JSON 化 →
 *    先把流读尽为字节数组再作为 result 绑定（失效范围：依赖 InputStream 方法/惰性读取的解密脚本）。
 *  - source 为 null 且规则非空：上游 null as ByteArray 抛 NPE → runCatching → null；本地显式抛错后返回 null。
 *  - AppLog.putDebug → Logger.warn（服务日志面，不进 golden 行）。
 */
import { BookSource } from '../data/entities/BookSource';
import { RssSource } from '../data/entities/RssSource';
import type { Book } from '../data/entities/Book';
import type { InputStream } from './InputStreamExtensions';
import { SourceScopeEvaluator } from '../service/jsengine/SourceScopeEvaluator';
import { Logger } from './AppLog';

/** java.io.ByteArrayInputStream 的最小替身（read/skip/available/close）。 */
export class ByteArrayInputStream implements InputStream {
  private readonly data: Uint8Array;
  private pos: number = 0;

  constructor(data: Uint8Array) {
    this.data = data;
  }

  read(buffer: Uint8Array, offset: number = 0, length: number = buffer.length - offset): number {
    if (length === 0) {
      return 0;
    }
    if (this.pos >= this.data.length) {
      return -1;
    }
    const remain: number = this.data.length - this.pos;
    const n: number = length < remain ? length : remain;
    buffer.set(this.data.subarray(this.pos, this.pos + n), offset);
    this.pos += n;
    return n;
  }

  skip(n: number): number {
    if (n <= 0) {
      return 0;
    }
    const remain: number = this.data.length - this.pos;
    const k: number = n < remain ? n : remain;
    this.pos += k;
    return k;
  }

  available(): number {
    return this.data.length - this.pos;
  }

  close(): void {
  }
}

function readAllBytes(input: InputStream): Uint8Array {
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
  for (let i = 0; i < chunks.length; i++) {
    out.set(chunks[i], offset);
    offset += chunks[i].length;
  }
  return out;
}

function toNumberArray(bytes: Uint8Array): number[] {
  const out: number[] = [];
  for (let i = 0; i < bytes.length; i++) {
    out.push(bytes[i]);
  }
  return out;
}

export class ImageUtils {
  /** 上游 decode(src, bytes: ByteArray, isCover, source, book = null): ByteArray? */
  static decodeBytes(src: string, bytes: Uint8Array, isCover: boolean,
    source: BookSource | RssSource | null, book: Book | null = null): Uint8Array | null {
    const ruleJs: string | null = ImageUtils.getRuleJs(source, isCover);
    if (ruleJs === null || ruleJs.trim().length === 0) {
      return bytes;
    }
    try {
      if (source === null) {
        throw new Error('NullPointerException: null cannot be cast to non-null type ByteArray');
      }
      return ImageUtils.evalJsBytes(source, ruleJs, src, bytes, book);
    } catch (e) {
      Logger.warn(src + '解密错误: ' + String(e));
      return null;
    }
  }

  /** 上游 decode(src, inputStream: InputStream, isCover, source, book = null): InputStream? */
  static decodeStream(src: string, inputStream: InputStream, isCover: boolean,
    source: BookSource | RssSource | null, book: Book | null = null): InputStream | null {
    const ruleJs: string | null = ImageUtils.getRuleJs(source, isCover);
    if (ruleJs === null || ruleJs.trim().length === 0) {
      return inputStream;
    }
    try {
      if (source === null) {
        throw new Error('NullPointerException: null cannot be cast to non-null type ByteArray');
      }
      const bytes: Uint8Array = readAllBytes(inputStream);
      const out: Uint8Array = ImageUtils.evalJsBytes(source, ruleJs, src, bytes, book);
      return new ByteArrayInputStream(out);
    } catch (e) {
      Logger.warn(src + '解密错误: ' + String(e));
      return null;
    }
  }

  /** 上游 skipDecode(source, isCover)：getRuleJs(source, isCover).isNullOrBlank() */
  static skipDecode(source: BookSource | RssSource | null, isCover: boolean): boolean {
    const ruleJs: string | null = ImageUtils.getRuleJs(source, isCover);
    return ruleJs === null || ruleJs.trim().length === 0;
  }

  /** 上游 private fun getRuleJs(source: BaseSource?, isCover: Boolean): String? */
  private static getRuleJs(source: BookSource | RssSource | null, isCover: boolean): string | null {
    if (source === null || source === undefined) {
      return null;
    }
    if (source instanceof BookSource) {
      if (isCover) {
        return source.coverDecodeJs;
      }
      return source.getContentRule().imageDecode;
    }
    if (source instanceof RssSource) {
      return source.coverDecodeJs;
    }
    return null;
  }

  private static sourceName(source: BookSource | RssSource): string {
    if (source instanceof BookSource) {
      return source.bookSourceName;
    }
    return (source as RssSource).sourceName;
  }

  private static sourceKey(source: BookSource | RssSource): string {
    if (source instanceof BookSource) {
      return source.bookSourceUrl;
    }
    return (source as RssSource).sourceUrl;
  }

  private static sourceVariable(source: BookSource | RssSource): string {
    if (source instanceof BookSource) {
      return source.getVariable();
    }
    return '';
  }

  private static evalJsBytes(source: BookSource | RssSource, ruleJs: string, src: string,
    bytes: Uint8Array, book: Book | null): Uint8Array {
    const jsLib: string | null = source.jsLib;
    const key: string = ImageUtils.sourceKey(source);
    const ctx: Record<string, Object | null> = {};
    ctx['name'] = ImageUtils.sourceName(source);
    ctx['sourceUrl'] = key;
    ctx['variable'] = ImageUtils.sourceVariable(source);
    const extra: Record<string, Object | null> = {};
    extra['sourceCtx'] = ctx;
    extra['book'] = book === null ? null : (JSON.parse(JSON.stringify(book)) as Object);
    extra['result'] = toNumberArray(bytes);
    extra['src'] = src;
    const extraJson: string = JSON.stringify(extra);
    const evaluated: Object | null =
      SourceScopeEvaluator.evalSourceJs(jsLib, key, null, ruleJs, extraJson);
    return ImageUtils.toByteArray(evaluated);
  }

  /** 上游 evalJS(...) as ByteArray：只接受字节数组结果（错误类型抛错由调用方 runCatching 吞成 null）。 */
  private static toByteArray(value: Object | null): Uint8Array {
    if (value === null || value === undefined) {
      throw new Error('NullPointerException: null cannot be cast to non-null type ByteArray');
    }
    if (!Array.isArray(value)) {
      throw new Error('ClassCastException: value is not a byte array');
    }
    const items: Object[] = value as Object[];
    const out: Uint8Array = new Uint8Array(items.length);
    for (let i = 0; i < items.length; i++) {
      const item: Object = items[i];
      if (item === null || item === undefined) {
        throw new Error('ClassCastException: byte array element is null');
      }
      const num: number = Number(item);
      if (isNaN(num)) {
        throw new Error('NumberFormatException: ' + String(item));
      }
      out[i] = Math.trunc(num) & 0xFF;
    }
    return out;
  }
}
