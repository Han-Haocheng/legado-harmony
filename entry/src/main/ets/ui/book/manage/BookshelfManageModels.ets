import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BatchChangeSourcePreviewItem } from '../../../domain/usecase/ChangeBookSourceUseCase';
import { ChangeSourceMigrationOptions } from '../../../domain/model/ChangeSourceMigrationOptions';

/**
 * 书架管理页的数据模型与纯函数，对应上游
 * ui/book/manage/BookshelfManageScreenViewModel.kt 里的 UiState / Intent / Effect / 选择集合运算。
 *
 * 选择集合语义（上游注释明确要求，逐行照抄）：
 *   - 全选只覆盖「当前列表内」的选择，其他分组已选的书保留（跨分组多选）；
 *   - 反选只翻转当前列表内的选择，其他分组不受影响；
 *   - 选中集合以 bookUrl 为准，不按分组分桶。
 */

/** 上游 BookshelfManageScreenUiState（鸿蒙端把不可用的能力先收成编译期字段，见 Controller） */
export class BookshelfManageUiState {
  groupId: number = -1;
  groupName: string = '';
  groupList: BookGroup[] = [];
  books: Book[] = [];
  /** 跨分组选中的书籍 url */
  selectedBookUrls: string[] = [];
  /** 选中 url 解析出的实体（导出 / 删除确认要用实体，不能只有 url） */
  selectedBooks: Book[] = [];
  bookSort: number = 0;
  bookSortOrder: number = 1;
  isDownloadRunning: boolean = false;
  isChangingSource: boolean = false;
  changeSourceProgress: string = '';
  changeSourceMessage: string = '';
  changeSourceError: string = '';
  /** 上游 batchChangePreviewItems：批量换源候选预览列表（波 1 只接纯控制动作，装填入口在波 2/3） */
  batchChangePreviewItems: BatchChangeSourcePreviewItem[] = [];
  /** 上游 batchChangeOptions：本次批量换源的迁移项（换源设置读取，见 Controller.currentChangeSourceOptions） */
  batchChangeOptions: ChangeSourceMigrationOptions = new ChangeSourceMigrationOptions();
  /** 上游 cacheVersion：书籍/缓存变更计数（一次性读改写下同时承担刷新信号） */
  cacheVersion: number = 0;
  /** 删除书架书时是否同时删本地文件（上游 LocalConfig.deleteBookOriginal） */
  deleteBookOriginal: boolean = false;
}

/** 上游选择集合运算：全选（只覆盖可见） */
export function selectionOfSelectVisible(selected: string[], visible: string[]): string[] {
  const result: string[] = [];
  for (const url of selected) {
    if (visible.indexOf(url) < 0) {
      result.push(url);
    }
  }
  for (const url of visible) {
    result.push(url);
  }
  return result;
}

/** 上游选择集合运算：反选（只翻转可见） */
export function selectionOfInvertVisible(selected: string[], visible: string[]): string[] {
  const result: string[] = [];
  for (const url of selected) {
    if (visible.indexOf(url) < 0) {
      result.push(url);
    }
  }
  for (const url of visible) {
    if (selected.indexOf(url) < 0) {
      result.push(url);
    }
  }
  return result;
}

/**
 * 上游 BookshelfManageScreenIntent（sealed interface）的 ArkTS 形态：枚举 kind + 字段类。
 * 波 1 承接 14 个 kind；波 2（issue #140）补数据面 8 个 kind（MOVE_BOOK_ORDER / CHANGE_BOOK_SOURCE /
 * MIGRATE_PREVIEW_ITEM / ADD_PREVIEW_ITEM_TO_SHELF / MIGRATE_ALL_PREVIEW_ITEMS /
 * ADD_ALL_PREVIEW_ITEMS_TO_SHELF / CLEAR_CACHES_FOR_BOOKS / CLEAR_BOOK_CACHE）。
 * 下载/导出执行 intent（StopDownload / ToggleBookDownload / DownloadBooks / SetExport* 等）仍不建 kind。
 */
