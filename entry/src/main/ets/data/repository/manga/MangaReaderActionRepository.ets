import { common } from '@kit.AbilityKit';
import { Book, ReadConfig } from '../../entities/Book';
import { ReplaceRule } from '../../entities/ReplaceRule';
import { BookChapter } from '../../entities/BookChapter';
import { BookSource } from '../../entities/BookSource';
import { BookType } from '../../../constant/BookType';
import { BookDao } from '../../dao/BookDao';
import { BookChapterDao } from '../../dao/BookChapterDao';
import { BookSourceDao } from '../../dao/BookSourceDao';
import { OtherSettingsGateway } from '../../../domain/gateway/OtherSettingsGateway';
import { ReadSettingsGateway } from '../../../domain/gateway/ReadSettingsGateway';
import { BookMigrationSupportPort } from '../../../domain/usecase/BookMigration';
import { removeType } from '../../../domain/usecase/ResolveBookshelfConflictUseCase';
import { isLocal } from '../../../help/book/BookExtensions';
import { WebBook } from '../../../model/webBook/WebBook';
import { NoStackTraceException } from '../../../service/localBook/import/Models';
import { isNotBlank } from '../../../utils/RegexDeadlineSequence';
import { AppEventBus, SourceChangedEvent } from '../../../utils/AppEventBus';

