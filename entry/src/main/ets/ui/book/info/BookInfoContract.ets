/**
 * 书籍详情页契约。上游：ui/book/info/BookInfoContract.kt（397 行）
 *
 * 逐段对应关系：
 *   BookInfoBookUi / BookInfoSourceUi        → 同名类
 *   BookInfoUiState                          → 同名类（只保留本波次真正填得出来的字段，
 *                                                        省略的字段在类注释里逐条列出原因）
 *   sealed interface BookInfoSheet           → BookInfoSheetKind + BookInfoSheet
 *   sealed interface BookInfoDialog          → BookInfoDialogKind + BookInfoDialog
 *   sealed interface BookInfoIntent          → BookInfoIntentKind + BookInfoIntent
 *   sealed interface BookInfoEffect          → BookInfoEffectKind + BookInfoEffect
 *   enum BookInfoMenuAction                  → 同名枚举，值逐字对齐
 *   ChangeSourceMigrationOptions（domain 包） → 同名类，9 个开关逐一对应
 *
 * ArkTS 没有 sealed interface / data class：上游「一个 data class 一种意图」改为
 * 「一个 kind 枚举 + 一个带载荷字段的类」，字段名沿用上游命名。
 */

import { BookshelfConflict, ConflictBookSummary } from '../../../domain/usecase/AddToBookshelfUseCase';
import { SearchBook } from '../../../data/entities/SearchBook';
import { ReadRecordTimelineDay } from '../../../data/entities/readRecord/ReadRecordTimelineDay';

/** 上游 BookInfoBookUi：详情页只读的书籍投影 */
export class BookInfoBookUi {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  origin: string = '';
  originName: string = '';
  coverPath: string | null = null;
  group: number = 0;
  isLocal: boolean = false;
  type: number = 0;
  canUpdate: boolean = true;
  disableReadRecord: boolean = false;
  durChapterTitle: string | null = null;
  latestChapterTitle: string | null = null;
  totalChapterNum: number = 0;
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  remark: string | null = null;
  intro: string | null = null;
  /** 本地文本书的超长章节拆分开关（上游 book.getSplitLongChapter()，经 config.splitLongChapter 派生） */
  splitLongChapter: boolean = true;
  /** 书籍自定义标签（#446 L8；上游 Book.customTag 原文，空串 = 未设置，UI 空值回退 '--'） */
  customTag: string = '';
}

/** 上游 BookInfoSourceUi：当前书源能不能登录 / 有没有自定义按钮 */
export class BookInfoSourceUi {
  sourceUrl: string = '';
  hasLogin: boolean = false;
  hasCustomButton: boolean = false;
}

/**
 * 详情页状态。上游 BookInfoUiState 的字段里，以下这些本波次**没有对应能力**，故不设字段
 * （不是忘了，是不想留永远为空的假字段）：
 *   webFiles 相关 —— 鸿蒙侧还没有网页书文件导入；ArchiveEntries 已随 Wave2 落地（A6）。
 *   highlightedTags / kindLabels 由标签规则仓库算，标签规则页还没移植；
 *   readRecordTimelineDays / readRecordTotalTime 已随 Wave2 落地（A1，ReadRecordRepository）；
 *   characters / knowledgeEntries / recentEvents —— 知识/事件数据层已移植
 *   （ui/book/knowledge，agent-7 交付 2,659 行），本页只保留「进入知识页」的入口（集成接线 agent-4），
 *   列表/详情在知识页内；relatedBooks 已随 Wave2 落地（A10 作者其它作品）；
 *   private* / showPrivatePasswordDialog —— 私密内容网关未移植；
 *   bookInfoFollowCoverColor / bookInfoNetworkCoverBackground / defaultCover 等封面设置
 *   —— 封面设置网关（ui/config/coverConfig）归设置波次。
 */
