/**
 * UMD 读方向转写（上游 me.ag2s.umdlib，Java）。
 *
 * 转写面见 README「转写面（重要）」：只转「读」方向被 read()/getContent() 消费的声明。
 * 写入方向（buildHeader/buildChapters/buildUmd/buildCover/buildEnd、文件读写、随机字节）未转。
 *
 * 与 Java 的对应关系逐类 1:1：类名、方法名、字段名（含 _AdditionalCheckNumber/_TotalContentLen）照抄。
 * 允许的差异只有日志（Java 的 System.out.println 不复刻）与 IOException 声明（JS 无受检异常）。
 *
 * 解压是唯一平台能力：Java 用 java.util.zip.Inflater，这里通过 Inflater 接口注入，
 * 由 replay.ts 提供 node:zlib 实现——store 本身不依赖任何宿主模块，可被 adapt-arkts 直接消费。
 */

/** 平台能力：zlib 解压（Java: java.util.zip.Inflater，nowrap=false） */
export interface Inflater {
  inflate(compress: number[]): number[];
}

/**
 * 携带 Java 异常类简单名的错误：golden 里记录的是 Java 的 getClass().getSimpleName()，
 * 直接抛 Error 会丢掉这层对应（例如 IOException vs Error）。
 */
export class UmdError extends Error {
  readonly javaName: string;

  constructor(javaName: string, message: string) {
    super(message);
    this.javaName = javaName;
  }
}

const HEX_DIGITS = "0123456789ABCDEF";

/** Java: (short) 强制转换 */
export function toShort(value: number): number {
  const v = value & 0xFFFF;
  return v >= 0x8000 ? v - 0x10000 : v;
}

/** Java: (byte) 强制转换 */
export function toByte(value: number): number {
  const v = value & 0xFF;
  return v >= 0x80 ? v - 0x100 : v;
}

/** Java: UmdUtils.stringToUnicodeBytes（StandardCharsets.UTF_16LE，无 BOM） */
export function stringToUnicodeBytes(s: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < s.length; i++) {
    const code = s.charCodeAt(i);
    out.push(code & 0xFF);
    out.push((code >> 8) & 0xFF);
  }
  return out;
}

/**
 * Java: UmdUtils.unicodeBytesToString（new String(bytes, UTF_16LE)）。
 *
 * 两处必须照抄 Java 的替换行为（JS 的 utf16le 解码器不保证一致）：
 *   1. 奇数尾字节 → 一个 U+FFFD；
 *   2. 孤立代理（高位无后续低位 / 孤立低位）→ 每个替换为 U+FFFD。
 */
export function unicodeBytesToString(bytes: number[] | null): string {
  if (bytes === null) {
    return "";
  }
  let out = "";
  let i = 0;
  while (i + 1 < bytes.length) {
    const code = bytes[i] | (bytes[i + 1] << 8);
    if (code >= 0xD800 && code <= 0xDBFF) {
      // JDK 的 UTF_16 解码器把「高位代理 + 非低位代理」整段（2 个码元）判为 malformed，
      // 只输出 1 个 U+FFFD 并吞掉第二个码元；只有到流尾（后面没有码元可取）时才只吞 1 个。
      // 实测（Oracle.java）：00d84100 → U+FFFD；00d800d8 → U+FFFD；00d8 → U+FFFD。
      if (i + 3 < bytes.length) {
        const next = bytes[i + 2] | (bytes[i + 3] << 8);
        if (next >= 0xDC00 && next <= 0xDFFF) {
          out += String.fromCharCode(code) + String.fromCharCode(next);
        } else {
          out += "\uFFFD";
        }
        i += 4;
      } else {
        out += "\uFFFD";
        i += 2;
      }
      continue;
    }
    if (code >= 0xDC00 && code <= 0xDFFF) {
      out += "\uFFFD";
      i += 2;
      continue;
    }
    out += String.fromCharCode(code);
    i += 2;
  }
  if (bytes.length % 2 === 1) {
    out += "\uFFFD";
  }
  return out;
}

