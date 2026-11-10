// 上游 ui/book/import/local/ImportBookViewModel.kt（868 行）的纯逻辑最小集，Kotlin→TS 逐行对照。
//
// 抽取口径见 src/io/legado/app/ui/book/import/local/ImportBookListPlanner.kt 头部表格。
// 语义对齐：
//   1. Kotlin compareBy(...).then(compareBy(AlphanumComparator)) → compareForSort()，排序稳定性由
//      Array.prototype.sort（Node ≥ 11 稳定排序）保证，与 JVM TimSort 一致。
//   2. Kotlin Set<out> 的 - / + → minusSet / plusSet（都为新建集合，保持插入顺序）。
//   3. Kotlin filterTo(hashSetOf()) → filterToSet。
//   4. scanDoc 的 Channel + mapParallel(16) → 单队列 BFS（同可达集合；上游顺序本就不确定，展示前统一排序）。
//   5. FileDoc.list(filter) → children 回调；FileDoc.exists() → exists 回调。

import { AppPattern, FileDoc, ImportBook } from "./Models";
import { AlphanumComparator } from "./Utils";
import { containsIgnoreCase, isBlank, matchesRegex } from "./Utils";

/** Kotlin Pair / Comparable 语义的小工具 */
function compareNumbers(a: number, b: number): number {
  if (a < b) return -1;
  if (a > b) return 1;
  return 0;
}

function minusString(values: Set<string>, value: string): Set<string> {
  const result = new Set<string>();
  values.forEach((item: string): void => {
    if (item !== value) result.add(item);
  });
  return result;
}

function plusString(values: Set<string>, value: string): Set<string> {
  const result = new Set<string>();
  values.forEach((item: string): void => {
    result.add(item);
  });
  result.add(value);
  return result;
}

function minusSet(values: Set<string>, other: Set<string>): Set<string> {
  const result = new Set<string>();
  values.forEach((item: string): void => {
    if (!other.has(item)) result.add(item);
  });
  return result;
}

function filterToSet(values: Set<string>, checkable: Set<string>): Set<string> {
  const result = new Set<string>();
  values.forEach((item: string): void => {
    if (checkable.has(item)) result.add(item);
  });
  return result;
}

function setToStrings(values: Set<string>): string[] {
  const result: string[] = [];
  values.forEach((item: string): void => {
    result.push(item);
  });
  return result;
}

export class DerivedList {
  readonly items: ImportBook[];
  readonly checkableIds: Set<string>;
  readonly selectedIds: Set<string>;
  readonly pathNames: string[];
  readonly canGoBack: boolean;

  constructor(
    items: ImportBook[],
    checkableIds: Set<string>,
    selectedIds: Set<string>,
    pathNames: string[],
    canGoBack: boolean,
  ) {
    this.items = items;
    this.checkableIds = checkableIds;
    this.selectedIds = selectedIds;
    this.pathNames = pathNames;
    this.canGoBack = canGoBack;
  }
}

export class SyncResult {
  readonly changed: boolean;
  readonly docs: FileDoc[];
  readonly selectedIds: Set<string>;

  constructor(changed: boolean, docs: FileDoc[], selectedIds: Set<string>) {
    this.changed = changed;
    this.docs = docs;
    this.selectedIds = selectedIds;
  }
}

export class NavState {
  readonly subDocs: FileDoc[];
  readonly selectedIds: Set<string>;

  constructor(subDocs: FileDoc[], selectedIds: Set<string>) {
    this.subDocs = subDocs;
    this.selectedIds = selectedIds;
  }
}

export class ArchiveEntryPlan {
  readonly kind: string;
  readonly fileNames: string[];

  constructor(kind: string, fileNames: string[]) {
    this.kind = kind;
    this.fileNames = fileNames;
  }
}

export class ImportBookListPlanner {
  static readonly CLICK_NAVIGATE_INTO: string = "NAVIGATE_INTO";
  static readonly CLICK_OPEN_IMPORTED: string = "OPEN_IMPORTED";
  static readonly CLICK_TOGGLE_SELECTION: string = "TOGGLE_SELECTION";

  static readonly ARCHIVE_NONE: string = "NONE";
  static readonly ARCHIVE_SINGLE: string = "SINGLE";
  static readonly ARCHIVE_MULTIPLE: string = "MULTIPLE";

