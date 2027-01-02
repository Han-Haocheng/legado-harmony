// 上游 TextFile.kt 的逐方法转写（Kotlin → TS）。
//
// 保真约束：同名字段、同分支顺序、同默认值、同常量（512000 / 102400 / 0x0a / txtBufferSize 8MB）。
// 平台边界（与 src/ 里的构造参数一一对应）：
//   openStream / tocRules / maxLengthWithNoTocSetting / detectCharset / txtBufferSize

import { Book } from "../../data/entities/Book";
import { BookChapter } from "../../data/entities/BookChapter";
import { TxtTocRule } from "../../data/entities/TxtTocRule";
import { CharsetCodec } from "../../utils/Charsets";
import { Utf8BomUtils } from "../../utils/Utf8BomUtils";
import {
  InputStream,
  KRegex,
  isBlank,
  isNullOrBlank,
  md5Encode16,
  substringAfter,
} from "../../service/localBook/Utils";
import { EmptyFileException } from "../../exception/EmptyFileException";
import { StringUtils } from "../../utils/StringUtils";
import { MIN_TXT_TOC_CHAPTER_MATCHES, selectTxtTocRule } from "./TxtTocRuleSelector";

/** Kotlin Pair<ArrayList<BookChapter>, Int> 的等价物 */
export class TocWordCount {
  toc: BookChapter[];
  wordCount: number;

  constructor(toc: BookChapter[], wordCount: number) {
    this.toc = toc;
    this.wordCount = wordCount;
  }
}

function lastOrNull<T>(list: T[]): T | null {
  return list.length > 0 ? list[list.length - 1] : null;
}

export class TextFile {
  // 上游 companion: private val padRegex = "^[\\n\\s]+".toRegex()
  // Java \s = [ \t\n\x0B\f\r]（不含 U+3000/U+00A0），JS \s 不同，故显式展开字符类。
  private static readonly PAD_REGEX: RegExp = /^[\n \t\u000B\f\r]+/;

  private book: Book;
  /** 边界：替代 LocalBook.getBookInputStream(book) */
  private openStream: () => InputStream;
  /** 边界：替代 appDb.txtTocRuleDao（调用方按 serialNumber 升序传入全部规则） */
  private tocRules: TxtTocRule[];
  /** 边界：替代 readSettingsGateway.currentSettings.maxLengthWithNoToc */
  private maxLengthWithNoTocSetting: number;
  /** 边界：替代 EncodingDetect.getEncode */
  private detectCharset: (bytes: Uint8Array) => string;
  /** 测试旋钮：默认 8 * 1024 * 1024 与上游常量一致 */
  private txtBufferSize: number;

  private blank: number = 0x0a;
  //默认从文件中获取数据的长度
  private bufferSize: number = 512000;
  //使用正则划分目录，每个章节的最大允许长度
  private maxLengthWithToc: number = 102400;

  private charset: CharsetCodec;

  private txtBuffer: Uint8Array | null = null;
  private bufferStart: number = -1;
  private bufferEnd: number = -1;

  constructor(
    book: Book,
    openStream: () => InputStream,
    tocRules: TxtTocRule[],
    maxLengthWithNoTocSetting: number,
    detectCharset: (bytes: Uint8Array) => string,
    txtBufferSize: number = 8 * 1024 * 1024,
  ) {
    this.book = book;
    this.openStream = openStream;
    this.tocRules = tocRules;
    this.maxLengthWithNoTocSetting = maxLengthWithNoTocSetting;
    this.detectCharset = detectCharset;
    this.txtBufferSize = txtBufferSize;
    this.charset = book.fileCharset();
  }

  private refreshCharset(): void {
    this.charset = this.book.fileCharset();
  }

