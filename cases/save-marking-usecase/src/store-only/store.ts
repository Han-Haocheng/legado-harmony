// 转写面：SaveMarkingUseCase（上游 app/src/main/java/io/legado/app/domain/usecase/SaveMarkingUseCase.kt，147 行）
//
// 逐字对应关系见 README §转写面。与上游的差异只有三处，且都写进 README：
// - withContext(Dispatchers.IO) → 恒等（块内无真实挂起点；协作式挂起在 replay 里就是 await）。
// - Mutex.withLock → 本文件的 Mutex（FIFO 等待队列，语义与 kotlinx 单线程模型一致）。
// - 工具替身：MarkingJson（Gson 替身语义）/ Md5 / Uuid（上游是 GSON / MD5Utils / kotlin.uuid.Uuid）。
//
// 禁止 any/unknown/as const/globalThis：本文件会被 adapt-arkts 直接吃（--fail-on-residual）。

/** 上游 domain/model/BookContentProcessModels.kt 的 TextProcessAnchor。 */
export interface TextProcessAnchor {
  chapterIndex: number;
  chapterPosition: number | null;
  selectedText: string;
  contextBefore: string;
  contextAfter: string;
  normalizedTextHash: string;
}

/** 上游 domain/model/BookContentProcessModels.kt 的 TextProcessStyle。 */
export interface TextProcessStyle {
  textColor: number | null;
  bgColor: number | null;
  underlineMode: number;
  underlineColor: number | null;
  underlineWidth: number;
  underlineOffset: number;
  underlineSvgPath: string | null;
}

/** 上游 data/entities/BookMarking.kt（book_marks 表）。 */
export interface BookMarking {
  id: string;
  bookUrl: string;
  bookName: string;
  bookAuthor: string;
  chapterIndex: number | null;
  anchorJson: string;
  styleJson: string | null;
  note: string;
  chapterName: string;
  enabled: boolean;
  createdAt: number;
  updatedAt: number;
}

/**
 * 上游 domain/gateway/BookMarkingGateway.kt 的**本用例消费面**（use case 点名的 5 个方法）。
 * flowAll / flowByBook 是目录 Sheet 与管理页的订阅面，本切片不转（README §转写面）。
 */
export interface BookMarkingGateway {
  getByBook(bookName: string, bookAuthor: string, chapterIndex: number | null): BookMarking[];
  getById(id: string): BookMarking | null;
  upsert(bookMarking: BookMarking): void;
  setEnabled(id: string, enabled: boolean): void;
  delete(id: string): void;
}

/** 上游 kotlin.require(cond) { msg } 的异常类型（IllegalArgumentException + message）。 */
export class IllegalArgumentException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

function isBlank(value: string): boolean {
  if (value.length === 0) {
    return true;
  }
  return !/\S/u.test(value);
}

function isProcessTrimChar(code: number): boolean {
  return code <= 0x20 || code === 0x3000;
}

/** Kotlin String.lines()：按 \n、\r\n、\r 切行（尾随换行不额外产出一行）。 */
function splitLines(text: string): string[] {
  const result: string[] = [];
  let current = "";
  let index = 0;
  while (index < text.length) {
    const ch = text.charAt(index);
    if (ch === "\r") {
      result.push(current);
      current = "";
      if (index + 1 < text.length && text.charAt(index + 1) === "\n") {
        index += 2;
      } else {
        index += 1;
      }
    } else if (ch === "\n") {
      result.push(current);
      current = "";
      index += 1;
    } else {
      current += ch;
      index += 1;
    }
  }
  result.push(current);
  return result;
}

/** Kotlin trim(predicate)：两端剥掉满足谓词的字符。 */
function trimWhere(text: string, predicate: (code: number) => boolean): string {
  let start = 0;
  let end = text.length;
  while (start < end && predicate(text.charCodeAt(start))) {
    start += 1;
  }
  while (end > start && predicate(text.charCodeAt(end - 1))) {
    end -= 1;
  }
  return text.substring(start, end);
}

/** UTF-8 字节序列（Kotlin String.toByteArray() 默认即 UTF-8）。 */
function utf8Bytes(text: string): number[] {
  const bytes: number[] = [];
  let i = 0;
  while (i < text.length) {
    let code = text.charCodeAt(i);
    let next = i + 1;
    if (code >= 0xd800 && code <= 0xdbff && next < text.length) {
      const low = text.charCodeAt(next);
      if (low >= 0xdc00 && low <= 0xdfff) {
        code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00);
        next = i + 2;
      }
    }
    if (code < 0x80) {
      bytes.push(code);
    } else if (code < 0x800) {
      bytes.push(0xc0 | (code >> 6));
      bytes.push(0x80 | (code & 0x3f));
    } else if (code < 0x10000) {
      bytes.push(0xe0 | (code >> 12));
      bytes.push(0x80 | ((code >> 6) & 0x3f));
      bytes.push(0x80 | (code & 0x3f));
    } else {
      bytes.push(0xf0 | (code >> 18));
      bytes.push(0x80 | ((code >> 12) & 0x3f));
      bytes.push(0x80 | ((code >> 6) & 0x3f));
      bytes.push(0x80 | (code & 0x3f));
    }
    i = next;
  }
  return bytes;
}

