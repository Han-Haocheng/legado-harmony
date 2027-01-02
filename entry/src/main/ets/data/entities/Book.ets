import { BookOrigin } from '../../common/Constants';
import { BookType } from '../../constant/BookType';
import { PageAnim } from '../../constant/PageAnim';
import { CharsetCodec, forName } from '../../utils/Charsets';
import { md5Encode16 } from '../../utils/MD5Utils';

/**
 * 单本书的阅读配置，对应上游 `Book.ReadConfig`（嵌套 data class）。
 * 上游用 TypeConverter 序列化成 JSON 存进 books.readConfig 列，鸿蒙端同样存 JSON 到 read_config。
 *
 * 注意：与 help/config/ReadBookConfig.ets 的全局阅读排版设置不是同一个东西。
 */
export class ReadConfig {
  reverseToc: boolean = false;
  /** 翻页动画，null 表示跟随全局 */
  pageAnim: number | null = null;
  reSegment: boolean = false;
  imageStyle: string | null = null;
  /** 正文使用净化替换规则，null 表示跟随全局默认 */
  useReplaceRule: boolean | null = null;
  /** 去除标签位标记，见 Book.hTag / Book.rubyTag */
  delTag: number = 0;
  ttsEngine: string | null = null;
  splitLongChapter: boolean = true;
  readSimulating: boolean = false;
  /** 模拟阅读起始日期，yyyy-MM-dd */
  startDate: string | null = null;
  /** 用户设置的起始章节 */
  startChapter: number | null = null;
  /** 用户设置的每日更新章节数 */
  dailyChapters: number = 3;
  mangaColorFilter: string | null = null;
  mangaScrollMode: number | null = null;
  webtoonSidePaddingDp: number | null = null;
  mangaBackground: string | null = null;
  /** 固定书籍类型，不随书源更新 */
  fixedType: boolean = false;
  /** 是否启用翻译阅读模式 */
  translationMode: boolean = false;
  /** 音频片头（秒） */
  openCredits: number = 0;
  /** 音频片尾（秒） */
  closeCredits: number = 0;
  /** 音频播放模式 */
  playMode: number = 0;
  /** 音频增益（mB，-6000..6000） */
  audioGain: number = 0;

  static copyOf(other: ReadConfig): ReadConfig {
    const config = new ReadConfig();
    config.reverseToc = other.reverseToc;
    config.pageAnim = other.pageAnim;
    config.reSegment = other.reSegment;
    config.imageStyle = other.imageStyle;
    config.useReplaceRule = other.useReplaceRule;
    config.delTag = other.delTag;
    config.ttsEngine = other.ttsEngine;
    config.splitLongChapter = other.splitLongChapter;
    config.readSimulating = other.readSimulating;
    config.startDate = other.startDate;
    config.startChapter = other.startChapter;
    config.dailyChapters = other.dailyChapters;
    config.mangaColorFilter = other.mangaColorFilter;
    config.mangaScrollMode = other.mangaScrollMode;
    config.webtoonSidePaddingDp = other.webtoonSidePaddingDp;
    config.mangaBackground = other.mangaBackground;
    config.fixedType = other.fixedType;
    config.translationMode = other.translationMode;
    config.openCredits = other.openCredits;
    config.closeCredits = other.closeCredits;
    config.playMode = other.playMode;
    config.audioGain = other.audioGain;
    return config;
  }

  /** JSON → 配置。空串/解析失败返回 null，缺失字段回落默认值。 */
  static fromJson(text: string | null): ReadConfig | null {
    if (text === null || text.length === 0) {
      return null;
    }
    let raw: ReadConfig;
    try {
      raw = JSON.parse(text) as ReadConfig;
    } catch (err) {
      return null;
    }
    if (raw === null || raw === undefined) {
      return null;
    }
    const config = new ReadConfig();
    config.reverseToc = raw.reverseToc === undefined || raw.reverseToc === null ? config.reverseToc : raw.reverseToc;
    config.pageAnim = raw.pageAnim === undefined || raw.pageAnim === null ? config.pageAnim : raw.pageAnim;
    config.reSegment = raw.reSegment === undefined || raw.reSegment === null ? config.reSegment : raw.reSegment;
    config.imageStyle = raw.imageStyle === undefined || raw.imageStyle === null ? config.imageStyle : raw.imageStyle;
    config.useReplaceRule =
      raw.useReplaceRule === undefined || raw.useReplaceRule === null ? config.useReplaceRule : raw.useReplaceRule;
    config.delTag = raw.delTag === undefined || raw.delTag === null ? config.delTag : raw.delTag;
    config.ttsEngine = raw.ttsEngine === undefined || raw.ttsEngine === null ? config.ttsEngine : raw.ttsEngine;
    config.splitLongChapter =
      raw.splitLongChapter === undefined || raw.splitLongChapter === null ? config.splitLongChapter : raw.splitLongChapter;
    config.readSimulating =
      raw.readSimulating === undefined || raw.readSimulating === null ? config.readSimulating : raw.readSimulating;
    config.startDate = raw.startDate === undefined || raw.startDate === null ? config.startDate : raw.startDate;
    config.startChapter = raw.startChapter === undefined || raw.startChapter === null ? config.startChapter : raw.startChapter;
    config.dailyChapters = raw.dailyChapters === undefined || raw.dailyChapters === null ? config.dailyChapters : raw.dailyChapters;
    config.mangaColorFilter =
      raw.mangaColorFilter === undefined || raw.mangaColorFilter === null ? config.mangaColorFilter : raw.mangaColorFilter;
    config.mangaScrollMode =
      raw.mangaScrollMode === undefined || raw.mangaScrollMode === null ? config.mangaScrollMode : raw.mangaScrollMode;
    config.webtoonSidePaddingDp = raw.webtoonSidePaddingDp === undefined || raw.webtoonSidePaddingDp === null ?
      config.webtoonSidePaddingDp : raw.webtoonSidePaddingDp;
    config.mangaBackground =
      raw.mangaBackground === undefined || raw.mangaBackground === null ? config.mangaBackground : raw.mangaBackground;
    config.fixedType = raw.fixedType === undefined || raw.fixedType === null ? config.fixedType : raw.fixedType;
    config.translationMode =
      raw.translationMode === undefined || raw.translationMode === null ? config.translationMode : raw.translationMode;
    config.openCredits = raw.openCredits === undefined || raw.openCredits === null ? config.openCredits : raw.openCredits;
    config.closeCredits = raw.closeCredits === undefined || raw.closeCredits === null ? config.closeCredits : raw.closeCredits;
    config.playMode = raw.playMode === undefined || raw.playMode === null ? config.playMode : raw.playMode;
    config.audioGain = raw.audioGain === undefined || raw.audioGain === null ? config.audioGain : raw.audioGain;
    return config;
  }