export class BookInfoUiState {
  book: BookInfoBookUi | null = null;
  hasChapters: boolean = false;
  /**
   * 章节数展示值：优先用书籍行的 totalChapterNum，行上为 0（本地书补目录未落库/在线书未解析）时
   * 退回本次实际读到的目录长度。0 表示确实不知道，界面显示「章节数未知」。
   */
  chapterCount: number = 0;
  tocLoadFailed: boolean = false;
  /**
   * 本地书但源文件读不到（备份恢复只带回书籍行，文件在 filesDir/books 下没随备份走）。
   * 真值来自 model/localBook/LocalBookSource.kindOf，不用"目录为空"反推——那是两回事：
   * 文件在、只是没解析过，会自动补解析（见 BookInfoViewModel.parseLocalChapters）。
   */
  localFileMissing: boolean = false;
  groupNames: string | null = null;
  hasCustomGroup: boolean = false;
  inBookshelf: boolean = false;
  bookSourceUi: BookInfoSourceUi | null = null;
  isTocLoading: boolean = false;
  isBusy: boolean = false;
  deleteAlertEnabled: boolean = true;
  deleteOriginal: boolean = false;
  sheet: number = 0;
  dialog: number = 0;
  /** 简介里去掉 HTML 标签后的纯文本（上游是 WebView 渲染 HTML，见 BookInfoScreen 文件头说明） */
  introText: string = '';
  /** 换源面板的候选源数量，用于按钮文案 */
  candidateSourceCount: number = 0;
  /** 加入书架时发现的疑似重复；非空时由冲突 Sheet 决定共存还是迁移（上游 BookInfoUiState.shelfConflict :58） */
  shelfConflict: BookshelfConflict | null = null;
  /** 冲突处理进行中（上游 isResolvingShelfConflict :59） */
  isResolvingShelfConflict: boolean = false;
  /** 书架里同一部作品的其他副本（上游 shelfDuplicates :71） */
  shelfDuplicates: ConflictBookSummary[] = [];
  /** 当前副本累计阅读时长（毫秒）。上游 BookInfoUiState.readRecordTotalTime :33 */
  readRecordTotalTime: number = 0;
  /** 当前副本按天时间线。上游 BookInfoUiState.readRecordTimelineDays :34-35 */
  readRecordTimelineDays: ReadRecordTimelineDay[] = [];
  /** 作者其它作品 / 关联书籍模块。上游 BookInfoUiState.relatedBooks :39 */
  relatedBooks: RelatedBooksUi[] = [];
  /** 详情页日志面板开关（上游 UiState.showAppLogSheet :68；面板本体随 notPorted 提示） */
  showAppLogSheet: boolean = false;
  /** 私密标记（上游 UiState.bookPrivate :64；网关未移植，常 false，菜单文案随它翻转） */
  bookPrivate: boolean = false;
}

/** 上游 ui/widget/components/variable/VariableEditor.kt:17-22 VariableEditorUiState（4 字段逐字对齐） */
export class VariableEditorUiState {
  title: string = '';
  key: string = '';
  value: string = '';
  comment: string = '';
}

/**
 * 上游 BookInfoContract.kt:187-193 RelatedBooksUi：key/title/url/resolvedUrl/books。
 * books 用 SearchBook[]（ImmutableList 的 ArkTS 形态）。
 */
export class RelatedBooksUi {
  key: string = '';
  title: string = '';
  url: string = '';
  resolvedUrl: string = '';
  books: SearchBook[] = [];
}

/** 上游 BookInfoContract.kt:165-169 ArchiveEntries Sheet 载荷（archiveUri/entries/openAfterImport 逐字对齐） */
export class ArchiveEntriesState {
  archiveUri: string = '';
  entries: string[] = [];
  openAfterImport: boolean = false;
}

/** 上游 BookInfoSheet 的种类 */
export enum BookInfoSheetKind {
  NONE = 0,
  COVER_PICKER = 1,
  GROUP_PICKER = 2,
  SOURCE_PICKER = 3,
  READ_RECORD = 4,
  SHELF_DELETE = 5,
  /** 上游 BookInfoSheet.Variable（Contract.kt:170） */
  VARIABLE = 6,
  /** 上游 BookInfoSheet.ArchiveEntries（Contract.kt:165-169） */
  ARCHIVE_ENTRIES = 7
}

/**
 * 上游是 sealed interface + data class 载荷（SourcePicker(oldBook)、WebFiles(...) 等）。
 * 鸿蒙侧用 kind + 载荷字段；本波次只有 SHELF_DELETE 需要载荷（是否连带删除原件）。
 */
