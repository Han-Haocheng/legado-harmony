import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { ReplaceRule } from '../model/ReplaceRule';
import { Logger } from '../common/Logger';
import {
  BookContent,
  BookLike,
  ChapterLike,
  ContentProcessor,
  ContentProcessorOptions,
  SettingsSnapshot,
} from './ContentProcessor';

/**
 * 鸿蒙端接线层：把 model/Book / model/BookChapter 适配成 ContentProcessor 要的 BookLike / ChapterLike，
 * 并按上游 ReplaceRuleDao 两条 SQL 的口径把规则切成「标题作用域」「正文作用域」。
 *
 * 为什么需要这一层（不放进 ContentProcessor.ets）：
 *   1. 上游 `Book.getUseReplaceRule` / `Book.getReSegment` 是实体方法，鸿蒙 Book 目前只有
 *      readConfig.useReplaceRule / readConfig.reSegment 字段，实体本身不在本次改动范围内；
 *      这里按上游实现逐行转写，避免在两个调用点各写一份而漂移。
 *   2. 上游规则由 DAO 过滤（isEnabled + scopeTitle/scopeContent + scope/excludeScope 含书名或书源），
 *      鸿蒙 ReplaceRuleRepository 只有 queryAll()，过滤必须在调用方做；
 *      阅读页与书内搜索必须用同一份过滤结果，否则两处正文不一致。
 *
 * 已知取舍（现状无对应设置项，先按「关闭」接线）：
 *   - chineseConverterType = 0：不做简繁转换（上游 ContentProcessor.captureSettings() 读的是
 *     `ReadSettingsGateway.currentSettings.chineseConverterType`，即 ReadSettings，不是旧的 ReadBookConfig）。
 *   - adaptSpecialStyle = false：不启用 `[newpage]` / `<usehtml>` 特殊排版（上游读阅读设置）。
 *   - replaceEnableDefault = true：书没有单独设置时默认启用净化（上游读 OtherSettings）。
 *
 * 另外本文件承担一处**有意偏离上游文本层**的修正（不是移植遗漏）：`stripLiteralImageTags`
 * 把正文里的字面 `<img ...>` 剥成空串 —— 鸿蒙端暂无图片渲染通道，留着标签就是用户可见缺陷。
 * 将来补图片渲染时应正经解析成占位元素/图片节点，并删除那段剥离，见其函数注释。
 */

/** 上游 ContentProcessor.captureSettings() 的鸿蒙取值 */
const SETTINGS: SettingsSnapshot = {
  chineseConverterType: 0,
  adaptSpecialStyle: false,
  replaceEnableDefault: true,
};

/** 上游 Book.getUseReplaceRule：readConfig.useReplaceRule 优先，图片类 / 本地 epub 默认关闭净化 */
export function bookUseReplaceRule(book: Book, defaultReplaceEnabled: boolean): boolean {
  const useReplaceRule: boolean | null = book.readConfig === null ? null : book.readConfig.useReplaceRule;
  if (useReplaceRule !== null) {
    return useReplaceRule;
  }
  //图片类书源 epub本地 默认关闭净化
  if (Book.isImage(book) || Book.isEpub(book)) {
    return false;
  }
  return defaultReplaceEnabled;
}

/** 上游 Book.getReSegment：readConfig 为空等同于关闭 */
export function bookReSegment(book: Book): boolean {
  return book.readConfig !== null && book.readConfig.reSegment === true;
}

/**
 * 上游 BookLike 适配。ArkTS 的 arkts-no-untyped-obj-literals 不允许用对象字面量实现带方法的接口，
 * 所以这里用显式类把两个方法挂上去。
 */
class BookLikeAdapter implements BookLike {
  name: string;
  /** 持有原实体：管线在阶段 2/3 里按需读 readConfig，不能只拷快照 */
  private book: Book;

  constructor(book: Book) {
    this.book = book;
    this.name = book.name;
  }

  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean {
    return bookUseReplaceRule(this.book, defaultReplaceEnabled);
  }

  getReSegment(): boolean {
    return bookReSegment(this.book);
  }
}

/** 把 Book 包成管线要的 BookLike */
export function bookLikeOf(book: Book): BookLike {
  return new BookLikeAdapter(book);
}

/** 上游 ChapterLike 适配：getContent 只用到 title / index */
export function chapterLikeOf(chapter: BookChapter): ChapterLike {
  const chapterLike: ChapterLike = {
    title: chapter.title,
    index: chapter.index,
  };
  return chapterLike;
}

