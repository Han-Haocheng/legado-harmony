/**
 * okhttp3.ResponseBody 的用点子集逐行转写。
 *
 * 上游对应点：
 *  - OkHttpUtils.kt: ResponseBody.text(encode) / ResponseBody.decompressed()
 *  - DecompressInterceptor.kt: body.byteStream() / body.contentType() / ResponseBody.EMPTY
 *  - CookieManager.saveResponse(response): response.body 只是被忽略
 *
 * 与上游的差异（无法避免）：okhttp 的 body 是流（source），可以边下载边读；本端由
 * @ohos.net.http 一次性返回完整字节（ARRAY_BUFFER），所以这里用 Uint8Array 持有全量。
 * 语义差别只在「超大响应体的内存占用」，不影响字节内容。
 */
import { MediaType } from './MediaType';
import { forName, CharsetCodec } from '../../utils/Charsets';
import { utf8Bytes } from './HttpUrl';

export class ResponseBody {
  private readonly contentTypeValue: MediaType | null;
  private readonly contentBytes: Uint8Array;
  /** okhttp: 已知长度（>0）或 -1（未知，来自解压/合并后的 body） */
  private readonly contentLengthValue: number;

  constructor(contentType: MediaType | null, bytes: Uint8Array, contentLength: number) {
    this.contentTypeValue = contentType;
    this.contentBytes = bytes;
    this.contentLengthValue = contentLength;
  }

  static ofBytes(contentType: MediaType | null, bytes: Uint8Array,
    contentLength: number = bytes.length): ResponseBody {
    return new ResponseBody(contentType, bytes, contentLength);
  }

  static ofUtf8(contentType: MediaType | null, text: string): ResponseBody {
    const bytes: Uint8Array = utf8Bytes(text);
    return new ResponseBody(contentType, bytes, bytes.length);
  }

  /** okhttp ResponseBody.create(contentType, string) */
  static ofString(contentType: MediaType | null, text: string): ResponseBody {
    return ResponseBody.ofUtf8(contentType, text);
  }

  contentType(): MediaType | null {
    return this.contentTypeValue;
  }

  /** okhttp: contentLength(): Long —— -1 表示未知 */
  contentLength(): number {
    return this.contentLengthValue;
  }

  /** okhttp: bytes(): ByteArray（读完全量） */
  bytes(): Uint8Array {
    return this.contentBytes;
  }

  isEmpty(): boolean {
    return this.contentBytes.length === 0;
  }

  /** okhttp ResponseBody.string()：charset 取 contentType，缺省 UTF-8。 */
  string(): string {
    const contentType: MediaType | null = this.contentTypeValue;
    const charset: string | null = contentType === null ? null : contentType.charset();
    return this.stringWithCharset(charset === null ? 'UTF-8' : charset);
  }

  /** Java String(bytes, Charset.forName(charset)) 的等价物 */
  stringWithCharset(charset: string): string {
    const codec: CharsetCodec = forName(charset);
    return codec.decode(this.contentBytes);
  }

  toString(): string {
    const contentType: MediaType | null = this.contentTypeValue;
    return 'ResponseBody(' + (contentType === null ? 'unknown' : contentType.toString()) + ')';
  }
}

/** okhttp ResponseBody.EMPTY：长度 0 且 contentLength 为 0 */
export const EMPTY_RESPONSE_BODY: ResponseBody = ResponseBody.ofBytes(null, new Uint8Array(0), 0);
