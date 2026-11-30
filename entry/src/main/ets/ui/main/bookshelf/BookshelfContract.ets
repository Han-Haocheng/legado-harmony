import { BookUiItem, BookshelfGroupUi } from './BookshelfModels';

/**
 * 书架契约。上游：ui/main/bookshelf/BookshelfUiState.kt（186 行）
 *   BookshelfUiState（69 行）/ BookshelfIntent（60 行）/ BookshelfOverlay（17 行）/ BookshelfEffect（15 行）
 *   + BookshelfGroupSelectorState（7 行）
 *
 * Kotlin 的 sealed interface 在 ArkTS 里用「枚举 kind + 字段类」表达（与 ui/main 既有页面一致）：
 * 每个上层的 data object / data class 对应一个 enum 成员，data class 的字段挂在类上。
 */

/** 分组选择器的展开状态（上游 BookshelfGroupSelectorState） */
export class BookshelfGroupSelectorState {
  /** 是否展开分组选择面板 */
  expanded: boolean = false;
  /** 当前选中的分组下标（-1 表示「全部」） */
  selectedIndex: number = -1;
}

/** 12 种覆盖层（上游 BookshelfOverlay） */
export enum BookshelfOverlayKind {
  NONE = 0,
  ADD_URL_DIALOG = 1,
  PRIVATE_PASSWORD = 2,
  IMPORT_SHEET = 3,
  EXPORT_SHEET = 4,
  CONFIG_SHEET = 5,
  GROUP_MANAGE_SHEET = 6,
  LOG_SHEET = 7,
  GROUP_MENU = 8,
  GROUP_SELECT_SHEET = 9,
  GROUP_EDIT_SHEET = 10,
  BATCH_DOWNLOAD_CONFIRM = 11,
  DELETE_BOOKS_CONFIRM = 12
}

export class BookshelfOverlay {
  kind: BookshelfOverlayKind = BookshelfOverlayKind.NONE;
  /** GROUP_EDIT_SHEET 的目标分组 */
  groupId: number = 0;
  /** PRIVATE_PASSWORD 的目标（上游 PrivateUnlockTarget：GROUP / BOOK） */
  privateTargetKind: number = 0;
  privateTargetId: string = '';

  static of(kind: BookshelfOverlayKind): BookshelfOverlay {
    const overlay: BookshelfOverlay = new BookshelfOverlay();
    overlay.kind = kind;
    return overlay;
  }

  static groupEdit(groupId: number): BookshelfOverlay {
    const overlay: BookshelfOverlay = new BookshelfOverlay();
    overlay.kind = BookshelfOverlayKind.GROUP_EDIT_SHEET;
    overlay.groupId = groupId;
    return overlay;
  }

  static privatePassword(targetKind: number, targetId: string): BookshelfOverlay {
    const overlay: BookshelfOverlay = new BookshelfOverlay();
    overlay.kind = BookshelfOverlayKind.PRIVATE_PASSWORD;
    overlay.privateTargetKind = targetKind;
    overlay.privateTargetId = targetId;
    return overlay;
  }
}

/** 书架页状态（上游 BookshelfUiState 的 P1 子集；AI 自动分组等留给后续波次） */
export class BookshelfUiState {
  /** 当前分组可见的书（已按排序规则排好） */
  books: BookUiItem[] = [];
  /** 全部分组（含计数与可见性） */
  groups: BookshelfGroupUi[] = [];
  groupSelector: BookshelfGroupSelectorState = new BookshelfGroupSelectorState();
  /** 当前分组 id；0 = 全部分组 */
  currentGroupId: number = 0;
  /** 布局：true 网格 / false 列表（上游 bookshelfLayoutMode） */
  gridMode: boolean = true;
  /** 排序方式（上游 bookSort，数值语义见 data 层） */
  sort: number = 0;
  sortAscending: boolean = false;
  /** 搜索 */
  searchMode: boolean = false;
  searchKey: string = '';
  /** 多选/编辑模式 */
  editMode: boolean = false;
  selectedBookUrls: string[] = [];
  /** 刷新 */
  refreshing: boolean = false;
  /** 正在更新的书（上游 updatingBooks） */
  updatingCount: number = 0;
  /** 已加载的书籍数 / 总数（顶部计数文案用） */
  loadedCount: number = 0;
  totalCount: number = 0;
  /** 当前覆盖层 */
  overlay: BookshelfOverlay = new BookshelfOverlay();
  /** 私密相关：是否已解锁、是否启用、是否每次打开都验证 */
  privateUnlocked: boolean = false;
  privateEnabled: boolean = false;
  verifyOnOpenBook: boolean = false;
}