/**
 * MangaReaderActionRepository —— 上游 data/repository/manga/MangaReaderActionRepository.kt（260 行）逐项复刻。
 *
 * 它是 MangaReaderDataRepository 的动作侧对偶：数据仓库管连续阅读会话（openBook/loadChapter/进度），
 * 本类管一次性动作（加书架/换源/改阅读配置/存图/付费重取目录）。上游两者共用同一套 DAO 与设置网关，
 * 本端也照此装配（构造口径同 data/repository/manga/MangaReaderDataRepository.ets）。
 *
 * 成员顺序与上游一致（含两个文件级类型）：
 *   MangaReaderActionPaymentResult(+OpenUrl/Refreshed) -> MangaSourceCustomButtonPayload -> 构造 ->
 *   getBook / refreshSource / getSourceCustomButtonPayload / disableSource / changeSource /
 *   removeTemporaryBook / addCurrentBookToShelf / addToShelf / persistOnShelf / updateReadConfig /
 *   invalidateChapter / saveImage / prepareImageFile / saveImages / setBookCover / loadBitmap /
 *   combineHorizontally / payCurrentChapter
 *
 * ## 形态差异（不是语义差异）
 *
 * | 项 | 上游 | 本端 | 理由 |
 * |---|---|---|---|
 * | 构造第 1 参 | application: Application | context: common.UIAbilityContext | 只用到 cacheDir（manga-actions 目录） |
 * | 构造第 2 参 | database: AppDatabase | bookDao / bookSourceDao / bookChapterDao 三件 | data/AppDatabase.ets 只有静态 store 句柄、没有 bookDao 属性（同 MangaReaderDataRepository 的既有做法） |
 * | 构造第 3 参 | imageLoader: ImageLoader（coil3） | 无对应参数 | 鸿蒙侧没有 coil；图像通道整体是缺口（TODO 1-4），不造空替身 |
 * | 构造末参 | 无 | migrationSupport: BookMigrationSupportPort | 上游 Book.migrateTo 内部直接调 ContentProcessor.get / BookHelp.getDurChapter；本端收成 domain/usecase/BookMigration.ets 已声明的同名端口（复用现成的，不另造） |
 * | sealed interface + data object | MangaReaderActionPaymentResult | abstract class + kind 常量 + 两个子类 | 同 domain/model/manga/MangaReaderSessionModels.ets 的判别联合写法 |
 * | require(urls.isNotEmpty()) | IllegalArgumentException | NoStackTraceException（消息写明 urls 不能为空） | 本仓域内错误统一用它；异常类型属「内部实现允许不同」 |
 * | 返回 java.io.File | prepareImageFile | 返回 string（文件路径） | ArkTS 没有 java.io.File；语义仍是「缓存目录里的 jpg 路径」 |
 * | Int / Long | 秒/毫秒 | number | 同全仓约定 |
 *
 * ## 判类表（数据面 1:1 / 像素通道）
 *
 * | 成员 | 判类 | 说明 |
 * |---|---|---|
 * | getBook / refreshSource / getSourceCustomButtonPayload / disableSource / removeTemporaryBook | 数据面·真实现 | 纯 DAO 读写 |
 * | addCurrentBookToShelf / addToShelf / persistOnShelf | 数据面·真实现 | 清 notShelf 位 -> order=minOrder-1 -> insert 书 + 目录 |
 * | changeSource | 数据面·真实现 | migrateTo（纯字段拷贝）+ 清 updateError -> 删旧书 -> 插新书 -> 插目录 |
 * | updateReadConfig | 数据面·真实现 | readConfig 缺省补 new ReadConfig()，apply(update) 后落库 |
 * | invalidateChapter / payCurrentChapter | 数据面·真实现 + 显式缺口 | 取书/章/源、payAction 空判定、三支分类与落库都是真代码；BookHelp.delContent 与 AnalyzeRule.evalJS 是缺口（TODO 5/6），抛错并指名 |
 * | saveImage / prepareImageFile / saveImages / setBookCover / loadBitmap / combineHorizontally | 像素通道 | 只留签名 + 依赖清单 TODO 1-4（coil ImageLoader / Bitmap.compress / Canvas.drawBitmap / ImageSaveUtils / photoAccessHelper / LocalBook.getCoverPath） |
 * | 纯函数段（本端新增） | 数据面·真实现 | isAbsUrl / isTrue / isNullOrBlank / classifyPayResult / orderForNewBook / maxHeight / combinedWidths / combinedWidth / migrateTo；对拍脚本 .tmp-work/manga-action/oracle.mjs（不进库） |
 *
 * combineHorizontally 的像素合成是缺口，但它的几何（等高缩放后每张宽度、总宽、整数除法）是纯计算，
 * 已抽成 combinedWidths / combinedWidth 真实现并对拍 —— 位图通道落地时直接复用。
 *
 * ## 依赖缺口（TODO，逐条写清缺哪个能力；不造空实现）
 *
 * 1. TODO(coil3 ImageLoader)：上游 saveImage/loadBitmap 用 ImageLoader.execute(ImageRequest.Builder(...)
 *    .data(url).allowHardware(false).extras[CoverExtras.Manga|MangaBookUrl|SourceOrigin]) 取图。
 *    本端没有 help/coil/CoverExtras、也没有 ImageLoader 绑定 -> 该通道显式抛错。
 * 2. TODO(android.graphics.Bitmap / Canvas)：bitmap.compress(JPEG, q, ByteArrayOutputStream)、
 *    Bitmap.createBitmap(w, h, ARGB_8888)、Canvas.drawBitmap(..., RectF, null) 都没有 ArkTS 对应物；
 *    鸿蒙侧应换成 @ohos.multimedia.image 的 PixelMap + @kit.ImageKit 的编码/绘图。
 * 3. TODO(utils/ImageSaveUtils.saveImageToGallery)：相册写入（photoAccessHelper / PhotoViewPicker 的
 *    保存授权流程）未移植；LocalBook.getCoverPath（externalFiles/covers/<md5-16>.jpg）同样未移植。
 * 4. TODO(像素合成)：combineHorizontally 的宽度数组已真实现（combinedWidths），合成与编码仍缺 TODO 2 的通道。
 * 5. TODO(BookHelp.delContent)：上游 help/book/BookHelp.kt 的 delContent(book, chapter) 删章节正文/图片缓存；
 *    本端 help/book/BookHelp.ets 只有 clearCache / updateCacheFolder 两个 sink，没有 delContent
 *    （invalidateChapter 与 payCurrentChapter 的 Refreshed 分支都依赖它）。
 * 6. TODO(AnalyzeRule(book, source) + evalJS)：上游 payAction 求值是 AnalyzeRule(book, source)
 *    .apply { setCoroutineContext(currentCoroutineContext()); setBaseUrl(chapter.url); setChapter(chapter) }
 *    .evalJS(payAction)。本端 model/analyzeRule/AnalyzeRule.ets 只有 new AnalyzeRule(ruleData) + 规则求值，
 *    没有 book/source 构造、没有 setCoroutineContext、没有 evalJS（model/webBook/WebBook.ets:319 同样记为缺口）。
 * 7. 已接（postEvent / EventBus）：changeSource 末尾按上游补 AppEventBus.post(new SourceChangedEvent(book.bookUrl))；
 *    事件总线本体见 utils/AppEventBus.ets（本仓最小事件集只有 SOURCE_CHANGED）。
 * 8. TODO(收敛 SourceType)：上游 help/source/BaseSourceExtensions.kt 的 getSourceType() 未移植；漫画阅读的
 *    source 恒是 BookSource -> SourceType.book=0，本端用 SOURCE_TYPE_BOOK 常量内联（与 MangaReaderDataRepository.ets:30 同名）。
 * 9. TODO(收敛 isAbsUrl / isTrue)：上游 utils/StringExtensions.kt:37/75 的两个扩展在全仓已有两处私有副本
 *    （domain/usecase/ImportBookshelfUseCase.ets:163 的 isAbsUrl、service/source/schedule/SourceScheduler.ets:646 的 isTrue）；
 *    本文件把两个都做成 public static 供对拍与后续复用，公共 utils 落地后三处合成一处。
 */

