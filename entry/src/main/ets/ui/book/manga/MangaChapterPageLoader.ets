/**
 * 章节图片加载 —— 上游 data/repository/manga/MangaChapterPageLoader.kt（90 行）的实现口径搬运。
 *
 * 上游取页顺序：BookHelp.getContent(book, chapter)（本地缓存）→ 缺失时 WebBook.getContent 拉取，
 * 再用 AppPattern.imgPattern 抽 <img src>，最后 NetworkUtils.getAbsoluteURL(chapter.url, src)；
 * 取页列表在 load 调用点还过一次 `.distinctUntilChanged()`（MangaChapterPageLoader.kt:33-35），本端合并进 extractImageUrls。
 * 本端：统一走 AppModule.parserOf(book).loadChapterContent(book, chapter)（在线/本地/EPUB 同一入口，
 * 缓存由解析器负责），抽图正则逐字照抄上游 AppPattern.imgPattern，绝对化用 service/source/engine/Utils.getAbsoluteURL。
 *
 * 保留上游的失败语义：
 *  - 内容为空且不是卷 → 抛「章节内容为空」；
 *  - 没有图片且不是卷 → 抛错（上游 MangaChapterPageLoader 同口径）；
 *  - 卷章节返回空页列表（上游 isVolume 允许空）。
 *
 * 未移植：上游的 retainedChapters 按 (bookUrl, chapterIndex) 常驻（供应跨章预合成）；
 * 本端只做单章缓存（LRU 上限 8 章），跨章预取/预合成见 PORTING.md「未实现」。
 */
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { AppModule } from '../../../di/AppModule';
import { getAbsoluteURL } from '../../../service/source/engine/Utils';

/** 上游 AppPattern.imgPattern，逐字搬（注意：只匹配双引号 src，单引号是上游既有局限） */
const IMG_PATTERN: RegExp = new RegExp('<img[^>]*src="([^"]*(?:"[^>]+\\})?)"[^>]*>', 'g');

const CACHE_LIMIT: number = 8;

export class MangaPageContent {
  url: string = '';
  index: number = 0;

  constructor(url: string, index: number) {
    this.url = url;
    this.index = index;
  }
}

export class MangaChapterContent {
  chapterIndex: number = 0;
  chapterTitle: string = '';
  chapterUrl: string = '';
  pages: MangaPageContent[] = [];
  isVolume: boolean = false;
  chapterSubject: string = '';

  /** 上游章节文件名去后缀（getFileName().substringBeforeLast('.')），用于页边距/命名展示 */
  static subjectOf(chapter: BookChapter): string {
    const name: string = chapter.getFileName();
    const dot: number = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }
}

export class MangaChapterPageLoader {
  private cache: Map<string, MangaChapterContent> = new Map<string, MangaChapterContent>();
  private order: string[] = [];

  /**
   * 上游 load 的取页列表 = `BookHelp.flowImages(chapter, content).distinctUntilChanged().toList()`
   * （MangaChapterPageLoader.kt:33-35）：
   *  - 逐 <img> 取 src（空串跳过）→ NetworkUtils.getAbsoluteURL(chapter.url, src) → 保持出现顺序；
   *  - 再按 kotlinx.coroutines.flow.distinctUntilChanged 的语义去掉**连续重复**
   *    （只与上一项比较，不是全量去重）：`1.png,1.png,2.png` → `1.png,2.png`，
   *    而 `1.png,2.png,1.png` 三项都保留。
   * 比较对象是绝对化之后的 URL（上游 distinctUntilChanged 作用在 flowImages 已绝对化的发射值上）。
   */
  static extractImageUrls(chapter: BookChapter, content: string): string[] {
    const urls: string[] = [];
    IMG_PATTERN.lastIndex = 0;
    let match: RegExpExecArray | null = IMG_PATTERN.exec(content);
    while (match !== null) {
      const src: string = match[1];
      if (src.length > 0) {
        const absolute: string = getAbsoluteURL(chapter.url, src);
        if (urls.length === 0 || urls[urls.length - 1] !== absolute) {
          urls.push(absolute);
        }
      }
      match = IMG_PATTERN.exec(content);
    }
    return urls;
  }

  async load(book: Book, chapter: BookChapter, retain: boolean): Promise<MangaChapterContent> {
    const key: string = book.bookUrl + '#' + chapter.index.toString();
    const hit: MangaChapterContent | undefined = this.cache.get(key);
    if (hit !== undefined) {
      return hit;
    }
    const parser = AppModule.parserOf(book);
    const raw: string = await parser.loadChapterContent(book, chapter);
    const urls: string[] = MangaChapterPageLoader.extractImageUrls(chapter, raw);
    if (urls.length === 0 && !chapter.isVolume) {
      throw new Error('章节内容为空');
    }
    const content: MangaChapterContent = new MangaChapterContent();
    content.chapterIndex = chapter.index;
    content.chapterTitle = chapter.title;
    content.chapterUrl = chapter.url;
    content.isVolume = chapter.isVolume;
    content.chapterSubject = MangaChapterContent.subjectOf(chapter);
    for (let i = 0; i < urls.length; i++) {
      content.pages.push(new MangaPageContent(urls[i], i));
    }
    if (retain) {
      this.cache.set(key, content);
      this.order.push(key);
      while (this.order.length > CACHE_LIMIT) {
        const oldest: string | undefined = this.order.shift();
        if (oldest !== undefined) {
          this.cache.delete(oldest);
        }
      }
    }
    return content;
  }

  /** 上游 retain(bookUrl, chapterIndexes)：丢掉不在集合里的章缓存 */
  retain(bookUrl: string, chapterIndexes: Set<number>): void {
    const kept: string[] = [];
    const keptKeys: string[] = [];
    for (let i = 0; i < this.order.length; i++) {
      const key: string = this.order[i];
      const parts: string[] = key.split('#');
      const sameBook: boolean = parts[0] === bookUrl;
      const chapterIndex: number = Number(parts[1]);
      if (sameBook && chapterIndexes.has(chapterIndex)) {
        kept.push(key);
      } else {
        this.cache.delete(key);
      }
    }
    this.order = keptKeys.length >= 0 ? kept : kept;
  }

  clear(): void {
    this.cache.clear();
    this.order = [];
  }
}
