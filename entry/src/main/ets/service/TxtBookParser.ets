import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { BookParser } from './BookParser';
import { Logger } from '../utils/AppLog';
import { TxtFileAdapter, TxtFileHandle } from './TxtFileAdapter';
import { BookChapter as TxtBookChapter } from '../data/entities/BookChapter';
import { TxtTocRule } from '../data/entities/TxtTocRule';

/**
 * 本地 TXT 解析：编码感知 + 整块正则分章。
 *
 * 实现来自上游「model/localBook/TextFile.kt」的逐行翻译（service/localBook/，
 * 19 场景 / 142 页保真），平台边界（文件流、编码探测、目录规则、设置）在
 * service/TxtFileAdapter.ets，这里只做 BookChapter 映射。
 *
 * 对外仍是鸿蒙的「字节偏移」模型，view/ 与 data/ 不用改：
 *   chapter.url    = 正文起始字节偏移（字符串）
 *   chapter.endPos = 正文结束字节偏移
 * 上游的 chapter.url（md5(originName + index + title)）在映射时丢弃。
 */
export class TxtBookParser implements BookParser {
  async parseChapters(book: Book): Promise<BookChapter[]> {
    try {
      // 落库过的规则字符串可能是 Java 方言（内联 (?i) 等），先归一化，编译不了就清空重新探测
      TxtFileAdapter.sanitizeTocUrl(book);
      const rules: TxtTocRule[] = await TxtFileAdapter.tocRules();
      const handle: TxtFileHandle = TxtFileAdapter.textFileFor(book, rules);
      const toc: TxtBookChapter[] = handle.file.getChapterList();
      // 上游 getChapterList 会回写 charset / tocUrl / wordCount / intro，导入时随整行入库
      TxtFileAdapter.writeBack(book, handle.ref);

      const chapters: BookChapter[] = [];
      for (let i = 0; i < toc.length; i++) {
        const source: TxtBookChapter = toc[i];
        const chapter: BookChapter = new BookChapter();
        chapter.bookUrl = book.bookUrl;
        chapter.index = i;
        chapter.title = source.title;
        chapter.url = source.start === null ? '0' : source.start.toString();
        chapter.endPos = source.end === null ? 0 : source.end;
        chapters.push(chapter);
      }
      return chapters;
    } catch (err) {
      // 上游空文件抛 EmptyFileException；对外沿用「解析不出章节返回空数组」的旧契约，
      // 由调用方（ImportService / 详情页重新解析）提示失败并回滚
      Logger.error('TXT 解析目录失败: ' + (err as Error).message);
      return [];
    }
  }

  async loadChapterContent(book: Book, chapter: BookChapter): Promise<string> {
    const size: number = TxtFileAdapter.fileSize(book);
    if (size <= 0) {
      return '';
    }
    let start: number = TxtBookParser.offsetOf(chapter.url);
    let end: number = chapter.endPos;
    // 与旧实现对齐：偏移越界（旧数据 / 文件被替换）时读到最后
    if (end <= start || end > size) {
      end = size;
    }
    if (start >= end) {
      return '';
    }
    try {
      const handle: TxtFileHandle = TxtFileAdapter.textFileFor(book, null);
      const target: TxtBookChapter = new TxtBookChapter();
      target.title = chapter.title;
      target.start = start;
      target.end = end;
      return TxtBookParser.normalize(handle.file.getContent(target));
    } catch (err) {
      Logger.error('TXT 读取正文失败: ' + (err as Error).message);
      return '';
    }
  }

  private static offsetOf(raw: string): number {
    const value: number = parseInt(raw, 10);
    if (Number.isNaN(value) || value < 0) {
      return 0;
    }
    return value;
  }

  /**
   * 展示层归一化：只影响返回给渲染的字符串，不参与字节偏移计算。
   *   - CRLF / 孤立 CR → LF：测量与分块（feature/reader/core/layout/ParagraphMeasurer.ets）只按 '\n' 切行，
   *     留着 '\r' 会按控制字符去测量宽度，让每行末尾多出一个字宽；
   *   - 去掉尾部空白：上游不 trim 尾部，章节末尾那个换行会多渲染一条空行并影响分页。
   */
  private static normalize(text: string): string {
    if (text.length === 0) {
      return text;
    }
    const lf: string = text.indexOf('\r') < 0 ? text : text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
    return lf.trimEnd();
  }
}