export class BookInfoSheet {
  kind: BookInfoSheetKind = BookInfoSheetKind.NONE;
  deleteOriginal: boolean = false;
  /** VARIABLE 载荷：上游 BookInfoSheet.Variable(editor) 的 editor */
  editor: VariableEditorUiState | null = null;
  /** ARCHIVE_ENTRIES 载荷：上游 BookInfoSheet.ArchiveEntries(archiveUri, entries, openAfterImport) */
  archive: ArchiveEntriesState | null = null;

  static of(kind: BookInfoSheetKind): BookInfoSheet {
    const sheet: BookInfoSheet = new BookInfoSheet();
    sheet.kind = kind;
    return sheet;
  }
}

/** 上游 BookInfoDialog 的种类（本波次只有编辑备注） */
export enum BookInfoDialogKind {
  NONE = 0,
  EDIT_REMARK = 1
}

export class BookInfoDialog {
  kind: BookInfoDialogKind = BookInfoDialogKind.NONE;
  remark: string = '';
}

/** 上游 BookInfoIntent 的种类 */
export enum BookInfoIntentKind {
  DISMISS_SHEET = 0,
  DISMISS_DIALOG = 1,
  MENU_ACTION = 2,
  AUTHOR_CLICK = 3,
  BOOK_NAME_CLICK = 4,
  ORIGIN_CLICK = 5,
  READ_CLICK = 6,
  SHELF_CLICK = 7,
  TOC_CLICK = 8,
  COVER_CLICK = 9,
  COVER_LONG_CLICK = 10,
  GROUP_CLICK = 11,
  CHANGE_SOURCE_CLICK = 12,
  READ_RECORD_CLICK = 13,
  REMARK_CLICK = 14,
  UPDATE_REMARK = 15,
  SELECT_GROUP = 16,
  SELECT_COVER = 17,
  SHELF_DELETE_CONFIRM = 18,
  REPLACE_WITH_SOURCE = 19,
  ADD_SOURCE_AS_NEW_BOOK = 20,
  PICK_SOURCE_CANDIDATE = 21,
  REFRESH_BOOK = 22,
  /** 集成接线（agent-4）：打开书籍知识页（上游 onOpenKnowledgeList 入口） */
  OPEN_KNOWLEDGE = 23,
  /** 书架冲突 Sheet：不处理直接收起（上游 DismissShelfConflict，Contract :229） */
  DISMISS_SHELF_CONFLICT = 24,
  /** 跳到冲突的在架书籍（上游 OpenShelfConflictBook，Contract :230） */
  OPEN_SHELF_CONFLICT_BOOK = 25,
  /** 删除 Sheet：切到同名同作者的其他副本（上游 OpenShelfDuplicate，Contract :234） */
  OPEN_SHELF_DUPLICATE = 26,
  /** 冲突解决：共存（上游 CoexistWithShelfConflict，Contract :237） */
  COEXIST_WITH_SHELF_CONFLICT = 27,
  /** 冲突解决：迁移（上游 MigrateShelfConflict，Contract :243） */
  MIGRATE_SHELF_CONFLICT = 28,
  /** 变量编辑：草稿更新（上游 UpdateVariable，Contract.kt:199） */
  UPDATE_VARIABLE = 29,
  /** 变量编辑：保存并关闭（上游 SaveVariable，Contract.kt:200） */
  SAVE_VARIABLE = 30,
  /** 压缩包条目导入（上游 SelectArchiveEntry，Contract.kt:262-266） */
  SELECT_ARCHIVE_ENTRY = 31,
  /** 关联书籍点击（上游 RelatedBookClick，Contract.kt:268） */
  RELATED_BOOK_CLICK = 32,
  /** 关联书籍 More（上游 RelatedBooksMore，Contract.kt:269） */
  RELATED_BOOKS_MORE = 33
}

