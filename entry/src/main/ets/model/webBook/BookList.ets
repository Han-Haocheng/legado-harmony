// Kotlin 源: app/src/main/java/io/legado/app/model/webBook/BookList.kt（308 行）
//
// 上游是 Kotlin object（单例 + suspend 方法），本端按产品惯例落成 static 方法的类。
//
// 平台差异：
//  1. AnalyzeRule(ruleData, bookSource)：产品 AnalyzeRule 只收 RuleData，实体没有实现该接口，
//     这里用 BookInfo.ruleDataOf(variable) 的只读替身（变量读可证，写回不落库）。
//  2. book.toSearchBook()：上游是 Book 实体方法，本端实体方法归属别的写域（未授权加），
//     改为私有 makeSearchBook(book)，字段映射逐字对照上游 toBook()/toSearchBook()。
//  3. coroutineContext.ensureActive()：Promise 没有协作式取消点，去掉（取消由调用方 Promise 承担）。
//  4. baseUrl.matches(pattern)：Kotlin matches 是整串匹配，JS RegExp.test 是子串匹配，
//     用 matchesWhole() 包成 ^(?:pattern)$，非法正则按「不匹配」处理（上游 toRegex() 抛异常）。
//  5. checkExploreJson：依赖调试会话 + GSONStrict；产品 Debug.hasActiveSession 恒 false，上游同样早退，
//     JSON 规范性检查的剩余分支属调试 UI，TODO 保留。
import { Book } from '../../data/entities/Book';
import { BookSource } from '../../data/entities/BookSource';
import { BookListRule } from '../../data/entities/rule/BookListRule';
import { SearchBook } from '../../data/entities/SearchBook';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { AnalyzeUrl } from '../analyzeRule/AnalyzeUrl';
import { AnalyzeRule, SourceRule } from '../analyzeRule/AnalyzeRule';
import { RuleData } from '../analyzeRule/RuleData';
import { BookInfo, ruleDataOf } from './BookInfo';
import { Debug } from '../Debug';
import { BookHelp } from '../../help/book/BookHelp';
import { format as formatHtml } from '../../utils/HtmlFormatter';
import { StringUtils } from '../../utils/StringUtils';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { BookType } from '../../constant/BookType';

