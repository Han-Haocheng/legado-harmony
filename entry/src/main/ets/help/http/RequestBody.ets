/**
 * okhttp3.RequestBody / FormBody / MultipartBody 的用点子集逐行转写。
 *
 * 上游对应点（全部在 OkHttpUtils.kt）：
 *  - encodedForm.toRequestBody(formContentType)                    -> RequestBody.create
 *  - json.toRequestBody("application/json; charset=UTF-8")         -> RequestBody.create
 *  - file.asRequestBody(mediaType) / file.toRequestBody(mediaType)  -> RequestBody.fromBytes
 *  - FormBody.Builder().add(name, value) / addEncoded(name, value)  -> FormBody.Builder
 *  - MultipartBody.Builder().setType(type).addFormDataPart(...)     -> MultipartBody.Builder
 *
 * 编码集与 okhttp 对齐：表单分量用 FORM_ENCODE_SET + plusIsSpace=true（空格 -> '+'），
 * Content-Disposition 里的 name/filename 用 okhttp 的 QUOTED 转义（\\ 与 "）。
 */
import { MediaType } from './MediaType';
import { utf8Bytes } from './HttpUrl';

/**
 * okhttp 5.5.0 FormBody 的转义集（用真实 okhttp 扫 0x20..0x7e 逐字符得证，见 .tmp-work/ocr-builders/real/sweep-real.tsv）。
 * 空格不在此集：它按 plusIsSpace 写成 '+'。
 */
const FORM_ENCODE_SET: string = '!"#$%&\'()+,/:;<=>?@[\\]^`{|}~';

export class RequestBody {
  private readonly contentTypeValue: MediaType | null;
  private readonly contentBytes: Uint8Array;

  constructor(contentType: MediaType | null, contentBytes: Uint8Array) {
    this.contentTypeValue = contentType;
    this.contentBytes = contentBytes;
  }

  /** RequestBody.create(mediaType, string) */
  static create(contentType: MediaType | null, content: string): RequestBody {
    return new RequestBody(contentType, utf8Bytes(content));
  }

  /** RequestBody.create(mediaType, byteArray) / File.asRequestBody(mediaType) */
  static fromBytes(contentType: MediaType | null, content: Uint8Array): RequestBody {
    return new RequestBody(contentType, content);
  }

  contentType(): MediaType | null {
    return this.contentTypeValue;
  }

  /** okhttp: contentLength(): Long —— 本端统一返回实际字节数 */
  contentLength(): number {
    return this.contentBytes.length;
  }

  bytes(): Uint8Array {
    return this.contentBytes;
  }

  isDuplex(): boolean {
    return false;
  }

  toString(): string {
    return 'RequestBody(' + this.contentBytes.length.toString() + ' byte body)';
  }
}

export class FormBody extends RequestBody {
  static readonly CONTENT_TYPE: MediaType =
    MediaType.toMediaType('application/x-www-form-urlencoded');

  private readonly names: string[];
  private readonly values: string[];

  private constructor(names: string[], values: string[]) {
    super(FormBody.CONTENT_TYPE, FormBody.encode(names, values));
    this.names = names;
    this.values = values;
  }

  size(): number {
    return this.names.length;
  }

  name(index: number): string {
    return this.names[index];
  }

  value(index: number): string {
    return this.values[index];
  }

  static builder(): FormBodyBuilder {
    return new FormBodyBuilder();
  }

  static createOf(names: string[], values: string[]): FormBody {
    return new FormBody(names, values);
  }

  private static encode(names: string[], values: string[]): Uint8Array {
    const text: string = FormBody.joinPairs(names, values);
    return utf8Bytes(text);
  }

  private static joinPairs(names: string[], values: string[]): string {
    const pairs: string[] = [];
    for (let i = 0; i < names.length; i++) {
      pairs.push(names[i] + '=' + values[i]);
    }
    return pairs.join('&');
  }
}