/** 上游 constant/SourceType.kt：const val book = 0（RssSource 才有 1；漫画阅读只可能是书源）—— TODO 8 */
const SOURCE_TYPE_BOOK: number = 0;

/** 上游 application.getString(R.string.no_book) */
const NO_BOOK_MESSAGE: string = '没有找到该书籍';

/** 上游 saveImage 的 Bitmap.CompressFormat.JPEG, 100 */
const SAVE_IMAGE_QUALITY: number = 100;

/** 上游 prepareImageFile 的 Bitmap.CompressFormat.JPEG, 95 */
const PREPARE_IMAGE_QUALITY: number = 95;

/** 上游 File(application.cacheDir, "manga-actions") 与 "manga-${System.currentTimeMillis()}.jpg" */
const MANGA_ACTIONS_DIR: string = 'manga-actions';
const MANGA_ACTION_FILE_PREFIX: string = 'manga-';
const MANGA_ACTION_FILE_SUFFIX: string = '.jpg';

/** 上游 saveImage / saveImages 的默认相册目录 folderName = "Legado" */
const DEFAULT_FOLDER_NAME: string = 'Legado';

/** 上游 result.isAbsUrl() 分支 */
const PAY_RESULT_OPEN_URL: number = 0;
/** 上游 result.isTrue() 分支 */
const PAY_RESULT_REFRESHED: number = 1;
/** 上游 else 分支：throw NoStackTraceException("pay action returned $result") */
const PAY_RESULT_INVALID: number = 2;

/**
 * 上游 "^(?:false|no|not|0|0.0)$".toRegex(RegexOption.IGNORE_CASE)。
 * 照抄上游正则：0.0 里的 . 在 Kotlin 里没有转义，是「任意一个字符」，
 * 所以 "0a0" / "0 0" 也会被判成 false（B 类：上游原样 bug，不改好）。
 */
const FALSE_PATTERN: RegExp = /^(?:false|no|not|0|0.0)$/i;

/** 上游 sealed interface MangaReaderActionPaymentResult */
export abstract class MangaReaderActionPaymentResult {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

/** 上游 data class OpenUrl(url, sourceOrigin, sourceName, sourceType) : MangaReaderActionPaymentResult */
export class MangaReaderActionPaymentOpenUrl extends MangaReaderActionPaymentResult {
  readonly url: string;
  readonly sourceOrigin: string | null;
  readonly sourceName: string | null;
  readonly sourceType: number | null;

  constructor(url: string, sourceOrigin: string | null, sourceName: string | null,
    sourceType: number | null) {
    super('OpenUrl');
    this.url = url;
    this.sourceOrigin = sourceOrigin;
    this.sourceName = sourceName;
    this.sourceType = sourceType;
  }

  /** 上游 data class copy() */
  clone(): MangaReaderActionPaymentOpenUrl {
    return new MangaReaderActionPaymentOpenUrl(this.url, this.sourceOrigin, this.sourceName, this.sourceType);
  }
}

/** 上游 data object Refreshed : MangaReaderActionPaymentResult */
export class MangaReaderActionPaymentRefreshed extends MangaReaderActionPaymentResult {
  constructor() {
    super('Refreshed');
  }
}

/** 上游 data class MangaSourceCustomButtonPayload(source, book, chapter) */
export class MangaSourceCustomButtonPayload {
  readonly source: BookSource;
  readonly book: Book;
  readonly chapter: BookChapter | null;

  constructor(source: BookSource, book: Book, chapter: BookChapter | null) {
    this.source = source;
    this.book = book;
    this.chapter = chapter;
  }

