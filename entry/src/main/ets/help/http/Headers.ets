/**
 * okhttp3.Headers 的子集逐行转写（上游 help/http 用到的全部成员）。
 *
 * 上游用法对照：
 *  - StrResponse.headers(): Headers / Cookies / header(name)      -> get / values / names
 *  - CookieManager.saveCookiesFromHeaders(url, headers)           -> Cookie.parseAll(url, headers)
 *  - CookieManager.toHeaders(): Headers.Builder.add(k, v)         -> HeadersBuilder.add
 *  - DecompressInterceptor: response.header("Content-Encoding")   -> Response.headers.get
 *  - HttpHelper 的 UA 拦截器: request.header(UA_NAME) / removeHeader -> get / newBuilder.removeAll
 *
 * okhttp 语义要点（照抄）：
 *  - 名字大小写不敏感，但保留首次出现时的大小写参与 names() 输出；
 *  - get(name) 返回**最后一个**值（okhttp Headers.get 即 getLast）；
 *  - 同名多值按添加顺序保存（Set-Cookie 依赖这一点）。
 */
export class Headers {
  private readonly nameList: string[];
  private readonly valueList: string[];

  private constructor(names: string[], values: string[]) {
    this.nameList = names;
    this.valueList = values;
  }

  static ofNamesValues(names: string[], values: string[]): Headers {
    return new Headers(names, values);
  }

  /** Headers.of(vararg namesAndValues: String) */
  static of(namesAndValues: string[]): Headers {
    if (namesAndValues.length % 2 !== 0) {
      throw new Error('Expected alternating header names and values');
    }
    const names: string[] = [];
    const values: string[] = [];
    let i: number = 0;
    while (i < namesAndValues.length) {
      const name: string = namesAndValues[i];
      const value: string = namesAndValues[i + 1];
      if (name.length === 0) {
        throw new Error('Headers cannot be empty');
      }
      names.push(name);
      values.push(value);
      i += 2;
    }
    return new Headers(names, values);
  }

  static builder(): HeadersBuilder {
    return new HeadersBuilder();
  }

  size(): number {
    return this.nameList.length;
  }

  name(index: number): string {
    return this.nameList[index];
  }

  value(index: number): string {
    return this.valueList[index];
  }

  names(): string[] {
    const out: string[] = [];
    const seen: Set<string> = new Set<string>();
    for (const name of this.nameList) {
      const lower: string = name.toLowerCase();
      if (!seen.has(lower)) {
        seen.add(lower);
        out.push(name);
      }
    }
    return out;
  }

  /** okhttp Headers.get(name): String? —— 最后一个值。 */
  get(name: string): string | null {
    for (let i = this.valueList.length - 1; i >= 0; i--) {
      if (this.nameList[i].toLowerCase() === name.toLowerCase()) {
        return this.valueList[i];
      }
    }
    return null;
  }

  /** okhttp Headers.values(name): List<String> */
  values(name: string): string[] {
    const out: string[] = [];
    for (let i = 0; i < this.nameList.length; i++) {
      if (this.nameList[i].toLowerCase() === name.toLowerCase()) {
        out.push(this.valueList[i]);
      }
    }
    return out;
  }

  toMultimap(): Map<string, string[]> {
    const out: Map<string, string[]> = new Map<string, string[]>();
    for (let i = 0; i < this.nameList.length; i++) {
      const name: string = this.nameList[i];
      const existing: string[] | undefined = out.get(name);
      if (existing === undefined) {
        out.set(name, [this.valueList[i]]);
      } else {
        existing.push(this.valueList[i]);
      }
    }
    return out;
  }

  newBuilder(): HeadersBuilder {
    const builder = new HeadersBuilder();
    for (let i = 0; i < this.nameList.length; i++) {
      builder.add(this.nameList[i], this.valueList[i]);
    }
    return builder;
  }

  /** okhttp Headers.Builder 的 name 校验 */
  static checkName(name: string): void {
    if (name.length === 0) {
      throw new Error('name is empty');
    }
    for (let i = 0; i < name.length; i++) {
      const ch: string = name.charAt(i);
      if (ch <= ' ' || ch >= '\u007f') {
        throw new Error('Unexpected char at index ' + i + ' in header name: ' + name);
      }
    }
  }

  /** okhttp Headers.Builder 的 value 校验 */
  static checkValue(value: string, name: string): void {
    for (let i = 0; i < value.length; i++) {
      const ch: string = value.charAt(i);
      if (ch === '\n' || ch === '\r' || ch < ' ') {
        throw new Error('Unexpected char at index ' + i + ' in value for header ' + name);
      }
    }
  }

  toString(): string {
    const out: string[] = [];
    for (let i = 0; i < this.nameList.length; i++) {
      out.push(this.nameList[i] + ': ' + this.valueList[i]);
    }
    return out.join('\n');
  }
}

export class HeadersBuilder {
  private readonly names: string[] = [];
  private readonly values: string[] = [];

  add(name: string, value: string): HeadersBuilder {
    Headers.checkName(name);
    Headers.checkValue(value, name);
    this.names.push(name);
    this.values.push(value);
    return this;
  }

  /** okhttp set(): 先删同名再追加 */
  set(name: string, value: string): HeadersBuilder {
    this.removeAll(name);
    return this.add(name, value);
  }

  removeAll(name: string): HeadersBuilder {
    let i: number = 0;
    while (i < this.names.length) {
      if (this.names[i].toLowerCase() === name.toLowerCase()) {
        this.names.splice(i, 1);
        this.values.splice(i, 1);
        continue;
      }
      i++;
    }
    return this;
  }

  get(name: string): string | null {
    for (let i = this.values.length - 1; i >= 0; i--) {
      if (this.names[i].toLowerCase() === name.toLowerCase()) {
        return this.values[i];
      }
    }
    return null;
  }

  build(): Headers {
    return Headers.ofNamesValues(this.names.slice(), this.values.slice());
  }
}