/** Java: UmdUtils.toHex（两位大写，无分隔） */
export function toHex(bytes: number[]): string {
  let out = "";
  for (let i = 0; i < bytes.length; i++) {
    const v = bytes[i] & 0xFF;
    out += HEX_DIGITS.charAt(Math.floor(v / 16)) + HEX_DIGITS.charAt(v % 16);
  }
  return out;
}

/** Java: UmdUtils.decompress —— 循环 inflate 到 finished 为止 */
export function decompress(compress: number[] | null, inflater: Inflater): number[] {
  if (compress === null) {
    throw new UmdError("NullPointerException", "NullPointerException");
  }
  return inflater.inflate(compress);
}

/** Java: ByteArrayOutputStream 里被 UmdChapters.contents 用到的子集 */
export class ByteSink {
  private data: number[] = [];

  write(bytes: number[]): void {
    for (let i = 0; i < bytes.length; i++) {
      this.data.push(bytes[i]);
    }
  }

  size(): number {
    return this.data.length;
  }

  toByteArray(): number[] {
    return this.data.slice();
  }

  reset(): void {
    this.data = [];
  }
}

/** Java: me.ag2s.umdlib.tool.StreamReader（读方向；is.read 逐字节等价 => EOF 补 0、部分读余位补 0） */
export class StreamReader {
  private readonly data: number[];
  private pos: number = 0;
  offset: number = 0;
  size: number = 0;

  constructor(data: number[]) {
    this.data = data;
  }

  private nextByte(): number {
    if (this.pos >= this.data.length) {
      return -1;
    }
    const v = this.data[this.pos];
    this.pos += 1;
    return v & 0xFF;
  }

  private incCount(value: number): void {
    const temp = this.offset + value;
    this.offset = temp < 0 ? 2147483647 : temp;
  }

  readUint8(): number {
    const v = this.nextByte();
    this.incCount(1);
    return v < 0 ? 0 : v;
  }

  readByte(): number {
    const v = this.nextByte();
    this.incCount(1);
    return v < 0 ? 0 : toByte(v);
  }

  /**
   * Java: is.read(byte[len])。ByteArrayInputStream 读到 EOF 时返回已读字节数、其余位保持 0；
   * 逐字节读与「一次读 + 余位补 0」结果相同。
   */
  readBytes(len: number): number[] | null {
    if (len < 0) {
      throw new UmdError("IllegalArgumentException", "Length must > 0: " + String(len));
    }
    if (len === 0) {
      return null;
    }
    const out: number[] = [];
    for (let i = 0; i < len; i++) {
      const v = this.nextByte();
      out.push(v < 0 ? 0 : v);
    }
    this.incCount(len);
    return out;
  }

  readHex(len: number): string {
    if (len < 1) {
      throw new UmdError("IllegalArgumentException", "Length must > 0: " + String(len));
    }
    const bytes: number[] = [];
    for (let i = 0; i < len; i++) {
      const v = this.nextByte();
      bytes.push(v < 0 ? 0 : v);
    }
    this.incCount(len);
    return toHex(bytes);
  }

  readShort(): number {
    const b0 = this.readUint8();
    const b1 = this.readUint8();
    return toShort((b0 << 8) | b1);
  }

  readShortLe(): number {
    const b0 = this.readUint8();
    const b1 = this.readUint8();
    return toShort((b1 << 8) | b0);
  }

  readInt(): number {
    const b0 = this.readUint8();
    const b1 = this.readUint8();
    const b2 = this.readUint8();
    const b3 = this.readUint8();
    return ((b0 << 24) | (b1 << 16) | (b2 << 8) | b3) | 0;
  }

  readIntLe(): number {
    const b0 = this.readUint8();
    const b1 = this.readUint8();
    const b2 = this.readUint8();
    const b3 = this.readUint8();
    return ((b3 << 24) | (b2 << 16) | (b1 << 8) | b0) | 0;
  }

  skip(len: number): void {
    this.readBytes(len);
  }

