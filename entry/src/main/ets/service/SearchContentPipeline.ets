// Kotlin 源: app/src/main/java/io/legado/app/help/book/ContentProcessor.kt
//
// 本文件**不是**第二个正文管线实现。上游 SearchContentRepository 只依赖 ContentProcessor 的四件事：
//   SettingsSnapshot / ContentProcessor.get(bookName, bookOrigin) / getContent(book, chapter, ...) /
//   getTitleReplaceRules() / 三类 revision。鸿蒙端已经有一条与上游逐行等价的管线
//   （help/book/ContentProcessor.ets）和它的 per-chapter 装配工厂（service/BookContentAdapter.ets，
//   额外剥掉渲染不了的 <img>）。这里只把那两个"per-chapter"接口包装成上游的"per-book"形状，
//   管线阶段、规则过滤、缩进、<img> 剥离全部复用现有实现，不复制任何一行正文逻辑。
//
// 命名（批 1 冲突收敛）：本类是**自创的 per-book 门面**，上游没有同名类；为不与逐行等价的
// help/book/ContentProcessor.ets 撞名，类名改为 SearchContentPipeline，返回类型改为
// SearchBookContent（上游 BookContent 的语义由 help/book/ContentProcessor.ets 的接口承载）。
//
// 为什么必须复用现有管线而不是用 .refs/search-case 里的替身：
//   搜索片段（resultText）的命中下标要和阅读页正文对齐。阅读页走的是
//   createContentProcessor(book, chapter, rules, config.paragraphIndent).getContent(raw, false)，
//   搜索若走另一套分段/净化，同一条命中的 queryIndexInChapter 就会落到另一个词上。
//
// 装配约定（由 service/BookSearchService.ets 保证）：
//   1. 每次搜索前 configure(book, rules, paragraphIndent)，搜索结束 reset()；
//   2. 平台边界的取值必须与 BookContentAdapter.SETTINGS 一致：
//      chineseConverterType = 0 / adaptSpecialStyle = false / replaceEnableDefault = true。
//      接入阅读设置时两处必须一起改，否则 SearchKey 的缓存身份与实际管线行为不符。

import { Book as ModelBook } from "../data/entities/Book";
import { BookChapter as ModelBookChapter } from "../data/entities/BookChapter";
import { ReplaceRule as ModelReplaceRule } from "../data/entities/ReplaceRule";
import { createContentProcessor, filterTitleRules } from "./BookContentAdapter";
import { Book as SearchBook } from "./search/data/entities/Book";
import { BookChapter as SearchBookChapter } from "./search/data/entities/BookChapter";
import { ReplaceRule } from "./search/data/entities/ReplaceRule";
import type { SettingsSnapshot } from "../help/book/ContentProcessor";


export function settingsSnapshotEquals(a: SettingsSnapshot, b: SettingsSnapshot): boolean {
  return a.chineseConverterType === b.chineseConverterType
    && a.adaptSpecialStyle === b.adaptSpecialStyle
    && a.replaceEnableDefault === b.replaceEnableDefault;
}

/** 默认值与 BookContentAdapter.SETTINGS 一致（不是上游 SettingsSnapshot 的默认构造：那边 adaptSpecialStyle 为 true） */
export function defaultSettingsSnapshot(): SettingsSnapshot {
  return { chineseConverterType: 0, adaptSpecialStyle: false, replaceEnableDefault: true };
}

/** 现有管线 BookContent 的本端包装（去掉 presentation）；textList = help/book/ContentProcessor.ets 的 BookContent.contents */
export class SearchBookContent {
  readonly sameTitleRemoved: boolean;
  readonly textList: string[];

  constructor(sameTitleRemoved: boolean, textList: string[]) {
    this.sameTitleRemoved = sameTitleRemoved;
    this.textList = textList;
  }
}

/** 现有管线的 ReplaceRule -> 转写仓储的 ReplaceRule（BookChapter.getDisplayTitle 用它净化标题） */
function toSearchRule(rule: ModelReplaceRule): ReplaceRule {
  return new ReplaceRule(
    rule.name,
    rule.pattern,
    rule.replacement,
    rule.isRegex,
    rule.isEnabled,
    rule.order,
  );
}