/** 上游 BookInfoIntent：一个 kind + 该 kind 需要的载荷字段 */
export class BookInfoIntent {
  kind: BookInfoIntentKind = BookInfoIntentKind.DISMISS_SHEET;
  action: number = 0;
  groupId: number = 0;
  coverUrl: string = '';
  remark: string = '';
  deleteOriginal: boolean = false;
  /** REPLACE_WITH_SOURCE / ADD_SOURCE_AS_NEW_BOOK 的载荷：书源主键与命中的搜索条目 */
  sourceUrl: string = '';
  searchBookUrl: string = '';
  searchBookName: string = '';
  searchBookAuthor: string = '';
  searchBookKind: string = '';
  searchBookIntro: string = '';
  searchBookCover: string = '';
  searchBookLastChapter: string = '';
  searchBookWordCount: string = '';
  /** REPLACE_WITH_SOURCE 的迁移开关（换源面板里的勾选项） */
  options: ChangeSourceMigrationOptions | null = null;
  /** OPEN_SHELF_CONFLICT_BOOK / OPEN_SHELF_DUPLICATE 载荷：冲突涉及的另一副本 */
  summary: ConflictBookSummary | null = null;
  /** COEXIST_WITH_SHELF_CONFLICT / MIGRATE_SHELF_CONFLICT 载荷：在架已有作品主键 */
  existingBookUrl: string = '';
  /** UPDATE_VARIABLE 载荷：编辑中的变量文本（上游 UpdateVariable(value)） */
  value: string = '';
  /** SELECT_ARCHIVE_ENTRY / RELATED_BOOKS_MORE 载荷：压缩包 uri / 模块 resolvedUrl */
  archiveUri: string = '';
  entryName: string = '';
  openAfterImport: boolean = false;
  resolvedUrl: string = '';
  /** RELATED_BOOK_CLICK 载荷：命中的搜索条目（上游 RelatedBookClick(book)） */
  relatedBook: SearchBook | null = null;

  static of(kind: BookInfoIntentKind): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = kind;
    return intent;
  }

  /** 集成接线（agent-4）：书籍知识页入口（上游 BookInfoEditScreen 的「书籍知识」卡片） */
  static openKnowledge(): BookInfoIntent {
    return BookInfoIntent.of(BookInfoIntentKind.OPEN_KNOWLEDGE);
  }

  static menu(action: number): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.MENU_ACTION;
    intent.action = action;
    return intent;
  }

  static selectGroup(groupId: number): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.SELECT_GROUP;
    intent.groupId = groupId;
    return intent;
  }

  static updateRemark(remark: string): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.UPDATE_REMARK;
    intent.remark = remark;
    return intent;
  }

  /** 上游 UpdateVariable(value)（Contract.kt:199） */
  static updateVariable(value: string): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.UPDATE_VARIABLE;
    intent.value = value;
    return intent;
  }

  /** 上游 SaveVariable（Contract.kt:200） */
  static saveVariable(): BookInfoIntent {
    return BookInfoIntent.of(BookInfoIntentKind.SAVE_VARIABLE);
  }

  /** 上游 SelectArchiveEntry(archiveUri, entryName, openAfterImport)（Contract.kt:262-266） */
  static selectArchiveEntry(archiveUri: string, entryName: string, openAfterImport: boolean): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.SELECT_ARCHIVE_ENTRY;
    intent.archiveUri = archiveUri;
    intent.entryName = entryName;
    intent.openAfterImport = openAfterImport;
    return intent;
  }

  /** 上游 RelatedBookClick(book: SearchBook)（Contract.kt:268） */
  static relatedBookClick(book: SearchBook): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.RELATED_BOOK_CLICK;
    intent.relatedBook = book;
    return intent;
  }

  /** 上游 RelatedBooksMore(title, url)（Contract.kt:269） */
  static relatedBooksMore(resolvedUrl: string): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.RELATED_BOOKS_MORE;
    intent.resolvedUrl = resolvedUrl;
    return intent;
  }

  static selectCover(coverUrl: string): BookInfoIntent {
    const intent: BookInfoIntent = new BookInfoIntent();
    intent.kind = BookInfoIntentKind.SELECT_COVER;
    intent.coverUrl = coverUrl;
    return intent;
  }
}