/**
 * 上游 SQL：`scope LIKE '%' || :name || '%' or scope LIKE '%' || :origin || '%' or scope is null or scope = ''`
 * 空 scope 视为全局规则。
 */
function scopeMatches(scope: string | null, book: Book): boolean {
  if (scope === null || scope.length === 0) {
    return true;
  }
  return scope.indexOf(book.name) >= 0 || scope.indexOf(book.origin) >= 0;
}

/** 上游 SQL：`excludeScope is null or (excludeScope not LIKE name and excludeScope not LIKE origin)` */
function notExcluded(excludeScope: string | null, book: Book): boolean {
  if (excludeScope === null) {
    return true;
  }
  return excludeScope.indexOf(book.name) < 0 && excludeScope.indexOf(book.origin) < 0;
}

/**
 * 上游 findEnabledByTitleScope(bookName, bookOrigin)：isEnabled + scopeTitle + scope/excludeScope 过滤。
 * sortOrder 升序由 queryAll() 保证，管线按数组顺序逐条应用，不再重排。
 */
export function filterTitleRules(rules: ReplaceRule[], book: Book): ReplaceRule[] {
  const out: ReplaceRule[] = [];
  for (const rule of rules) {
    if (!rule.isEnabled || !rule.scopeTitle) {
      continue;
    }
    if (!scopeMatches(rule.scope, book) || !notExcluded(rule.excludeScope, book)) {
      continue;
    }
    out.push(rule);
  }
  return out;
}

/** 上游 findEnabledByContentScope(bookName, bookOrigin)，口径同上但取 scopeContent */
export function filterContentRules(rules: ReplaceRule[], book: Book): ReplaceRule[] {
  const out: ReplaceRule[] = [];
  for (const rule of rules) {
    if (!rule.isEnabled || !rule.scopeContent) {
      continue;
    }
    if (!scopeMatches(rule.scope, book) || !notExcluded(rule.excludeScope, book)) {
      continue;
    }
    out.push(rule);
  }
  return out;
}

/**
 * 字面 `<img ...>` 标签，含 `<img ...>`（HTML 语法，无闭合）与 `<img ... />`（XHTML 自闭合）
 * 以及畸形的 `</img>`。属性值里的 `>` 不能当成标签结束（`alt="a > b"` 在真实 EPUB 里很常见），
 * 所以按 MixedContentSegments.LEGACY_TAG（= 上游 AppPattern.htmlTagRegex）同一构造先吞引号段。
 *   - `\b` 让 `<image>` / `<imgx>` 不被误伤；
 *   - `<` 与 `img` 之间**不**允许空白：上游 LocalBookSemanticHtml.plainText 会先把源码里的
 *     `&lt;img` 改写成 `&lt; img`，解码后是作者本来就要显示的正文 `< img>`（语料
 *     synth/s14_entities.xhtml 就有），剥掉它等于改正文。
 */
const IMG_TAG_REGEX: RegExp = /<\/?img\b(?:(?:"[^"]*")|(?:'[^']*')|[^'">])*>/gi;

/** 剥完标签后留下的空行：连续 3 个以上换行压成 2 个 */
const BLANK_LINES_REGEX: RegExp = /\n{3,}/g;

/**
 * 剥掉正文里的字面 `<img ...>` 标签（替换为空串），并折叠它留下的空行。
 *
 * **这是有意偏离上游文本层，不是移植遗漏。**
 *   上游正文链 `LocalBookSemanticHtml.plainText` 刻意保留 `<img src="...">`（formatKeepImg 口径），
 *   Android 侧有富文本/图片通道把它消化成真正的图片，用户看不到标签。鸿蒙阅读器目前只有纯文本
 *   通道，标签会原样显示给用户：EPUB 封面页（Project Gutenberg 的 wrap0000.html，正文只有一张
 *   封面图）在阅读页就是一行 `<img src="xxx_cover.jpg">`。保留原始标签对用户是可见缺陷，
 *   因此这里把它替换为空串。
 *
 * 将来做图片渲染时**不要**沿用这份剥离：应在管线里把图片正经解析成占位元素/图片节点
 *   （上游图片通道 + LocalBookSemanticHtml 的 projection 那一层的位置），届时删除本函数。
 *
 * 折叠那一半的适用范围：paragraphs() 产出的每段本身是单行，按段调用时连续换行只可能来自
 *   自带换行的富文本段（`<usehtml>`，当前 adaptSpecialStyle=false 还用不到）。留着是为了让函数
 *   对「整段多行文本」也成立，并挡住标签被换成空串后剩下的空行。
 */