/** 获取书籍列表（上游 BookList.analyzeBookList 的逐块对应） */
export class BookList {
  /**
   * 上游 suspend fun analyzeBookList(bookSource, ruleData, analyzeUrl, baseUrl, body,
   *   isSearch = true, isRedirect = false, filter, shouldBreak)
   */
  static async analyzeBookList(bookSource: BookSource, ruleData: RuleData, analyzeUrl: AnalyzeUrl,
    baseUrl: string, body: string | null, isSearch: boolean = true, isRedirect: boolean = false,
    filter: ((name: string, author: string, kind: string | null) => boolean) | null = null,
    shouldBreak: ((size: number) => boolean) | null = null): Promise<SearchBook[]> {
    if (body === null) {
      throw new NoStackTraceException('获取正文失败:' + analyzeUrl.ruleUrl);
    }
    const bookList: SearchBook[] = [];
    Debug.log(bookSource.bookSourceUrl, '≡获取成功:' + analyzeUrl.ruleUrl);
    Debug.log(bookSource.bookSourceUrl, body, true, false, true, 10);
    const analyzeRule: AnalyzeRule = new AnalyzeRule(ruleData);
    analyzeRule.setContent(body).setBaseUrl(baseUrl);
    analyzeRule.setRedirectUrl(baseUrl);
    if (!isSearch) {
      BookList.checkExploreJson(bookSource);
    }
    const bookUrlPattern: string | null = bookSource.bookUrlPattern;
    if (isSearch && bookUrlPattern !== null && bookUrlPattern.length > 0) {
      if (BookList.matchesWhole(baseUrl, bookUrlPattern)) {
        Debug.log(bookSource.bookSourceUrl, '≡链接为详情页');
        const infoBook: SearchBook | null = await BookList.getInfoItem(bookSource, analyzeRule, analyzeUrl,
          body, baseUrl, ruleData.getVariableJson(), isRedirect, filter);
        if (infoBook !== null) {
          infoBook.infoHtml = body;
          bookList.push(infoBook);
        }
        return bookList;
      }
    }
    // 上游 when { isSearch -> getSearchRule(); explore.bookList 空 -> getSearchRule(); else -> explore }
    const exploreRule = bookSource.getExploreRule();
    const bookListRule: BookListRule = isSearch ? bookSource.getSearchRule()
      : ((exploreRule.bookList === null || exploreRule.bookList.trim().length === 0)
        ? bookSource.getSearchRule() : exploreRule);
    let reverse: boolean = false;
    let ruleList: string = bookListRule.bookList === null ? '' : bookListRule.bookList;
    if (ruleList.startsWith('-')) {
      reverse = true;
      ruleList = ruleList.substring(1);
    }
    if (ruleList.startsWith('+')) {
      ruleList = ruleList.substring(1);
    }
    Debug.log(bookSource.bookSourceUrl, '┌获取书籍列表');
    const collections: Object[] = analyzeRule.getElements(ruleList);
    if (collections.length === 0 && (bookUrlPattern === null || bookUrlPattern.length === 0)) {
      Debug.log(bookSource.bookSourceUrl, '└列表为空,按详情页解析');
      const infoBook: SearchBook | null = await BookList.getInfoItem(bookSource, analyzeRule, analyzeUrl,
        body, baseUrl, ruleData.getVariableJson(), isRedirect, filter);
      if (infoBook !== null) {
        infoBook.infoHtml = body;
        bookList.push(infoBook);
      }
    } else {
      const ruleName: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.name);
      const ruleBookUrl: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.bookUrl);
      const ruleAuthor: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.author);
      const ruleCoverUrl: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.coverUrl);
      const ruleIntro: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.intro);
      const ruleKind: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.kind);
      const ruleLastChapter: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.lastChapter);
      const ruleWordCount: SourceRule[] = analyzeRule.splitSourceRule(bookListRule.wordCount);
      Debug.log(bookSource.bookSourceUrl, '└列表大小:' + collections.length);
      for (let index: number = 0; index < collections.length; index++) {
        const searchBook: SearchBook | null = await BookList.getSearchItem(bookSource, analyzeRule,
          collections[index], baseUrl, ruleData.getVariableJson(), index === 0, filter,
          ruleName, ruleBookUrl, ruleAuthor, ruleCoverUrl, ruleIntro, ruleKind, ruleLastChapter,
          ruleWordCount);
        if (searchBook !== null) {
          if (baseUrl === searchBook.bookUrl) {
            searchBook.infoHtml = body;
          }
          bookList.push(searchBook);
        }
        if (shouldBreak !== null && shouldBreak(bookList.length)) {
          break;
        }
      }
      // 上游 LinkedHashSet(bookList)：SearchBook 的 equals/hashCode 在实体上，本端用 origin+bookUrl 去重
      const seen: Set<string> = new Set<string>();
      const deduped: SearchBook[] = [];
      for (const item of bookList) {
        const key: string = item.origin + '|' + item.bookUrl;
        if (!seen.has(key)) {
          seen.add(key);
          deduped.push(item);
        }
      }
      bookList.length = 0;
      for (const item of deduped) {
        bookList.push(item);
      }
      if (reverse) {
        bookList.reverse();
      }
    }
    Debug.log(bookSource.bookSourceUrl, '◇书籍总数:' + bookList.length);
    return bookList;
  }

  /**
   * 上游 private suspend fun getInfoItem(...)：正文即详情页时合成一本 SearchBook。
   * variable 是上游 ruleData.getVariable()（变量 JSON 串）。
   */
  private static async getInfoItem(bookSource: BookSource, analyzeRule: AnalyzeRule, analyzeUrl: AnalyzeUrl,
    body: string, baseUrl: string, variable: string | null, isRedirect: boolean,
    filter: ((name: string, author: string, kind: string | null) => boolean) | null): Promise<SearchBook | null> {
    const book: Book = new Book();
    book.variable = variable;
    book.bookUrl = isRedirect ? baseUrl : getAbsoluteURL(analyzeUrl.url, analyzeUrl.ruleUrl);
    book.origin = bookSource.bookSourceUrl;
    book.originName = bookSource.bookSourceName;
    book.originOrder = bookSource.customOrder;
    book.type = BookList.bookTypeOf(bookSource);
    analyzeRule.setRuleData(ruleDataOf(variable));
    BookInfo.analyzeBookInfoOf(book, body, analyzeRule, bookSource, baseUrl, baseUrl, false);
    if (filter !== null && !filter(book.name, book.author, book.kind)) {
      return null;
    }
    if (book.name.trim().length > 0) {
      return BookList.makeSearchBook(book);
    }
    return null;
  }

  /** 上游 private suspend fun getSearchItem(...)：列表项 → SearchBook */
  private static async getSearchItem(bookSource: BookSource, analyzeRule: AnalyzeRule, item: Object,
    baseUrl: string, variable: string | null, log: boolean,
    filter: ((name: string, author: string, kind: string | null) => boolean) | null,
    ruleName: SourceRule[], ruleBookUrl: SourceRule[], ruleAuthor: SourceRule[], ruleCoverUrl: SourceRule[],
    ruleIntro: SourceRule[], ruleKind: SourceRule[], ruleLastChapter: SourceRule[],
    ruleWordCount: SourceRule[]): Promise<SearchBook | null> {
    const searchBook: SearchBook = new SearchBook();
    searchBook.variable = variable;
    searchBook.type = BookList.bookTypeOf(bookSource);
    searchBook.origin = bookSource.bookSourceUrl;
    searchBook.originName = bookSource.bookSourceName;
    searchBook.originOrder = bookSource.customOrder;
    analyzeRule.setRuleData(ruleDataOf(variable));
    analyzeRule.setContent(item);
    Debug.log(bookSource.bookSourceUrl, '┌获取书名', log);
    searchBook.name = BookHelp.formatBookName(analyzeRule.getStringOf(ruleName));
    Debug.log(bookSource.bookSourceUrl, '└' + searchBook.name, log);
    if (searchBook.name.length > 0) {
      Debug.log(bookSource.bookSourceUrl, '┌获取作者', log);
      searchBook.author = BookHelp.formatBookAuthor(analyzeRule.getStringOf(ruleAuthor));
      Debug.log(bookSource.bookSourceUrl, '└' + searchBook.author, log);
      Debug.log(bookSource.bookSourceUrl, '┌获取分类', log);
      try {
        const kinds: string[] | null = analyzeRule.getStringListOf(ruleKind);
        if (kinds !== null) {
          let kindText: string = kinds.join(',');
          if (kindText.length > 1000) {
            kindText = kindText.substring(0, 1000);
          }
          searchBook.kind = kindText;
        }
        Debug.log(bookSource.bookSourceUrl, '└' + (searchBook.kind === null ? '' : searchBook.kind), log);
      } catch (err) {
        Debug.log(bookSource.bookSourceUrl, '└' + BookList.errorText(err), log);
      }
      if (filter !== null && !filter(searchBook.name, searchBook.author, searchBook.kind)) {
        return null;
      }
      Debug.log(bookSource.bookSourceUrl, '┌获取字数', log);
      try {
        searchBook.wordCount = StringUtils.wordCountFormatText(analyzeRule.getStringOf(ruleWordCount));
        Debug.log(bookSource.bookSourceUrl, '└' + searchBook.wordCount, log);
      } catch (err) {
        Debug.log(bookSource.bookSourceUrl, '└' + BookList.errorText(err), log);
      }
      Debug.log(bookSource.bookSourceUrl, '┌获取最新章节', log);
      try {
        searchBook.latestChapterTitle = analyzeRule.getStringOf(ruleLastChapter);
        Debug.log(bookSource.bookSourceUrl, '└' + searchBook.latestChapterTitle, log);
      } catch (err) {
        Debug.log(bookSource.bookSourceUrl, '└' + BookList.errorText(err), log);
      }
      Debug.log(bookSource.bookSourceUrl, '┌获取简介', log);
      try {
        let intro: string = formatHtml(analyzeRule.getStringOf(ruleIntro));
        if (intro.length > 5000) {
          intro = intro.substring(0, 5000);
        }
        searchBook.intro = intro;
        Debug.log(bookSource.bookSourceUrl, '└' + searchBook.intro, log);
      } catch (err) {
        Debug.log(bookSource.bookSourceUrl, '└' + BookList.errorText(err), log);
      }
      Debug.log(bookSource.bookSourceUrl, '┌获取封面链接', log);
      try {
        const cover: string = analyzeRule.getStringOf(ruleCoverUrl);
        if (cover.length > 0) {
          searchBook.coverUrl = getAbsoluteURL(baseUrl, cover);
        }
        Debug.log(bookSource.bookSourceUrl, '└' + (searchBook.coverUrl === null ? '' : searchBook.coverUrl), log);
      } catch (err) {
        Debug.log(bookSource.bookSourceUrl, '└' + BookList.errorText(err), log);
      }
      Debug.log(bookSource.bookSourceUrl, '┌获取详情页链接', log);
      searchBook.bookUrl = analyzeRule.getStringOf(ruleBookUrl, null, true);
      if (searchBook.bookUrl.length === 0) {
        searchBook.bookUrl = baseUrl;
      }
      Debug.log(bookSource.bookSourceUrl, '└' + searchBook.bookUrl, log);
      return searchBook;
    }
    return null;
  }

  /**
   * 上游 checkExploreJson：只在调试会话里校验发现地址规则的 JSON 规范性。
   * TODO(依赖缺失): Debug 会话 + GSONStrict（产品 Debug.hasActiveSession 恒 false，先保留前置早退）。
   */
  private static checkExploreJson(bookSource: BookSource): void {
    if (!Debug.hasActiveSession()) {
      return;
    }
  }

  /** 上游 Book.toSearchBook() 的字段映射（实体方法归属别的写域，这里按上游逐字映射） */
  private static makeSearchBook(book: Book): SearchBook {
    const searchBook: SearchBook = new SearchBook();
    searchBook.bookUrl = book.bookUrl;
    searchBook.origin = book.origin;
    searchBook.originName = book.originName;
    searchBook.originOrder = book.originOrder;
    searchBook.name = book.name;
    searchBook.author = book.author;
    searchBook.kind = book.kind;
    searchBook.coverUrl = book.coverUrl;
    searchBook.intro = book.intro;
    searchBook.wordCount = book.wordCount;
    searchBook.latestChapterTitle = book.latestChapterTitle;
    searchBook.tocUrl = book.tocUrl;
    searchBook.type = book.type;
    searchBook.variable = book.variable;
    searchBook.infoHtml = book.infoHtml;
    searchBook.tocHtml = book.tocHtml;
    return searchBook;
  }

  /**
   * 上游 help/source/BookSourceExtensions.getBookType(source)：按书源 type 位推书籍类型。
   * 与 WebBook 内的同名私有实现同源；help/source 落地后两边合并成一份（避免 BookList -> WebBook 的循环导入）。
   */
  private static bookTypeOf(source: BookSource): number {
    const type: number = source.bookSourceType;
    if (type === 3) {
      return BookType.text | BookType.webFile;
    }
    if (type === 2) {
      return BookType.image;
    }
    if (type === 1) {
      return BookType.audio;
    }
    if (type === 4) {
      return BookType.video;
    }
    return BookType.text;
  }

  /** Kotlin String.matches(regex)：整串匹配；非法正则按「不匹配」处理 */
  private static matchesWhole(text: string, pattern: string): boolean {
    try {
      return new RegExp('^(?:' + pattern + ')$').test(text);
    } catch (err) {
      return false;
    }
  }

  private static errorText(err: Object): string {
    return err instanceof Error ? err.message : String(err);
  }
}