  /** 配置 → JSON，落库用（null 存 null，由仓储层决定） */
  static toJson(config: ReadConfig | null): string {
    if (config === null) {
      return '';
    }
    return JSON.stringify(config);
  }
}

/**
 * Kotlin data class `Book.copy(...)` 的补丁参数：未出现的字段沿用原值。
 * ArkTS 不接受 `Partial<T>`，所以显式写出可写字段（与 Kotlin 的具名参数等价）。
 */
export interface BookPatch {
  bookUrl?: string;
  tocUrl?: string;
  origin?: string;
  originName?: string;
  name?: string;
  author?: string;
  kind?: string | null;
  customTag?: string | null;
  coverUrl?: string | null;
  customCoverUrl?: string | null;
  intro?: string | null;
  customIntro?: string | null;
  remark?: string | null;
  charset?: string | null;
  type?: number;
  group?: number;
  isPrivate?: boolean;
  latestChapterTitle?: string | null;
  latestChapterTime?: number;
  lastCheckTime?: number;
  lastCheckCount?: number;
  totalChapterNum?: number;
  durChapterTitle?: string | null;
  durChapterIndex?: number;
  durChapterPos?: number;
  durChapterTime?: number;
  wordCount?: string | null;
  canUpdate?: boolean;
  disableReadRecord?: boolean;
  order?: number;
  originOrder?: number;
  variable?: string | null;
  readConfig?: ReadConfig | null;
  syncTime?: number;
  listIntro?: string | null;
}

/**
 * 书籍实体。字段与上游 `data/entities/Book.kt` 的 data class 主构造逐项对齐
 * （名字、类型、默认值、列语义一一对应），另加三个鸿蒙端本地持久化字段、两个兼容字段和两个兼容访问器。
 *
 * 构造方式（批 4 收敛）：主构造参数**顺序与上游 data class 完全一致**，全部带默认值，
 * 因此 `new Book()` 等价于 Kotlin 的 `Book()`。合并前本端有 5 份同名 Book（
 * data/entities、service/search/data/entities、service/backup/model、service/localBook/Models、
 * service/localBook/import/Models），各自的位置参数顺序互不相同，换 import 会静默错位；
 * 现在只有这一份声明，位置参数顺序只认上游。
 *
 * 兼容字段为什么有的是真实字段、有的是访问器：ArkUI 的 @Prop 深拷贝只保留基本类型/Map/Set/Date/Array，
 * 类实例会丢原型（访问器消失）。view 里经 @Prop 拿到 Book 后还会读 originType/coverPath，
 * 所以这两个必须是数据属性；groupId/orderNum 只在 @Prop 之外使用，暂用访问器。
 *
 * 类型映射：String→string，Int/Long→number，Boolean→boolean，Kotlin 可空→`| null`。
 */
export class Book {
  // ---------------- 上游主构造字段 ----------------

  /** 详情页 Url（本地书籍存完整文件路径）。上游 @PrimaryKey */
  bookUrl: string = '';
  /** 目录页 Url（toc = table of contents） */
  tocUrl: string = '';
  /** 书源 Url；本地书固定为 BookType.localTag */
  origin: string = BookType.localTag;
  /** 书源名称，或本地书籍文件名 */
  originName: string = '';
  /** 书籍名称（书源获取） */
  name: string = '';
  /** 作者名称（书源获取） */
  author: string = '';
  /** 分类信息（书源获取） */
  kind: string | null = null;
  /** 分类信息（用户修改） */
  customTag: string | null = null;
  /** 封面 Url（书源获取） */
  coverUrl: string | null = null;
  /** 封面 Url（用户修改） */
  customCoverUrl: string | null = null;
  /** 简介内容（书源获取） */
  intro: string | null = null;
  /** 简介内容（用户修改） */
  customIntro: string | null = null;
  remark: string | null = null;
  /** 自定义字符集名称（仅本地书籍） */
  charset: string | null = null;
  /**
   * 详情页 HTML 缓存（上游 Book.kt 的 @Ignore 字段，不入库）：搜索/发现页已抓到详情页时存下来，
   * 进详情页直接用，省一次请求。上游 releaseHtmlData() 会清空两者。
   */
  infoHtml: string | null = null;
  /** 目录页 HTML 缓存（上游 @Ignore） */
  tocHtml: string | null = null;
  /** 书籍类型位标记，见 BookType。上游 @ColumnInfo(defaultValue = "0") */
  type: number = BookType.text;
  /** 自定义分组索引号 */
  group: number = 0;
  /** 单独标记为私密书籍（与所属分组无关） */
  isPrivate: boolean = false;
  /** 最新章节标题 */
  latestChapterTitle: string | null = null;
  /** 最新章节标题更新时间 */
  latestChapterTime: number = Date.now();
  /** 最近一次更新书籍信息的时间 */
  lastCheckTime: number = Date.now();
  /** 最近一次发现新章节的数量 */
  lastCheckCount: number = 0;
  /** 书籍目录总数 */
  totalChapterNum: number = 0;
  /** 当前章节名称 */
  durChapterTitle: string | null = null;
  /** 当前章节索引 */
  durChapterIndex: number = 0;
  /** 当前阅读进度（上游为首行字符索引） */
  durChapterPos: number = 0;
  /** 最近一次阅读书籍的时间（打开正文的时间） */
  durChapterTime: number = Date.now();
  /** 字数 */
  wordCount: string | null = null;
  /** 刷新书架时是否更新书籍信息。上游 @ColumnInfo(defaultValue = "1") */
  canUpdate: boolean = true;
  /** 单独为本书关闭阅读记录 */
  disableReadRecord: boolean = false;
  /** 手动排序 */
  order: number = 0;
  /** 书源排序 */
  originOrder: number = 0;
  /** 自定义书籍变量信息（书源规则检索书籍信息用） */
  variable: string | null = null;
  /** 阅读设置（上游用 TypeConverter 存 JSON） */
  readConfig: ReadConfig | null = null;
  /** 同步时间 */
  syncTime: number = 0;
  /** 简介内容（书源列表/发现规则获取），列表场景优先于 intro 使用 */
  listIntro: string | null = null;

