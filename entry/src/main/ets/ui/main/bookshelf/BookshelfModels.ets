import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookType } from '../../../constant/BookType';

/**
 * 书架 UI 模型。上游：
 *   ui/main/bookshelf/BookShelfItem.kt（136 行：BookUiItem / isLocked）
 *   ui/main/bookshelf/BookGroupUi.kt（27 行：BookGroup → BookGroupUi 投影）
 *
 * 与上游的差异：上游 BookUiItem 带 Compose 的 ImageRequest / Color 等 UI 类型，
 * 本端只保留纯数据字段（图片地址、颜色值用 string/number），渲染交给组件库。
 * 实体字段多为可空（string | null），这里统一收敛成非空类型，避免调用方到处判空。
 */

/** 上游 BookUiItem：书架上的一本书 */
export class BookUiItem {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
  /** 分类标签（上游 Book.kind） */
  kind: string = '';
  coverUrl: string = '';
  /** 最近阅读章节序号 */
  durChapterIndex: number = 0;
  durChapterTitle: string = '';
  durChapterPos: number = 0;
  latestChapterTitle: string = '';
  latestChapterTime: number = 0;
  /** 总章数（上游 BookShelfItem.totalChapterNum）：未读角标判据 */
  totalChapterNum: number = 0;
  /** 上次检测出的新增章数（上游 BookShelfItem.lastCheckCount）：> 0 即「有新章」（isNew） */
  lastCheckCount: number = 0;
  /** 阅读时间（毫秒），用于「最近阅读」排序 */
  readTime: number = 0;
  groupId: number = 0;
  /** BookType 位掩码：本地/音频/更新错误等 */
  type: number = BookType.text;
  intro: string = '';

  isLocal(): boolean {
    return (this.type & BookType.local) !== 0;
  }

  isAudio(): boolean {
    return (this.type & BookType.audio) !== 0;
  }

  /** 漫画/图片书（上游 Book.isImage；书架点击时按它分派到漫画阅读页） */
  isImage(): boolean {
    return (this.type & BookType.image) !== 0;
  }

  /** 视频书（上游 Book.isVideo；本端暂无独立播放页，宿主按阅读页打开并登记为偏差） */
  isVideo(): boolean {
    return (this.type & BookType.video) !== 0;
  }

  hasUpdateError(): boolean {
    return (this.type & BookType.updateError) !== 0;
  }

  /** 上游 BookShelfItem.kt:50 val isNew get() = lastCheckCount > 0（更新圆点判据） */
  isNew(): boolean {
    return this.lastCheckCount > 0;
  }

  /** 上游 BookShelfItem.kt:52 getUnreadChapterNum() = max(totalChapterNum - durChapterIndex - 1, 0) */
  getUnreadChapterNum(): number {
    return Math.max(this.totalChapterNum - this.durChapterIndex - 1, 0);
  }
}

/** 上游 BookGroupUi：书架顶部的分组项 */
export class BookshelfGroupUi {
  groupId: number = 0;
  groupName: string = '';
  bookCount: number = 0;
  /** 是否在分组栏显示（上游 BookGroup.show + 私密组过滤后的结果） */
  visible: boolean = true;
  /** 私密分组（上游 BookGroup.isPrivate） */
  isPrivate: boolean = false;
  /** 分组封面堆叠用的前几本书封面 */
  covers: string[] = [];
}

/** 上游 BookGroupUi.kt 的 BookGroup.toBookGroupUi() */
export function toBookshelfGroupUi(group: BookGroup, bookCount: number, visible: boolean): BookshelfGroupUi {
  const ui: BookshelfGroupUi = new BookshelfGroupUi();
  ui.groupId = group.groupId;
  ui.groupName = group.groupName;
  ui.bookCount = bookCount;
  ui.visible = visible;
  ui.isPrivate = group.isPrivate;
  return ui;
}

/** 上游 Book.toBookUiItem()（BookshelfViewModel 里的映射，这里收敛成纯函数便于测试） */
export function toBookUiItem(book: Book, groupId: number): BookUiItem {
  const item: BookUiItem = new BookUiItem();
  item.bookUrl = book.bookUrl;
  item.name = book.name;
  item.author = book.author;
  const kind: string | null = book.kind;
  item.kind = kind === null ? '' : kind;
  const custom: string | null = book.customCoverUrl;
  const cover: string | null = book.coverUrl;
  if (custom !== null && custom.length > 0) {
    item.coverUrl = custom;
  } else {
    item.coverUrl = cover === null ? '' : cover;
  }
  item.durChapterIndex = book.durChapterIndex;
  const durTitle: string | null = book.durChapterTitle;
  item.durChapterTitle = durTitle === null ? '' : durTitle;
  item.durChapterPos = book.durChapterPos;
  const latest: string | null = book.latestChapterTitle;
  item.latestChapterTitle = latest === null ? '' : latest;
  item.latestChapterTime = book.latestChapterTime;
  item.totalChapterNum = book.totalChapterNum;
  item.lastCheckCount = book.lastCheckCount;
  item.readTime = book.readTime;
  item.type = book.type;
  item.groupId = groupId;
  const intro: string | null = book.intro;
  item.intro = intro === null ? '' : intro;
  return item;
}

/**
 * 上游 BookShelfItem.kt 的 isLocked(access, verifyOnOpenBook)：
 * 私密分组 + 已启用私密 + 未解锁 → 遮罩；若开启「每次打开都验证」，已解锁也还要验证。
 */
export function isBookLocked(isPrivateGroup: boolean, privateEnabled: boolean,
  unlocked: boolean, verifyOnOpenBook: boolean): boolean {
  if (!isPrivateGroup || !privateEnabled) {
    return false;
  }
  if (!unlocked) {
    return true;
  }
  return verifyOnOpenBook;
}