  // Java 的 read(byte[]) / read(byte[], int, int) 是缓冲区重载，读方向无调用方，按转写面声明未转。
}

/** Java: me.ag2s.umdlib.domain.UmdHeader（字段 + 访问器 + toString；buildHeader/buildType 属写入方向，未转） */
export class UmdHeader {
  private umdType: number = 0;
  private title: string | null = null;
  private author: string | null = null;
  private year: string | null = null;
  private month: string | null = null;
  private day: string | null = null;
  private bookType: string | null = null;
  private bookMan: string | null = null;
  private shopKeeper: string | null = null;

  getUmdType(): number {
    return this.umdType;
  }

  setUmdType(value: number): void {
    this.umdType = value;
  }

  getTitle(): string | null {
    return this.title;
  }

  setTitle(value: string | null): void {
    this.title = value;
  }

  getAuthor(): string | null {
    return this.author;
  }

  setAuthor(value: string | null): void {
    this.author = value;
  }

  getYear(): string | null {
    return this.year;
  }

  setYear(value: string | null): void {
    this.year = value;
  }

  getMonth(): string | null {
    return this.month;
  }

  setMonth(value: string | null): void {
    this.month = value;
  }

  getDay(): string | null {
    return this.day;
  }

  setDay(value: string | null): void {
    this.day = value;
  }

  getBookType(): string | null {
    return this.bookType;
  }

  setBookType(value: string | null): void {
    this.bookType = value;
  }

  getBookMan(): string | null {
    return this.bookMan;
  }

  setBookMan(value: string | null): void {
    this.bookMan = value;
  }

  getShopKeeper(): string | null {
    return this.shopKeeper;
  }

  setShopKeeper(value: string | null): void {
    this.shopKeeper = value;
  }

  toString(): string {
    return "UmdHeader{" +
      "umdType=" + String(this.umdType) +
      ", title='" + nullToText(this.title) + "'" +
      ", author='" + nullToText(this.author) + "'" +
      ", year='" + nullToText(this.year) + "'" +
      ", month='" + nullToText(this.month) + "'" +
      ", day='" + nullToText(this.day) + "'" +
      ", bookType='" + nullToText(this.bookType) + "'" +
      ", bookMan='" + nullToText(this.bookMan) + "'" +
      ", shopKeeper='" + nullToText(this.shopKeeper) + "'" +
      "}";
  }
}

/** Java 字符串拼接把 null 变成 "null" */
export function nullToText(value: string | null): string {
  return value === null ? "null" : value;
}

/** Java: me.ag2s.umdlib.domain.UmdCover（数据字段 + 访问器；buildCover/load/initDefaultCover 未转） */
export class UmdCover {
  private coverData: number[] | null = null;

  constructor(coverData: number[] | null) {
    this.coverData = coverData;
  }

  getCoverData(): number[] | null {
    return this.coverData;
  }

  setCoverData(value: number[] | null): void {
    this.coverData = value;
  }
}

/** Java: me.ag2s.umdlib.domain.UmdEnd —— 只有 buildEnd（写入方向），无转写成员 */
export class UmdEnd {
}

/** Java: me.ag2s.umdlib.domain.UmdChapters（读方向：标题表 / 偏移表 / 正文流 / 切分） */
export class UmdChapters {
  private titles: number[][] = [];
  contentLengths: number[] = [];
  contents: ByteSink = new ByteSink();
  private totalContentLen: number = 0;

  getTitles(): number[][] {
    return this.titles;
  }

  addTitle(s: number[] | null): void {
    if (s === null) {
      return;
    }
    this.titles.push(s);
  }

  addContentLength(value: number): void {
    this.contentLengths.push(value);
  }

  getContentLength(index: number): number {
    return this.contentLengths[index];
  }