export function stripLiteralImageTags(text: string): string {
  const withoutImages: string = text.replace(IMG_TAG_REGEX, "");
  if (withoutImages === text) {
    return text;
  }
  return withoutImages.replace(BLANK_LINES_REGEX, "\n\n");
}

/**
 * 在内核管线**之后**加一道「用户可见性」修正：剥掉字面 `<img ...>`，别的阶段一律不改。
 *
 * 为什么用子类而不是改 ContentProcessor：ContentProcessor 与上游逐行等价，是 golden/可达性
 * 门禁的对象；这次偏离只属于鸿蒙的渲染能力缺口，放在接线层才不会污染内核行为。
 * 为什么不在调用点做：阅读页与书内搜索都必须拿到同一份正文，包在这里才不会漏掉一处。
 */
class ImageTagFreeContentProcessor extends ContentProcessor {
  getContent(
    content: string,
    includeTitle: boolean = true,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    reSegment: boolean = true,
    paragraphIndent: string | null = null,
  ): BookContent {
    const result: BookContent = super.getContent(
      content,
      includeTitle,
      useReplace,
      chineseConvert,
      reSegment,
      paragraphIndent,
    );
    const contents: string[] = [];
    let changed: boolean = false;
    for (const paragraph of result.contents) {
      const stripped: string = stripLiteralImageTags(paragraph);
      if (stripped === paragraph) {
        contents.push(paragraph);
        continue;
      }
      changed = true;
      // 整段只有图片（典型：EPUB 封面页）剥完只剩缩进，再留一段就是阅读页里一行看不见的空行。
      // paragraphs() 自己从不产出空段，所以这里丢掉的必定是「剥完才变空」的段。
      if (stripped.trim().length === 0) {
        continue;
      }
      contents.push(stripped);
    }
    if (!changed) {
      return result;
    }
    return {
      sameTitleRemoved: result.sameTitleRemoved,
      contents: contents,
      effectiveReplaceRules: result.effectiveReplaceRules,
    };
  }
}

/**
 * 缺省首行缩进：上游 ReadBookConfig.ParagraphIndent 的默认值（两个全角空格）。
 * 调用方不传 paragraphIndent 时用它，行为与参数化之前一致。
 */
const DEFAULT_PARAGRAPH_INDENT: string = '　　';

/**
 * 按上游 `ContentProcessor.get(book)` 的构造口径装配一章的处理器。
 *
 * 规则读库留在调用方（管线本身同步）：`const rules = await AppServices.replaceRules.queryAll()`。
 * 阅读页与书内搜索都走这个工厂，保证两处正文的阶段与顺序完全一致（唯一可变量是下面的缩进参数）。
 *
 * 其余参数对应上游平台边界：鸿蒙没有下载阶段 → removeSameTitleCache 为空集、chapterFileName 无意义；
 * 没有简繁词典 → chineseConverter = null（type 为 0 时本来也不会调用）。
 *
 * 首行缩进走 `paragraphIndent` 参数（上游 `paragraphIndent ?: ReadBookConfig.paragraphIndent` 的同口径）：
 * 缩进是管线阶段 0 拼在每段行首的真实字符，渲染层没有对应通道（ArkUI 的 Text 不吃 text-indent），
 * 只能由调用方把阅读设置传进来。传空串表示不缩进；不传则沿用旧默认值 `DEFAULT_PARAGRAPH_INDENT`
 * （书内搜索 `BookSearchService` 目前不传；它的片段本来就用 `\s+` 归一化空白，缩进差异不会露到界面上）。
 *
 * 返回的是 ImageTagFreeContentProcessor：内核阶段与 ContentProcessor 完全一致，只在最后剥掉
 * 鸿蒙渲染不了的 `<img ...>`（见 stripLiteralImageTags 的说明）。
 */
export function createContentProcessor(
  book: Book,
  chapter: BookChapter,
  rules: ReplaceRule[],
  paragraphIndent: string | null = null,
): ContentProcessor {
  const options: ContentProcessorOptions = {
    book: bookLikeOf(book),
    chapter: chapterLikeOf(chapter),
    settings: SETTINGS,
    titleReplaceRules: filterTitleRules(rules, book),
    contentReplaceRules: filterContentRules(rules, book),
    removeSameTitleCache: new Set<string>(),
    chapterFileName: '',
    defaultParagraphIndent: paragraphIndent !== null ? paragraphIndent : DEFAULT_PARAGRAPH_INDENT,
    chineseConverter: null,
    logger: (message: string): void => {
      Logger.warn(message);
    },
  };
  return new ImageTagFreeContentProcessor(options);
}
