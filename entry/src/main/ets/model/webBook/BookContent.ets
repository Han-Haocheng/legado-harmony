// Kotlin 源: app/src/main/java/io/legado/app/model/webBook/BookContent.kt（265 行）
//
// 平台差异：
//  1. appDb.bookChapterDao.getChapter(...)：model 不能反向依赖 di，改由 setChapterLookup 注入查询器
//     （di/AppModule 待接线）；未注入时 nextChapterUrl 缺省保持 null（与接线前同）。
//  2. mapAsync(threadCount.coerceIn(1,4)) 并发取后续页：本端串行（结果一致，只是慢）。
//  3. adaptSpecialStyle / 设置网关：ReadSettingsGateway 未接入 → 先不做 usehtml 占位保护（TODO）。
//     上游此分支只在「保留原始 usehtml 片段」时生效，正文净化本身不变。
//  4. BookHelp.saveContent 已接（BookHelp.ets 内容/图片缓存批）；titleMD5 字段产品无，标题分支的
//     chapterDao.update 仍留 TODO（见下方注释）。
//  5. book.isVideo 扩展未移植 → 用 isType(book, BookType.video) 等价判断。
//  6. StringEscapeUtils.unescapeHtml4 → service/source/engine/Utils.unescapeHtml4（同实现口径）。
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { ContentRule } from '../../data/entities/rule/ContentRule';
import { BookType } from '../../constant/BookType';
import { AppPattern } from '../../service/localBook/import/Models';
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import { ContentEmptyException } from '../../exception/ContentEmptyException';
import { AnalyzeRule } from '../analyzeRule/AnalyzeRule';
import { AnalyzeUrl } from '../analyzeRule/AnalyzeUrl';
import { Debug } from '../Debug';
import { formatKeepImg } from '../../utils/HtmlFormatter';
import { isAudio, isOnLineTxt, isType } from '../../help/book/BookExtensions';
import { unescapeHtml4 } from '../../service/source/engine/Utils';
import { getAbsoluteURL } from '../../utils/NetworkUtils';
import { BookHelp } from '../../help/book/BookHelp';

/** 上游 Pair<String, List<String>>：正文 + 后续页地址 */
class ContentData {
  content: string = '';
  nextUrls: string[] = [];
}

/** 上游 appDb.bookChapterDao.getChapter 的注入面（async：产品 DAO 统一 Promise） */
export type BookChapterLookup = (bookUrl: string, index: number) => Promise<BookChapter | null>;

/** 获取正文（上游 BookContent） */
export class BookContent {
  private static readonly MAX_NEXT_PAGE_CONCURRENCY: number = 4;
  /** 组合根注入的章节查询器（di/AppModule 待接线；未注入时保持旧的 null 缺省语义） */
  private static chapterLookupProvider: BookChapterLookup | null = null;

  /** 接线点：注入 appDb.bookChapterDao.getChapter 的等价查询（bookUrl, index -> chapter | null） */
  static setChapterLookup(provider: BookChapterLookup | null): void {
    BookContent.chapterLookupProvider = provider;
  }

