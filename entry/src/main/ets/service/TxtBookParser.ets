import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { BookParser } from './BookParser';
import { Logger } from '../common/Logger';
import { AppServices } from './AppServices';
import { compileRuleRegex } from './RegexCompat';
import { TxtTocRule } from '../model/TxtTocRule';

/** 分块读取大小 64KB */
const CHUNK_SIZE: number = 64 * 1024;
/** 大文件解析上限 64MB */
const MAX_FILE_SIZE: number = 64 * 1024 * 1024;
/** 无章节时按约 3000 字符分节 */
const SECTION_CHARS: number = 3000;
/** 章标题行最大长度，超过视为正文误匹配 */
const TITLE_MAX_LEN: number = 50;
const FILE_PREFIX: string = 'file://';
/** 探测分章规则时读取的字节数 */
const PROBE_BYTES: number = 200 * 1024;

/** 常见中文章章节标题（行首匹配） */
const CHAPTER_PATTERN: RegExp =
  /^[ \t\u3000]*(第[0-9零〇一二三四五六七八九十百千万两]+[章节回卷集部篇]|Chapter[ \t]+[0-9]+|序章|楔子|引子|尾声|后记|番外)/i;

/**
 * 本地 TXT 解析：按字节偏移切章。
 * chapter.url 存起始字节偏移，chapter.endPos 存结束字节偏移。
 */
export class TxtBookParser implements BookParser {
  private decoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  /**
   * 选择用于分章的标题规则。
   *
   * 先取用户/导入的规则（按 serialNumber 升序），用前 200KB 试匹配：
   * 某条规则命中 >= 2 行就采用它，否则回退到内置的 CHAPTER_PATTERN。
   * 这样避免一条过宽的规则把正文误判成标题。
   */
  private async selectTitleRule(path: string, limit: number): Promise<RegExp> {
    let rules: TxtTocRule[] = [];
    try {
      rules = await AppServices.txtTocRules.queryAll();
    } catch (err) {
      Logger.warn('读取 TXT 分章规则失败，使用内置规则: ' + (err as Error).message);
      return CHAPTER_PATTERN;
    }
    const compiled: RegExp[] = [];
    for (const rule of rules) {
      if (!rule.enable || rule.chapterRule.length === 0) {
        continue;
      }
      const re: RegExp | null = compileRuleRegex(rule.chapterRule);
      if (re !== null) {
        compiled.push(re);
      }
    }
    if (compiled.length === 0) {
      return CHAPTER_PATTERN;
    }
    const probeBytes: number = Math.min(limit, PROBE_BYTES);
    let probeText: string = '';
    try {
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      try {
        const buf: ArrayBuffer = new ArrayBuffer(probeBytes);
        const readLen: number = fileIo.readSync(file.fd, buf, { offset: 0, length: probeBytes });
        probeText = this.decoder.decodeToString(new Uint8Array(buf, 0, readLen));
      } finally {
        fileIo.closeSync(file);
      }
    } catch (err) {
      Logger.warn('探测分章规则失败: ' + (err as Error).message);
      return CHAPTER_PATTERN;
    }
    const lines: string[] = probeText.split('\n');
    for (const re of compiled) {
      let hits: number = 0;
      for (const line of lines) {
        const trimmed: string = line.trim();
        if (trimmed.length === 0 || trimmed.length > TITLE_MAX_LEN) {
          continue;
        }
        re.lastIndex = 0;
        if (re.test(trimmed)) {
          hits += 1;
          if (hits >= 2) {
            return re;
          }
        }
      }
    }
    return CHAPTER_PATTERN;
  }

  async parseChapters(book: Book): Promise<BookChapter[]> {
    const path: string = TxtBookParser.pathOf(book.bookUrl);
    const size: number = TxtBookParser.fileSize(path);
    let limit: number = size;
    if (size > MAX_FILE_SIZE) {
      limit = MAX_FILE_SIZE;
      Logger.warn('TXT 超过 64MB，仅解析前 64MB: ' + book.name);
    }
    if (limit <= 0) {
      return [];
    }

    const titleRule: RegExp = await this.selectTitleRule(path, limit);
    const chapterList: BookChapter[] = [];
    const sectionList: BookChapter[] = [];
    const firstSection = new BookChapter();
    firstSection.bookUrl = book.bookUrl;
    firstSection.title = '第1节';
    firstSection.url = '0';
    sectionList.push(firstSection);

    let pos: number = 0;
    let sectionChars: number = 0;
    let lastSectionByte: number = 0;

    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      while (pos < limit) {
        const want: number = Math.min(CHUNK_SIZE, limit - pos);
        const buf: ArrayBuffer = new ArrayBuffer(want);
        const readLen: number = fileIo.readSync(file.fd, buf, { offset: pos, length: want });
        if (readLen <= 0) {
          break;
        }
        const bytes: Uint8Array = new Uint8Array(buf, 0, readLen);

        // 切到最后一个换行之后，保证不会把多字节字符劈开
        let cut: number = readLen;
        let nextPos: number = pos + readLen;
        const lastNl: number = TxtBookParser.lastNewline(bytes, 0, readLen);
        if (lastNl >= 0) {
          cut = lastNl + 1;
          nextPos = pos + cut;
        } else if (nextPos < limit) {
          cut = TxtBookParser.safeUtf8Len(bytes, 0, readLen);
          nextPos = pos + cut;
        }
        if (cut <= 0) {
          cut = readLen;
          nextPos = pos + cut;
        }

        const text: string = this.decoder.decodeToString(bytes.subarray(0, cut));
        let lineBegin: number = 0;
        let lineByte: number = pos;
        let scanning: boolean = true;
        while (scanning) {
          let nl: number = text.indexOf('\n', lineBegin);
          let isLastLine: boolean = false;
          if (nl < 0) {
            nl = text.length;
            isLastLine = true;
          }
          const line: string = text.substring(lineBegin, nl);
          const trimmed: string = line.trim();

          let isTitle: boolean = false;
          if (trimmed.length > 0 && trimmed.length <= TITLE_MAX_LEN) {
            titleRule.lastIndex = 0;
            isTitle = titleRule.test(trimmed);
          }
          if (isTitle) {
            const chapter = new BookChapter();
            chapter.bookUrl = book.bookUrl;
            chapter.title = trimmed;
            chapter.url = lineByte.toString();
            chapterList.push(chapter);
          }
          if (sectionChars >= SECTION_CHARS && lineByte > lastSectionByte) {
            const section = new BookChapter();
            section.bookUrl = book.bookUrl;
            section.title = '第' + (sectionList.length + 1).toString() + '节';
            section.url = lineByte.toString();
            sectionList.push(section);
            lastSectionByte = lineByte;
            sectionChars = 0;
          }
          sectionChars += line.length;

          if (isLastLine) {
            scanning = false;
          } else {
            lineByte += TxtBookParser.utf8Len(line) + 1;
            lineBegin = nl + 1;
          }
        }
        pos = nextPos;
      }
    } finally {
      fileIo.closeSync(file);
    }