  /** 获取目录 */
  getChapterList(): BookChapter[] {
    this.refreshCharset();
    const modified = this.book.isLocalModified();
    if (this.book.charset === null || isBlank(this.book.tocUrl) || modified) {
      const bis = this.openStream();
      try {
        const buffer = new Uint8Array(this.bufferSize);
        const length = bis.read(buffer);
        if (length === -1) {
          throw new EmptyFileException("Unexpected Empty Txt File");
        }
        if (isNullOrBlank(this.book.charset) || modified) {
          this.book.charset = this.detectCharset(buffer.slice(0, length));
        }
        this.charset = this.book.fileCharset();
        if (isBlank(this.book.tocUrl) || modified) {
          const blockContent = this.charset.decode(buffer, 0, length);
          const tocRule = this.getTocRule(blockContent);
          this.book.tocUrl = tocRule !== null ? tocRule.chapterRule : "";
        }
      } finally {
        bis.close();
      }
    }
    const volumePattern = this.getVolumePattern(this.book.tocUrl);
    const analyzed = this.analyze(new KRegex(this.book.tocUrl, "m"), volumePattern);
    const toc = analyzed.toc;
    this.book.wordCount = StringUtils.wordCountFormat(analyzed.wordCount);
    // 上游：book.upKind() —— 只改 book.kind 展示串，不影响目录/正文，已剥离
    for (let index = 0; index < toc.length; index++) {
      const bookChapter = toc[index];
      bookChapter.index = index;
      bookChapter.bookUrl = this.book.bookUrl;
      bookChapter.url = md5Encode16(this.book.originName + index + bookChapter.title);
    }
    let tocLevel = 0;
    for (let i = 0; i < toc.length; i++) {
      const chapter = toc[i];
      if (chapter.isVolume) {
        tocLevel = 0;
      }
      chapter.tocLevel = tocLevel;
      if (chapter.isVolume) {
        tocLevel = 1;
      }
    }
    return toc;
  }

  getContent(chapter: BookChapter): string {
    this.refreshCharset();
    const start: number = chapter.start!;
    const end: number = chapter.end!;
    if (this.txtBuffer === null || start > this.bufferEnd || end < this.bufferStart) {
      const bis = this.openStream();
      try {
        this.bufferStart = this.txtBufferSize * Math.floor(start / this.txtBufferSize);
        this.txtBuffer = new Uint8Array(Math.min(this.txtBufferSize, bis.available() - this.bufferStart));
        this.bufferEnd = this.bufferStart + this.txtBuffer.length;
        bis.skip(this.bufferStart);
        bis.read(this.txtBuffer);
      } finally {
        bis.close();
      }
    }

    const count = end - start;
    const buffer = new Uint8Array(count);

    if (start < this.bufferEnd && end > this.bufferEnd || start < this.bufferStart && end > this.bufferStart) {
      /** 章节内容在缓冲区交界处 */
      const bis = this.openStream();
      try {
        bis.skip(start);
        bis.read(buffer);
      } finally {
        bis.close();
      }
    } else {
      /** 章节内容在缓冲区内 */
      const src = this.txtBuffer!;
      buffer.set(src.subarray(start - this.bufferStart, end - this.bufferStart), 0);
    }

    return substringAfter(this.charset.decode(buffer), chapter.title)
      .replace(TextFile.PAD_REGEX, "　　");
  }