  // ---------------- 鸿蒙端本地字段（上游无对应列） ----------------

  /**
   * 本地行号。上游以 bookUrl 为主键、没有 id 列；鸿蒙端沿用自增 id + book_url 唯一索引，
   * 仅用于插入返回值与行定位，不参与业务语义。
   */
  id: number = 0;
  /** 加入书架时间（毫秒）。上游没有该列：书架排序用 order 与 durChapterTime */
  addTime: number = 0;
  /** 累计阅读时长（毫秒）。上游的阅读时长在阅读会话表里，不在书籍行上 */
  readTime: number = 0;

  // ---------------- 兼容 1.0 字段名（调用点仍在使用，逐步迁移） ----------------

  /**
   * 1.0 的本地格式枚举（见 BookOrigin）。上游用 origin + type 位 + 文件名后缀表达同一信息，
   * 数据层负责双向同步：读库时按 origin/type/bookUrl 推导，写库时据此补齐 origin/type。
   * -1 表示未设置（非本地书）。
   *
   * 必须是真实字段而不是访问器：ArkUI @Prop 深拷贝会丢掉原型，而 ReaderView 会把 @Prop 拿到的
   * book 传给 AppModule.parserOf(book)，那里读 originType 决定用 txt 还是 epub 解析器。
   */
  originType: number = -1;

  /**
   * 1.0 的封面文件路径。上游对应 customCoverUrl / coverUrl（展示取 custom 优先，同 getDisplayCover）；
   * 数据层读库时回填，写库时在 coverUrl 为空的情况下回填到 cover_url。
   * 必须是真实字段，原因同上：书架/详情/搜索三个 view 都在 @Prop 组件里读 book.coverPath。
   */
  coverPath: string = '';

  // ---------------- 主构造（顺序与上游 data class 逐项一致） ----------------

  /**
   * 主构造参数顺序 = 上游 `data/entities/Book.kt` 的 data class 顺序，全部带默认值。
   *
   * 上游是 Kotlin data class（全部具名默认参数）；ArkTS/TS 只能用位置参数 + 默认值表达。
   * 三处本地字段（id / addTime / readTime）与两个 1.0 兼容字段（originType / coverPath）
   * 不在上游构造里，仍由字段初始化兜底，落库后由数据层回填。
   */
  /**
   * 上游 Book.kt:197-204：@IgnoredOnParcel val config: ReadConfig get() { if (readConfig == null) readConfig = ReadConfig(); return readConfig!! }
   * 懒建并回写 readConfig（readConfig 是 Book.kt:132 的可空 backing 字段）。
   */
  get config(): ReadConfig {
    const current: ReadConfig | null = this.readConfig;
    if (current !== null) {
      return current;
    }
    const created: ReadConfig = new ReadConfig();
    this.readConfig = created;
    return created;
  }

  constructor(
    bookUrl: string = '',
    tocUrl: string = '',
    origin: string = BookType.localTag,
    originName: string = '',
    name: string = '',
    author: string = '',
    kind: string | null = null,
    customTag: string | null = null,
    coverUrl: string | null = null,
    customCoverUrl: string | null = null,
    intro: string | null = null,
    customIntro: string | null = null,
    remark: string | null = null,
    charset: string | null = null,
    type: number = BookType.text,
    group: number = 0,
    isPrivate: boolean = false,
    latestChapterTitle: string | null = null,
    latestChapterTime: number = Date.now(),
    lastCheckTime: number = Date.now(),
    lastCheckCount: number = 0,
    totalChapterNum: number = 0,
    durChapterTitle: string | null = null,
    durChapterIndex: number = 0,
    durChapterPos: number = 0,
    durChapterTime: number = Date.now(),
    wordCount: string | null = null,
    canUpdate: boolean = true,
    disableReadRecord: boolean = false,
    order: number = 0,
    originOrder: number = 0,
    variable: string | null = null,
    readConfig: ReadConfig | null = null,
    syncTime: number = 0,
    listIntro: string | null = null,
  ) {
    this.bookUrl = bookUrl;
    this.tocUrl = tocUrl;
    this.origin = origin;
    this.originName = originName;
    this.name = name;
    this.author = author;
    this.kind = kind;
    this.customTag = customTag;
    this.coverUrl = coverUrl;
    this.customCoverUrl = customCoverUrl;
    this.intro = intro;
    this.customIntro = customIntro;
    this.remark = remark;
    this.charset = charset;
    this.type = type;
    this.group = group;
    this.isPrivate = isPrivate;
    this.latestChapterTitle = latestChapterTitle;
    this.latestChapterTime = latestChapterTime;
    this.lastCheckTime = lastCheckTime;
    this.lastCheckCount = lastCheckCount;
    this.totalChapterNum = totalChapterNum;
    this.durChapterTitle = durChapterTitle;
    this.durChapterIndex = durChapterIndex;
    this.durChapterPos = durChapterPos;
    this.durChapterTime = durChapterTime;
    this.wordCount = wordCount;
    this.canUpdate = canUpdate;
    this.disableReadRecord = disableReadRecord;
    this.order = order;
    this.originOrder = originOrder;
    this.variable = variable;
    this.readConfig = readConfig;
    this.syncTime = syncTime;
    this.listIntro = listIntro;
  }

