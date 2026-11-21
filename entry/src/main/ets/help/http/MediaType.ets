/**
 * 上游用 okhttp3.MediaType，本端按用到的子集逐行转写。
 *
 * 上游对应点：
 *  - OkHttpUtils.kt: formContentType = "application/x-www-form-urlencoded".toMediaType()
 *  - OkHttpUtils.kt: json.toRequestBody("application/json; charset=UTF-8".toMediaType())
 *  - OkHttpUtils.kt: (value["contentType"] as? String)?.toMediaType()
 *  - OkHttpUtils.kt: multipartBody.setType(type.toMediaType())
 *  - OkHttpUtils.kt: ResponseBody.contentType()?.charset() —— text() 的字符集第二优先级
 *  - DecompressInterceptor.kt: body.contentType() 原样带到解码后的 body
 *
 * okhttp3.MediaType.parse() 的行为（4.x/5.x 相同）：
 *  - "type/subtype; k=v; k2=\"v2\""，两侧空白去掉，type/subtype 转小写；
 *  - type 与 subtype 必须非空且是 token，否则返回 null；
 *  - charset() 就是 parameters["charset"]（不做大小写归一、不做合法性校验）；
 *    上游 text() 里 Charset.forName 才校验，非法名字抛 UnsupportedCharsetException ——
 *    本端由 utils/Charsets.forName 抛 RangeError 对应，这里不预校验。
 */
export class MediaType {
  readonly mediaType: string;
  readonly type: string;
  readonly subtype: string;
  readonly parameters: Map<string, string>;

  private constructor(mediaType: string, type: string, subtype: string,
    parameters: Map<string, string>) {
    this.mediaType = mediaType;
    this.type = type;
    this.subtype = subtype;
    this.parameters = parameters;
  }

  /** okhttp3.MediaType.Companion.toMediaType(str)：parse 失败抛 IllegalArgumentException。 */
  static toMediaType(mediaType: string): MediaType {
    const parsed: MediaType | null = MediaType.parse(mediaType);
    if (parsed === null) {
      throw new Error('Malformed media type: ' + mediaType);
    }
    return parsed;
  }

  /** okhttp3.MediaType.parse(str)：非法返回 null（不抛）。 */
  static parse(mediaType: string): MediaType | null {
    const slash: number = mediaType.indexOf('/');
    if (slash < 0) {
      return null;
    }
    const type: string = mediaType.substring(0, slash).trim().toLowerCase();
    if (type.length === 0 || !MediaType.isToken(type)) {
      return null;
    }
    const semicolon: number = mediaType.indexOf(';', slash + 1);
    const subtypeRaw: string = semicolon < 0
      ? mediaType.substring(slash + 1)
      : mediaType.substring(slash + 1, semicolon);
    const subtype: string = subtypeRaw.trim().toLowerCase();
    if (subtype.length === 0 || !MediaType.isToken(subtype)) {
      return null;
    }
    const parameters: Map<string, string> = new Map<string, string>();
    if (semicolon >= 0) {
      let pos: number = semicolon;
      const length: number = mediaType.length;
      while (pos < length) {
        const eq: number = MediaType.indexIn(mediaType, '=', pos + 1, length);
        if (eq < 0) {
          return null;
        }
        const name: string = mediaType.substring(pos + 1, eq).trim().toLowerCase();
        if (name.length === 0) {
          return null;
        }
        let valueStart: number = eq + 1;
        while (valueStart < length && MediaType.isWhitespace(mediaType.charAt(valueStart))) {
          valueStart++;
        }
        let value: string;
        if (valueStart < length && mediaType.charAt(valueStart) === '"') {
          valueStart++;
          const closeQuote: number = mediaType.indexOf('"', valueStart);
          if (closeQuote < 0) {
            return null;
          }
          value = mediaType.substring(valueStart, closeQuote);
          const afterQuote: number = mediaType.indexOf(';', closeQuote + 1);
          pos = afterQuote < 0 ? length : afterQuote;
        } else {
          const nextSemicolon: number = mediaType.indexOf(';', valueStart);
          const valueEnd: number = nextSemicolon < 0 ? length : nextSemicolon;
          value = mediaType.substring(valueStart, valueEnd).trim();
          pos = valueEnd;
        }
        parameters.set(name, value);
      }
    }
    return new MediaType(type + '/' + subtype + MediaType.renderParameters(parameters),
      type, subtype, parameters);
  }

  /** okhttp: fun charset(): Charset? —— 这里只回名字，解码交给调用方。 */
  charset(): string | null {
    const value: string | undefined = this.parameters.get('charset');
    if (value === undefined) {
      return null;
    }
    return value;
  }

  toString(): string {
    return this.mediaType;
  }

  private static renderParameters(parameters: Map<string, string>): string {
    if (parameters.size === 0) {
      return '';
    }
    const parts: string[] = [];
    const keys: string[] = Array.from(parameters.keys());
    for (const key of keys) {
      const value: string | undefined = parameters.get(key);
      parts.push('; ' + key + '=' + (value === undefined ? '' : value));
    }
    return parts.join('');
  }

  private static indexIn(text: string, ch: string, from: number, end: number): number {
    for (let i = from; i < end; i++) {
      if (text.charAt(i) === ch) {
        return i;
      }
    }
    return -1;
  }

  private static isWhitespace(ch: string): boolean {
    return ch === ' ' || ch === '\t' || ch === '\r' || ch === '\n';
  }

  /** RFC 7230 token（okhttp 用 HttpHeaders.isToken）。 */
  private static isToken(value: string): boolean {
    for (let i = 0; i < value.length; i++) {
      const ch: string = value.charAt(i);
      if (ch <= ' ' || ch >= '\u007f' || '()<>@,;:\\"/[]?={}'.indexOf(ch) >= 0) {
        return false;
      }
    }
    return true;
  }
}
