// java.io 等价物（上游 BasicDictionary.convert 依赖 Reader/Writer/PushbackReader 的**确切**语义）。
// 本文件没有上游对应文件，属于标准库等价层；语义按 JDK 21 java.io 实现逐行复刻。
//
// 为什么必须复刻而不是直接按字符串下标扫：
//   上游 convert(Reader, Writer) 是「定长窗口 + 回推」，窗口是否补满决定了长词还能不能匹配上。
//   实测（本案例跑过 Java Trace 副本）：PushbackReader.read 在回推内容之外**还会向底层补读**，
//   所以窗口恒为 min(剩余文本, maxLen)，与「每个位置都用完整窗口」等价；但这是被复刻下的行为，
//   不是重写后的假设 —— 端口保留原结构，未来词典变大（maxLen 变长）时行为仍然一致。
//
// 另外：Java 侧是 PushbackReader(new BufferedReader(reader), maxLen)。BufferedReader 只影响
// 底层一次读多少，对 StringReader 不产生行为差异（StringReader 总是返回 min(len, 剩余)），
// 所以这里省掉 BufferedReader，并在 StringReader/ PushbackReader 上保持同样的边界检查。

/** java.io.Reader 的最小等价接口：read(char[] cbuf) 读满返回 n，EOF 返回 -1。 */
export interface Reader {
  read(cbuf: string[], off: number, len: number): number;
}

/** java.io.Writer 的最小等价接口：只用到 write(String)。 */
export interface Writer {
  write(text: string): void;
}

/** java.io.StringReader */
export class StringReader implements Reader {
  private text: string;
  private next: number = 0;

  constructor(text: string) {
    this.text = text;
  }

  read(cbuf: string[], off: number, len: number): number {
    if (off < 0 || off > cbuf.length || len < 0 || off + len > cbuf.length || off + len < 0) {
      throw new Error("IndexOutOfBoundsException");
    } else if (len === 0) {
      return 0;
    }
    if (this.next >= this.text.length) {
      return -1;
    }
    const n: number = Math.min(this.text.length - this.next, len);
    for (let i = 0; i < n; i++) {
      cbuf[off + i] = this.text.charAt(this.next + i);
    }
    this.next += n;
    return n;
  }
}

/** java.io.StringWriter（只实现 write(String) 与 toString()） */
export class StringWriter implements Writer {
  private buffer: string = "";

  write(text: string): void {
    this.buffer = this.buffer + text;
  }

  toString(): string {
    return this.buffer;
  }
}

/**
 * java.io.PushbackReader（JDK 21 语义）：
 *   read(cbuf, off, len) 先出回推内容（avail 个），若 len 仍有剩余则向底层补读 n 个；
 *   底层 EOF 时返回 avail > 0 ? avail : -1。
 *   unread(cbuf, off, len) 要求 len <= pos，否则 IOException("Pushback buffer overflow")。
 */
export class PushbackReader implements Reader {
  private reader: Reader;
  private buf: string[];
  private pos: number;

  constructor(reader: Reader, size: number) {
    if (size <= 0) {
      throw new Error("IllegalArgumentException: size <= 0");
    }
    this.reader = reader;
    this.buf = new Array<string>(size).fill("");
    this.pos = size;
  }

  unread(cbuf: string[], off: number, len: number): void {
    if (len > this.pos) {
      throw new Error("IOException: Pushback buffer overflow");
    }
    this.pos -= len;
    for (let i = 0; i < len; i++) {
      this.buf[this.pos + i] = cbuf[off + i];
    }
  }

  read(cbuf: string[], off: number, len: number): number {
    let avail: number = 0;
    if (len === 0) {
      return 0;
    }
    if (this.pos < this.buf.length) {
      avail = this.buf.length - this.pos;
      if (len < avail) {
        avail = len;
      }
      for (let i = 0; i < avail; i++) {
        cbuf[off + i] = this.buf[this.pos + i];
      }
      this.pos += avail;
      off += avail;
      len -= avail;
    }
    if (len > 0) {
      const n: number = this.reader.read(cbuf, off, len);
      if (n === -1) {
        return avail > 0 ? avail : -1;
      }
      return avail + n;
    }
    return avail;
  }

  /** java.io.Reader.read()：读 1 个 code unit（这里返回 code unit 字符串，EOF 抛错由调用方保证不发生）。 */
  readChar(): string {
    if (this.pos < this.buf.length) {
      const ch: string = this.buf[this.pos];
      this.pos += 1;
      return ch;
    }
    const single: string[] = [""];
    const n: number = this.reader.read(single, 0, 1);
    if (n === -1) {
      throw new Error("IOException: end of stream");
    }
    return single[0];
  }
}