/** 上游 BookInfoEffect 的种类 */
export enum BookInfoEffectKind {
  SHOW_MESSAGE = 0,
  FINISH = 1,
  OPEN_BOOK_INFO_EDIT = 2,
  OPEN_TOC = 3,
  OPEN_READER = 4,
  OPEN_BOOK_SOURCE_EDIT = 5,
  OPEN_SOURCE_LOGIN = 6,
  COPY_TEXT = 7,
  OPEN_SEARCH = 8,
  /**
   * 书籍知识（角色/事件/知识条目）。集成接线（agent-4）：上游 BookInfoEffect.OpenKnowledgeList，
   * 由详情页跳到知识列表页（MainRouteBookKnowledgeList(bookUrl)）。
   */
  OPEN_KNOWLEDGE = 9,
  /** 跳到另一本书的详情页（上游 BookInfoEffect.NavigateToBookInfo，Contract :319-324） */
  NAVIGATE_TO_BOOK_INFO = 10,
  /** 跳到发现页（上游 BookInfoEffect.NavigateToExploreShow，Contract :325-330） */
  NAVIGATE_TO_EXPLORE_SHOW = 11
}

/** 上游 BookInfoEffect：一次性副作用，由宿主（BookInfoRouteScreen）执行 */
export class BookInfoEffect {
  kind: BookInfoEffectKind = BookInfoEffectKind.SHOW_MESSAGE;
  message: string = '';
  text: string = '';
  bookUrl: string = '';
  sourceUrl: string = '';
  /** OPEN_READER 的载荷：是否在书架、目录是否变过 */
  inBookshelf: boolean = false;
  chapterChanged: boolean = false;
  /** NAVIGATE_TO_BOOK_INFO 载荷：目标书籍入参（上游 NavigateToBookInfo name/author/origin/coverPath） */
  navName: string = '';
  navAuthor: string = '';
  navOrigin: string = '';
  navCoverPath: string = '';
  /** NAVIGATE_TO_EXPLORE_SHOW 载荷：上游 NavigateToExploreShow(title, sourceUrl, exploreUrl) */
  navTitle: string = '';
  navExploreUrl: string = '';

  static message(message: string): BookInfoEffect {
    const effect: BookInfoEffect = new BookInfoEffect();
    effect.kind = BookInfoEffectKind.SHOW_MESSAGE;
    effect.message = message;
    return effect;
  }

  static of(kind: BookInfoEffectKind): BookInfoEffect {
    const effect: BookInfoEffect = new BookInfoEffect();
    effect.kind = kind;
    return effect;
  }
}

/** 上游 enum BookInfoMenuAction：值逐字对齐（顺序也一致） */
export enum BookInfoMenuAction {
  CUSTOM_BUTTON = 0,
  EDIT = 1,
  SHARE = 2,
  UPLOAD = 3,
  SYNC_REMOTE = 4,
  REFRESH = 5,
  READ_RECORD = 6,
  TOGGLE_READ_RECORD_DISABLED = 7,
  LOGIN = 8,
  TOP = 9,
  SET_SOURCE_VARIABLE = 10,
  SET_BOOK_VARIABLE = 11,
  COPY_BOOK_URL = 12,
  COPY_TOC_URL = 13,
  TOGGLE_CAN_UPDATE = 14,
  TOGGLE_SPLIT_LONG_CHAPTER = 15,
  TOGGLE_DELETE_ALERT = 16,
  CLEAR_CACHE = 17,
  SHOW_LOG = 18,
  TOGGLE_PRIVATE = 19
}

/**
 * 换源迁移开关。上游：domain/usecase/ChangeBookSourceUseCase.kt 的 ChangeSourceMigrationOptions。
 * 9 个开关顺序与默认值逐字对齐。
 */
export class ChangeSourceMigrationOptions {
  migrateChapters: boolean = true;
  migrateReadingProgress: boolean = true;
  migrateGroup: boolean = true;
  migrateCover: boolean = true;
  migrateCategory: boolean = true;
  migrateRemark: boolean = true;
  migrateAuthor: boolean = true;
  migrateReadConfig: boolean = true;
  deleteDownloadedChapters: boolean = false;

  copyOf(): ChangeSourceMigrationOptions {
    const next: ChangeSourceMigrationOptions = new ChangeSourceMigrationOptions();
    next.migrateChapters = this.migrateChapters;
    next.migrateReadingProgress = this.migrateReadingProgress;
    next.migrateGroup = this.migrateGroup;
    next.migrateCover = this.migrateCover;
    next.migrateCategory = this.migrateCategory;
    next.migrateRemark = this.migrateRemark;
    next.migrateAuthor = this.migrateAuthor;
    next.migrateReadConfig = this.migrateReadConfig;
    next.deleteDownloadedChapters = this.deleteDownloadedChapters;
    return next;
  }
}
