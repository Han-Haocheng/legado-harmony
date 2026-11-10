import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { Logger } from '../utils/AppLog';
import {
  BookContent,
  BookLike,
  ChapterLike,
  ChineseConverter,
  ContentProcessor,
  ContentProcessorOptions,
  SettingsSnapshot,
} from '../help/book/ContentProcessor';
import { ReaderImagePathResolver, ReaderImageTags } from '../reader/model/ReaderContentBlock';
import { AppModule } from '../di/AppModule';
import { ChineseUtils } from '../utils/ChineseUtils';

/**
 * 鸿蒙端接线层：把 model/Book / model/BookChapter 适配成 ContentProcessor 要的 BookLike / ChapterLike，
 * 并按上游 ReplaceRuleDao 两条 SQL 的口径把规则切成「标题作用域」「正文作用域」。
 *
 * 为什么需要这一层（不放进 ContentProcessor.ets）：
 *   1. 上游 `Book.getUseReplaceRule` / `Book.getReSegment` 是实体方法，批 2 已按上游搬回
 *      data/entities/Book.ets；本层的 BookLikeAdapter 只做委托，不再各写一份。
 *   2. 上游规则由 DAO 过滤（isEnabled + scopeTitle/scopeContent + scope/excludeScope 含书名或书源），
 *      鸿蒙 ReplaceRuleDao 只有 getAll()，过滤必须在调用方做；
 *      阅读页与书内搜索必须用同一份过滤结果，否则两处正文不一致。
 *
 * 设置快照的取值（与上游 ContentProcessor.captureSettings() 对齐）：
 *   - chineseConverterType：读 `AppModule.currentReadConfig.chineseConverterType`，即持久化的全局阅读设置
 *     `ReadBookConfig`（help/config/ReadBookConfig.ets）。注意**不是** `Book.readConfig`（data/entities/Book.ets
 *     的 `ReadConfig`，单本书的阅读配置，没有这个字段）；上游同名取值在
 *     `ReadSettingsGateway.currentSettings.chineseConverterType`，鸿蒙端由 AppModule 内存快照等价承载。
 *   - adaptSpecialStyle：读 `AppModule.currentReadConfig.adaptSpecialStyle`（上游 ReadSettings
 *     的同名字段，缺省 true）。开启时 `[newpage]` / `<usehtml>` 走特殊排版分支。
 *   - replaceEnableDefault = true：书没有单独设置时默认启用净化（上游读 OtherSettings）。
 *
 * 另外本文件承担一处**平台必需的接线**：上游正文文本保留字面 `<img src="...">`，由 Android 渲染侧
 * 解析成 Drawable；鸿蒙渲染侧只能按 EPUB 包内路径取字节，所以 `ImageAwareContentProcessor`
 * 只把能解析的 src 归一成包内路径（标签形态与上游 formatKeepImg 输出相同）。
 * 解析不到时**原样保留标签**——占位/剥标签都是正文内容差异，上游没有这两种口径。
 */

/**
 * 上游 ContentProcessor.captureSettings() 的鸿蒙取值。
 *
 * 每次装配时重新取，不缓存成常量：阅读设置可以在运行期改变（设置面板 / 备份恢复），
 * 管线却是同步构造的，所以取值口必须是「当前值」而不是启动时的值。
 */
function currentSettings(): SettingsSnapshot {
  const snapshot: SettingsSnapshot = {
    chineseConverterType: AppModule.currentReadConfig.chineseConverterType,
    adaptSpecialStyle: AppModule.currentReadConfig.adaptSpecialStyle,
    replaceEnableDefault: true,
  };
  return snapshot;
}

/**
 * ChineseConverter 的唯一实现：等价上游 ContentProcessor 里的
 * `ChineseUtils::t2s` / `ChineseUtils::s2t`（同一入口的两种 type）。
 *
 * type 语义按上游 `chineseConvert` 参数：1 = 繁转简（t2s），其余（2）= 简转繁（s2t）。
 * `convertMapped` 的第三个参数是文本投影记账对象，这里不记账传 null —— 与上游
 * `ContentProcessor` 调用处的口径一致（那里只在编辑/划线场景才传 projection）。
 */
export class ChineseConverterImpl implements ChineseConverter {
  convert(text: string, type: number): string {
    return ChineseUtils.convertMapped(text, type, null);
  }
}