    const result: BookChapter[] = chapterList.length > 0 ? chapterList : sectionList;
    for (let i = 0; i < result.length; i++) {
      result[i].index = i;
      result[i].bookUrl = book.bookUrl;
      if (i + 1 < result.length) {
        result[i].endPos = parseInt(result[i + 1].url, 10);
      } else {
        result[i].endPos = limit;
      }
    }
    return result;
  }

  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const path: string = TxtBookParser.pathOf(book.bookUrl);
    const size: number = TxtBookParser.fileSize(path);
    let start: number = parseInt(chapter.url, 10);
    if (Number.isNaN(start) || start < 0) {
      start = 0;
    }
    let end: number = chapter.endPos;
    if (end <= start || end > size) {
      end = size;
    }
    if (start >= end) {
      return '';
    }

    const parts: Uint8Array[] = [];
    let total: number = 0;
    let cursor: number = start;
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      while (cursor < end) {
        const want: number = Math.min(CHUNK_SIZE, end - cursor);
        const buf: ArrayBuffer = new ArrayBuffer(want);
        const readLen: number = fileIo.readSync(file.fd, buf, { offset: cursor, length: want });
        if (readLen <= 0) {
          break;
        }
        parts.push(new Uint8Array(buf.slice(0, readLen)));
        total += readLen;
        cursor += readLen;
      }
    } finally {
      fileIo.closeSync(file);
    }
    if (total <= 0) {
      return '';
    }

    const merged: Uint8Array = new Uint8Array(total);
    let offset: number = 0;
    for (let i = 0; i < parts.length; i++) {
      merged.set(parts[i], offset);
      offset += parts[i].length;
    }

    let text: string = this.decoder.decodeToString(merged);
    text = text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    // 去重：首行若与章节标题一致则不重复展示
    const firstNl: number = text.indexOf('\n');
    if (firstNl > 0 && text.substring(0, firstNl).trim() === chapter.title.trim()) {
      text = text.substring(firstNl + 1);
    }
    return text.trim();
  }

  /** file:// + 沙箱绝对路径 → 绝对路径 */
  private static pathOf(bookUrl: string): string {
    if (bookUrl.indexOf(FILE_PREFIX) === 0) {
      return bookUrl.substring(FILE_PREFIX.length);
    }
    return bookUrl;
  }

  private static fileSize(path: string): number {
    try {
      return fileIo.statSync(path).size;
    } catch (err) {
      Logger.error('TXT 文件不可用: ' + path);
      return 0;
    }
  }

  private static lastNewline(bytes: Uint8Array, from: number, to: number): number {
    for (let i = to - 1; i >= from; i--) {
      if (bytes[i] === 0x0A) {
        return i;
      }
    }
    return -1;
  }

  /** 从尾部回退到完整 UTF-8 字符边界 */
  private static safeUtf8Len(bytes: Uint8Array, from: number, to: number): number {
    if (to - from < 4) {
      return to;
    }
    let i: number = to - 1;
    let back: number = 0;
    while (i > from && back < 3 && (bytes[i] & 0xC0) === 0x80) {
      i--;
      back++;
    }
    const lead: number = bytes[i];
    let need: number = 1;
    if ((lead & 0x80) === 0) {
      need = 1;
    } else if ((lead & 0xE0) === 0xC0) {
      need = 2;
    } else if ((lead & 0xF0) === 0xE0) {
      need = 3;
    } else if ((lead & 0xF8) === 0xF0) {
      need = 4;
    }
    if (i + need > to) {
      return i > from ? i : to;
    }
    return to;
  }

  /** UTF-8 字节长度 */
  private static utf8Len(s: string): number {
    let count: number = 0;
    for (let i = 0; i < s.length; i++) {
      const code: number = s.charCodeAt(i);
      if (code < 0x80) {
        count += 1;
      } else if (code < 0x800) {
        count += 2;
      } else if (code >= 0xD800 && code <= 0xDBFF) {
        count += 4;
        i++;
      } else {
        count += 3;
      }
    }
    return count;
  }
}