  /** 上游 data class copy()：浅拷贝（三个引用原样传过去） */
  clone(): MangaSourceCustomButtonPayload {
    return new MangaSourceCustomButtonPayload(this.source, this.book, this.chapter);
  }
}

/**
 * 上游注释（语义保留）：One-shot reader operations. Every operation receives explicit session identity.
 */
export class MangaReaderActionRepository {
  private readonly context: common.UIAbilityContext;
  private readonly bookDao: BookDao;
  private readonly bookSourceDao: BookSourceDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly otherSettingsGateway: OtherSettingsGateway;
  private readonly readSettingsGateway: ReadSettingsGateway;
  /** 上游 Book.migrateTo 内部直接取的四个能力（见文件头「形态差异」） */
  private readonly migrationSupport: BookMigrationSupportPort;

  constructor(
    context: common.UIAbilityContext,
    bookDao: BookDao,
    bookSourceDao: BookSourceDao,
    bookChapterDao: BookChapterDao,
    otherSettingsGateway: OtherSettingsGateway,
    readSettingsGateway: ReadSettingsGateway,
    migrationSupport: BookMigrationSupportPort,
  ) {
    this.context = context;
    this.bookDao = bookDao;
    this.bookSourceDao = bookSourceDao;
    this.bookChapterDao = bookChapterDao;
    this.otherSettingsGateway = otherSettingsGateway;
    this.readSettingsGateway = readSettingsGateway;
    this.migrationSupport = migrationSupport;
  }

  // ---------------- 纯函数（上游内联表达式/私有辅助抽出，生产代码直接调用，对拍见 .tmp-work） ----------------