function rotateLeft(value: number, shift: number): number {
  return (value << shift) | (value >>> (32 - shift));
}

function hex32(value: number): string {
  let text = "";
  let rest = value >>> 0;
  for (let i = 0; i < 4; i++) {
    const byte = rest & 0xff;
    text += byte.toString(16).padStart(2, "0");
    rest = rest >>> 8;
  }
  return text;
}

/** 上游 utils/MD5Utils.kt 的 md5Encode(String)：UTF-8 字节 → 小写十六进制。 */
export class Md5 {
  static encode(text: string): string {
    const source = utf8Bytes(text);
    const buffer: number[] = [];
    for (let i = 0; i < source.length; i++) {
      buffer.push(source[i]);
    }
    buffer.push(0x80);
    while (buffer.length % 64 !== 56) {
      buffer.push(0);
    }
    const bitLength = source.length * 8;
    let high = Math.floor(bitLength / 4294967296);
    let low = bitLength - high * 4294967296;
    for (let i = 0; i < 4; i++) {
      buffer.push(low & 0xff);
      low = Math.floor(low / 256);
    }
    for (let i = 0; i < 4; i++) {
      buffer.push(high & 0xff);
      high = Math.floor(high / 256);
    }
    let a0 = 0x67452301;
    let b0 = 0xefcdab89;
    let c0 = 0x98badcfe;
    let d0 = 0x10325476;
    const shifts: number[] = [
      7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
      5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
      4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
      6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
    ];
    const constants: number[] = [];
    for (let i = 0; i < 64; i++) {
      constants.push(Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) | 0);
    }
    for (let offset = 0; offset < buffer.length; offset += 64) {
      const words: number[] = [];
      for (let i = 0; i < 16; i++) {
        const base = offset + i * 4;
        words.push(
          (buffer[base] | (buffer[base + 1] << 8) | (buffer[base + 2] << 16) | (buffer[base + 3] << 24)) | 0,
        );
      }
      let a = a0;
      let b = b0;
      let c = c0;
      let d = d0;
      for (let i = 0; i < 64; i++) {
        let f = 0;
        let g = 0;
        if (i < 16) {
          f = (b & c) | (~b & d);
          g = i;
        } else if (i < 32) {
          f = (d & b) | (~d & c);
          g = (5 * i + 1) % 16;
        } else if (i < 48) {
          f = b ^ c ^ d;
          g = (3 * i + 5) % 16;
        } else {
          f = c ^ (b | ~d);
          g = (7 * i) % 16;
        }
        const sum = (a + f + constants[i] + words[g]) | 0;
        const rotated = rotateLeft(sum, shifts[i]);
        const next = (b + rotated) | 0;
        a = d;
        d = c;
        c = b;
        b = next;
      }
      a0 = (a0 + a) | 0;
      b0 = (b0 + b) | 0;
      c0 = (c0 + c) | 0;
      d0 = (d0 + d) | 0;
    }
    return hex32(a0) + hex32(b0) + hex32(c0) + hex32(d0);
  }
}

/** 上游 kotlin.uuid.Uuid.random().toString()：随机 UUID v4 的 36 字符形式。 */
export class Uuid {
  static random(): string {
    const bytes: number[] = [];
    for (let i = 0; i < 16; i++) {
      bytes.push(Math.floor(Math.random() * 256));
    }
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    const hex: string[] = [];
    for (let i = 0; i < 16; i++) {
      hex.push(bytes[i].toString(16).padStart(2, "0"));
    }
    return hex.slice(0, 4).join("") + "-" + hex.slice(4, 6).join("") + "-" +
      hex.slice(6, 8).join("") + "-" + hex.slice(8, 10).join("") + "-" + hex.slice(10, 16).join("");
  }
}

/**
 * Gson 替身语义（与 golden 侧 cases/_shared-stubs/gson 的替身输出逐字节一致）：
 * 2 空格缩进、字段按声明序、**null 字段显式输出**（共享替身固定 serializeNulls=true，
 * 与真实 Gson 默认省略 null 不同，见 README §与上游的差异）、整数十进制、Float 保留 .0。
 */
