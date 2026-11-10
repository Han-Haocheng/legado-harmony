import { BookOrigin } from '../../common/Constants';
import { BookType } from '../../constant/BookType';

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
 * 书籍实体。字段与上游 `data/entities/Book.kt` 的 data class 主构造逐项对齐
 * （名字、类型、默认值、列语义一一对应），另加三个鸿蒙端本地持久化字段、两个兼容字段和两个兼容访问器。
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
    const useReplaceRule: boolean | null = this.readConfig === null ? null : this.readConfig.useReplaceRule;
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
    return this.readConfig !== null && this.readConfig.reSegment === true;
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
