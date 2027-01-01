// Kotlin 源: app/src/main/java/io/legado/app/model/webBook/BookChapterList.kt（304 行）
//
// 平台差异：
//  1. setCoroutineContext / ensureActive：Promise 无协作取消点，去掉。
//  2. mapAsync 并发解析多页目录：本端串行 for 循环（缓存线程数来自 DownloadCacheSettingsGateway，
//     设置面未接入，见 TODO；串行结果与并发一致，只是慢）。
//  3. formatJs 逐章标题格式化：#276 起经 JsRuleEval.evalRaw 真实求值（java 宿主面可用，
//     chapter 实体位为标量投影：index/title；gInt 语义=计数器初值 0）。
//  4. preserveChapterMetadata：依赖 appDb.bookChapterDao（产品 DB 单例未就绪），TODO 跳过（会丢已读元数据）。
//  5. ContentProcessor.getTitleReplaceRules / 两个设置网关：设置面未接入，先传 null/false/0 并标 TODO；
//     getDisplayTitle 的形参与上游一致，等设置接入后直接换实参。
//  6. appDb 的持久化（book.durChapterTitle 等）本端直接写实体字段，DAO 落库由调用方负责。
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { TocRule } from '../../data/entities/rule/TocRule';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { TocEmptyException } from '../../exception/TocEmptyException';
import { AnalyzeRule, SourceRule } from '../analyzeRule/AnalyzeRule';
import { AnalyzeUrl } from '../analyzeRule/AnalyzeUrl';
import { Debug } from '../Debug';
import { JsRuleEval } from '../../service/jsengine/JsRuleEval';

/** 上游 Pair<List<BookChapter>, List<String>>：目录页数据 + 后续页地址 */
class ChapterData {
  chapters: BookChapter[] = [];
  nextUrls: string[] = [];
}