  // ---------------- 本地 TXT 解析所需（合并自 service/localBook/Models 的切片字段） ----------------

  /**
   * 无目录分章时是否把过长章节拆成子章。上游是 `readConfig?.splitLongChapter ?: true` 的派生值，
   * 鸿蒙端由 TxtFileAdapter 在解析前用同一判据显式写入（模块加载时读不到全局设置）。
   */
  private splitLongChapterFlag: boolean = false;

  /**
   * 上游 Book.kt 的 transient 目录名缓存（getFolderName 首次计算后回写；@IgnoredOnParcel，不入库）。
   * 本端手写 JSON 序列化，不会写进 read_config/book 行。
   */
  folderName: string | null = null;
  /** 本地文件是否在上次解析后被修改过（上游 isLocalModified() 的 File.mtime 判据的内存替身） */
  localModified: boolean = false;

  // ---------------- 兼容旧名（仅 @Prop 之外可用，逐步迁移） ----------------

  /** 兼容旧字段名 groupId，映射到上游 group */
  get groupId(): number {
    return this.group;
  }

  set groupId(value: number) {
    this.group = value;
  }

  /** 兼容旧字段名 orderNum，映射到上游 order */
  get orderNum(): number {
    return this.order;
  }

  set orderNum(value: number) {
    this.order = value;
  }

  // ---------------- 切片版合并进来的实例方法 ----------------
  //
  // 合并前 `service/localBook/import/Models.ets`（Book.copy）与 `service/localBook/Models.ets`
  // （fileCharset / getSplitLongChapter / setSplitLongChapter / isLocalModified）各自持有一份同名 Book，
  // 批 4 把这些方法搬进唯一实体，方法体逐行保留（含 Models.isLocalModified 的「内存标记」判据，
  // 上游是 File(bookUrl).lastModified() > latestChapterTime，鸿蒙端还没有维护 mtime）。

  /** Kotlin data class `copy(...)`：未出现的字段沿用原值；不传等价于全量浅拷贝 */
  copy(patch: BookPatch | null = null): Book {
    const p: BookPatch = patch === null ? {} : patch;
    const book = new Book();
    book.bookUrl = p.bookUrl !== undefined ? p.bookUrl : this.bookUrl;
    book.tocUrl = p.tocUrl !== undefined ? p.tocUrl : this.tocUrl;
    book.origin = p.origin !== undefined ? p.origin : this.origin;
    book.originName = p.originName !== undefined ? p.originName : this.originName;
    book.name = p.name !== undefined ? p.name : this.name;
    book.author = p.author !== undefined ? p.author : this.author;
    book.kind = p.kind !== undefined ? p.kind : this.kind;
    book.customTag = p.customTag !== undefined ? p.customTag : this.customTag;
    book.coverUrl = p.coverUrl !== undefined ? p.coverUrl : this.coverUrl;
    book.customCoverUrl = p.customCoverUrl !== undefined ? p.customCoverUrl : this.customCoverUrl;
    book.intro = p.intro !== undefined ? p.intro : this.intro;
    book.customIntro = p.customIntro !== undefined ? p.customIntro : this.customIntro;
    book.remark = p.remark !== undefined ? p.remark : this.remark;
    book.charset = p.charset !== undefined ? p.charset : this.charset;
    book.type = p.type !== undefined ? p.type : this.type;
    book.group = p.group !== undefined ? p.group : this.group;
    book.isPrivate = p.isPrivate !== undefined ? p.isPrivate : this.isPrivate;
    book.latestChapterTitle = p.latestChapterTitle !== undefined ? p.latestChapterTitle : this.latestChapterTitle;
    book.latestChapterTime = p.latestChapterTime !== undefined ? p.latestChapterTime : this.latestChapterTime;
    book.lastCheckTime = p.lastCheckTime !== undefined ? p.lastCheckTime : this.lastCheckTime;
    book.lastCheckCount = p.lastCheckCount !== undefined ? p.lastCheckCount : this.lastCheckCount;
    book.totalChapterNum = p.totalChapterNum !== undefined ? p.totalChapterNum : this.totalChapterNum;
    book.durChapterTitle = p.durChapterTitle !== undefined ? p.durChapterTitle : this.durChapterTitle;
    book.durChapterIndex = p.durChapterIndex !== undefined ? p.durChapterIndex : this.durChapterIndex;
    book.durChapterPos = p.durChapterPos !== undefined ? p.durChapterPos : this.durChapterPos;
    book.durChapterTime = p.durChapterTime !== undefined ? p.durChapterTime : this.durChapterTime;
    book.wordCount = p.wordCount !== undefined ? p.wordCount : this.wordCount;
    book.canUpdate = p.canUpdate !== undefined ? p.canUpdate : this.canUpdate;
    book.disableReadRecord = p.disableReadRecord !== undefined ? p.disableReadRecord : this.disableReadRecord;
    book.order = p.order !== undefined ? p.order : this.order;
    book.originOrder = p.originOrder !== undefined ? p.originOrder : this.originOrder;
    book.variable = p.variable !== undefined ? p.variable : this.variable;
    book.readConfig = p.readConfig !== undefined ? p.readConfig : this.readConfig;
    book.syncTime = p.syncTime !== undefined ? p.syncTime : this.syncTime;
    book.listIntro = p.listIntro !== undefined ? p.listIntro : this.listIntro;
    // 鸿蒙端本地字段与 1.0 兼容字段：Kotlin copy() 也会带上，这里同样保留
    book.id = this.id;
    book.addTime = this.addTime;
    book.readTime = this.readTime;
    book.originType = this.originType;
    book.coverPath = this.coverPath;
    book.splitLongChapterFlag = this.splitLongChapterFlag;
    book.localModified = this.localModified;
    return book;
  }

  /** 上游 `Book.fileCharset()`：charset 为空按 UTF-8 */
  fileCharset(): CharsetCodec {
    return forName(this.charset !== null ? this.charset : 'UTF-8');
  }

  /** 上游 Book.kt:303-309 getSplitLongChapter()/setSplitLongChapter()：经 config.splitLongChapter */
  getSplitLongChapter(): boolean {
    return this.config.splitLongChapter;
  }