export class SearchContentPipeline {
  /** configure 绑定的真实实体：管线需要 readConfig（useReplaceRule / reSegment）与 name / origin */
  private static boundBook: ModelBook | null = null;
  /** 现有工厂会按书过滤规则，这里存全量规则，过滤交给工厂（与阅读页同一份口径） */
  private static boundRules: ModelReplaceRule[] = [];
  private static boundIndent: string = "";
  /** 已按书过滤的标题规则，供 BookChapter.getDisplayTitle 使用 */
  private static titleRules: ReplaceRule[] = [];
  /** 规则版本：鸿蒙端没有规则热更新生产者，每次装配自增，保证单次搜索内 SearchKey 稳定 */
  private static rulesRevision: number = 0;

  /**
   * 装配一次搜索的管线上下文。搜索是单线程单飞（UI 用 searching 标志串行化），
   * 因此静态绑定足够；不要并发调用两次搜索，否则后一次会覆盖前一次的绑定。
   */
  static configure(book: ModelBook, rules: ModelReplaceRule[], paragraphIndent: string): void {
    SearchContentPipeline.boundBook = book;
    SearchContentPipeline.boundRules = rules;
    SearchContentPipeline.boundIndent = paragraphIndent;
    SearchContentPipeline.titleRules = filterTitleRules(rules, book).map(
      (rule: ModelReplaceRule): ReplaceRule => toSearchRule(rule));
    SearchContentPipeline.rulesRevision += 1;
  }

  /** 搜索结束后解绑，避免旧书的规则/缩进留在静态字段里 */
  static reset(): void {
    SearchContentPipeline.boundBook = null;
    SearchContentPipeline.boundRules = [];
    SearchContentPipeline.boundIndent = "";
    SearchContentPipeline.titleRules = [];
  }

  /** 上游 ContentProcessor.get(bookName, bookOrigin)：实例本身不持有状态，状态在静态绑定里 */
  static get(bookName: string, bookOrigin: string): SearchContentPipeline {
    return new SearchContentPipeline();
  }

  static getRulesRevision(): number {
    return SearchContentPipeline.rulesRevision;
  }

  /**
   * 上游 ContentProcessor.chapterRevision / semanticRevision：鸿蒙端还没有语义正文/分段重排的
   * 生产者（ReaderChapterSourceParser 那一层未移植），版本恒为 0，ensureConsistent 的比较恒等，
   * 不会误报 SearchContentChangedException。接入语义正文时在这里接真实版本号。
   */
  static chapterRevision(bookUrl: string, chapterIndex: number): number {
    return 0;
  }

  static semanticRevision(bookUrl: string): number {
    return 0;
  }

  /** 上游 getTitleReplaceRules()：已按书过滤、已排序的标题作用域规则 */
  getTitleReplaceRules(): ReplaceRule[] {
    return SearchContentPipeline.titleRules;
  }

  /**
   * 上游 ContentProcessor.getContent(book, chapter, content, includeTitle, useReplace, ...)。
   *
   * book 参数只为对齐上游签名：真实实体在 configure 时绑定（搜索期间同一本书，逐章不必重建）。
   * chapter 逐章不同，按 title / index 合成管线的 ChapterLike（管线只读这两个字段）。
   */
  getContent(
    book: SearchBook,
    chapter: SearchBookChapter,
    content: string,
    includeTitle: boolean = true,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    reSegment: boolean = true,
    paragraphIndent: string | null = null,
    settings: SettingsSnapshot = defaultSettingsSnapshot(),
  ): SearchBookContent {
    const bound: ModelBook | null = SearchContentPipeline.boundBook;
    if (bound === null) {
      throw new Error("SearchContentPipeline 未装配：搜索前必须先 configure(book, rules, indent)");
    }
    const chapterLike: ModelBookChapter = new ModelBookChapter();
    chapterLike.url = chapter.url;
    chapterLike.title = chapter.title;
    chapterLike.isVolume = chapter.isVolume;
    chapterLike.bookUrl = chapter.bookUrl;
    chapterLike.index = chapter.index;
    const indent: string = paragraphIndent !== null ? paragraphIndent : SearchContentPipeline.boundIndent;
    // 阅读页同一条装配路径：per-chapter 工厂 + 同一份规则过滤 + 同一段首缩进 + <img> 剥离
    const processor = createContentProcessor(bound, chapterLike, SearchContentPipeline.boundRules, indent);
    const core = processor.getContent(content, includeTitle, useReplace, chineseConvert, reSegment, paragraphIndent);
    return new SearchBookContent(core.sameTitleRemoved, core.contents);
  }
}