export class FormBodyBuilder {
  private readonly names: string[] = [];
  private readonly values: string[] = [];

  /** okhttp FormBody.Builder.add(name, value) */
  add(name: string, value: string): FormBodyBuilder {
    this.names.push(canonicalizeForm(name, false));
    this.values.push(canonicalizeForm(value, false));
    return this;
  }

  /** okhttp FormBody.Builder.addEncoded(name, value) */
  addEncoded(name: string, value: string): FormBodyBuilder {
    this.names.push(name);
    this.values.push(value);
    return this;
  }

  build(): FormBody {
    return FormBody.createOf(this.names.slice(), this.values.slice());
  }
}

/**
 * okhttp canonicalize(FORM_ENCODE_SET, plusIsSpace = true, alreadyEncoded = false)。
 * 空格 -> '+'；'%' 与 '+' 必须转义（否则服务端把 '+' 解成空格、把 '%XX' 当已编码）；
 * 其余 >=0x80 / <0x20 / 0x7f / 在集合内的一律 UTF-8 百分号转义。
 * 代理对按码点整体编码（okhttp 用 codePointAt），不能逐 charCode 编成两个 '?'。
 */
function canonicalizeForm(value: string, alreadyEncoded: boolean): string {
  let out: string = '';
  for (let i = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    const code: number = value.charCodeAt(i);
    if (ch === ' ') {
      out += '+';
      continue;
    }
    let unit: string = ch;
    if (code >= 0xd800 && code <= 0xdbff && i + 1 < value.length) {
      const low: number = value.charCodeAt(i + 1);
      if (low >= 0xdc00 && low <= 0xdfff) {
        unit = ch + value.charAt(i + 1);
        i++;
      }
    }
    if (unit.length > 1 || code >= 0x80 || code < 0x20 || code === 0x7f ||
      FORM_ENCODE_SET.indexOf(ch) >= 0) {
      const bytes: Uint8Array = utf8Bytes(unit);
      for (let bi = 0; bi < bytes.length; bi++) {
        const b: number = bytes[bi];
        out += '%';
        out += '0123456789ABCDEF'.charAt((b >> 4) & 0xf);
        out += '0123456789ABCDEF'.charAt(b & 0xf);
      }
      continue;
    }
    out += unit;
  }
  return out;
}

export class MultipartPart {
  /** okhttp Part.headers 的文本形态：每行一个头 */
  readonly headers: string[];
  readonly body: RequestBody;

  constructor(headers: string[], body: RequestBody) {
    this.headers = headers;
    this.body = body;
  }

  static createFormData(name: string, filename: string | null, body: RequestBody): MultipartPart {
    const disposition: string[] = [];
    disposition.push('form-data; name=' + MultipartPart.quote(name));
    if (filename !== null) {
      disposition.push('filename=' + MultipartPart.quote(filename));
    }
    const headers: string[] = [];
    headers.push('Content-Disposition: ' + disposition.join('; '));
    const contentType: MediaType | null = body.contentType();
    if (contentType !== null) {
      headers.push('Content-Type: ' + contentType.toString());
    }
    return new MultipartPart(headers, body);
  }

  /** okhttp appendQuotedString：\\ 和 " 加反斜杠 */
  private static quote(value: string): string {
    let out: string = '\"';
    for (let i = 0; i < value.length; i++) {
      const ch: string = value.charAt(i);
      if (ch === '\n') {
        out += '%0A';
        continue;
      }
      if (ch === '\r') {
        out += '%0D';
        continue;
      }
      if (ch === '"') {
        out += '%22';
        continue;
      }
      out += ch;
    }
    return out + '\"';
  }
}

export class MultipartBody extends RequestBody {
  private readonly parts: MultipartPart[];
  private readonly boundaryValue: string;
  private readonly typeValue: MediaType;