  /** 上游 utils/StringExtensions.kt:37 String?.isAbsUrl()：http/https 前缀，忽略大小写，null -> false */
  static isAbsUrl(value: string | null): boolean {
    if (value === null) {
      return false;
    }
    const lower: string = value.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  /** 上游 utils/StringExtensions.kt:75 String?.isTrue(nullIsTrue = false) */
  static isTrue(value: string | null, nullIsTrue: boolean = false): boolean {
    if (MangaReaderActionRepository.isNullOrBlank(value) || value === 'null') {
      return nullIsTrue;
    }
    const text: string = value === null ? '' : value;
    return !FALSE_PATTERN.test(text.trim());
  }

  /** 上游 String?.isNullOrBlank()：复用全仓唯一的 Kotlin isNotBlank（utils/RegexDeadlineSequence.ets:63） */
  static isNullOrBlank(value: string | null): boolean {
    return value === null || !isNotBlank(value);
  }

  /** 上游 payCurrentChapter 的 when 三支分类（0=OpenUrl / 1=Refreshed / 2=else 抛错） */
  static classifyPayResult(result: string): number {
    if (MangaReaderActionRepository.isAbsUrl(result)) {
      return PAY_RESULT_OPEN_URL;
    }
    if (MangaReaderActionRepository.isTrue(result)) {
      return PAY_RESULT_REFRESHED;
    }
    return PAY_RESULT_INVALID;
  }

  /** 上游 persistOnShelf 的 if (book.order == 0) book.order = database.bookDao.minOrder - 1 */
  static orderForNewBook(order: number, minOrder: number): number {
    return order === 0 ? minOrder - 1 : order;
  }

  /**
   * 上游 combineHorizontally 第一段：val height = bitmaps.maxOf(Bitmap::getHeight)。
   * 上游对空列表会抛 NoSuchElementException；这里同样不守卫（调用方保证非空，Bitmap 高度恒 > 0）。
   */
  static maxHeight(bitmapHeights: number[]): number {
    let height: number = bitmapHeights[0];
    for (let index: number = 1; index < bitmapHeights.length; index++) {
      if (bitmapHeights[index] > height) {
        height = bitmapHeights[index];
      }
    }
    return height;
  }

  /** 上游 combineHorizontally 第二段：bitmaps.map { it.width * height / it.height }（非负整数除法 -> floor） */
  static combinedWidths(bitmapWidths: number[], bitmapHeights: number[]): number[] {
    const height: number = MangaReaderActionRepository.maxHeight(bitmapHeights);
    const widths: number[] = [];
    for (let index: number = 0; index < bitmapWidths.length; index++) {
      widths.push(Math.floor(bitmapWidths[index] * height / bitmapHeights[index]));
    }
    return widths;
  }

  /** 上游 Bitmap.createBitmap(widths.sum(), height, ARGB_8888) 的宽度参数 */
  static combinedWidth(bitmapWidths: number[], bitmapHeights: number[]): number {
    const widths: number[] = MangaReaderActionRepository.combinedWidths(bitmapWidths, bitmapHeights);
    let total: number = 0;
    for (let index: number = 0; index < widths.length; index++) {
      total += widths[index];
    }
    return total;
  }

  /**
   * 上游 data/entities/Book.kt:408-438 Book.migrateTo(newBook, toc, defaultReplaceEnabled, chineseConverterType)。
   *
   * 本端 Book 实体没有 migrateTo（换源方向的 domain/usecase/BookMigration.ets 是选项版 migrateInto，语义不同，
   * 不能互相顶替），故在这里按上游原序落地；四个外部能力走迁移支持端口。调用顺序照抄：
   * 先按旧进度定位新章 -> 取新书名字作用域的标题规则 -> 取是否启用净化 -> 算展示标题 -> 逐字段搬运
   * -> fixedType 时连 type 一起搬 -> 搬 readConfig -> wordCount 为空才补。
   */
  static async migrateTo(source: Book, target: Book, toc: BookChapter[], defaultReplaceEnabled: boolean,
    chineseConverterType: number, support: BookMigrationSupportPort): Promise<Book> {
    target.durChapterIndex = support.getDurChapter(source.durChapterIndex, source.durChapterTitle, toc,
      source.totalChapterNum);
    // 上游 ContentProcessor.get(target.name, target.origin) 是同步 Room 读；本端规则表是异步 RDB，
    // 故本方法改 async（语义不变：取规则时点与上游相同——都在取展示标题之前）。
    const titleRules: ReplaceRule[] = await support.getTitleReplaceRules(target.name, target.origin);
    const useReplaceRule: boolean = support.getUseReplaceRule(source, defaultReplaceEnabled);
    // 上游 toc[newBook.durChapterIndex].getDisplayTitle(rules, useReplace, chineseConverterType = ...)：
    // 第三个位置参数（chineseConvert）上游是默认值 true，具名实参只改了 chineseConverterType。
    target.durChapterTitle = support.getDisplayTitle(toc[target.durChapterIndex], titleRules, useReplaceRule,
      chineseConverterType);
    target.durChapterPos = source.durChapterPos;
    target.durChapterTime = source.durChapterTime;
    target.group = source.group;
    target.order = source.order;
    target.customCoverUrl = source.customCoverUrl;
    target.customIntro = source.customIntro;
    target.customTag = source.customTag;
    target.canUpdate = source.canUpdate;
    target.disableReadRecord = source.disableReadRecord;
    const config: ReadConfig | null = source.readConfig;
    // 上游 config.fixedType：Book.config 是「readConfig 为空就建一个空 ReadConfig」的 getter，
    // 空配置的 fixedType 恒 false，故这里等价于 config !== null && config.fixedType。
    if (config !== null && config.fixedType) {
      target.type = source.type;
    }
    target.readConfig = source.readConfig;
    if (MangaReaderActionRepository.isNullOrBlank(target.wordCount)) {
      target.wordCount = source.wordCount;
    }
    return target;
  }

  // ---------------- 上游成员（顺序逐条对应） ----------------

  /** 上游 suspend fun getBook(bookUrl: String): Book? = database.bookDao.getBook(bookUrl) */
  async getBook(bookUrl: string): Promise<Book | null> {
    return await this.bookDao.getBook(bookUrl);
  }

  /** 上游 suspend fun refreshSource(sourceOrigin: String?) = sourceOrigin?.let { database.bookSourceDao.getBookSource(it) } */
  async refreshSource(sourceOrigin: string | null): Promise<BookSource | null> {
    if (sourceOrigin === null) {
      return null;
    }
    return await this.bookSourceDao.getBookSource(sourceOrigin);
  }

  /** 上游 suspend fun getSourceCustomButtonPayload(bookUrl, chapterIndex): MangaSourceCustomButtonPayload? */
  async getSourceCustomButtonPayload(bookUrl: string,
    chapterIndex: number): Promise<MangaSourceCustomButtonPayload | null> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return null;
    }
    const source: BookSource | null = await this.bookSourceDao.getBookSource(book.origin);
    // 上游 ?.takeIf { it.customButton } ?: return null
    if (source === null || !source.customButton) {
      return null;
    }
    const chapter: BookChapter | null = await this.bookChapterDao.getChapter(bookUrl, chapterIndex);
    return new MangaSourceCustomButtonPayload(source, book, chapter);
  }