  /**
   * 上游 suspend fun analyzeContent(bookSource, book, bookChapter, baseUrl, redirectUrl, body,
   *   nextChapterUrl, needSave = true): String
   */
  static async analyzeContent(bookSource: BookSource, book: Book, bookChapter: BookChapter, baseUrl: string,
    redirectUrl: string, body: string | null, nextChapterUrl: string | null,
    needSave: boolean = true): Promise<string> {
    if (body === null) {
      throw new NoStackTraceException('获取正文失败:' + baseUrl);
    }
    Debug.log(bookSource.bookSourceUrl, '≡获取成功:' + baseUrl);
    if (!needSave) {
      Debug.log(bookSource.bookSourceUrl, body, true, false, true, 40);
    }
    let mNextChapterUrl: string | null = nextChapterUrl;
    if (mNextChapterUrl === null || mNextChapterUrl.length === 0) {
      // 上游：appDb.bookChapterDao.getChapter(book.bookUrl, bookChapter.index + 1)?.url
      //   ?: appDb.bookChapterDao.getChapter(book.bookUrl, 0)?.url
      const lookup: BookChapterLookup | null = BookContent.chapterLookupProvider;
      if (lookup === null) {
        mNextChapterUrl = null;
      } else {
        const nextChapter: BookChapter | null = await lookup(book.bookUrl, bookChapter.index + 1);
        if (nextChapter !== null) {
          mNextChapterUrl = nextChapter.url;
        } else {
          const firstChapter: BookChapter | null = await lookup(book.bookUrl, 0);
          mNextChapterUrl = firstChapter !== null ? firstChapter.url : null;
        }
      }
    }
    let pageCount: number = 0;
    let contentBuilder: string = '';
    const appendContent = (content: string): void => {
      if (pageCount > 0) {
        contentBuilder += '\n';
      }
      contentBuilder += content;
      pageCount++;
    };
    const nextUrlList: string[] = [redirectUrl];
    const contentRule: ContentRule = bookSource.getContentRule();
    const analyzeRule: AnalyzeRule = AnalyzeRule.withSource(null, bookSource, book);
    analyzeRule.setContent(body, baseUrl);
    analyzeRule.setRedirectUrl(redirectUrl);
    analyzeRule.setChapter(bookChapter);
    analyzeRule.setNextChapterUrl(mNextChapterUrl);
    let contentData: ContentData = await BookContent.analyzeContentOf(book, baseUrl, redirectUrl, body,
      contentRule, bookChapter, bookSource, mNextChapterUrl);
    appendContent(contentData.content);
    if (contentData.nextUrls.length === 1) {
      let nextUrl: string = contentData.nextUrls[0];
      while (nextUrl.length > 0 && nextUrlList.indexOf(nextUrl) < 0) {
        if (mNextChapterUrl !== null && mNextChapterUrl.length > 0 &&
          getAbsoluteURL(redirectUrl, nextUrl) === getAbsoluteURL(redirectUrl, mNextChapterUrl)) {
          break;
        }
        nextUrlList.push(nextUrl);
        const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(nextUrl, null, null, '', bookSource, null, null);
        const res = await analyzeUrl.getStrResponseAwait();
        if (res.body !== null) {
          const nextBody: string = res.body;
          contentData = await BookContent.analyzeContentOf(book, nextUrl, res.url(), nextBody, contentRule,
            bookChapter, bookSource, mNextChapterUrl, false, false);
          nextUrl = contentData.nextUrls.length > 0 ? contentData.nextUrls[0] : '';
          appendContent(contentData.content);
          Debug.log(bookSource.bookSourceUrl, '第' + pageCount + '页完成');
        }
      }
      Debug.log(bookSource.bookSourceUrl, '◇本章总页数:' + nextUrlList.length);
    } else if (contentData.nextUrls.length > 1) {
      Debug.log(bookSource.bookSourceUrl, '◇并发解析正文,总页数:' + contentData.nextUrls.length);
      // 上游 mapAsync(threadCount.coerceIn(1, MAX_NEXT_PAGE_CONCURRENCY))：本端串行（见文件头差异 2）
      for (const urlStr of contentData.nextUrls) {
        const analyzeUrl: AnalyzeUrl = AnalyzeUrl.create(urlStr, null, null, '', bookSource, null, null);
        const res = await analyzeUrl.getStrResponseAwait();
        const nextBody: string = res.body === null ? '' : res.body;
        const page: ContentData = await BookContent.analyzeContentOf(book, urlStr, res.url(), nextBody,
          contentRule, bookChapter, bookSource, mNextChapterUrl, false, false);
        appendContent(page.content);
      }
    }
    const subContentRule: string | null = contentRule.subContent;
    if (subContentRule !== null && subContentRule.trim().length > 0) {
      const rawSubContent: string = analyzeRule.getStringUnescaped(subContentRule, false).trim();
      let subContent: string = rawSubContent;
      if (rawSubContent.toLowerCase().startsWith('http')) {
        const subAnalyzeUrl: AnalyzeUrl = AnalyzeUrl.create(rawSubContent, null, null, '', bookSource, null, null);
        const subRes = await subAnalyzeUrl.getStrResponseAwait();
        subContent = subRes.body === null ? '' : subRes.body;
      }
      if (subContent.trim().length > 0) {
        if (isOnLineTxt(book)) {
          appendContent(subContent);
        } else if (isAudio(book)) {
          bookChapter.putVariable('lyric', subContent);
        }
      }
    }
    let contentStr: string = contentBuilder;
    const titleRule: string | null = contentRule.title;
    if (titleRule !== null && titleRule.trim().length > 0) {
      try {
        let title: string = analyzeRule.getString(titleRule);
        if (title.trim().length > 0) {
          const match: RegExpExecArray | null = AppPattern.imgRegex.exec(title);
          if (match !== null) {
            const group1: string = match[1];
            const group2: string = match[2];
            title = group1.length > 0 ? group1 : bookChapter.title;
            bookChapter.reviewImg = group2;
          }
          bookChapter.title = title;
          // TODO(依赖缺失): 上游还会清 bookChapter.titleMD5 = null 并 appDb.bookChapterDao.update(bookChapter)；
          // 产品实体无 titleMD5、DB 单例未就绪，两行都不落地（标题已在内存实体上更新）。
        }
      } catch (err) {
        Debug.log(bookSource.bookSourceUrl, '获取标题出错, ' + BookContent.errorText(err));
      }
    }
    const replaceRegex: string | null = contentRule.replaceRegex;
    if (replaceRegex !== null && replaceRegex.length > 0) {
      contentStr = BookContent.rewriteLines(contentStr, false);
      contentStr = analyzeRule.getString(replaceRegex, contentStr);
      contentStr = BookContent.rewriteLines(contentStr, true);
    }
    Debug.log(bookSource.bookSourceUrl, '┌获取章节名称');
    Debug.log(bookSource.bookSourceUrl, '└' + bookChapter.title);
    Debug.log(bookSource.bookSourceUrl, '┌获取正文内容');
    if (needSave) {
      Debug.log(bookSource.bookSourceUrl, '└正文长度:' + contentStr.length);
    } else {
      Debug.log(bookSource.bookSourceUrl, '└\n' + contentStr);
    }
    if (!bookChapter.isVolume && contentStr.trim().length === 0) {
      throw new ContentEmptyException('内容为空');
    }
    if (needSave) {
      // 上游：BookHelp.saveContent(bookSource, book, bookChapter, contentStr)
      BookHelp.saveContent(bookSource, book, bookChapter, contentStr);
    }
    return contentStr;
  }