  setSplitLongChapter(limitLongContent: boolean): void {
    this.config.splitLongChapter = limitLongContent;
    // 兼容字段：TxtFileAdapter 预置与旧数据仍从这里读（Book.ets 构造/拷贝面未动）
    this.splitLongChapterFlag = limitLongContent;
  }

  /** 上游 `Book.isLocalModified()`：鸿蒙端以内存标记代替 File.mtime 比较 */
  isLocalModified(): boolean {
    return this.localModified;
  }

  // ---------------- 变量读写（上游 BaseBook 默认实现 + RuleDataInterface，A2 变量编辑的 1:1 补齐） ----------------
  //
  // 上游 data/entities/BaseBook.kt:19-40：putVariable 写 variableMap 后回写 GSON JSON、
  // putCustomVariable/getCustomVariable 固定键 "custom"、putBigVariable/getBigVariable 走 RuleBigDataHelp。
  // 本端没有 GSON 与 RuleBigDataHelp：
  //   - variableMap 用 BookChapter.ets:218 readVariables 同款 JSON 读写（与 golden 口径一致）；
  //   - 大变量（≥10000 字符）本端没有文件存储层，与 RuleData.ets 同样落回 variableMap（C 类替身，
  //     可证范围：小变量读写/删除语义与上游一致；失效范围：>9999 字符的变量不走文件，仍在 variable 列）。
  // 返回值语义照抄上游 BaseBook.putVariable：恒 true（上游接口如此）。

  /**
   * 上游 BaseBook.kt:19-24 putVariable：先经父接口改 variableMap，返回 true（写入成功）才回写
   * variable = GSON.toJson(variableMap)。Gson 对空 map 序列化为 "{}"（不是 null）；
   * null 删除且 key 原不存在时父接口返回 false → 不回写，variable 保持原值。
   */
  putVariable(key: string, value: string | null): boolean {
    const variables: Map<string, string> = Book.readVariables(this.variable);
    const keyExist: boolean = variables.has(key);
    if (value === null) {
      variables.delete(key);
    } else {
      variables.set(key, value);
    }
    const shouldWrite: boolean = value !== null || keyExist;
    if (shouldWrite) {
      this.variable = Book.writeVariables(variables);
    }
    return true;
  }

  /** 上游 RuleDataInterface.kt:28-30 getVariable：variableMap 缺失时回落 getBigVariable（本端同为内存表），最终空串 */
  getVariable(key: string): string {
    const variables: Map<string, string> = Book.readVariables(this.variable);
    const value: string | undefined = variables.get(key);
    return value === undefined ? '' : value;
  }

  /** 上游 BaseBook.kt:26-28 putCustomVariable：固定键 "custom" */
  putCustomVariable(value: string | null): void {
    this.putVariable('custom', value);
  }

  /** 上游 BaseBook.kt:30-32 getCustomVariable：固定键 "custom"，缺省空串 */
  getCustomVariable(): string {
    return this.getVariable('custom');
  }

  /** 上游 BaseBook.kt:34-36 putBigVariable：本端无 RuleBigDataHelp 文件层，退回 variableMap（C 类，同 putVariable 注） */
  putBigVariable(key: string, value: string | null): void {
    const variables: Map<string, string> = Book.readVariables(this.variable);
    if (value === null) {
      variables.delete(key);
    } else {
      variables.set(key, value);
    }
    this.variable = variables.size === 0 ? null : Book.writeVariables(variables);
  }

  /** 上游 BaseBook.kt:38-40 getBigVariable：本端无文件层，读内存表，缺失 null */
  getBigVariable(key: string): string | null {
    const variables: Map<string, string> = Book.readVariables(this.variable);
    const value: string | undefined = variables.get(key);
    return value === undefined ? null : value;
  }

  /** variable 列 JSON → Map（与 BookChapter.readVariables 同口径；非 {"k":"v"} 形态返回空表） */
  static readVariables(json: string | null): Map<string, string> {
    const result: Map<string, string> = new Map<string, string>();
    if (json === null || json.length === 0) {
      return result;
    }
    try {
      const parsed: Record<string, string> = JSON.parse(json) as Record<string, string>;
      const keys: string[] = Object.keys(parsed);
      for (let i: number = 0; i < keys.length; i++) {
        const value: string = parsed[keys[i]];
        if (typeof value === 'string') {
          result.set(keys[i], value);
        }
      }
    } catch (err) {
      return result;
    }
    return result;
  }

  /** Map → variable 列 JSON（与 BookChapter.writeVariables 同口径） */
  static writeVariables(variables: Map<string, string>): string {
    const plain: Record<string, string> = {};
    variables.forEach((value: string, key: string): void => {
      plain[key] = value;
    });
    return JSON.stringify(plain);
  }

  // ---------------- 工具方法 ----------------

  /**
   * 全量拷贝。Book SQL_UPDATE 会重写整行，所以这里必须覆盖每一个持久化字段，
   * 漏字段等于在保存时把该列清空。
   */
  static copyOf(other: Book): Book {
    const book = new Book();
    // 上游字段
    book.bookUrl = other.bookUrl;
    book.tocUrl = other.tocUrl;
    book.origin = other.origin;
    book.originName = other.originName;
    book.name = other.name;
    book.author = other.author;
    book.kind = other.kind;
    book.customTag = other.customTag;
    book.coverUrl = other.coverUrl;
    book.customCoverUrl = other.customCoverUrl;
    book.intro = other.intro;
    book.customIntro = other.customIntro;
    book.remark = other.remark;
    book.charset = other.charset;
    book.type = other.type;
    book.group = other.group;
    book.isPrivate = other.isPrivate;
    book.latestChapterTitle = other.latestChapterTitle;
    book.latestChapterTime = other.latestChapterTime;
    book.lastCheckTime = other.lastCheckTime;
    book.lastCheckCount = other.lastCheckCount;
    book.totalChapterNum = other.totalChapterNum;
    book.durChapterTitle = other.durChapterTitle;
    book.durChapterIndex = other.durChapterIndex;
    book.durChapterPos = other.durChapterPos;
    book.durChapterTime = other.durChapterTime;
    book.wordCount = other.wordCount;
    book.canUpdate = other.canUpdate;
    book.disableReadRecord = other.disableReadRecord;
    book.order = other.order;
    book.originOrder = other.originOrder;
    book.variable = other.variable;
    book.readConfig = other.readConfig === null ? null : ReadConfig.copyOf(other.readConfig);
    book.syncTime = other.syncTime;
    book.listIntro = other.listIntro;
    // 本地字段
    book.id = other.id;
    book.addTime = other.addTime;
    book.readTime = other.readTime;
    // 兼容 1.0 字段
    book.originType = other.originType;
    book.coverPath = other.coverPath;
    return book;
  }