export class MarkingJson {
  static anchorJson(anchor: TextProcessAnchor): string {
    const rows: string[] = [];
    rows.push("  \"chapterIndex\": " + MarkingJson.intText(anchor.chapterIndex));
    rows.push("  \"chapterPosition\": " + MarkingJson.nullableInt(anchor.chapterPosition));
    rows.push("  \"selectedText\": " + MarkingJson.quote(anchor.selectedText));
    rows.push("  \"contextBefore\": " + MarkingJson.quote(anchor.contextBefore));
    rows.push("  \"contextAfter\": " + MarkingJson.quote(anchor.contextAfter));
    rows.push("  \"normalizedTextHash\": " + MarkingJson.quote(anchor.normalizedTextHash));
    return "{\n" + rows.join(",\n") + "\n}";
  }

  static styleJson(style: TextProcessStyle): string {
    const rows: string[] = [];
    rows.push("  \"textColor\": " + MarkingJson.nullableInt(style.textColor));
    rows.push("  \"bgColor\": " + MarkingJson.nullableInt(style.bgColor));
    rows.push("  \"underlineMode\": " + MarkingJson.intText(style.underlineMode));
    rows.push("  \"underlineColor\": " + MarkingJson.nullableInt(style.underlineColor));
    rows.push("  \"underlineWidth\": " + MarkingJson.floatText(style.underlineWidth));
    rows.push("  \"underlineOffset\": " + MarkingJson.floatText(style.underlineOffset));
    rows.push("  \"underlineSvgPath\": " + (style.underlineSvgPath === null ? "null" : MarkingJson.quote(style.underlineSvgPath)));
    return "{\n" + rows.join(",\n") + "\n}";
  }

  /** 上游 GSON.fromJsonObject<TextProcessAnchor>(json).getOrNull()：解析失败 → null。 */
  static parseAnchor(json: string | null): TextProcessAnchor | null {
    if (json === null) {
      return null;
    }
    try {
      const raw = JSON.parse(json) as AnchorDto;
      return {
        chapterIndex: raw.chapterIndex === undefined ? 0 : raw.chapterIndex,
        chapterPosition: raw.chapterPosition === undefined || raw.chapterPosition === null ? null : raw.chapterPosition,
        selectedText: raw.selectedText === undefined ? "" : raw.selectedText,
        contextBefore: raw.contextBefore === undefined ? "" : raw.contextBefore,
        contextAfter: raw.contextAfter === undefined ? "" : raw.contextAfter,
        normalizedTextHash: raw.normalizedTextHash === undefined ? "" : raw.normalizedTextHash,
      };
    } catch (error) {
      return null;
    }
  }

  /** 上游 Int 是 32 位有符号：0xFFFF0000 在 Kotlin 里是 -65536，TS 的 number 是无符号视图 → 显式回转。 */
  private static intText(value: number): string {
    return String(value | 0);
  }

  private static nullableInt(value: number | null): string {
    return value === null ? "null" : String(value | 0);
  }

  /** Java Float.toString：整数值补 ".0"，1.5 → "1.5"，3.25 → "3.25"。 */
  private static floatText(value: number): string {
    if (value % 1 === 0) {
      return value.toFixed(1);
    }
    return String(value);
  }

  private static quote(value: string): string {
    let text = "\"";
    for (let i = 0; i < value.length; i++) {
      const ch = value.charAt(i);
      const code = value.charCodeAt(i);
      if (ch === "\"") {
        text += "\\\"";
      } else if (ch === "\\") {
        text += "\\\\";
      } else if (ch === "\n") {
        text += "\\n";
      } else if (ch === "\r") {
        text += "\\r";
      } else if (ch === "\t") {
        text += "\\t";
      } else if (ch === "\b") {
        text += "\\b";
      } else if (ch === "\f") {
        text += "\\f";
      } else if (code < 0x20) {
        text += "\\u" + code.toString(16).padStart(4, "0");
      } else if (code === 0x2028 || code === 0x2029) {
        text += "\\u" + code.toString(16).padStart(4, "0");
      } else {
        text += ch;
      }
    }
    return text + "\"";
  }
}

interface AnchorDto {
  chapterIndex?: number;
  chapterPosition?: number | null;
  selectedText?: string;
  contextBefore?: string;
  contextAfter?: string;
  normalizedTextHash?: string;
}

/** 上游 kotlinx.coroutines.sync.Mutex 的转写：FIFO 等待队列，unlock 直接把锁交给队头。 */
export class Mutex {
  private locked: boolean = false;
  private waiters: (() => void)[] = [];