  /** 按规则解析目录 */
  private analyze(pattern: KRegex | null, volumePattern: KRegex | null = null): TocWordCount {
    if (pattern === null || pattern.pattern.length === 0) {
      return this.analyzeRange();
    }
    const toc: BookChapter[] = [];
    let bookWordCount = 0;
    const bis = this.openStream();
    try {
      let blockContent: string;
      //加载章节
      let curOffset: number = 0;
      //读取的长度
      let length: number;
      let lastChapterWordCount = 0;
      const buffer = new Uint8Array(this.bufferSize);
      let bufferStart = 3;
      bis.read(buffer, 0, 3);
      if (Utf8BomUtils.hasBom(buffer)) {
        bufferStart = 0;
        curOffset = 3;
      }
      //获取文件中的数据到buffer，直到没有数据为止
      while (true) {
        length = bis.read(buffer, bufferStart, this.bufferSize - bufferStart);
        if (!(length > 0)) {
          break;
        }
        let end = bufferStart + length;
        if (end === this.bufferSize) {
          for (let i = bufferStart + length - 1; i >= 0; i--) {
            if (buffer[i] === this.blank) {
              end = i;
              break;
            }
          }
        }
        //将数据转换成String, 不能超过length
        blockContent = this.charset.decode(buffer, 0, end);
        buffer.copyWithin(0, end, bufferStart + length);
        bufferStart = bufferStart + length - end;
        length = end;
        //当前Block下使过的String的指针
        let seekPos = 0;
        //进行正则匹配
        const matches = pattern.findAll(blockContent);
        for (let mi = 0; mi < matches.length; mi++) {
          const m = matches[mi];
          const chapterStart = m.start;
          //获取章节内容
          const chapterContent = blockContent.substring(seekPos, chapterStart);
          const chapterLength = this.charset.byteLength(chapterContent);
          const lastChapter = lastOrNull(toc);
          const lastStart = lastChapter !== null && lastChapter.start !== null ? lastChapter.start : curOffset;
          if (this.book.getSplitLongChapter() && curOffset + chapterLength - lastStart > this.maxLengthWithToc) {
            // 章节太长：整段（含标题行）交给子章，并把原章从目录里去掉。
            const lastTitle = lastChapter !== null ? lastChapter.title : null;
            if (toc.length > 0) {
              toc.pop();
            }
            const sub = this.analyzeRange(lastStart, curOffset + chapterLength);
            if (lastTitle !== null) {
              for (let index = 0; index < sub.toc.length; index++) {
                sub.toc[index].title = lastTitle + "(" + (index + 1) + ")";
              }
            }
            for (let ci = 0; ci < sub.toc.length; ci++) {
              toc.push(sub.toc[ci]);
            }
            bookWordCount += sub.wordCount;
            //创建当前章节
            const curChapter = new BookChapter();
            curChapter.title = m.value;
            curChapter.start = curOffset + chapterLength;
            curChapter.end = curChapter.start;
            toc.push(curChapter);
            lastChapterWordCount = 0;
          } else if (seekPos === 0 && chapterStart !== 0) {
            /**
             * 如果 seekPos == 0 && chapterStart != 0 表示当前block处前面有一段内容
             * 第一种情况一定是序章 第二种情况是上一个章节的内容
             */
            if (toc.length === 0) { //如果当前没有章节，那么就是序章
              //加入简介
              if (!isBlank(chapterContent)) {
                const qyChapter = new BookChapter();
                qyChapter.title = "前言";
                qyChapter.start = curOffset;
                qyChapter.end = curOffset + chapterLength;
                qyChapter.wordCount = StringUtils.wordCountFormat(chapterContent.length);
                toc.push(qyChapter);
                this.book.intro = chapterContent.length <= 500
                  ? chapterContent
                  : chapterContent.substring(0, 500);
              }
              //创建当前章节
              const curChapter = new BookChapter();
              curChapter.title = m.value;
              curChapter.start = curOffset + chapterLength;
              curChapter.end = curChapter.start;
              toc.push(curChapter);
            } else { //否则就block分割之后，上一个章节的剩余内容
              //获取上一章节
              const lastChapter2 = toc[toc.length - 1];
              if (volumePattern === null) {
                lastChapter2.isVolume = isBlank(substringAfter(chapterContent, lastChapter2.title));
              } else {
                lastChapter2.isVolume = volumePattern.containsMatchIn(lastChapter2.title);
              }
              //将当前段落添加上一章去
              lastChapter2.end = lastChapter2.end! + chapterLength;
              lastChapterWordCount += chapterContent.length;
              lastChapter2.wordCount = StringUtils.wordCountFormat(lastChapterWordCount);
              //创建当前章节
              const curChapter = new BookChapter();
              curChapter.title = m.value;
              curChapter.start = lastChapter2.end;
              curChapter.end = curChapter.start;
              toc.push(curChapter);
            }
            bookWordCount += chapterContent.length;
            lastChapterWordCount = 0;
          } else {
            if (toc.length > 0) { //获取章节内容
              //获取上一章节
              const lastChapter3 = toc[toc.length - 1];
              if (volumePattern === null) {
                lastChapter3.isVolume = isBlank(substringAfter(chapterContent, lastChapter3.title));
              } else {
                lastChapter3.isVolume = volumePattern.containsMatchIn(lastChapter3.title);
              }
              lastChapter3.end = lastChapter3.start! + chapterLength;
              lastChapter3.wordCount = StringUtils.wordCountFormat(chapterContent.length);
              //创建当前章节
              const curChapter = new BookChapter();
              curChapter.title = m.value;
              curChapter.start = lastChapter3.end;
              curChapter.end = curChapter.start;
              toc.push(curChapter);
            } else { //如果章节不存在则创建章节
              const curChapter = new BookChapter();
              curChapter.title = m.value;
              curChapter.start = curOffset;
              curChapter.end = curOffset;
              curChapter.wordCount = StringUtils.wordCountFormat(chapterContent.length);
              toc.push(curChapter);
            }
            bookWordCount += chapterContent.length;
            lastChapterWordCount = 0;
          }
          //设置指针偏移
          seekPos += chapterContent.length;
        }
        const wordCount = blockContent.length - seekPos;
        bookWordCount += wordCount;
        lastChapterWordCount += wordCount;
        //block的偏移点
        curOffset += length;
        //设置上一章的结尾
        const tail = lastOrNull(toc);
        if (tail !== null) {
          tail.end = curOffset;
          tail.wordCount = StringUtils.wordCountFormat(lastChapterWordCount);
        }
      }
      // 检查最后一章是否为分卷（循环中无法检测到最后一章），并处理长章节拆分
      const last = lastOrNull(toc);
      if (last !== null) {
        if (volumePattern !== null) {
          last.isVolume = volumePattern.containsMatchIn(last.title);
        }
        //章节字数太多进行拆分
        if (this.book.getSplitLongChapter() && last.end! - last.start! > this.maxLengthWithToc) {
          // 同上：整段（含标题行）交给子章，不留零长度空壳原章
          const start = last.start!;
          const end = last.end!;
          const lastTitle = last.title;
          if (toc.length > 0) {
            toc.pop();
          }
          const sub = this.analyzeRange(start, end);
          for (let index = 0; index < sub.toc.length; index++) {
            sub.toc[index].title = lastTitle + "(" + (index + 1) + ")";
          }
          for (let ci = 0; ci < sub.toc.length; ci++) {
            toc.push(sub.toc[ci]);
          }
        }
      }
    } finally {
      bis.close();
    }
    // 上游：System.gc() / System.runFinalization() —— 无行为，剥离
    return new TocWordCount(toc, bookWordCount);
  }