  // ---------------- 净化开关（对齐上游 Book.kt 的实例方法） ----------------
  //
  // 上游 data/entities/Book.kt:254 getUseReplaceRule(defaultReplaceEnabled) / :270 getReSegment()。
  // 鸿蒙端原先写在 service/BookContentAdapter.ets 的顶层函数里（bookUseReplaceRule / bookReSegment），
  // 批 2 按上游改回实体实例方法，方法体逐行照搬，调用点改为 book.getX(...)。

  /** 上游 Book.getUseReplaceRule：readConfig.useReplaceRule 优先，图片类 / 本地 epub 默认关闭净化 */
  getUseReplaceRule(defaultReplaceEnabled: boolean): boolean {
    const useReplaceRule: boolean | null = this.config.useReplaceRule;
    if (useReplaceRule !== null) {
      return useReplaceRule;
    }
    //图片类书源 epub本地 默认关闭净化
    if (Book.isImage(this) || Book.isEpub(this)) {
      return false;
    }
    return defaultReplaceEnabled;
  }

  /** 上游 Book.getReSegment：readConfig 为空等同于关闭 */
  getReSegment(): boolean {
    return this.config.reSegment === true;
  }

  // ---------------- 上游 Book.kt 成员访问器（成组补齐，方法名/签名逐字对齐） ----------------
  //
  // 上游 38 个 `fun (get|set)[A-Z]` 全部是 Book 成员方法，经 `val config`（Book.kt:197-204）读写
  // ReadConfig 的字段。本端原先只有 4 个（splitLongChapter / useReplaceRule / reSegment），
  // 其余 34 个在此补齐；config 懒建语义见上方 get config()。

  /** 上游 Book.kt:179 getRealAuthor()：去掉「作者：」前缀 */
  getRealAuthor(): string {
    return this.author.replace(new RegExp('^\\s*作\\s*者[:：\\s]+|\\s+著'), '');
  }

  /** 上游 Book.kt:181 getUnreadChapterNum()：max(simulatedTotalChapterNum() - durChapterIndex - 1, 0) */
  getUnreadChapterNum(): number {
    return Math.max(this.simulatedTotalChapterNum() - this.durChapterIndex - 1, 0);
  }

  /** 上游 Book.kt:183 getDisplayCover()：自定义封面为空则用 coverUrl */
  getDisplayCover(): string | null {
    const custom: string | null = this.customCoverUrl;
    if (custom !== null && custom.length > 0) {
      return custom;
    }
    return this.coverUrl;
  }

  /** 上游 Book.kt:185 getDisplayIntro()：自定义简介为空则用 intro */
  getDisplayIntro(): string | null {
    const custom: string | null = this.customIntro;
    if (custom !== null && custom.length > 0) {
      return custom;
    }
    return this.intro;
  }

  /** 上游 Book.kt:207-214 音频片头（秒） */
  setOpenCredits(openCredits: number): void {
    this.config.openCredits = openCredits;
  }

  getOpenCredits(): number {
    return this.config.openCredits;
  }

  /** 上游 Book.kt:216-223 音频片尾（秒） */
  setCloseCredits(closeCredits: number): void {
    this.config.closeCredits = closeCredits;
  }

  getCloseCredits(): number {
    return this.config.closeCredits;
  }

  /** 上游 Book.kt:225-232 音频播放模式（books 表持久化的 ordinal） */
  setPlayMode(playMode: number): void {
    this.config.playMode = playMode;
  }

  getPlayMode(): number {
    return this.config.playMode;
  }

  /** 上游 Book.kt:234-241 音频增益（mB） */
  setAudioGain(audioGain: number): void {
    this.config.audioGain = audioGain;
  }

  getAudioGain(): number {
    return this.config.audioGain;
  }

  /** 上游 Book.kt:242-248 目录倒序 */
  setReverseToc(reverseToc: boolean): void {
    this.config.reverseToc = reverseToc;
  }

  getReverseToc(): boolean {
    return this.config.reverseToc;
  }

  /** 上游 Book.kt:250-252 setUseReplaceRule：null 表示跟随全局，因此接受 boolean */
  setUseReplaceRule(useReplaceRule: boolean): void {
    this.config.useReplaceRule = useReplaceRule;
  }

  /** 上游 Book.kt:266-272 setReSegment */
  setReSegment(reSegment: boolean): void {
    this.config.reSegment = reSegment;
  }

  /** 上游 Book.kt:274-285 setPageAnim/getPageAnim */
  setPageAnim(pageAnim: number | null): void {
    this.config.pageAnim = pageAnim;
  }

  /**
   * 上游 Book.kt:278-285：
   *   pageAnim ?: (type and BookType.image > 0 ? PageAnim.scrollPageAnim : ReadBookConfig.pageAnim)；
   *   若结果 < 0 再回落到 ReadBookConfig.pageAnim。
   * 翻页动画常量取 constant/PageAnim.ets（scrollPageAnim=3、coverPageAnim=0）；ReadBookConfig 会反向
   * import 数据层，不能引，故「全局默认」取 PageAnim.coverPageAnim（= ReadBookConfig.ets:187 pageAnim 初值 0）。
   * 属本端受限：全局翻页动画被用户改过时这里仍按 0 回落，接线时改为注入全局默认值。
   */
  getPageAnim(): number {
    const globalPageAnim: number = PageAnim.coverPageAnim;
    let pageAnim: number = this.config.pageAnim === null
      ? (Book.isType(this, BookType.image) ? PageAnim.scrollPageAnim : globalPageAnim)
      : this.config.pageAnim;
    if (pageAnim < 0) {
      pageAnim = globalPageAnim;
    }
    return pageAnim;
  }

