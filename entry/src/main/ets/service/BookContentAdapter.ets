import { Book } from '../model/Book';
import { BookChapter } from '../model/BookChapter';
import { ReplaceRule } from '../model/ReplaceRule';
import { Logger } from '../common/Logger';
import { BookLike, ChapterLike, ContentProcessor, ContentProcessorOptions, SettingsSnapshot } from './ContentProcessor';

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
 *   - chineseConverterType = 0：不做简繁转换（上游读 ReadBookConfig.chineseConverterType）。
 *   - adaptSpecialStyle = false：不启用 `[newpage]` / `<usehtml>` 特殊排版（上游读阅读设置）。
 *   - replaceEnableDefault = true：书没有单独设置时默认启用净化（上游读 OtherSettings）。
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
 * 按上游 `ContentProcessor.get(book)` 的构造口径装配一章的处理器。
 *
 * 规则读库留在调用方（管线本身同步）：`const rules = await AppServices.replaceRules.queryAll()`。
 * 阅读页与书内搜索都走这个工厂，保证两处正文完全一致。
 *
 * 其余参数对应上游平台边界：鸿蒙没有下载阶段 → removeSameTitleCache 为空集、chapterFileName 无意义；
 * 没有简繁词典 → chineseConverter = null（type 为 0 时本来也不会调用）。
 */
export function createContentProcessor(book: Book, chapter: BookChapter, rules: ReplaceRule[]): ContentProcessor {
  const options: ContentProcessorOptions = {
    book: bookLikeOf(book),
    chapter: chapterLikeOf(chapter),
    settings: SETTINGS,
    titleReplaceRules: filterTitleRules(rules, book),
    contentReplaceRules: filterContentRules(rules, book),
    removeSameTitleCache: new Set<string>(),
    chapterFileName: '',
    defaultParagraphIndent: '　　',
    chineseConverter: null,
    logger: (message: string): void => {
      Logger.warn(message);
    },
  };
  return new ContentProcessor(options);
}
