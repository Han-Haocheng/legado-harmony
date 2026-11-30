// Kotlin 源: app/src/main/java/io/legado/app/model/webBook/BookInfo.kt（183 行）
//
// 上游是 Kotlin object（单例 + suspend 重载），本端按产品惯例落成 static 方法的类。
//
// 平台差异：
//  1. 构造 AnalyzeRule：上游 AnalyzeRule(book, bookSource) 把 Book 当 RuleDataInterface（变量读写直接落库）；
//     产品 AnalyzeRule 只收 RuleData 类，Book/BookChapter 未实现该接口，所以这里用私有 ruleDataOf(book)
//     把 book.variable 的 JSON 灌进一个只读 RuleData。可证范围：变量读；失效范围：变量写回落库（依赖
//     JS 子系统的位面，尚未移植，见 evalJS 的 TODO）。
//  2. setCoroutineContext：产品 AnalyzeRule 没有协程上下文，取消语义靠调用方的 Promise；不传。
//  3. webFile 分支：上游写 book.downloadUrls（books.downloadUrls 列）并判空。产品 Book 实体尚无该字段，
//     依赖缺失就显式抛错，不伪造成功（TXT/普通书源不受影响）。
//  4. DebugLog.e -> Logger.error（产品 utils/AppLog 的门面），日志文本保持上游中文。
import { Book } from '../../data/entities/Book';
import { BookInfoRule, BookSource } from '../../data/entities/BookSource';
import { NoStackTraceException } from '../../service/localBook/import/Models';
import { AnalyzeRule, RuleData } from '../analyzeRule/AnalyzeRule';
import { Debug } from '../Debug';
import { HtmlFormatter } from '../../utils/HtmlFormatter';
import { BookHelp, stringToInt } from '../../help/book/BookHelp';
import { isWebFile } from '../../help/book/BookExtensions';
import { getAbsoluteURL } from '../../service/source/engine/Utils';
import { wordCountFormat } from '../../service/localBook/Utils';
import { Logger } from '../../utils/AppLog';

/** 获取详情（上游 BookInfo.analyzeBookInfo 的两个重载：公开入口 + 已建好 AnalyzeRule 的内部入口） */
export class BookInfo {
  /**
   * 上游 suspend fun analyzeBookInfo(bookSource, book, baseUrl, redirectUrl, body, canReName)
   * body 为空即抛 NoStackTraceException（上游 R.string.error_get_web_content + url）。
   */
  static async analyzeBookInfo(bookSource: BookSource, book: Book, baseUrl: string, redirectUrl: string,
    body: string | null, canReName: boolean): Promise<void> {
    if (body === null) {
      throw new NoStackTraceException('获取正文失败:' + baseUrl);
    }
    Debug.log(bookSource.bookSourceUrl, '≡获取成功:' + baseUrl);
    Debug.log(bookSource.bookSourceUrl, body, true, false, true, 20);
    const analyzeRule: AnalyzeRule = new AnalyzeRule(ruleDataOf(book.variable));
    analyzeRule.setContent(body).setBaseUrl(baseUrl);
    analyzeRule.setRedirectUrl(redirectUrl);
    BookInfo.analyzeBookInfoOf(book, body, analyzeRule, bookSource, baseUrl, redirectUrl, canReName);
  }