  /** 无规则拆分目录 */
  private analyzeRange(fileStart: number = 0, fileEnd: number = Number.MAX_SAFE_INTEGER): TocWordCount {
    const toc: BookChapter[] = [];
    let bookWordCount = 0;
    const maxByteLengthWithNoToc = this.maxLengthWithNoTocBytes(this.charset, this.maxLengthWithNoTocSetting);
    const bis = this.openStream();
    try {
      //block的个数
      let blockPos = 0;
      //加载章节
      let curOffset: number = 0;
      let chapterPos = 0;
      //读取的长度
      let length = 0;
      let lastChapterWordCount = 0;
      const buffer = new Uint8Array(this.bufferSize);
      let bufferStart = 3;
      if (fileStart === 0) {
        bis.read(buffer, 0, 3);
        if (Utf8BomUtils.hasBom(buffer)) {
          bufferStart = 0;
          curOffset = 3;
        }
      } else {
        bis.skip(fileStart);
        curOffset = fileStart;
        bufferStart = 0;
      }
      //获取文件中的数据到buffer，直到没有数据为止
      while (true) {
        if (!(fileEnd - curOffset - bufferStart > 0)) {
          break;
        }
        const want = Math.min(this.bufferSize - bufferStart, fileEnd - curOffset - bufferStart);
        length = bis.read(buffer, bufferStart, want);
        if (!(length > 0)) {
          break;
        }
        blockPos++;
        //章节在buffer的偏移量
        let chapterOffset = 0;
        //当前剩余可分配的长度
        length += bufferStart;
        let strLength = length;
        //分章的位置
        chapterPos = 0;
        while (strLength > 0) {
          chapterPos++;
          //是否长度超过一章
          if (strLength > maxByteLengthWithNoToc) { //在buffer中一章的终止点
            let end = length;
            //寻找换行符作为终止点
            for (let i = chapterOffset + maxByteLengthWithNoToc; i < length; i++) {
              if (buffer[i] === this.blank) {
                end = i;
                break;
              }
            }
            const content = this.charset.decode(buffer, chapterOffset, end - chapterOffset);
            bookWordCount += content.length;
            lastChapterWordCount = content.length;
            const chapter = new BookChapter();
            chapter.title = "第" + blockPos + "章(" + chapterPos + ")";
            const prev = lastOrNull(toc);
            chapter.start = prev !== null && prev.end !== null ? prev.end : curOffset;
            chapter.end = chapter.start! + end - chapterOffset;
            chapter.wordCount = StringUtils.wordCountFormat(content.length);
            toc.push(chapter);
            //减去已经被分配的长度
            strLength -= (end - chapterOffset);
            //设置偏移的位置
            chapterOffset = end;
          } else {
            buffer.copyWithin(0, length - strLength, length);
            length -= strLength;
            bufferStart = strLength;
            strLength = 0;
          }
        }
        //block的偏移点
        curOffset += length;
      }
      //设置结尾章节
      const content = this.charset.decode(buffer, 0, bufferStart);
      bookWordCount += content.length;
      if (bufferStart > 100 || toc.length === 0) {
        const chapter = new BookChapter();
        chapter.title = "第" + blockPos + "章(" + chapterPos + ")";
        const prev = lastOrNull(toc);
        chapter.start = prev !== null && prev.end !== null ? prev.end : curOffset;
        chapter.end = chapter.start! + bufferStart;
        chapter.wordCount = StringUtils.wordCountFormat(content.length);
        toc.push(chapter);
      } else {
        const wordCount = lastChapterWordCount + content.length;
        const last = lastOrNull(toc);
        if (last !== null) {
          last.end = last.end! + bufferStart;
          last.wordCount = StringUtils.wordCountFormat(wordCount);
        }
      }
    } finally {
      bis.close();
    }
    return new TocWordCount(toc, bookWordCount);
  }