  /** 上游 Book.kt:287-293 图片样式 */
  setImageStyle(imageStyle: string | null): void {
    this.config.imageStyle = imageStyle;
  }

  getImageStyle(): string | null {
    return this.config.imageStyle;
  }

  /** 上游 Book.kt:295-301 TTS 引擎 */
  setTtsEngine(ttsEngine: string | null): void {
    this.config.ttsEngine = ttsEngine;
  }

  getTtsEngine(): string | null {
    return this.config.ttsEngine;
  }

  /** 上游 Book.kt:312-318 模拟阅读开关 */
  setReadSimulating(readSimulating: boolean): void {
    this.config.readSimulating = readSimulating;
  }

  getReadSimulating(): boolean {
    return this.config.readSimulating;
  }

  /** 上游 Book.kt:321-323 setStartDate：LocalDate → 存 yyyy-MM-dd 字符串 */
  setStartDate(startDate: string | null): void {
    this.config.startDate = startDate;
  }

  /**
   * 上游 Book.kt:325-336 getStartDate：非模拟或未设置时返回今天；解析失败也返回今天。
   * 本端 startDate 已是 yyyy-MM-dd 字符串，解析等价于「能否切成三段数字」。
   */
  getStartDate(): string {
    if (!this.config.readSimulating || this.config.startDate === null) {
      return Book.todayString();
    }
    const parsed: string | null = Book.normalizeDate(this.config.startDate);
    return parsed === null ? Book.todayString() : parsed;
  }

  /** 上游 Book.kt:338-345 setStartChapter/getStartChapter：非模拟时读当前进度 */
  setStartChapter(startChapter: number): void {
    this.config.startChapter = startChapter;
  }

  getStartChapter(): number {
    if (this.config.readSimulating) {
      const value: number | null = this.config.startChapter;
      return value === null ? 0 : value;
    }
    return this.durChapterIndex;
  }

  /** 上游 Book.kt:347-353 翻译阅读 */
  setTranslationMode(enabled: boolean): void {
    this.config.translationMode = enabled;
  }

  getTranslationMode(): boolean {
    return this.config.translationMode;
  }

  /** 上游 Book.kt:356-362 每日章节数 */
  setDailyChapters(dailyChapters: number): void {
    this.config.dailyChapters = dailyChapters;
  }

  getDailyChapters(): number {
    return this.config.dailyChapters;
  }

  /** 上游 Book.kt:364-366 getDelTag(tag)：按位与非零即已删 */
  getDelTag(tag: number): boolean {
    return (this.config.delTag & tag) === tag;
  }

  /** 上游 Book.kt:376-383 getFolderName：缓存优先，未命中走 getFolderNameNoCache */
  getFolderName(): string {
    const cached: string | null = this.folderName;
    if (cached !== null) {
      return cached;
    }
    const computed: string = this.getFolderNameNoCache();
    this.folderName = computed;
    return computed;
  }

  /** 上游 help/book/BookExtensions.kt:609-613 getFolderNameNoCache：书名去非法字符取前 9 位 + md5Encode16(bookUrl) */
  getFolderNameNoCache(): string {
    const cleaned: string = this.name.replace(new RegExp('[\\\\/:*?"<>|.]', 'g'), '');
    const prefix: string = cleaned.substring(0, Math.min(9, cleaned.length));
    return prefix + md5Encode16(this.bookUrl);
  }

  // ---------------- 上游扩展函数（BookExtensions.kt）在 ArkTS 无扩展，按成员方法落 ----------------
  //
  // 与 getUseReplaceRule/getReSegment 同样的处理（本仓既有先例：help/book/BookExtensions 未移植，
  // 上游扩展函数改回实体成员方法，保证数据面 1:1 的调用形态）。

  /** 上游 help/book/BookExtensions.kt:734-736 readSimulating()：config.readSimulating */
  readSimulating(): boolean {
    return this.config.readSimulating;
  }

  /**
   * 上游 help/book/BookExtensions.kt:710-731 simulatedTotalChapterNum()：
   * 非模拟 → totalChapterNum；模拟 → min(totalChapterNum, max(0, startChapter + days * dailyChapters))，
   * days = 起始日期到今天的天数 + 1（无起始日期/解析失败按 1）。
   */
  simulatedTotalChapterNum(): number {
    if (!this.config.readSimulating) {
      return this.totalChapterNum;
    }
    const todayDay: number = Book.dayNumber(Book.todayString());
    let daysPassed: number = 1;
    const startDate: string | null = this.config.startDate;
    if (startDate !== null) {
      const startDay: number = Book.dayNumber(startDate);
      daysPassed = startDay < 0 ? 1 : (todayDay - startDay) + 1;
    }
    const startChapter: number = this.config.startChapter === null ? 0 : this.config.startChapter;
    const chaptersToUnlock: number = Math.max(0, startChapter + daysPassed * this.config.dailyChapters);
    return Math.min(this.totalChapterNum, chaptersToUnlock);
  }

  /** 本地日期 yyyy-MM-dd（对齐上Clock.System.todayIn 的本地时区语义） */
  private static todayString(): string {
    const now: Date = new Date();
    return Book.pad2(now.getFullYear()) + '-' + Book.pad2(now.getMonth() + 1) + '-'
      + Book.pad2(now.getDate());
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + value : '' + value;
  }

  /** yyyy-MM-dd → 自 1970-01-01 的 UTC 日序号；非法返回 -1（对齐上游解析失败分支） */
  private static dayNumber(text: string): number {
    const parts: string[] = text.split('-');
    if (parts.length < 3) {
      return -1;
    }
    const year: number = Number(parts[0]);
    const month: number = Number(parts[1]);
    const day: number = Number(parts[2]);
    if (isNaN(year) || isNaN(month) || isNaN(day) || month < 1 || month > 12 || day < 1 || day > 31) {
      return -1;
    }
    return Math.floor(Date.UTC(year, month - 1, day) / 86400000);
  }