export enum BookshelfManageIntentKind {
  INITIALIZE = 0,
  CHANGE_GROUP = 1,
  TOGGLE_BOOK_SELECTION = 2,
  SELECT_VISIBLE_BOOKS = 3,
  INVERT_VISIBLE_BOOKS = 4,
  CLEAR_BOOK_SELECTION = 5,
  MOVE_BOOKS_TO_GROUP = 6,
  DELETE_BOOKS = 7,
  BATCH_CHANGE_BOOK_SOURCE = 8,
  SKIP_PREVIEW_ITEM = 9,
  SELECT_PREVIEW_CANDIDATE = 10,
  UPDATE_PREVIEW_ITEM = 11,
  REMOVE_PREVIEW_ITEM = 12,
  OPEN_BOOK_INFO_PREVIEW = 13,
  /** 波 2：拖拽排序落库（上游 MoveBookOrder :752） */
  MOVE_BOOK_ORDER = 14,
  /** 波 2：单本换源（上游 ChangeBookSource :797） */
  CHANGE_BOOK_SOURCE = 15,
  /** 波 2：预览迁移执行（上游 MigratePreviewItem :889） */
  MIGRATE_PREVIEW_ITEM = 16,
  /** 波 2：预览候选入架（上游 AddPreviewItemToShelf :982） */
  ADD_PREVIEW_ITEM_TO_SHELF = 17,
  /** 波 2：全部预览迁移（上游 MigrateAllPreviewItems :1028） */
  MIGRATE_ALL_PREVIEW_ITEMS = 18,
  /** 波 2：全部预览入架（上游 AddAllPreviewItemsToShelf :1069） */
  ADD_ALL_PREVIEW_ITEMS_TO_SHELF = 19,
  /** 波 2：批量清缓存（上游 ClearCachesForBooks :737） */
  CLEAR_CACHES_FOR_BOOKS = 20,
  /** 波 2：单本清缓存（上游 ClearBookCache :1108） */
  CLEAR_BOOK_CACHE = 21,
  /** 波 3：可见书批量缓存（上游 StartDownloadForVisibleBooks :663） */
  START_DOWNLOAD_FOR_VISIBLE_BOOKS = 22,
  /** 波 3：单本下载开关（上游 ToggleBookDownload :677） */
  TOGGLE_BOOK_DOWNLOAD = 23,
  /** 波 3：批量下载（上游 DownloadBooks :776） */
  DOWNLOAD_BOOKS = 24,
  /** 本批（Goal #162）：停止下载（上游 StopDownload，dispatch :243 CacheBook.stop） */
  STOP_DOWNLOAD = 25,
  /** 本批：删除单书下载任务（上游 DeleteBookDownload，dispatch :245 CacheBook.remove） */
  DELETE_BOOK_DOWNLOAD = 26,
  /** 本批：清除换源状态三件套（上游 DismissChangeSourceStatus，dispatch :292） */
  DISMISS_CHANGE_SOURCE_STATUS = 27,
  /** 本批：清空预览队列（上游 DismissBatchChangePreview，dispatch :299） */
  DISMISS_BATCH_CHANGE_PREVIEW = 28,
  /** 本批：导出开关族（上游 SetExport* :305-:358 → updateExportSetting） */
  SET_EXPORT_USE_REPLACE = 29,
  SET_ENABLE_CUSTOM_EXPORT = 30,
  SET_EXPORT_NO_CHAPTER_NAME = 31,
  SET_EXPORT_TO_WEB_DAV = 32,
  SET_EXPORT_PICTURE_FILE = 33,
  SET_PARALLEL_EXPORT_BOOK = 34,
  SET_EXPORT_TYPE = 35,
  SET_MANGA_EXPORT_FORMAT = 36,
  SET_EXPORT_CHARSET = 37,
  SET_BOOK_EXPORT_FILE_NAME = 38,
  SET_EPISODE_EXPORT_FILE_NAME = 39
}

