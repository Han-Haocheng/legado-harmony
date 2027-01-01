// 上游 app/src/main/java/io/legado/app/lib/mobi/KF6Book.kt（140 行）逐条转写。
//
// 语言库/平台替身（登记见 cases/mobi-b6/README.md 与 docs/known-deviations.md）：
//   1. java.util.regex.Pattern/Matcher 在 CharBuffer 上的 find()/start()/end()/reset() ->
//      本文件私有 CharWindow（CharBuffer 的 capacity/limit/position/flip/compact/put 子集）
//      + 模块内正则搜索（仅 mbpPagebreakRegex，无捕获组/回溯引用/锚点，find 语义与 Java 一致）。
//   2. java.io.InputStream.reader(Charsets.ISO_8859_1).read(CharBuffer) -> readCharsInto：
//      按字节 0..255 一比一填满 CharWindow 到 limit（ISO-8859-1 单字节解码），EOF 返回 -1。
//   3. Kotlin String.substringAfter/toIntOrNull/padStart -> 模块内同语义 helper。
//   4. Kotlin String(bytes, charset) -> CharsetCodec.decode(bytes)（既有产品真源）。
//   5. TOC 嵌套递归（上游局部函数 fmap）-> 私有方法 ncxToToc / addSectionTocMap（行为逐字对应）。

import { MobiBook } from './MobiBook';
import type { MobiInputStream } from './MobiBook';
import { PDBFile } from './PDBFile';
import { KF6Section } from './entities/KF6Section';
import { MobiEntryHeaders } from './entities/MobiEntryHeaders';
import { NCX } from './entities/NCX';
import { TOC } from './entities/TOC';

/** Kotlin String.substringAfter(delimiter)（缺失分隔符返回原串）。 */
function substringAfter(value: string, delimiter: string): string {
  const index: number = value.indexOf(delimiter);
  if (index === -1) {
    return value;
  }
  return value.substring(index + delimiter.length);
}

/** Kotlin String.toIntOrNull()：可选正负号 + 十进制数字，Int 范围之外返回 null。 */
function toIntOrNull(value: string): number | null {
  if (!/^[+-]?[0-9]+$/.test(value)) {
    return null;
  }
  const parsed: number = Number(value);
  if (!Number.isInteger(parsed) || parsed < -2147483648 || parsed > 2147483647) {
    return null;
  }
  return parsed === 0 ? 0 : parsed;
}

/** java.nio.CharBuffer 的最小替身（本文件消费面：capacity/limit/position/flip/compact/put）。 */
class CharWindow {
  readonly capacity: number;
  limit: number;
  position: number = 0;
  readonly chars: Array<number>;

  constructor(capacity: number) {
    this.capacity = capacity;
    this.limit = capacity;
    this.chars = new Array<number>(capacity).fill(0);
  }

  flip(): void {
    this.limit = this.position;
    this.position = 0;
  }

  setPosition(pos: number): void {
    this.position = pos;
  }

  compact(): void {
    const remaining: number = this.limit - this.position;
    for (let i = 0; i < remaining; i++) {
      this.chars[i] = this.chars[this.position + i];
    }
    this.position = remaining;
    this.limit = this.capacity;
  }

  /** Java CharBuffer.put(CharBuffer src)：从 src.position 起拷 src.remaining() 个字符到当前 position，双方 position 前移。 */
  put(src: CharWindow): void {
    const n: number = src.limit - src.position;
    for (let i = 0; i < n; i++) {
      this.chars[this.position + i] = src.chars[src.position + i];
    }
    this.position += n;
    src.position += n;
  }

  /** Matcher 以 buffer[position=0..limit) 为 CharSequence 搜索；flip/reset 后 position 恒为 0。 */
  text(): string {
    let out: string = '';
    for (let i = 0; i < this.limit; i++) {
      out += String.fromCharCode(this.chars[i]);
    }
    return out;
  }
}

/** Kotlin reader.read(CharBuffer)：从输入流按 ISO-8859-1 填 target 到 limit；无字符可读返回 -1。 */
function readCharsInto(stream: MobiInputStream, target: CharWindow): number {
  let count: number = 0;
  while (target.position < target.limit) {
    const b: number = stream.read();
    if (b === -1) {
      break;
    }
    target.chars[target.position] = b;
    target.position++;
    count++;
  }
  return count === 0 ? -1 : count;
}

/** Java Matcher.find()：从 startPos 起找最左匹配，返回 [start, end) 或 null。 */
function findPagebreak(pattern: RegExp, text: string, startPos: number): Array<number> | null {
  const rest: string = text.substring(startPos);
  const m: RegExpExecArray | null = pattern.exec(rest);
  if (m === null) {
    return null;
  }
  const start: number = startPos + m.index;
  return [start, start + m[0].length];
}

/**
 * Kindle Format 6 Book
 */
export class KF6Book extends MobiBook {
  sections: Array<KF6Section> = [];
  sectionIdMap: Map<number, Array<TOC>> = new Map<number, Array<TOC>>();

