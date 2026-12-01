/**
 * CacheMaintenanceIssue —— 上游 domain/model/CacheMaintenanceIssue.kt（58 行，4 个 data class）逐项复刻。
 *
 * 形态差异：data class -> 带只读字段与默认值构造参数的类；Long -> number；List<String> -> string[]。
 * 上游注释（语义要保留，都写回字段上）：
 *  - OrphanedChapterGroup：磁盘上有缓存条目、但章节列表里查不到对应章节（章节标题改名或换源后目录重建），
 *    entryNames 是相对该书缓存目录的条目名，删除时由 Repository 还原绝对路径；
 *  - DeletedChapterCache.skippedBooks：因正在下载/正在阅读或读不到章节列表而整本跳过的书数，
 *    这些书没被删，调用方要把它们留在列表里；
 *  - WordCountRecountTarget.unsolvedChapters 非 0 时无法得出可信整书字数（既无缓存、库存字数也无法解析），
 *    此时整书字数字段保持为空，不能写一个系统性偏小的假数字。
 */
export class OrphanedChapterGroup {
  readonly bookUrl: string;
  readonly bookName: string;
  readonly entryNames: string[];
  readonly bytes: number;
  readonly containsImages: boolean;

  constructor(bookUrl: string, bookName: string, entryNames: string[], bytes: number,
    containsImages: boolean) {
    this.bookUrl = bookUrl;
    this.bookName = bookName;
    this.entryNames = entryNames;
    this.bytes = bytes;
    this.containsImages = containsImages;
  }
}

export class DeletedChapterCache {
  readonly deletedEntries: number;
  readonly freedBytes: number;
  readonly skippedBooks: number;

  constructor(deletedEntries: number, freedBytes: number, skippedBooks: number = 0) {
    this.deletedEntries = deletedEntries;
    this.freedBytes = freedBytes;
    this.skippedBooks = skippedBooks;
  }
}

export class WordCountRecountTarget {
  readonly bookUrl: string;
  readonly bookName: string;
  /** 本次将要重算的章节数：有缓存且当前无字数 */
  readonly recountableChapters: number;
  /** 无法得到字数的章节数：既无缓存、库存字数也无法解析；非 0 则整书字数不更新 */
  readonly unsolvedChapters: number;

  constructor(bookUrl: string, bookName: string, recountableChapters: number, unsolvedChapters: number) {
    this.bookUrl = bookUrl;
    this.bookName = bookName;
    this.recountableChapters = recountableChapters;
    this.unsolvedChapters = unsolvedChapters;
  }
}

export class RecountOutcome {
  readonly updatedChapters: number;
  readonly updatedBooks: number;
  readonly skippedChapters: number;

  constructor(updatedChapters: number, updatedBooks: number, skippedChapters: number) {
    this.updatedChapters = updatedChapters;
    this.updatedBooks = updatedBooks;
    this.skippedChapters = skippedChapters;
  }
}