  /** 上游 uiState 的纯计算部分 */
  static derive(
    sourceDocs: FileDoc[],
    localFileNames: Set<string>,
    searchKey: string,
    sort: number,
    selectedIdsIn: Set<string>,
    rootDoc: FileDoc | null,
    subDocs: FileDoc[],
  ): DerivedList {
    const docs: ImportBook[] = [];
    for (let i = 0; i < sourceDocs.length; i++) {
      const fileDoc = sourceDocs[i];
      docs.push(new ImportBook(
        fileDoc,
        !fileDoc.isDir && localFileNames.has(fileDoc.name),
      ));
    }

    let filteredDocs: ImportBook[];
    if (isBlank(searchKey)) {
      filteredDocs = docs;
    } else {
      const matched: ImportBook[] = [];
      for (let i = 0; i < docs.length; i++) {
        if (containsIgnoreCase(docs[i].name, searchKey)) matched.push(docs[i]);
      }
      filteredDocs = matched;
    }

    const sortedDocs = filteredDocs.slice();
    sortedDocs.sort(ImportBookListPlanner.comparator(sort));

    const checkableIds = new Set<string>();
    for (let i = 0; i < sortedDocs.length; i++) {
      const item = sortedDocs[i];
      if (!item.isDir && !item.isOnBookShelf) checkableIds.add(item.selectionId);
    }

    const selectedIds = filterToSet(selectedIdsIn, checkableIds);
    const pathNames: string[] = [];
    if (rootDoc !== null) {
      pathNames.push(rootDoc.name);
      for (let i = 0; i < subDocs.length; i++) pathNames.push(subDocs[i].name);
    }

    return new DerivedList(
      sortedDocs,
      checkableIds,
      selectedIds,
      pathNames,
      subDocs.length > 0,
    );
  }

  /** 上游 comparator：compareBy({ !isDir }[, {-lastModified} | {-size}]).then(compareBy(AlphanumComparator){name}) */
  private static comparator(sort: number): (a: ImportBook, b: ImportBook) => number {
    return (a: ImportBook, b: ImportBook): number => {
      const aDirFirst = a.isDir ? 0 : 1;
      const bDirFirst = b.isDir ? 0 : 1;
      let result = compareNumbers(aDirFirst, bDirFirst);
      if (result !== 0) return result;
      if (sort === 2) {
        result = compareNumbers(-a.lastModified, -b.lastModified);
        if (result !== 0) return result;
      } else if (sort === 1) {
        result = compareNumbers(-a.size, -b.size);
        if (result !== 0) return result;
      }
      return AlphanumComparator.compare(a.name, b.name);
    };
  }

  static toggleSelection(selectedIds: Set<string>, id: string): Set<string> {
    if (selectedIds.has(id)) {
      return minusString(selectedIds, id);
    }
    return plusString(selectedIds, id);
  }