/** 29 种意图（上游 BookshelfIntent；按功能归类，顺序与上游文件一致） */
export enum BookshelfIntentKind {
  CHANGE_GROUP = 0,
  SET_SEARCH_KEY = 1,
  SET_SEARCH_MODE = 2,
  SHOW_OVERLAY = 3,
  DISMISS_OVERLAY = 4,
  TOGGLE_EDIT_MODE = 5,
  EXIT_EDIT_MODE = 6,
  CLEAR_SELECTION = 7,
  SELECT_ALL_VISIBLE = 8,
  INVERT_VISIBLE_SELECTION = 9,
  TOGGLE_BOOK_SELECTION = 10,
  SET_IN_FOLDER_ROOT = 11,
  MOVE_BOOKS_TO_GROUP = 12,
  DOWNLOAD_BOOKS = 13,
  DELETE_BOOKS = 14,
  REFRESH_BOOKS = 15,
  START_DRAGGING = 16,
  MOVE_DRAGGING = 17,
  FINISH_DRAGGING = 18,
  SCROLL_TO_TOP = 19,
  REFRESH_ALL = 20,
  REFRESH_TOC = 21,
  ADD_BOOK_BY_URL = 22,
  EXPORT_TO_URI = 23,
  UPLOAD_BOOKSHELF = 24,
  IMPORT_FROM_URI = 25,
  UPDATE_SETTING = 26,
  TOGGLE_LAYOUT = 27,
  CHANGE_SORT = 28,
  /** 排序方向（上游 bookshelfSortOrder：0 升序 / 1 降序） */
  SET_SORT_ORDER = 29,
  /** 导入本地书籍（上游 ImportSheet 的「本地导入」入口） */
  IMPORT_LOCAL_BOOKS = 30
}

export class BookshelfIntent {
  kind: BookshelfIntentKind = BookshelfIntentKind.SCROLL_TO_TOP;
  groupId: number = 0;
  searchKey: string = '';
  searchMode: boolean = false;
  bookUrl: string = '';
  bookUrls: string[] = [];
  /** 批量操作是否包含全部章节（下载） */
  allChapters: boolean = false;
  /** 删除时是否删源文件 */
  deleteOriginal: boolean = false;
  overlay: BookshelfOverlay = new BookshelfOverlay();
  /** 拖拽：源下标/目标下标 */
  fromIndex: number = -1;
  toIndex: number = -1;
  /** 设置项键值与开关值（UPDATE_SETTING） */
  settingKey: string = '';
  settingValue: boolean = false;
  settingNumber: number = 0;
  /** 排序方式（CHANGE_SORT；取值见 BookshelfViewModel 的 SHELF_SORT_*） */
  sort: number = 0;
  /** 排序方向（SET_SORT_ORDER；0 升序 / 1 降序） */
  sortOrder: number = 1;

  static of(kind: BookshelfIntentKind): BookshelfIntent {
    const intent: BookshelfIntent = new BookshelfIntent();
    intent.kind = kind;
    return intent;
  }

  static changeGroup(groupId: number): BookshelfIntent {
    const intent: BookshelfIntent = new BookshelfIntent();
    intent.kind = BookshelfIntentKind.CHANGE_GROUP;
    intent.groupId = groupId;
    return intent;
  }

  static setSearchMode(active: boolean): BookshelfIntent {
    const intent: BookshelfIntent = new BookshelfIntent();
    intent.kind = BookshelfIntentKind.SET_SEARCH_MODE;
    intent.searchMode = active;
    return intent;
  }

  static toggleBookSelection(bookUrl: string): BookshelfIntent {
    const intent: BookshelfIntent = new BookshelfIntent();
    intent.kind = BookshelfIntentKind.TOGGLE_BOOK_SELECTION;
    intent.bookUrl = bookUrl;
    return intent;
  }

  static showOverlay(overlay: BookshelfOverlay): BookshelfIntent {
    const intent: BookshelfIntent = new BookshelfIntent();
    intent.kind = BookshelfIntentKind.SHOW_OVERLAY;
    intent.overlay = overlay;
    return intent;
  }
}

/** 一次性副作用（上游 BookshelfEffect） */
export enum BookshelfEffectKind {
  NONE = 0,
  SHOW_TOAST = 1,
  OPEN_BOOK = 2,
  SCROLL_TO_TOP = 3,
  SHOW_DIALOG = 4,
  CLOSE_PAGE = 5
}

export class BookshelfEffect {
  kind: BookshelfEffectKind = BookshelfEffectKind.NONE;
  message: ResourceStr = '';
  bookUrl: string = '';

  static toast(message: ResourceStr): BookshelfEffect {
    const effect: BookshelfEffect = new BookshelfEffect();
    effect.kind = BookshelfEffectKind.SHOW_TOAST;
    effect.message = message;
    return effect;
  }

  static openBook(bookUrl: string): BookshelfEffect {
    const effect: BookshelfEffect = new BookshelfEffect();
    effect.kind = BookshelfEffectKind.OPEN_BOOK;
    effect.bookUrl = bookUrl;
    return effect;
  }

  static scrollToTop(): BookshelfEffect {
    const effect: BookshelfEffect = new BookshelfEffect();
    effect.kind = BookshelfEffectKind.SCROLL_TO_TOP;
    return effect;
  }
}