/** 获取目录（上游 BookChapterList） */
export class BookChapterList {
  /**
   * 上游 suspend fun analyzeChapterList(bookSource, book, baseUrl, redirectUrl, body): List<BookChapter>
   */
  static async analyzeChapterList(bookSource: BookSource, book: Book, baseUrl: string, redirectUrl: string,
    body: string | null): Promise<BookChapter[]> {
    if (body === null) {
      throw new NoStackTraceException('获取正文失败:' + baseUrl);
    }
    const chapterList: BookChapter[] = [];
    Debug.log(bookSource.bookSourceUrl, '≡获取成功:' + baseUrl);
    Debug.log(bookSource.bookSourceUrl, body, true, false, true, 30);
    const tocRule: TocRule = bookSource.getTocRule();
    const nextUrlList: string[] = [redirectUrl];
    let reverse: boolean = false;
    let listRule: string = tocRule.chapterList === null ? '' : tocRule.chapterList;
    if (listRule.startsWith('-')) {
      reverse = true;
      listRule = listRule.substring(1);
    }
    if (listRule.startsWith('+')) {
      listRule = listRule.substring(1);
    }
    let chapterData: ChapterData = await BookChapterList.analyzeChapterListOf(book, baseUrl, redirectUrl, body,
      tocRule, listRule, bookSource, true, true);
    for (const chapter of chapterData.chapters) {
      chapterList.push(chapter);
    }
    if (chapterData.nextUrls.length === 1) {
      let nextUrl: string = chapterData.nextUrls[0];
      while (nextUrl.length > 0 && nextUrlList.indexOf(nextUrl) < 0) {
        nextUrlList.push(nextUrl);
        const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(nextUrl, null, null, '', bookSource, null, null);
        const res = await analyzeUrl.getStrResponseAwait();
        if (res.body !== null) {
          const nextBody: string = res.body;
          chapterData = await BookChapterList.analyzeChapterListOf(book, nextUrl, nextUrl, nextBody,
            tocRule, listRule, bookSource, true, false);
          nextUrl = chapterData.nextUrls.length > 0 ? chapterData.nextUrls[0] : '';
          for (const chapter of chapterData.chapters) {
            chapterList.push(chapter);
          }
        }
      }
      Debug.log(bookSource.bookSourceUrl, '◇目录总页数:' + nextUrlList.length);
    } else if (chapterData.nextUrls.length > 1) {
      Debug.log(bookSource.bookSourceUrl, '◇并发解析目录,总页数:' + chapterData.nextUrls.length);
      // 上游 mapAsync(threadCount)：本端串行（见文件头差异 2）
      for (const urlStr of chapterData.nextUrls) {
        const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(urlStr, null, null, '', bookSource, null, null);
        const res = await analyzeUrl.getStrResponseAwait();
        const nextBody: string = res.body === null ? '' : res.body;
        const page: ChapterData = await BookChapterList.analyzeChapterListOf(book, urlStr, res.url(), nextBody,
          tocRule, listRule, bookSource, true, false);
        for (const chapter of page.chapters) {
          chapterList.push(chapter);
        }
      }
    }
    if (chapterList.length === 0) {
      throw new TocEmptyException('目录为空');
    }
    if (!reverse) {
      chapterList.reverse();
    }
    const seen: Set<string> = new Set<string>();
    const list: BookChapter[] = [];
    for (const chapter of chapterList) {
      if (!seen.has(chapter.url)) {
        seen.add(chapter.url);
        list.push(chapter);
      }
    }
    if (!BookChapterList.reverseToc(book)) {
      list.reverse();
    }
    Debug.log(book.origin, '◇目录总数:' + list.length);
    for (let index: number = 0; index < list.length; index++) {
      list[index].index = index;
    }
    const formatJs: string | null = tocRule.formatJs;
    if (formatJs !== null && formatJs.trim().length > 0) {
      // 上游 BookChapterList.kt:141-159：Rhino 逐章跑 formatJs（bindings: gInt=0/index/chapter/title），
      // 失败只记日志、标题保持原样（runCatching.onFailure）。本端逐章同步求值（js 段 ≤1s 超时由
      // JsEngineClient 兜底），失败同样只记日志；chapter 实体位以标量投影 {index,title} 绑定。
      for (let index: number = 0; index < list.length; index++) {
        const chapter: BookChapter = list[index];
        const bindings: string = '{"gInt":0,"index":' + String(index + 1)
          + ',"chapter":{"index":' + String(chapter.index) + ',"title":' + JSON.stringify(chapter.title)
          + ',"url":' + JSON.stringify(chapter.url) + '},"title":' + JSON.stringify(chapter.title) + '}';
        try {
          const reply = JsRuleEval.evalRaw(formatJs, bindings, JsRuleEval.getTimeoutMs());
          if (reply.ok && reply.valueKind === 'string' && reply.value.length > 0) {
            chapter.title = reply.value;
          }
        } catch (error) {
          Debug.log(book.origin, '格式化标题出错, ' + (error instanceof Error ? error.message : String(error)));
        }
      }
    }
    // TODO(依赖偏好): 上游 ContentProcessor.get(book).getTitleReplaceRules() + 两个设置网关；
    // 设置面未接入，先用空替换规则与默认开关（不影响 title 文本本身，只影响净化/简繁）。
    const replaceRules = null;
    const useReplace: boolean = false;
    const chineseConverterType: number = 0;
    const durIndex: number = book.durChapterIndex;
    const durChapter: BookChapter = durIndex >= 0 && durIndex < list.length ? list[durIndex] : list[list.length - 1];
    book.durChapterTitle = durChapter.getDisplayTitle(replaceRules, useReplace, true, chineseConverterType);
    if (book.totalChapterNum < list.length) {
      book.lastCheckCount = list.length - book.totalChapterNum;
      book.latestChapterTime = Date.now();
    }
    book.lastCheckTime = Date.now();
    book.totalChapterNum = list.length;
    const latestIndex: number = BookChapterList.simulatedTotalChapterNum(book, list.length) - 1;
    const latestChapter: BookChapter = latestIndex >= 0 && latestIndex < list.length
      ? list[latestIndex] : list[list.length - 1];
    book.latestChapterTitle = latestChapter.getDisplayTitle(replaceRules, useReplace, true, chineseConverterType);
    BookChapterList.preserveChapterMetadata(list, book);
    return list;
  }

