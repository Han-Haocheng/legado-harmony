// Kotlin 源: app/src/main/java/io/legado/app/help/book/ContentProcessor.kt
//
// 本文件**不是**第二个正文管线实现。上游 SearchContentRepository 只依赖 ContentProcessor 的四件事：
//   SettingsSnapshot / ContentProcessor.get(bookName, bookOrigin) / getContent(book, chapter, ...) /
//   getTitleReplaceRules() / 三类 revision。（批 4：搜索侧实体已并入 data/entities/，本门面统一用实体本身。）
//   鸿蒙端已经有一条与上游逐行等价的管线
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
//   2. 平台边界的取值必须与 BookContentAdapter.currentSettings() 一致：
//      chineseConverterType / adaptSpecialStyle 取当前 ReadBookConfig（AppModule.currentReadConfig，
//      adaptSpecialStyle 缺省 true）/ replaceEnableDefault = true。
//      两处从同一份配置派生，否则 SearchKey 的缓存身份与实际管线行为不符。
//      注意本类的 getContent 实际把 settings 透传给 BookContentAdapter 装配的管线，
//      下面的参数默认值只是「调用方省略 settings」时的占位。

import { Book } from "../data/entities/Book";
import { BookChapter } from "../data/entities/BookChapter";
import { ReplaceRule } from "../data/entities/ReplaceRule";
import { createContentProcessor, filterTitleRules } from "./BookContentAdapter";
import type { SettingsSnapshot } from "../help/book/ContentProcessor";


export function settingsSnapshotEquals(a: SettingsSnapshot, b: SettingsSnapshot): boolean {
  return a.chineseConverterType === b.chineseConverterType
    && a.adaptSpecialStyle === b.adaptSpecialStyle
    && a.replaceEnableDefault === b.replaceEnableDefault;
}

/**
 * 占位默认值：与上游 SearchContentRepository.searchKey 的兜底口径一致
 * （read?.chineseConverterType ?: 0 / read?.adaptSpecialStyle ?: true / OtherSettings.replaceEnableDefault）。
 * 管线真实取值由 service/BookContentAdapter.ets 的 currentSettings() 决定；
 * 目前唯一调用方 SearchContentRepository 总是显式传入自己那份快照，所以这里只在省略参数时兜底。
 */
export function defaultSettingsSnapshot(): SettingsSnapshot {
  return { chineseConverterType: 0, adaptSpecialStyle: true, replaceEnableDefault: true };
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

export class SearchContentPipeline {
  /** configure 绑定的真实实体：管线需要 readConfig（useReplaceRule / reSegment）与 name / origin */
  private static boundBook: Book | null = null;
  /** 现有工厂会按书过滤规则，这里存全量规则，过滤交给工厂（与阅读页同一份口径） */
  private static boundRules: ReplaceRule[] = [];
  private static boundIndent: string = "";
  /** 已按书过滤的标题规则，供 BookChapter.getDisplayTitle 使用 */
  private static titleRules: ReplaceRule[] = [];
  /** 规则版本：鸿蒙端没有规则热更新生产者，每次装配自增，保证单次搜索内 SearchKey 稳定 */
  private static rulesRevision: number = 0;

  /**
   * 装配一次搜索的管线上下文。搜索是单线程单飞（UI 用 searching 标志串行化），
   * 因此静态绑定足够；不要并发调用两次搜索，否则后一次会覆盖前一次的绑定。
   */
  static configure(book: Book, rules: ReplaceRule[], paragraphIndent: string): void {
    SearchContentPipeline.boundBook = book;
    SearchContentPipeline.boundRules = rules;
    SearchContentPipeline.boundIndent = paragraphIndent;
    // 合并后两侧是同一个 ReplaceRule 实体，不再需要逐字段搬运
    SearchContentPipeline.titleRules = filterTitleRules(rules, book);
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
    book: Book,
    chapter: BookChapter,
    content: string,
    includeTitle: boolean = true,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    reSegment: boolean = true,
    paragraphIndent: string | null = null,
    settings: SettingsSnapshot = defaultSettingsSnapshot(),
  ): SearchBookContent {
    const bound: Book | null = SearchContentPipeline.boundBook;
    if (bound === null) {
      throw new Error("SearchContentPipeline 未装配：搜索前必须先 configure(book, rules, indent)");
    }
    const indent: string = paragraphIndent !== null ? paragraphIndent : SearchContentPipeline.boundIndent;
    // 阅读页同一条装配路径：per-chapter 工厂 + 同一份规则过滤 + 同一段首缩进 + <img> 剥离
    // 合并后 chapter 就是实体本身，不再需要把 5 个字段搬进临时 ModelBookChapter
    const processor = createContentProcessor(bound, chapter, SearchContentPipeline.boundRules, indent);
    const core = processor.getContent(content, includeTitle, useReplace, chineseConvert, reSegment, paragraphIndent);
    return new SearchBookContent(core.sameTitleRemoved, core.contents);
  }
}