export class BookshelfManageIntent {
  kind: BookshelfManageIntentKind = BookshelfManageIntentKind.CLEAR_BOOK_SELECTION;
  /** INITIALIZE / CHANGE_GROUP / MOVE_BOOKS_TO_GROUP 的分组 id */
  groupId: number = -1;
  /** 单本动作的书籍 url（ToggleBookSelection / 预览族） */
  bookUrl: string = '';
  /** 批量动作（当前实现从选中集合取 url，字段保留与上游对齐） */
  bookUrls: string[] = [];
  /** SELECT_PREVIEW_CANDIDATE 的候选下标 */
  candidateIndex: number = -1;
  /** BATCH_CHANGE_BOOK_SOURCE / UPDATE_PREVIEW_ITEM 的目标书源 */
  source: BookSource | null = null;
  /** UPDATE_PREVIEW_ITEM / OPEN_BOOK_INFO_PREVIEW 的候选书籍 */
  book: Book | null = null;
  /** CHANGE_BOOK_SOURCE 的整本目录 */
  chapters: BookChapter[] = [];
  /** MOVE_BOOK_ORDER 的拖拽起止下标 */
  fromIndex: number = -1;
  toIndex: number = -1;
  /** START_DOWNLOAD_FOR_VISIBLE_BOOKS / DOWNLOAD_BOOKS 的范围开关（true = 全部章节） */
  downloadAllChapters: boolean = false;
  /** UPDATE_PREVIEW_ITEM 的章数；OPEN_BOOK_INFO_PREVIEW 里复用为 inBookshelf 标志（1 = 已入架） */
  chapterCount: number = 0;
  /** Set* 导出开关布尔值（上游 intent.enabled） */
  enabled: boolean = false;
  /** SET_EXPORT_TYPE 的导出类型值 */
  exportType: number = 0;
  /** SET_MANGA_EXPORT_FORMAT 的格式名（上游 MangaExportFormat） */
  exportFormat: string = 'cbz';
  /** SET_EXPORT_CHARSET 的编码名 */
  exportCharset: string = 'UTF-8';
  /** SET_BOOK_EXPORT_FILE_NAME 的文件名模板（null = 清除自定义） */
  exportFileName: string | null = null;
  /** SET_EPISODE_EXPORT_FILE_NAME 的章节文件名模板 */
  episodeExportFileName: string = '';

  static of(kind: BookshelfManageIntentKind): BookshelfManageIntent {
    const intent: BookshelfManageIntent = new BookshelfManageIntent();
    intent.kind = kind;
    return intent;
  }

  static initialize(groupId: number): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.INITIALIZE);
    intent.groupId = groupId;
    return intent;
  }

  static changeGroup(groupId: number): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.CHANGE_GROUP);
    intent.groupId = groupId;
    return intent;
  }

  static toggleBookSelection(bookUrl: string): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.TOGGLE_BOOK_SELECTION);
    intent.bookUrl = bookUrl;
    return intent;
  }

  static skipPreviewItem(oldBookUrl: string): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SKIP_PREVIEW_ITEM);
    intent.bookUrl = oldBookUrl;
    return intent;
  }

  static selectPreviewCandidate(oldBookUrl: string, candidateIndex: number): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.SELECT_PREVIEW_CANDIDATE);
    intent.bookUrl = oldBookUrl;
    intent.candidateIndex = candidateIndex;
    return intent;
  }

  static updatePreviewItem(oldBookUrl: string, source: BookSource, book: Book, chapterCount: number): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.UPDATE_PREVIEW_ITEM);
    intent.bookUrl = oldBookUrl;
    intent.source = source;
    intent.book = book;
    intent.chapterCount = chapterCount;
    return intent;
  }

  static removePreviewItem(oldBookUrl: string): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.REMOVE_PREVIEW_ITEM);
    intent.bookUrl = oldBookUrl;
    return intent;
  }

  static openBookInfoPreview(book: Book, inBookshelf: boolean): BookshelfManageIntent {
    const intent: BookshelfManageIntent = BookshelfManageIntent.of(BookshelfManageIntentKind.OPEN_BOOK_INFO_PREVIEW);
    intent.book = book;
    intent.chapterCount = inBookshelf ? 1 : 0;
    return intent;
  }
}