  async lock(): Promise<void> {
    if (!this.locked) {
      this.locked = true;
      return;
    }
    await new Promise<void>((resolve: () => void) => {
      this.waiters.push(resolve);
    });
  }

  unlock(): void {
    const next = this.waiters.shift();
    if (next === undefined) {
      this.locked = false;
    } else {
      next();
    }
  }

  async withLock<T>(block: () => Promise<T>): Promise<T> {
    await this.lock();
    try {
      return await block();
    } finally {
      this.unlock();
    }
  }
}

/** 上游 domain/model/BookContentProcessEngine.kt 的 normalizeProcessText（本切片只消费这一个函数）。 */
export class BookContentProcessEngine {
  static normalizeProcessText(text: string): string {
    const lines = splitLines(text);
    const trimmed: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      trimmed.push(trimWhere(lines[i], isProcessTrimChar));
    }
    return trimWhere(trimmed.join("\n"), isProcessTrimChar);
  }
}

/**
 * 上游 domain/usecase/SaveMarkingUseCase.kt 的 1:1 转写。
 * 串行化「查旧 → 更新/新增」整段：快速双击保存会并发执行，各自查到「无旧标记」就会重复划线；
 * 锁住后两次保存退化成正确的先更新再更新。
 */
export class SaveMarkingUseCase {
  private readonly bookMarkingGateway: BookMarkingGateway;
  private readonly saveMutex: Mutex = new Mutex();

  constructor(bookMarkingGateway: BookMarkingGateway) {
    this.bookMarkingGateway = bookMarkingGateway;
  }

  async save(
    bookName: string,
    bookAuthor: string,
    bookUrl: string,
    chapterIndex: number,
    chapterPosition: number,
    selectedText: string,
    style: TextProcessStyle,
    chapterName: string = "",
    note: string = "",
    contextBefore: string = "",
    contextAfter: string = "",
  ): Promise<BookMarking> {
    return this.saveMutex.withLock(async () => {
      const normalized = BookContentProcessEngine.normalizeProcessText(selectedText);
      if (isBlank(normalized)) {
        throw new IllegalArgumentException("Selected text is empty");
      }
      const existing = await this.find(bookName, bookAuthor, chapterIndex, chapterPosition, normalized);
      const anchor: TextProcessAnchor = {
        chapterIndex: chapterIndex,
        chapterPosition: chapterPosition,
        selectedText: normalized,
        contextBefore: contextBefore,
        contextAfter: contextAfter,
        normalizedTextHash: Md5.encode(normalized),
      };
      const now = Date.now();
      if (existing !== null) {
        const updated: BookMarking = {
          id: existing.id,
          bookUrl: bookUrl,
          bookName: existing.bookName,
          bookAuthor: existing.bookAuthor,
          chapterIndex: existing.chapterIndex,
          anchorJson: MarkingJson.anchorJson(anchor),
          styleJson: MarkingJson.styleJson(style),
          note: note,
          chapterName: isBlank(chapterName) ? existing.chapterName : chapterName,
          enabled: true,
          createdAt: existing.createdAt,
          updatedAt: now,
        };
        this.bookMarkingGateway.upsert(updated);
        return updated;
      }
      const mark: BookMarking = {
        id: Uuid.random(),
        bookUrl: bookUrl,
        bookName: bookName,
        bookAuthor: bookAuthor,
        chapterIndex: chapterIndex,
        anchorJson: MarkingJson.anchorJson(anchor),
        styleJson: MarkingJson.styleJson(style),
        note: note,
        chapterName: chapterName,
        enabled: true,
        createdAt: now,
        updatedAt: now,
      };
      this.bookMarkingGateway.upsert(mark);
      return mark;
    });
  }

  async find(
    bookName: string,
    bookAuthor: string,
    chapterIndex: number,
    chapterPosition: number,
    selectedText: string,
  ): Promise<BookMarking | null> {
    const normalized = BookContentProcessEngine.normalizeProcessText(selectedText);
    const candidates = this.bookMarkingGateway.getByBook(bookName, bookAuthor, chapterIndex);
    for (let i = 0; i < candidates.length; i++) {
      const anchor = this.anchor(candidates[i]);
      if (anchor !== null && anchor.chapterPosition === chapterPosition && anchor.selectedText === normalized) {
        return candidates[i];
      }
    }
    return null;
  }

  async findById(id: string): Promise<BookMarking | null> {
    return this.bookMarkingGateway.getById(id);
  }

  async delete(id: string): Promise<void> {
    this.bookMarkingGateway.delete(id);
  }

  private anchor(mark: BookMarking): TextProcessAnchor | null {
    return MarkingJson.parseAnchor(mark.anchorJson);
  }
}