  /**
   * Java: UmdChapters.getContent。
   * 注意上游语义：contentLengths 存的是每章**起始偏移**（不是长度），
   * 末章长度取 TotalContentLen —— 与写入方向 addChapter 存长度的做法不一致，属上游既有行为，照抄。
   */
  getContent(index: number): number[] {
    if (index < 0 || index >= this.contentLengths.length) {
      throw new UmdError("IndexOutOfBoundsException", "Index out of bounds: " + String(index));
    }
    const st = this.contentLengths[index];
    const b = this.contents.toByteArray();
    const end = index + 1 < this.contentLengths.length ? this.contentLengths[index + 1] : this.getTotalContentLen();
    const length = end - st;
    if (length < 0) {
      throw new UmdError("NegativeArraySizeException", String(length));
    }
    if (st < 0 || st + length > b.length) {
      throw new UmdError("ArrayIndexOutOfBoundsException", "arraycopy out of bounds");
    }
    const out: number[] = [];
    for (let i = 0; i < length; i++) {
      out.push(b[st + i]);
    }
    return out;
  }

  getContentString(index: number): string {
    return replace0x2029(unicodeBytesToString(this.getContent(index)));
  }

  getTitle(index: number): string {
    return unicodeBytesToString(this.titles[index]);
  }

  getTotalContentLen(): number {
    return this.totalContentLen;
  }

  setTotalContentLen(value: number): void {
    this.totalContentLen = value;
  }

  clearChapters(): void {
    this.titles = [];
    this.contentLengths = [];
    this.contents.reset();
  }
}

/** Java: String.replace((char) 0x2029, '\n') —— 替换全部出现 */
export function replace0x2029(value: string): string {
  let out = "";
  for (let i = 0; i < value.length; i++) {
    const c = value.charAt(i);
    out += c === "\u2029" ? "\n" : c;
  }
  return out;
}

/** Java: me.ag2s.umdlib.domain.UmdBook（字段 + 访问器；buildUmd 属写入方向，未转） */
export class UmdBook {
  private num: number = 0;
  private header: UmdHeader = new UmdHeader();
  private chapters: UmdChapters = new UmdChapters();
  private cover: UmdCover = new UmdCover(null);
  private end: UmdEnd = new UmdEnd();

  getNum(): number {
    return this.num;
  }

  setNum(value: number): void {
    this.num = value;
  }

  getHeader(): UmdHeader {
    return this.header;
  }

  setHeader(value: UmdHeader): void {
    this.header = value;
  }

  getChapters(): UmdChapters {
    return this.chapters;
  }

  setChapters(value: UmdChapters): void {
    this.chapters = value;
  }

  getCover(): UmdCover {
    return this.cover;
  }

  setCover(value: UmdCover): void {
    this.cover = value;
  }

  getEnd(): UmdEnd {
    return this.end;
  }

  setEnd(value: UmdEnd): void {
    this.end = value;
  }
}

/** Java: 0xde9a9b89 作为 int 字面量是负数，这里用 |0 取同一 32 位值 */
const UMD_MAGIC = 0xde9a9b89 | 0;

/**
 * Java: me.ag2s.umdlib.umd.UmdReader（读方向）。
 * 未转：UmdReader.toString（Java 版拼的是 Object.toString 的身份串，不可端口化）。
 */
export class UmdReader {
  book: UmdBook | null = null;
  _AdditionalCheckNumber: number = 0;
  _TotalContentLen: number = 0;
  end: boolean = false;
  private readonly inflater: Inflater;

  constructor(inflater: Inflater) {
    this.inflater = inflater;
  }

  read(input: number[]): UmdBook {
    const book = new UmdBook();
    this.book = book;
    const reader = new StreamReader(input);
    const umdHeader = new UmdHeader();
    book.setHeader(umdHeader);
    if (reader.readIntLe() !== UMD_MAGIC) {
      throw new UmdError("IOException", "Wrong header");
    }
    let num1 = -1;
    let ch = reader.readByte();
    while (ch === 35) {
      let segType = reader.readShortLe();
      const segFlag = reader.readByte();
      const len = toShort(reader.readUint8() - 5);
      this.readSection(segType, segFlag, len, reader, umdHeader);
      if (segType === 241 || segType === 10) {
        segType = num1;
      }
      ch = reader.readByte();
      while (ch === 36) {
        const additionalCheckNumber = reader.readIntLe();
        const length2 = reader.readIntLe() - 9;
        this.readAdditionalSection(segType, additionalCheckNumber, length2, reader);
        ch = reader.readByte();
      }
      num1 = segType;
    }
    return book;
  }