  static selectAllCheckable(items: ImportBook[]): Set<string> {
    const result = new Set<string>();
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (!item.isDir && !item.isOnBookShelf) result.add(item.selectionId);
    }
    return result;
  }

  static invertSelection(items: ImportBook[], selectedIds: Set<string>): Set<string> {
    const checkableIds = new Set<string>();
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (!item.isDir && !item.isOnBookShelf) checkableIds.add(item.selectionId);
    }
    return minusSet(checkableIds, selectedIds);
  }

  /** 上游 addSelectedToBookshelf 的待导入集合（顺序保持 items 顺序） */
  static selectedBooksToShelf(items: ImportBook[], selectedIds: Set<string>): ImportBook[] {
    const result: ImportBook[] = [];
    for (let i = 0; i < items.length; i++) {
      const item = items[i];
      if (!selectedIds.has(item.selectionId)) continue;
      if (item.isDir || item.isOnBookShelf) continue;
      result.push(item);
    }
    return result;
  }

  /** 上游 deleteSelectedDocs 的删除目标 */
  static deleteTargets(sourceDocs: FileDoc[], selectedIdsIn: Set<string>): FileDoc[] {
    const selectedIds = new Set<string>();
    selectedIdsIn.forEach((value: string): void => {
      selectedIds.add(value.toString());
    });
    if (selectedIds.size === 0) return [];
    const result: FileDoc[] = [];
    for (let i = 0; i < sourceDocs.length; i++) {
      if (selectedIds.has(sourceDocs[i].toString())) result.push(sourceDocs[i]);
    }
    return result;
  }

  static onItemClick(item: ImportBook): string {
    if (item.isDir) return ImportBookListPlanner.CLICK_NAVIGATE_INTO;
    if (item.isOnBookShelf) return ImportBookListPlanner.CLICK_OPEN_IMPORTED;
    return ImportBookListPlanner.CLICK_TOGGLE_SELECTION;
  }

  /** 上游 onImportedFileClick 的压缩包条目判定（getArchiveFilesName 的 bookFileRegex 过滤提到这里） */
  static archiveEntryPlan(entries: string[]): ArchiveEntryPlan {
    const fileNames: string[] = [];
    for (let i = 0; i < entries.length; i++) {
      if (matchesRegex(AppPattern.bookFileRegex, entries[i])) fileNames.push(entries[i]);
    }
    if (fileNames.length === 0) return new ArchiveEntryPlan(ImportBookListPlanner.ARCHIVE_NONE, fileNames);
    if (fileNames.length === 1) return new ArchiveEntryPlan(ImportBookListPlanner.ARCHIVE_SINGLE, fileNames);
    return new ArchiveEntryPlan(ImportBookListPlanner.ARCHIVE_MULTIPLE, fileNames);
  }

  static listCurrentDocDocs(fileDoc: FileDoc, list: (doc: FileDoc) => FileDoc[] | null): FileDoc[] {
    const children = list(fileDoc);
    if (children === null) return [];
    const result: FileDoc[] = [];
    for (let i = 0; i < children.length; i++) {
      const item = children[i];
      if (item.name.startsWith(".")) continue;
      if (item.isDir) {
        result.push(item);
      } else if (matchesRegex(AppPattern.bookFileRegex, item.name) ||
        matchesRegex(AppPattern.archiveFileRegex, item.name)) {
        result.push(item);
      }
    }
    return result;
  }

  static scanDoc(fileDoc: FileDoc, list: (doc: FileDoc) => FileDoc[] | null): FileDoc[] {
    const pending: FileDoc[] = [fileDoc];
    let head = 0;
    const docs: FileDoc[] = [];
    while (head < pending.length) {
      const current = pending[head];
      head++;
      const fileDocs = list(current);
      if (fileDocs === null) continue;
      for (let i = 0; i < fileDocs.length; i++) {
        const item = fileDocs[i];
        if (item.isDir) {
          pending.push(item);
        } else if (matchesRegex(AppPattern.bookFileRegex, item.name) ||
          matchesRegex(AppPattern.archiveFileRegex, item.name)) {
          docs.push(item);
        }
      }
    }
    return docs;
  }

  static syncCurrentDir(
    latestDocs: FileDoc[] | null,
    sourceDocs: FileDoc[],
    selectedIds: Set<string>,
  ): SyncResult {
    if (latestDocs === null) return new SyncResult(false, sourceDocs, selectedIds);
    const latestIds = new Set<string>();
    for (let i = 0; i < latestDocs.length; i++) latestIds.add(latestDocs[i].toString());
    const sourceIds = new Set<string>();
    for (let i = 0; i < sourceDocs.length; i++) sourceIds.add(sourceDocs[i].toString());
    if (sameSet(latestIds, sourceIds)) return new SyncResult(false, sourceDocs, selectedIds);
    return new SyncResult(true, latestDocs, filterToSet(selectedIds, latestIds));
  }

  static syncRecursive(
    latestDocs: FileDoc[] | null,
    sourceDocs: FileDoc[],
    selectedIds: Set<string>,
    exists: (doc: FileDoc) => boolean,
  ): SyncResult {
    let allAlive = true;
    for (let i = 0; i < sourceDocs.length; i++) {
      if (!exists(sourceDocs[i])) {
        allAlive = false;
        break;
      }
    }
    if (allAlive) return new SyncResult(false, sourceDocs, selectedIds);
    if (latestDocs === null) return new SyncResult(false, sourceDocs, selectedIds);
    const latestIds = new Set<string>();
    for (let i = 0; i < latestDocs.length; i++) latestIds.add(latestDocs[i].toString());
    return new SyncResult(true, latestDocs, filterToSet(selectedIds, latestIds));
  }

  static navigateNext(subDocs: FileDoc[], fileDoc: FileDoc): NavState {
    const next: FileDoc[] = [];
    for (let i = 0; i < subDocs.length; i++) next.push(subDocs[i]);
    next.push(fileDoc);
    return new NavState(next, new Set<string>());
  }

  static navigateBack(subDocs: FileDoc[]): NavState | null {
    const hasSubDocs = subDocs.length > 0;
    if (!hasSubDocs) return null;
    const next: FileDoc[] = [];
    for (let i = 0; i < subDocs.length - 1; i++) next.push(subDocs[i]);
    return new NavState(next, new Set<string>());
  }

  static navigateToLevel(
    rootDoc: FileDoc | null,
    subDocs: FileDoc[],
    index: number,
  ): NavState | null {
    if (rootDoc === null) return null;
    if (index < 0 || index > subDocs.length) return null;
    let newSubDocs: FileDoc[];
    if (index === 0) {
      newSubDocs = [];
    } else {
      newSubDocs = subDocs.slice(0, index);
    }
    return new NavState(newSubDocs, new Set<string>());
  }

  private constructor() {}
}

function sameSet(a: Set<string>, b: Set<string>): boolean {
  if (a.size !== b.size) return false;
  let same = true;
  a.forEach((item: string): void => {
    if (!b.has(item)) same = false;
  });
  return same;
}

/** 调试用：把 Set 按排序还原成字符串数组（golden 渲染用） */
export function setToSortedArray(values: Set<string>): string[] {
  const items = setToStrings(values);
  items.sort();
  return items;
}