  /** 上游 suspend fun analyzeBookInfo(book, body, analyzeRule, bookSource, baseUrl, redirectUrl, canReName)——公开给 BookList 复用 */
  static analyzeBookInfoOf(book: Book, body: string, analyzeRule: AnalyzeRule, bookSource: BookSource,
    baseUrl: string, redirectUrl: string, canReName: boolean): void {
    const infoRule: BookInfoRule = bookSource.getBookInfoRule();
    const init: string | null = infoRule.init;
    if (init !== null && init.trim().length > 0) {
      Debug.log(bookSource.bookSourceUrl, '≡执行详情页初始化规则');
      const initContent: Object | null = analyzeRule.getElement(init);
      if (initContent !== null) {
        analyzeRule.setContent(initContent);
      }
    }
    const canReNameFlag: boolean = canReName && infoRule.canReName !== null &&
      infoRule.canReName.trim().length > 0;

    Debug.log(bookSource.bookSourceUrl, '┌获取书名');
    const name: string = BookHelp.formatBookName(analyzeRule.getString(infoRule.name));
    if (name.length > 0 && (canReNameFlag || book.name.length === 0)) {
      book.name = name;
    }
    Debug.log(bookSource.bookSourceUrl, '└' + name);

    Debug.log(bookSource.bookSourceUrl, '┌获取作者');
    const author: string = BookHelp.formatBookAuthor(analyzeRule.getString(infoRule.author));
    if (author.length > 0 && (canReNameFlag || book.author.length === 0)) {
      book.author = author;
    }
    Debug.log(bookSource.bookSourceUrl, '└' + author);

    Debug.log(bookSource.bookSourceUrl, '┌获取分类');
    try {
      const kinds: string[] | null = analyzeRule.getStringList(infoRule.kind);
      if (kinds !== null) {
        let kindText: string = kinds.join(',');
        if (kindText.length > 1000) {
          kindText = kindText.substring(0, 1000);
        }
        if (kindText.length > 0) {
          book.kind = kindText;
        }
        Debug.log(bookSource.bookSourceUrl, '└' + kindText);
      } else {
        Debug.log(bookSource.bookSourceUrl, '└');
      }
    } catch (err) {
      Debug.log(bookSource.bookSourceUrl, '└' + BookInfo.errorText(err));
      Logger.error('获取分类出错: ' + BookInfo.errorText(err));
    }

    Debug.log(bookSource.bookSourceUrl, '┌获取字数');
    try {
      const wordCountText: string = wordCountFormatText(analyzeRule.getString(infoRule.wordCount));
      if (wordCountText.length > 0) {
        book.wordCount = wordCountText;
      }
      Debug.log(bookSource.bookSourceUrl, '└' + wordCountText);
    } catch (err) {
      Debug.log(bookSource.bookSourceUrl, '└' + BookInfo.errorText(err));
      Logger.error('获取字数出错: ' + BookInfo.errorText(err));
    }

    Debug.log(bookSource.bookSourceUrl, '┌获取最新章节');
    try {
      const lastChapter: string = analyzeRule.getString(infoRule.lastChapter);
      if (lastChapter.length > 0) {
        book.latestChapterTitle = lastChapter;
      }
      Debug.log(bookSource.bookSourceUrl, '└' + lastChapter);
    } catch (err) {
      Debug.log(bookSource.bookSourceUrl, '└' + BookInfo.errorText(err));
      Logger.error('获取最新章节出错: ' + BookInfo.errorText(err));
    }

    Debug.log(bookSource.bookSourceUrl, '┌获取简介');
    try {
      // 渲染指令前缀（<usehtml>/<md>/<useweb>）的简介必须原样保留：
      // 否则 <button>@onclick 等书源交互标记会被清理掉；上游 BookInfoActivity 同此处理。
      const intro: string = analyzeRule.getString(infoRule.intro);
      const introTrim: string = intro.trimStart();
      if (introTrim.startsWith('<usehtml>') || introTrim.startsWith('<md>') ||
        introTrim.startsWith('<useweb>')) {
        book.intro = introTrim;
        Debug.log(bookSource.bookSourceUrl, '└' + introTrim);
      } else {
        let formatted: string = HtmlFormatter.format(introTrim);
        if (formatted.length > 5000) {
          formatted = formatted.substring(0, 5000);
        }
        if (formatted.length > 0) {
          book.intro = formatted;
        }
        Debug.log(bookSource.bookSourceUrl, '└' + formatted);
      }
    } catch (err) {
      Debug.log(bookSource.bookSourceUrl, '└' + BookInfo.errorText(err));
      Logger.error('获取简介出错: ' + BookInfo.errorText(err));
    }

    Debug.log(bookSource.bookSourceUrl, '┌获取封面链接');
    try {
      const cover: string = analyzeRule.getString(infoRule.coverUrl);
      if (cover.length > 0) {
        book.coverUrl = getAbsoluteURL(redirectUrl, cover);
      }
      Debug.log(bookSource.bookSourceUrl, '└' + cover);
    } catch (err) {
      Debug.log(bookSource.bookSourceUrl, '└' + BookInfo.errorText(err));
      Logger.error('获取封面出错: ' + BookInfo.errorText(err));
    }

    if (!isWebFile(book)) {
      Debug.log(bookSource.bookSourceUrl, '┌获取目录链接');
      book.tocUrl = analyzeRule.getString(infoRule.tocUrl, null, true);
      if (book.tocUrl.length === 0) {
        book.tocUrl = baseUrl;
      }
      if (book.tocUrl === baseUrl) {
        book.tocHtml = body;
      }
      Debug.log(bookSource.bookSourceUrl, '└' + book.tocUrl);
    } else {
      // TODO(依赖缺失): Book.downloadUrls（上游 books.downloadUrls 列）—— 本端实体没有该字段，
      // 整段「获取文件下载链接 + 判空抛错」无法逐字落地。webFile（音频/视频）书源在补字段前不解析详情页。
      throw new NoStackTraceException('BookInfo: Book.downloadUrls 尚未移植（webFile 详情页解析不可用）');
    }
  }

  /** 上游 StringUtils.isNumeric：要求全为 ASCII 数字且非空 */
  private static isNumericText(text: string): boolean {
    if (text.length === 0) {
      return false;
    }
    for (let i: number = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      if (code < 0x30 || code > 0x39) {
        return false;
      }
    }
    return true;
  }

  private static errorText(err: Object): string {
    return err instanceof Error ? err.message : String(err);
  }
}

/**
 * 上游 AnalyzeRule(book, bookSource) 的只读替身：把 variable 的 JSON 灌进 RuleData。
 * 失效范围：put 不写回实体/数据库（上游 Book/BookChapter 实现 RuleDataInterface 会落库）。
 * 供 BookInfo / BookList / WebBook 共用（同一份语义，避免每个解析类各写一遍）。
 */
export function ruleDataOf(variable: string | null): RuleData {
  const ruleData: RuleData = new RuleData();
  const json: string | null = variable;
    if (json === null || json.length === 0) {
      return ruleData;
    }
    try {
      const parsed: Record<string, string> = JSON.parse(json) as Record<string, string>;
      const keys: string[] = Object.keys(parsed);
      for (const key of keys) {
        const value: string = parsed[key];
        if (typeof value === 'string') {
          ruleData.variableMap.set(key, value);
        }
      }
    } catch (err) {
      // 上游 GSON 解析失败同样得到空 map
    }
    return ruleData;
  }

  /** 上游 StringUtils.wordCountFormat(wc: String?)：null -> ""；纯数字按字数格式化；其它原样返回 */
  private static wordCountFormatText(wc: string | null): string {
    if (wc === null) {
      return '';
    }
    if (BookInfo.isNumeric(wc)) {
      return wordCountFormat(stringToInt(wc));
    }
    return wc;
  }

  /** 上游 StringUtils.isNumeric：要求全为 ASCII 数字且非空 */
  private static isNumeric(text: string): boolean {
    if (text.length === 0) {
      return false;
    }
    for (let i: number = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      if (code < 0x30 || code > 0x39) {
        return false;
      }
    }
    return true;
  }

  private static errorText(err: Object): string {
    return err instanceof Error ? err.message : String(err);
  }
}