  /**
   * 把无目录时章节的"字数"上限换算成 buffer 的字节长度上限。
   */
  private maxLengthWithNoTocBytes(charset: CharsetCodec, chars: number): number {
    const name = charset.name.toUpperCase();
    let bytesPerChar: number;
    if (name.indexOf("UTF-8") >= 0) {
      bytesPerChar = 3;
    } else if (name.startsWith("GB")) {
      bytesPerChar = 2;
    } else if (name.indexOf("UTF-16") >= 0) {
      bytesPerChar = 2;
    } else {
      bytesPerChar = 1;
    }
    return chars * bytesPerChar;
  }

  /** 获取合适的目录规则 */
  private getTocRule(content: string): TxtTocRule | null {
    return selectTxtTocRule(
      this.getTocRules(),
      content,
      MIN_TXT_TOC_CHAPTER_MATCHES,
      (_tocRule: TxtTocRule, _error: Error): void => {
        // 上游：AppLog.put("TXT目录规则正则语法错误:...", error) —— 平台日志剥离
      },
    );
  }

  /** 根据章节正则查找对应的分卷正则（搜索全部规则，含已禁用的） */
  private getVolumePattern(chapterPattern: string): KRegex | null {
    if (isBlank(chapterPattern)) {
      return null;
    }
    let rule: TxtTocRule | null = null;
    for (let i = 0; i < this.tocRules.length; i++) {
      if (this.tocRules[i].chapterRule === chapterPattern) {
        rule = this.tocRules[i];
        break;
      }
    }
    const volumeRule = rule !== null ? rule.volumeRule : null;
    if (volumeRule === null || isBlank(volumeRule)) {
      return null;
    }
    try {
      return new KRegex(volumeRule, "m");
    } catch (e) {
      // 上游：AppLog.put("TXT分卷规则正则语法错误:...", e) —— 平台日志剥离
      return null;
    }
  }

  /** 获取启用的目录规则 */
  private getTocRules(): TxtTocRule[] {
    // 上游：appDb.txtTocRuleDao.enabled（enable = 1 order by serialNumber）
    const out: TxtTocRule[] = [];
    for (let i = 0; i < this.tocRules.length; i++) {
      if (this.tocRules[i].enable) {
        out.push(this.tocRules[i]);
      }
    }
    return out;
  }
}