  /** 上游 suspend fun disableSource(sourceOrigin: String?)：书源存在才清 enabled 并写回 */
  async disableSource(sourceOrigin: string | null): Promise<void> {
    const source: BookSource | null =
      sourceOrigin === null ? null : await this.bookSourceDao.getBookSource(sourceOrigin);
    if (source === null) {
      return;
    }
    source.enabled = false;
    await this.bookSourceDao.update([source]);
  }

  /** 上游 suspend fun changeSource(currentBookUrl, book, toc) */
  async changeSource(currentBookUrl: string, book: Book, toc: BookChapter[]): Promise<void> {
    const current: Book | null = await this.bookDao.getBook(currentBookUrl);
    // 上游 ?.migrateTo(...)：旧书不存在时整段跳过（两侧网关也一并不读，保持上游短路语义）
    if (current !== null) {
      const defaultReplaceEnabled: boolean =
        (await this.otherSettingsGateway.currentSettings()).replaceEnableDefault;
      const chineseConverterType: number =
        (await this.readSettingsGateway.currentSettings()).chineseConverterType;
      await MangaReaderActionRepository.migrateTo(current, book, toc, defaultReplaceEnabled,
        chineseConverterType, this.migrationSupport);
    }
    removeType(book, BookType.updateError);
    const oldBook: Book | null = await this.bookDao.getBook(currentBookUrl);
    if (oldBook !== null) {
      await this.bookDao.delete([oldBook]);
    }
    await this.bookDao.insert([book]);
    await this.bookChapterDao.insert(book.bookUrl, toc);
    // 上游 postEvent(EventBus.SOURCE_CHANGED, book.bookUrl)：广播换源结果（订阅端见 utils/AppEventBus.ets）
    AppEventBus.post(new SourceChangedEvent(book.bookUrl));
  }