/** 无状态，装配期复用一个实例（词典本身在 utils/ChineseUtils 内部懒加载） */
const CHINESE_CONVERTER: ChineseConverter = new ChineseConverterImpl();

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
    return this.book.getUseReplaceRule(defaultReplaceEnabled);
  }

  getReSegment(): boolean {
    return this.book.getReSegment();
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
 * 正文管线**之后**的平台接线：把能解析的 `<img src>` 归一成 EPUB 包内路径。
 *
 * 为什么用子类而不是改 ContentProcessor：ContentProcessor 与上游逐行等价，是 golden/可达性
 * 门禁的对象；图片路径解析属于鸿蒙渲染层（Android 由 LocalBook.getImage 按书上下文解析，
 * 鸿蒙只能按 zip 包内路径取字节），放在接线层才不会污染内核行为。
 * 为什么不在调用点做：阅读页与书内搜索都必须拿到同一份正文，包在这里才不会漏掉一处。
 *
 * 口径（唯一判定点是 ReaderImageTags.rewrite）：正文里的标签一律保留；解析成功只改写 src，
 * 解析失败原样不动。上一版在这里自创过「失败换占位 / 无 resolver 剥标签」两种正文写法，
 * 与上游 HtmlFormatter.formatKeepImg「正文只保留标签」不一致，已撤掉。
 * 取不到图片的降级在 ReaderView 的图片通道里，属于平台能力边界，不改正文文本。
 */
class ImageAwareContentProcessor extends ContentProcessor {
  private readonly imageResolver: ReaderImagePathResolver;

  constructor(options: ContentProcessorOptions, imageResolver: ReaderImagePathResolver) {
    super(options);
    this.imageResolver = imageResolver;
  }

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
    for (const paragraph of result.contents) {
      contents.push(ReaderImageTags.rewrite(paragraph, this.imageResolver));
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
 * 规则读库留在调用方（管线本身同步）：`const rules = await AppModule.replaceRules.getAll()`。
 * 阅读页与书内搜索都走这个工厂，保证两处正文的阶段与顺序完全一致（唯一可变量是下面的缩进参数）。
 *
 * **只对可读章节调用**：上游 `BookChapter.isVolume` 语义是「卷名，只是目录里的分组标题」，
 * 卷本身不含正文、子章节才可读。阅读页在调用前就把卷判掉（ReaderView.loadChapter），
 * 否则空串会白跑完整条管线、用户还会看到一页空白；书内搜索的章节列表同样先滤掉卷。
 *
 * 其余参数对应上游平台边界：鸿蒙没有下载阶段 → removeSameTitleCache 为空集、chapterFileName 无意义；
 * 简繁转换注入 ChineseConverterImpl（词典见 lib/quick/transfer + utils/ChineseUtils.ets），
 * type 为 0/其它时管线阶段 4 自己跳过，不做无谓调用。
 *
 * 首行缩进走 `paragraphIndent` 参数（上游 `paragraphIndent ?: ReadBookConfig.paragraphIndent` 的同口径）：
 * 缩进是管线阶段 0 拼在每段行首的真实字符，渲染层没有对应通道（ArkUI 的 Text 不吃 text-indent），
 * 只能由调用方把阅读设置传进来。传空串表示不缩进；不传则沿用旧默认值 `DEFAULT_PARAGRAPH_INDENT`
 * （书内搜索 `BookSearchService` 目前不传；它的片段本来就用 `\s+` 归一化空白，缩进差异不会露到界面上）。
 *
 * 图片走 `imageResolver` 参数（可选）：阅读页传解析器的 `resolveImagePath`，把能解析的
 * `<img src>` 归一成 EPUB 包内路径；不传（书内搜索没有图片通道 / TXT 书）时正文原样返回，
 * 标签按上游口径保留（不剥、不换占位）。
 *
 * 返回的是 ImageAwareContentProcessor：内核阶段与 ContentProcessor 完全一致，只在最后做图片 src 归一；
 * `imageResolver === null` 时直接返回内核实例，保证与上游 TextProcessor 完全同一条路径。
 */
export function createContentProcessor(
  book: Book,
  chapter: BookChapter,
  rules: ReplaceRule[],
  paragraphIndent: string | null = null,
  imageResolver: ReaderImagePathResolver | null = null,
): ContentProcessor {
  const options: ContentProcessorOptions = {
    book: bookLikeOf(book),
    chapter: chapterLikeOf(chapter),
    settings: currentSettings(),
    titleReplaceRules: filterTitleRules(rules, book),
    contentReplaceRules: filterContentRules(rules, book),
    removeSameTitleCache: new Set<string>(),
    chapterFileName: '',
    defaultParagraphIndent: paragraphIndent !== null ? paragraphIndent : DEFAULT_PARAGRAPH_INDENT,
    chineseConverter: CHINESE_CONVERTER,
    logger: (message: string): void => {
      Logger.warn(message);
    },
  };
  return imageResolver === null
    ? new ContentProcessor(options)
    : new ImageAwareContentProcessor(options, imageResolver);
}