  /** 日期规范化：合法则原样返回（补齐前导零），非法返回 null */
  private static normalizeDate(text: string): string | null {
    const day: number = Book.dayNumber(text);
    if (day < 0) {
      return null;
    }
    const parts: string[] = text.split('-');
    return Book.pad2(Number(parts[0])) + '-' + Book.pad2(Number(parts[1])) + '-' + Book.pad2(Number(parts[2]));
  }

  /** 类型位判定，对应上游 Book.isType：type 与目标位按位与非零即命中 */
  static isType(book: Book, bookType: number): boolean {
    return (book.type & bookType) > 0;
  }

  /** 是否本地书籍，对应上游 Book.isLocal；type 为 0 的旧数据回落到 origin 判断 */
  static isLocal(book: Book): boolean {
    if (book.type === 0) {
      return book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag);
    }
    return Book.isType(book, BookType.local);
  }

  // ---------------- 本地格式判定（对齐上游 help/book/BookExtensions.kt） ----------------
  //
  // 上游的格式判定一律只认 originName 的扩展名，这里原样照抄，不要改成按书名或 bookUrl 判断：
  // 本地书导入时 originName 存的是带扩展名的完整文件名（见 ImportService.importOne），
  // 去掉扩展名会让 isEpub / isLocalTxt 等全部失效，parserOf 就会给 EPUB 选错解析器。

  /** 是否本地 txt，对应上游 Book.isLocalTxt */
  static isLocalTxt(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.txt');
  }

  /** 是否本地 epub，对应上游 Book.isEpub */
  static isEpub(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.epub');
  }

  /** 是否本地 umd，对应上游 Book.isUmd */
  static isUmd(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.umd');
  }

  /** 是否本地 pdf，对应上游 Book.isPdf */
  static isPdf(book: Book): boolean {
    return Book.isLocal(book) && Book.endsWithIgnoreCase(book.originName, '.pdf');
  }

  /** 是否本地 mobi / azw3 / azw，对应上游 Book.isMobi */
  static isMobi(book: Book): boolean {
    return Book.isLocal(book) && (Book.endsWithIgnoreCase(book.originName, '.mobi') ||
      Book.endsWithIgnoreCase(book.originName, '.azw3') ||
      Book.endsWithIgnoreCase(book.originName, '.azw'));
  }

  /** 是否有声书，对应上游 Book.isAudio */
  static isAudio(book: Book): boolean {
    return Book.isType(book, BookType.audio);
  }

  /** 是否漫画，对应上游 Book.isImage */
  static isImage(book: Book): boolean {
    return Book.isType(book, BookType.image);
  }

  /** 是否视频书，对应上游 Book.isVideo */
  static isVideo(book: Book): boolean {
    return Book.isType(book, BookType.video);
  }

  /** 是否在线文本，对应上游 Book.isOnLineTxt */
  static isOnLineTxt(book: Book): boolean {
    return !Book.isLocal(book) && Book.isType(book, BookType.text);
  }

  /** 是否只提供下载服务的网站，对应上游 Book.isWebFile */
  static isWebFile(book: Book): boolean {
    return Book.isType(book, BookType.webFile);
  }

  /** 是否更新失败，对应上游 Book.isUpError */
  static isUpError(book: Book): boolean {
    return Book.isType(book, BookType.updateError);
  }

  /** 是否从压缩包解压而来，对应上游 Book.isArchive */
  static isArchive(book: Book): boolean {
    return Book.isType(book, BookType.archive);
  }

  /** 是否未正式加入书架的临时阅读书籍，对应上游 Book.isNotShelf */
  static isNotShelf(book: Book): boolean {
    return Book.isType(book, BookType.notShelf);
  }

  /** 展示用封面，对应上游 getDisplayCover：customCoverUrl 优先，其次 coverUrl */
  static displayCover(book: Book): string {
    const custom: string | null = book.customCoverUrl;
    if (custom !== null && custom.length > 0) {
      return custom;
    }
    const cover: string | null = book.coverUrl;
    return cover === null ? '' : cover;
  }

  /**
   * 由上游 origin/type/bookUrl 推导 1.0 的本地格式枚举，是 originType 字段的读侧同步点。
   * 判定顺序与上游一致：先 isLocal，再 isEpub；本地 epub → LOCAL_EPUB，本地其他 → LOCAL_TXT，非本地 → -1。
   *
   * 中间的 bookUrl 兜底只服务于修复 originName 之前已入库的旧行（那些行的 originName 被去掉了扩展名，
   * 但 bookUrl 末段仍带 .epub）；新导入的书走 isEpub 主路径。旧数据清空后这条分支可以删掉。
   */
  static localFormat(book: Book): number {
    if (!Book.isLocal(book)) {
      return -1;
    }
    if (Book.isEpub(book)) {
      return BookOrigin.LOCAL_EPUB;
    }
    if (Book.endsWithIgnoreCase(Book.baseName(book.bookUrl), '.epub')) {
      return BookOrigin.LOCAL_EPUB;
    }
    return BookOrigin.LOCAL_TXT;
  }

  /** 去掉 query/fragment 后取路径最后一段 */
  static baseName(url: string): string {
    if (url.length === 0) {
      return '';
    }
    let path: string = url;
    const cutIndex: number = url.indexOf('?');
    if (cutIndex >= 0) {
      path = url.substring(0, cutIndex);
    }
    const hashIndex: number = path.indexOf('#');
    if (hashIndex >= 0) {
      path = path.substring(0, hashIndex);
    }
    const slashIndex: number = path.lastIndexOf('/');
    return slashIndex >= 0 ? path.substring(slashIndex + 1) : path;
  }

  static endsWithIgnoreCase(text: string, suffix: string): boolean {
    if (text.length < suffix.length) {
      return false;
    }
    return text.toLowerCase().endsWith(suffix.toLowerCase());
  }
}
