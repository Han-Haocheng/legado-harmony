import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';

/**
 * 书架管理页的数据模型与纯函数，对应上游
 * ui/book/manage/BookshelfManageScreenViewModel.kt 里的 UiState / Intent / 选择集合运算。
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