  constructor(pdbFile: PDBFile, headers: MobiEntryHeaders, kf8BoundaryOffset: number, resourceStart: number) {
    super(pdbFile, headers, kf8BoundaryOffset, resourceStart);
    this.processSections();
    this.processNCX();
    this.processSectionsMap();
  }

  getResourceByHref(href: string): Uint8Array | null {
    const recindex: number | null = toIntOrNull(substringAfter(href, 'recindex:'));
    if (recindex === null) {
      return null;
    }
    return this.getResource(recindex - 1).array();
  }

  getSectionText(section: KF6Section): string {
    const inputStream: MobiInputStream = this.getTextRecordInputStream();
    const byteArray: Uint8Array = new Uint8Array(section.length);
    inputStream.skip(section.start);
    inputStream.readBytes(byteArray);
    return this.charset.decode(byteArray);
  }

  getSectionByHref(href: string): KF6Section | null {
    const index: number = this.getIndexByHref(href);
    if (index < 0 || index >= this.sections.length) {
      return null;
    }
    return this.sections[index];
  }

  private processSectionsMap(): void {
    this.sectionIdMap = new Map<number, Array<TOC>>();
    if (this.toc === null) {
      return;
    }
    for (const item of this.toc) {
      this.addSectionTocMap(item);
    }
  }

  private addSectionTocMap(item: TOC): void {
    const index: number = this.getIndexByHref(item.href);
    if (index === -1) {
      return;
    }
    let array: Array<TOC> | undefined = this.sectionIdMap.get(index);
    if (array === undefined) {
      array = [];
      this.sectionIdMap.set(index, array);
    }
    array.push(item);
    if (item.subitems !== null) {
      for (const sub of item.subitems) {
        this.addSectionTocMap(sub);
      }
    }
  }

  private getIndexByHref(href: string): number {
    const filepos: number | null = toIntOrNull(substringAfter(href, 'filepos:'));
    if (filepos === null) {
      return -1;
    }
    for (let i = 0; i < this.sections.length; i++) {
      if (this.sections[i].end > filepos) {
        return i;
      }
    }
    return -1;
  }

  private processNCX(): void {
    const ncx: Array<NCX> | null = this.getNCX();
    if (ncx === null) {
      return;
    }
    const toc: Array<TOC> = [];
    for (const item of ncx) {
      toc.push(this.ncxToToc(item));
    }
    this.toc = toc;
  }

  private ncxToToc(item: NCX): TOC {
    if (item.offset === null) {
      throw new Error('null');
    }
    const filepos: number = item.offset;
    const href: string = 'filepos:' + String(filepos).padStart(10, '0');
    let subitems: Array<TOC> | null = null;
    if (item.children !== null) {
      subitems = [];
      for (const child of item.children) {
        subitems.push(this.ncxToToc(child));
      }
    }
    return new TOC(item.label, href, subitems);
  }

  private processSections(): void {
    const sections: Array<KF6Section> = [];
    const pattern: RegExp = KF6Book.mbpPagebreakRegex;
    const inputStream: MobiInputStream = this.getTextRecordInputStream();
    const available: number = inputStream.available();
    let buffer: CharWindow = new CharWindow(4096);
    readCharsInto(inputStream, buffer);
    buffer.flip();
    let matcherText: string = buffer.text();
    let matcherPos: number = 0;
    let droppedOffset: number = 0;
    let nextStart: number = 0;
    let position: number = 0;
    while (true) {
      const found: Array<number> | null = findPagebreak(pattern, matcherText, matcherPos);
      if (found === null) {
        buffer.setPosition(position);
        if (buffer.limit === buffer.capacity) {
          if (position > 0) {
            buffer.compact();
          } else {
            const newBuf: CharWindow = new CharWindow(buffer.capacity * 2);
            newBuf.put(buffer);
            buffer = newBuf;
          }
          droppedOffset += position;
          position = 0;
        }
        if (readCharsInto(inputStream, buffer) === -1) {
          break;
        }
        buffer.flip();
        matcherText = buffer.text();
        matcherPos = 0;
      } else {
        matcherPos = found[1];
        const last: KF6Section | null = sections.length > 0 ? sections[sections.length - 1] : null;
        const index: number = sections.length;
        const start: number = nextStart;
        const end: number = found[0] + droppedOffset;
        nextStart = found[1] + droppedOffset;
        position = found[1];
        const length: number = end - start;
        const href: string = 'filepos:' + String(start).padStart(10, '0');
        const section: KF6Section = new KF6Section(index, start, end, length, href);
        if (last !== null) {
          last.next = section;
        }
        sections.push(section);
      }
    }
    if (nextStart > 0) {
      const last: KF6Section | null = sections.length > 0 ? sections[sections.length - 1] : null;
      const index: number = sections.length;
      const start: number = nextStart;
      const length: number = available - start;
      const href: string = 'filepos:' + String(start).padStart(10, '0');
      const section: KF6Section = new KF6Section(index, start, available, length, href);
      if (last !== null) {
        last.next = section;
      }
      sections.push(section);
    }
    this.sections = sections;
  }

  static readonly mbpPagebreakRegex: RegExp =
    /<[ \t\n\x0b\f\r]*(?:mbp:)?pagebreak[^>]*>/i;
}