  /** 上游 suspend fun removeTemporaryBook(bookUrl: String) */
  async removeTemporaryBook(bookUrl: string): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book !== null) {
      await this.bookDao.delete([book]);
    }
  }

  /** 上游 suspend fun addCurrentBookToShelf(bookUrl: String)：无书即抛 no_book */
  async addCurrentBookToShelf(bookUrl: string): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      throw new NoStackTraceException(NO_BOOK_MESSAGE);
    }
    await this.persistOnShelf(book, await this.bookChapterDao.getChapterList(book.bookUrl));
  }

  /** 上游 suspend fun addToShelf(book: Book, toc: List<BookChapter>) = persistOnShelf(book, toc) */
  async addToShelf(book: Book, toc: BookChapter[]): Promise<void> {
    await this.persistOnShelf(book, toc);
  }

  /** 上游 private suspend fun persistOnShelf(book, toc) */
  private async persistOnShelf(book: Book, toc: BookChapter[]): Promise<void> {
    removeType(book, BookType.notShelf);
    if (book.order === 0) {
      book.order = MangaReaderActionRepository.orderForNewBook(book.order, await this.bookDao.minOrder());
    }
    await this.bookDao.insert([book]);
    await this.bookChapterDao.insert(book.bookUrl, toc);
  }

  /** 上游 suspend fun updateReadConfig(bookUrl, update: ReadConfig.() -> Unit) */
  async updateReadConfig(bookUrl: string, update: (config: ReadConfig) => void): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return;
    }
    // 上游 (book.readConfig ?: ReadConfig()).apply(update)
    const config: ReadConfig = book.readConfig === null ? new ReadConfig() : book.readConfig;
    update(config);
    book.readConfig = config;
    await this.bookDao.update([book]);
  }

  /** 上游 suspend fun invalidateChapter(bookUrl, chapterIndex) */
  async invalidateChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return;
    }
    const chapter: BookChapter | null = await this.bookChapterDao.getChapter(bookUrl, chapterIndex);
    if (chapter !== null) {
      this.deleteChapterContent(book, chapter);
    }
  }

  /** 上游 suspend fun saveImage(url, bookUrl, sourceOrigin, folderName = "Legado"): Boolean —— 像素通道，TODO 1-3 */
  async saveImage(url: string, bookUrl: string, sourceOrigin: string | null,
    folderName: string = DEFAULT_FOLDER_NAME): Promise<boolean> {
    // 上游：ImageLoader.execute(ImageRequest(...)) -> result.image.toBitmap() ->
    //       ByteArrayOutputStream{ compress(JPEG, 100) } -> ImageSaveUtils.saveImageToGallery(...)
    throw new NoStackTraceException(
      'MangaReaderActionRepository.saveImage: 缺 coil3 ImageLoader + Bitmap.compress(JPEG,' + SAVE_IMAGE_QUALITY
        + ') + ImageSaveUtils.saveImageToGallery（TODO 1/2/3；url=' + url + ', bookUrl=' + bookUrl
        + ', sourceOrigin=' + (sourceOrigin === null ? 'null' : sourceOrigin) + ', folderName=' + folderName + '）');
  }

  /** 上游 suspend fun prepareImageFile(urls, bookUrl, sourceOrigin): File —— 像素通道（返回路径 string），TODO 1-4 */
  async prepareImageFile(urls: string[], bookUrl: string, sourceOrigin: string | null): Promise<string> {
    // 上游 require(urls.isNotEmpty())
    if (urls.length === 0) {
      throw new NoStackTraceException('MangaReaderActionRepository.prepareImageFile: urls 不能为空');
    }
    // 上游：urls.map { loadBitmap(...) } -> 单张直用 / 多张 combineHorizontally ->
    //       File(cacheDir, "manga-actions")/manga-<now>.jpg -> FileOutputStream{ compress(JPEG, 95) }
    throw new NoStackTraceException(
      'MangaReaderActionRepository.prepareImageFile: 缺 Bitmap/Canvas/FileOutputStream 通道（TODO 1/2/4；'
        + 'urls=' + urls.length + ' 张, bookUrl=' + bookUrl
        + ', sourceOrigin=' + (sourceOrigin === null ? 'null' : sourceOrigin) + ', cacheDir=' + this.context.cacheDir
        + '/' + MANGA_ACTIONS_DIR + '/' + MANGA_ACTION_FILE_PREFIX + '<now>' + MANGA_ACTION_FILE_SUFFIX
        + ', quality=' + PREPARE_IMAGE_QUALITY + '）');
  }

  /** 上游 suspend fun saveImages(urls, bookUrl, sourceOrigin): Boolean */
  async saveImages(urls: string[], bookUrl: string, sourceOrigin: string | null): Promise<boolean> {
    const file: string = await this.prepareImageFile(urls, bookUrl, sourceOrigin);
    // TODO(依赖缺口 3)：上游 ImageSaveUtils.saveImageToGallery(application, file.readBytes(), folderName = "Legado")
    throw new NoStackTraceException(
      'MangaReaderActionRepository.saveImages: 缺相册写入 ImageSaveUtils.saveImageToGallery（TODO 3；file=' + file
        + ', folderName=' + DEFAULT_FOLDER_NAME + '）');
  }

  /** 上游 suspend fun setBookCover(bookUrl, imageUrl) —— 依赖 prepareImageFile + LocalBook.getCoverPath，TODO 1-4 */
  async setBookCover(bookUrl: string, imageUrl: string): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return;
    }
    const sourceFile: string = await this.prepareImageFile([imageUrl], book.bookUrl, book.origin);
    // 上游：coverFile = File(LocalBook.getCoverPath(book)).apply { parentFile?.mkdirs() }；
    //       sourceFile.copyTo(coverFile, overwrite = true)；book.customCoverUrl = coverFile.toURI().toString()；
    //       database.bookDao.update(book)
    throw new NoStackTraceException(
      'MangaReaderActionRepository.setBookCover: 缺 LocalBook.getCoverPath + 文件复制（TODO 3/4；bookUrl='
        + book.bookUrl + ', sourceFile=' + sourceFile + '）');
  }

  /** 上游 private suspend fun loadBitmap(url, bookUrl, sourceOrigin): Bitmap —— 像素通道，TODO 1-4 */
  private async loadBitmap(url: string, bookUrl: string, sourceOrigin: string | null): Promise<void> {
    throw new NoStackTraceException(
      'MangaReaderActionRepository.loadBitmap: 缺 coil3 ImageLoader -> Bitmap 通道（TODO 1/2；url=' + url
        + ', bookUrl=' + bookUrl + ', sourceOrigin=' + (sourceOrigin === null ? 'null' : sourceOrigin) + '）');
  }

  /**
   * 上游 private fun combineHorizontally(bitmaps: List<Bitmap>): Bitmap —— 像素合成通道，TODO 2/4。
   * 入参从 Bitmap 列表退化成「宽度/高度两个数组」：ArkTS 没有 Bitmap 类型，函数本身抛缺口，
   * 但几何（每张等高缩放后的宽度、总宽）已在 combinedWidths / combinedWidth 里真实现。
   */
  private combineHorizontally(bitmapWidths: number[], bitmapHeights: number[]): void {
    throw new NoStackTraceException(
      'MangaReaderActionRepository.combineHorizontally: 缺 Bitmap.createBitmap + Canvas.drawBitmap(RectF) 通道'
        + '（TODO 2/4；位图数=' + bitmapWidths.length + '/' + bitmapHeights.length
        + ', 目标宽=' + MangaReaderActionRepository.combinedWidth(bitmapWidths, bitmapHeights) + '）');
  }

  /** 上游 suspend fun payCurrentChapter(bookUrl, chapterIndex): MangaReaderActionPaymentResult */
  async payCurrentChapter(bookUrl: string, chapterIndex: number): Promise<MangaReaderActionPaymentResult> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      throw new NoStackTraceException(NO_BOOK_MESSAGE);
    }
    if (isLocal(book)) {
      throw new NoStackTraceException('local book');
    }
    const chapter: BookChapter | null = await this.bookChapterDao.getChapter(bookUrl, chapterIndex);
    if (chapter === null) {
      throw new NoStackTraceException('no chapter');
    }
    const source: BookSource | null = await this.bookSourceDao.getBookSource(book.origin);
    if (source === null) {
      throw new NoStackTraceException('no book source');
    }
    const payAction: string | null = source.getContentRule().payAction;
    if (MangaReaderActionRepository.isNullOrBlank(payAction)) {
      throw new NoStackTraceException('no pay action');
    }
    const action: string = payAction === null ? '' : payAction;
    const result: string = MangaReaderActionRepository.evalPayAction(book, source, chapter, action);
    return await this.handlePaymentResult(book, chapter, source, result);
  }

  /**
   * 上游 AnalyzeRule(book, source).apply { setCoroutineContext(currentCoroutineContext());
   * setBaseUrl(chapter.url); setChapter(chapter) }.evalJS(payAction).toString() —— TODO 6。
   */
  private static evalPayAction(book: Book, source: BookSource, chapter: BookChapter, payAction: string): string {
    throw new NoStackTraceException(
      'MangaReaderActionRepository.evalPayAction: 缺 AnalyzeRule(book, source) 构造 + setCoroutineContext + evalJS'
        + '（TODO 6；book=' + book.bookUrl + ', source=' + source.bookSourceUrl + ', chapter=' + chapter.index
        + ', payAction=' + payAction + '）');
  }

  /** 上游 payCurrentChapter 的 when 三支落库（真代码；求值结果由 evalPayAction 提供） */
  private async handlePaymentResult(book: Book, chapter: BookChapter, source: BookSource,
    result: string): Promise<MangaReaderActionPaymentResult> {
    const kind: number = MangaReaderActionRepository.classifyPayResult(result);
    if (kind === PAY_RESULT_OPEN_URL) {
      return new MangaReaderActionPaymentOpenUrl(result, source.bookSourceUrl, source.bookSourceName,
        SOURCE_TYPE_BOOK);
    }
    if (kind === PAY_RESULT_REFRESHED) {
      this.deleteChapterContent(book, chapter);
      // 上游 WebBook.getChapterListAwait(source, book, true).getOrThrow()：本端同名入口失败即抛
      const chapters: BookChapter[] = await WebBook.getChapterListAwait(source, book, true);
      await this.bookChapterDao.delByBook(book.bookUrl);
      await this.bookChapterDao.insert(book.bookUrl, chapters);
      return new MangaReaderActionPaymentRefreshed();
    }
    throw new NoStackTraceException('pay action returned ' + result);
  }

  /** 上游 BookHelp.delContent(book, chapter) —— TODO 5 */
  private deleteChapterContent(book: Book, chapter: BookChapter): void {
    throw new NoStackTraceException(
      'MangaReaderActionRepository.deleteChapterContent: 缺 BookHelp.delContent(book, chapter)'
        + '（TODO 5；book=' + book.bookUrl + ', chapter=' + chapter.index + ', title=' + chapter.title + '）');
  }
}