/**
 * 上游 BookshelfManageScreenEffect（sealed interface）的 ArkTS 形态。
 * NOTIFY_BOOKS_CHANGED 是本端为「上游 Flow 订阅自动刷新」补的批量回传通道（observe 改写登记，
 * 见 issue #140 波 1 #11/#12）：上游靠 books Flow 重发列表，本端一次性读只能显式通知宿主。
 */
export enum BookshelfManageEffectKind {
  SHOW_MESSAGE = 0,
  OPEN_BOOK_INFO = 1,
  NOTIFY_BOOK_CHANGED = 2,
  NOTIFY_BOOKS_CHANGED = 3
}

export class BookshelfManageEffect {
  kind: BookshelfManageEffectKind = BookshelfManageEffectKind.SHOW_MESSAGE;
  message: string = '';
  bookUrl: string = '';
  bookUrls: string[] = [];
  name: string = '';
  author: string = '';

  static showMessage(message: string): BookshelfManageEffect {
    const effect: BookshelfManageEffect = new BookshelfManageEffect();
    effect.kind = BookshelfManageEffectKind.SHOW_MESSAGE;
    effect.message = message;
    return effect;
  }

  static openBookInfo(bookUrl: string, name: string, author: string): BookshelfManageEffect {
    const effect: BookshelfManageEffect = new BookshelfManageEffect();
    effect.kind = BookshelfManageEffectKind.OPEN_BOOK_INFO;
    effect.bookUrl = bookUrl;
    effect.name = name;
    effect.author = author;
    return effect;
  }

  static notifyBookChanged(bookUrl: string): BookshelfManageEffect {
    const effect: BookshelfManageEffect = new BookshelfManageEffect();
    effect.kind = BookshelfManageEffectKind.NOTIFY_BOOK_CHANGED;
    effect.bookUrl = bookUrl;
    return effect;
  }

  static notifyBooksChanged(bookUrls: string[]): BookshelfManageEffect {
    const effect: BookshelfManageEffect = new BookshelfManageEffect();
    effect.kind = BookshelfManageEffectKind.NOTIFY_BOOKS_CHANGED;
    effect.bookUrls = bookUrls;
    return effect;
  }
}

/** 上游书架排序选项（bookshelfSort）：0=阅读时间 1=书名 2=添加时间；order 1 升序 -1 降序 */
export class BookshelfSortMode {
  static readonly BY_READ_TIME: number = 0;
  static readonly BY_NAME: number = 1;
  static readonly BY_ADD_TIME: number = 2;

  static label(mode: number): string {
    if (mode === BookshelfSortMode.BY_NAME) {
      return '书名';
    }
    if (mode === BookshelfSortMode.BY_ADD_TIME) {
      return '添加时间';
    }
    return '阅读时间';
  }
}

/** 分组选择项的展示形态（含「全部」与「未分组」两个虚拟项） */
export class GroupOption {
  groupId: number = 0;
  label: string = '';

  constructor(groupId: number = 0, label: string = '') {
    this.groupId = groupId;
    this.label = label;
  }
}

/** 按当前排序规则排序书籍（与书架页 BookshelfRouteScreen.sortBooks 保持一致） */
export function sortBooks(books: Book[], mode: number, order: number): Book[] {
  const copy: Book[] = books.slice();
  if (mode === BookshelfSortMode.BY_NAME) {
    copy.sort((a: Book, b: Book) => a.name.localeCompare(b.name));
  } else if (mode === BookshelfSortMode.BY_ADD_TIME) {
    copy.sort((a: Book, b: Book) => b.addTime - a.addTime);
  } else {
    copy.sort((a: Book, b: Book) => b.durChapterTime - a.durChapterTime);
  }
  if (order === 1) {
    copy.reverse();
  }
  return copy;
}