  readSection(segType: number, segFlag: number, length: number, reader: StreamReader, header: UmdHeader): void {
    const book = this.requireBook();
    switch (segType) {
      case 1: // umd 文件头 DCTS_CMD_ID_VERSION
        header.setUmdType(reader.readByte());
        reader.readBytes(2); // Random 2
        break;
      case 2: // 文件标题 DCTS_CMD_ID_TITLE
        header.setTitle(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 3: // 作者
        header.setAuthor(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 4: // 年
        header.setYear(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 5: // 月
        header.setMonth(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 6: // 日
        header.setDay(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 7: // 小说类型
        header.setBookType(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 8: // 出版商
        header.setBookMan(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 9: // 零售商
        header.setShopKeeper(unicodeBytesToString(reader.readBytes(length)));
        break;
      case 10: // CONTENT ID
        reader.readHex(length);
        break;
      case 11: // 内容长度 DCTS_CMD_ID_FILE_LENGTH
        this._TotalContentLen = reader.readIntLe();
        book.getChapters().setTotalContentLen(this._TotalContentLen);
        break;
      case 12: // UMD 文件结束
        this.end = true;
        reader.readIntLe();
        break;
      case 13:
        break;
      case 14: {
        const num3 = reader.readByte();
        break;
      }
      case 15:
        reader.readBytes(length);
        break;
      case 129: // 正文
      case 131: // 章节偏移
        this._AdditionalCheckNumber = reader.readIntLe();
        break;
      case 132: // 章节标题，正文
        this._AdditionalCheckNumber = reader.readIntLe();
        break;
      case 130: { // 封面（jpg）
        const num4 = reader.readByte();
        this._AdditionalCheckNumber = reader.readIntLe();
        break;
      }
      case 135: // 页面偏移（Page Offset）
        reader.readUint8(); // fontSize
        reader.readUint8(); // screenWidth
        reader.readBytes(4); // BlockRandom
        break;
      case 240: // CDS KEY
        break;
      case 241: // 许可证（LICENCE KEY）
        reader.readHex(16);
        break;
      default:
        if (length > 0) {
          reader.readBytes(length);
        }
    }
  }

  /** Java 版这两个方法直接解引用 this.book（read() 已赋值）；这里显式抛 NPE 以保持同一失败面。 */
  private requireBook(): UmdBook {
    const book = this.book;
    if (book === null) {
      throw new UmdError("NullPointerException", "NullPointerException");
    }
    return book;
  }

  private readAdditionalSection(segType: number, additionalCheckNumber: number, length: number, reader: StreamReader): void {
    const book = this.requireBook();
    switch (segType) {
      case 14:
        // 上游此处不消费 payload（会与流错位），照抄空分支
        break;
      case 15:
        break;
      case 129:
        reader.readBytes(length);
        break;
      case 130:
        book.setCover(new UmdCover(reader.readBytes(length)));
        break;
      case 131: {
        book.setNum(Math.trunc(length / 4));
        const count = Math.trunc(length / 4);
        for (let i = 0; i < count; ++i) {
          book.getChapters().addContentLength(reader.readIntLe());
        }
        break;
      }
      case 132:
        if (this._AdditionalCheckNumber !== additionalCheckNumber) {
          book.getChapters().contents.write(decompress(reader.readBytes(length), this.inflater));
          break;
        } else {
          const num = book.getNum();
          for (let i = 0; i < num; i++) {
            const len = reader.readUint8();
            const title = reader.readBytes(len);
            book.getChapters().addTitle(title);
          }
        }
        break;
      default:
        // 上游 default 不消费 payload（会与流错位），照抄空分支
        break;
    }
  }
}