  private constructor(parts: MultipartPart[], boundary: string, type: MediaType,
    contentType: MediaType, content: Uint8Array) {
    super(contentType, content);
    this.parts = parts;
    this.boundaryValue = boundary;
    this.typeValue = type;
  }

  size(): number {
    return this.parts.length;
  }

  part(index: number): MultipartPart {
    return this.parts[index];
  }

  boundary(): string {
    return this.boundaryValue;
  }

  type(): MediaType {
    return this.typeValue;
  }

  static builder(): MultipartBodyBuilder {
    return new MultipartBodyBuilder();
  }

  static createOf(parts: MultipartPart[], boundary: string, type: MediaType,
    contentType: MediaType, content: Uint8Array): MultipartBody {
    return new MultipartBody(parts, boundary, type, contentType, content);
  }
}

export class MultipartBodyBuilder {
  private readonly parts: MultipartPart[] = [];
  private boundaryValue: string | null = null;
  private typeValue: MediaType | null = null;

  /** okhttp MultipartBody.Builder.setType(type) */
  setType(type: MediaType): MultipartBodyBuilder {
    this.typeValue = type;
    return this;
  }

  /** okhttp addFormDataPart(name, filename, body) */
  addFormDataPart(name: string, filename: string | null, body: RequestBody): MultipartBodyBuilder {
    this.parts.push(MultipartPart.createFormData(name, filename, body));
    return this;
  }

  /** okhttp addFormDataPart(name, value)（无文件名，Content-Type 由 body 决定） */
  addFormDataValue(name: string, value: string): MultipartBodyBuilder {
    this.parts.push(MultipartPart.createFormData(name, null,
      RequestBody.create(MediaType.toMediaType('text/plain; charset=utf-8'), value)));
    return this;
  }

  setBoundary(boundary: string): MultipartBodyBuilder {
    this.boundaryValue = boundary;
    return this;
  }

  build(): MultipartBody {
    const boundary: string = this.boundaryValue === null ? randomBoundary() : this.boundaryValue;
    const type: MediaType = this.typeValue === null
      ? MediaType.toMediaType('multipart/mixed') : this.typeValue;
    const contentType: MediaType = MediaType.toMediaType(type.toString() + '; boundary=' + boundary);
    const content: Uint8Array = MultipartBodyBuilder.encode(this.parts, boundary);
    return MultipartBody.createOf(this.parts.slice(), boundary, type, contentType, content);
  }

  /** okhttp MultipartBody.writeOrCountBytes 的字节流部分（一次性收集，不流式） */
  private static encode(parts: MultipartPart[], boundary: string): Uint8Array {
    const chunks: number[] = [];
    for (const part of parts) {
      MultipartBodyBuilder.appendUtf8(chunks, '--' + boundary + '\r\n');
      for (const header of part.headers) {
        MultipartBodyBuilder.appendUtf8(chunks, header + '\r\n');
      }
      MultipartBodyBuilder.appendUtf8(chunks, '\r\n');
      const bodyBytes: Uint8Array = part.body.bytes();
      for (let i = 0; i < bodyBytes.length; i++) {
        chunks.push(bodyBytes[i]);
      }
      MultipartBodyBuilder.appendUtf8(chunks, '\r\n');
    }
    MultipartBodyBuilder.appendUtf8(chunks, '--' + boundary + '--\r\n');
    return new Uint8Array(chunks);
  }

  private static appendUtf8(target: number[], text: string): void {
    const bytes: Uint8Array = utf8Bytes(text);
    for (let i = 0; i < bytes.length; i++) {
      target.push(bytes[i]);
    }
  }
}

/** okhttp: UUID.randomUUID().toString() as boundary */
function randomBoundary(): string {
  let out: string = '';
  const hex: string = '0123456789abcdef';
  for (let i = 0; i < 32; i++) {
    if (i === 8 || i === 12 || i === 16 || i === 20) {
      out += '-';
    }
    out += hex.charAt(Math.floor(Math.random() * 16));
  }
  return out;
}