  /**
   * 上游 private suspend fun analyzeContent(book, baseUrl, redirectUrl, body, contentRule, chapter, bookSource,
   *   nextChapterUrl, getNextPageUrl = true, printLog = true): Pair<String, List<String>>
   */
  private static async analyzeContentOf(book: Book, baseUrl: string, redirectUrl: string, body: string,
    contentRule: ContentRule, chapter: BookChapter, bookSource: BookSource, nextChapterUrl: string | null,
    getNextPageUrl: boolean = true, printLog: boolean = true): Promise<ContentData> {
    const analyzeRule: AnalyzeRule = AnalyzeRule.withSource(null, bookSource, book);
    analyzeRule.setContent(body, baseUrl);
    const rUrl: string | null = analyzeRule.setRedirectUrl(redirectUrl);
    analyzeRule.setNextChapterUrl(nextChapterUrl);
    const result: ContentData = new ContentData();
    analyzeRule.setChapter(chapter);
    let content: string = analyzeRule.getStringUnescaped(contentRule.content, false);
    if (!isAudio(book) && !isType(book, BookType.video)) {
      // TODO(依赖缺失): 上游按 ReadSettingsGateway.adaptSpecialStyle 用 AppPattern.useHtmlRegex
      // 把 <usehtml>…</usehtml> 换成占位符、净化后再还原；设置网关未接入，这里直接净化。
      content = formatKeepImg(content, rUrl);
      if (content.indexOf('&') > -1) {
        content = unescapeHtml4(content);
      }
    }
    if (getNextPageUrl) {
      const nextUrlRule: string | null = contentRule.nextContentUrl;
      if (nextUrlRule !== null && nextUrlRule.length > 0) {
        Debug.log(bookSource.bookSourceUrl, '┌获取正文下一页链接', printLog);
        const nextList: string[] | null = analyzeRule.getStringList(nextUrlRule, null, true);
        if (nextList !== null) {
          for (const item of nextList) {
            result.nextUrls.push(item);
          }
        }
        Debug.log(bookSource.bookSourceUrl, '└' + result.nextUrls.join('，'), printLog);
      }
    }
    result.content = content;
    return result;
  }

  /** 上游 replaceRegex 分支里的「按行 trim / 按行加两全角空格」两段处理 */
  private static rewriteLines(text: string, indent: boolean): string {
    const lines: string[] = text.split(AppPattern.LFRegex);
    const out: string[] = [];
    for (const line of lines) {
      out.push(indent ? '　　' + line.trim() : line.trim());
    }
    return out.join('\n');
  }

  private static errorText(err: Object): string {
    return err instanceof Error ? err.message : String(err);
  }
}