  /**
   * 上游 private suspend fun analyzeChapterList(book, baseUrl, redirectUrl, body, tocRule, listRule, bookSource,
   *   getNextUrl = true, log = false): Pair<List<BookChapter>, List<String>>
   */
  private static async analyzeChapterListOf(book: Book, baseUrl: string, redirectUrl: string, body: string,
    tocRule: TocRule, listRule: string, bookSource: BookSource, getNextUrl: boolean = true,
    log: boolean = false): Promise<ChapterData> {
    const analyzeRule: AnalyzeRule = AnalyzeRule.withSource(null, bookSource, book);
    analyzeRule.setContent(body).setBaseUrl(baseUrl);
    analyzeRule.setRedirectUrl(redirectUrl);
    const result: ChapterData = new ChapterData();
    Debug.log(bookSource.bookSourceUrl, '┌获取目录列表', log);
    const elements: Object[] = analyzeRule.getElements(listRule);
    Debug.log(bookSource.bookSourceUrl, '└列表大小:' + elements.length, log);
    const nextTocRule: string | null = tocRule.nextTocUrl;
    if (getNextUrl && nextTocRule !== null && nextTocRule.length > 0) {
      Debug.log(bookSource.bookSourceUrl, '┌获取目录下一页列表', log);
      const nextList: string[] | null = analyzeRule.getStringList(nextTocRule, null, true);
      if (nextList !== null) {
        for (const item of nextList) {
          if (item !== redirectUrl) {
            result.nextUrls.push(item);
          }
        }
      }
      Debug.log(bookSource.bookSourceUrl, '└' + result.nextUrls.join('，\n'), log);
    }
    if (elements.length > 0) {
      Debug.log(bookSource.bookSourceUrl, '┌解析目录列表', log);
      const nameRule: SourceRule[] = analyzeRule.splitSourceRule(tocRule.chapterName);
      const urlRule: SourceRule[] = analyzeRule.splitSourceRule(tocRule.chapterUrl);
      const vipRule: SourceRule[] = analyzeRule.splitSourceRule(tocRule.isVip);
      const payRule: SourceRule[] = analyzeRule.splitSourceRule(tocRule.isPay);
      const upTimeRule: SourceRule[] = analyzeRule.splitSourceRule(tocRule.updateTime);
      const isVolumeRule: SourceRule[] = analyzeRule.splitSourceRule(tocRule.isVolume);
      for (let index: number = 0; index < elements.length; index++) {
        analyzeRule.setContent(elements[index]);
        const bookChapter: BookChapter = new BookChapter();
        bookChapter.bookUrl = book.bookUrl;
        bookChapter.baseUrl = redirectUrl;
        analyzeRule.setChapter(bookChapter);
        bookChapter.title = analyzeRule.getStringOf(nameRule);
        bookChapter.url = analyzeRule.getStringOf(urlRule);
        bookChapter.tag = analyzeRule.getStringOf(upTimeRule);
        const isVolume: string = analyzeRule.getStringOf(isVolumeRule);
        bookChapter.isVolume = false;
        if (BookChapterList.isTrueText(isVolume)) {
          bookChapter.isVolume = true;
        }
        if (bookChapter.url.length === 0) {
          if (bookChapter.isVolume) {
            bookChapter.url = bookChapter.title + index;
            Debug.log(bookSource.bookSourceUrl, '⇒一级目录' + index + '未获取到url,使用标题替代');
          } else {
            bookChapter.url = baseUrl;
            Debug.log(bookSource.bookSourceUrl, '⇒目录' + index + '未获取到url,使用baseUrl替代');
          }
        }
        if (bookChapter.title.length > 0) {
          const isVip: string = analyzeRule.getStringOf(vipRule);
          const isPay: string = analyzeRule.getStringOf(payRule);
          if (BookChapterList.isTrueText(isVip)) {
            bookChapter.isVip = true;
          }
          if (BookChapterList.isTrueText(isPay)) {
            bookChapter.isPay = true;
          }
          result.chapters.push(bookChapter);
        }
      }
      Debug.log(bookSource.bookSourceUrl, '└目录列表解析完成', log);
      if (result.chapters.length === 0) {
        Debug.log(bookSource.bookSourceUrl, '◇章节列表为空', log);
      } else {
        Debug.log(bookSource.bookSourceUrl, '≡首章信息', log);
        Debug.log(bookSource.bookSourceUrl, '◇章节名称:' + result.chapters[0].title, log);
        Debug.log(bookSource.bookSourceUrl, '◇章节链接:' + result.chapters[0].url, log);
        Debug.log(bookSource.bookSourceUrl, '◇章节信息:' + (result.chapters[0].tag === null ? '' : result.chapters[0].tag), log);
        Debug.log(bookSource.bookSourceUrl, '◇是否VIP:' + result.chapters[0].isVip, log);
        Debug.log(bookSource.bookSourceUrl, '◇是否购买:' + result.chapters[0].isPay, log);
      }
    }
    return result;
  }

  /**
   * 上游 private fun preserveChapterMetadata(list, book)：从已有 chapters 保留 wordCount/variable/reviewImg。
   * TODO(依赖缺失): appDb.bookChapterDao.getChapterList(book.bookUrl)（产品 DB 单例未就绪）；
   * 现在直接返回 = 重抓目录会清掉这三列，等 DAO 接入后按 getFileName() 关联补回。
   */
  private static preserveChapterMetadata(list: BookChapter[], book: Book): void {
    // 见上方 TODO：DAO 缺失，暂不保留
  }

  /** 上游 Book.getReverseToc()：阅读配置 reverseToc，null 时按 false（上游默认 readConfig.reverseToc = false） */
  private static reverseToc(book: Book): boolean {
    const config = book.readConfig;
    return config !== null && config.reverseToc === true;
  }

  /**
   * 上游 Book.simulatedTotalChapterNum()：最新章节标题取 totalChapterNum-1，越界回退末章。
   * TODO(依赖缺失): 上游扩展函数（help/book/BookExtensions.simulatedTotalChapterNum）未移植，
   * 这里按 totalChapterNum，0 时回退目录长度。
   */
  private static simulatedTotalChapterNum(book: Book, listSize: number): number {
    return book.totalChapterNum > 0 ? book.totalChapterNum : listSize;
  }

  /** 上游 String.isTrue()：trim 后忽略大小写等于 "true" */
  private static isTrueText(text: string): boolean {
    return text.trim().toLowerCase() === 'true';
  }
}
