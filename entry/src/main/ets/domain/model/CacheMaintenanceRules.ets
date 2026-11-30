/**
 * CacheMaintenanceRules —— 上游 domain/model/CacheMaintenanceRules.kt（75 行，3 个纯函数）逐项复刻。
 *
 * 上游注释（语义要保留）：全部是不碰 File/Database 的纯函数，便于单独覆盖最容易出错的口径
 * （孤儿识别边界、字数解析精度、溢出处理）。
 *
 * 形态差异：Kotlin object -> 类 + 静态方法；Int.MAX_VALUE -> 2147483647；Iterable<Int> -> number[]；
 * Regex("...") -> RegExp；matchEntire 用 exec 结果与整串相等来判定（Kotlin matchEntire 要求全串匹配）。
 */
export class CacheMaintenanceRules {
  /** Int.MAX_VALUE（上游溢出截断用） */
  private static readonly INT_MAX: number = 2147483647;

  /** 上游 wanRegex = Regex("^(\\d+(?:\\.\\d+)?)万字$") */
  private static readonly WAN_REGEX: RegExp = new RegExp('^(\\d+(?:\\.\\d+)?)万字$');

  /** 上游 plainRegex = Regex("^(\\d+)字?$") */
  private static readonly PLAIN_REGEX: RegExp = new RegExp('^(\\d+)字?$');

  /**
   * 上游 fun findOrphanSubjects(cachedEntryNames, legalSubjects: Set<String>, bookImageFolderName): List<String>
   * 由调用方保证 cachedEntryNames 只含章节目录与章节正文文件；legalSubjects 为空时不产出任何孤儿
   * （书刚入库还没拉到目录时，磁盘上的缓存不能因为「查无此章」被判成要删）。
   */
  static findOrphanSubjects(cachedEntryNames: string[], legalSubjects: Set<string>,
    bookImageFolderName: string): string[] {
    if (legalSubjects.size === 0) {
      return [];
    }
    const orphans: string[] = [];
    for (let i = 0; i < cachedEntryNames.length; i++) {
      const name: string = cachedEntryNames[i];
      if (name === bookImageFolderName) {
        continue;
      }
      const subject: string = CacheMaintenanceRules.substringBeforeLast(name, '.nb');
      if (!legalSubjects.has(subject)) {
        orphans.push(subject);
      }
    }
    return orphans;
  }

  /**
   * 上游 fun parseStoredWordCount(raw: String?): Int?
   * 只认「N字 / N万字」与纯数字；解析不了返回 null（让调用方放弃，而不是猜一个数）。
   * N万字 只保留两位小数，反解误差不到万字档的一半，作展示级近似是安全的。
   */
  static parseStoredWordCount(raw: string | null): number | null {
    if (raw === null) {
      return null;
    }
    const value: string = raw.trim();
    if (value.length === 0) {
      return null;
    }
    const wan: RegExpExecArray | null = CacheMaintenanceRules.WAN_REGEX.exec(value);
    if (wan !== null && wan[0] === value) {
      const parsed: number = Number(wan[1]);
      if (isNaN(parsed)) {
        return null;
      }
      return CacheMaintenanceRules.coerceInt(Math.trunc(parsed * 10000));
    }
    const plain: RegExpExecArray | null = CacheMaintenanceRules.PLAIN_REGEX.exec(value);
    if (plain !== null && plain[0] === value) {
      const parsed: number = Number(plain[1]);
      if (isNaN(parsed)) {
        return null;
      }
      return CacheMaintenanceRules.coerceInt(parsed);
    }
    return null;
  }

  /**
   * 上游 fun sumWordCounts(values: Iterable<Int>): Int —— 多章字数求和，溢出截断到 Int.MAX_VALUE
   * （上游 StringUtils.wordCountFormat 只吃 Int，不兜住会让超大书求和成负数）。
   */
  static sumWordCounts(values: number[]): number {
    let total: number = 0;
    for (let i = 0; i < values.length; i++) {
      total += values[i];
      if (total > CacheMaintenanceRules.INT_MAX) {
        return CacheMaintenanceRules.INT_MAX;
      }
    }
    return total;
  }

  /** 上游 coerceIn(0L, Int.MAX_VALUE.toLong()).toInt() */
  private static coerceInt(value: number): number {
    if (value < 0) {
      return 0;
    }
    if (value > CacheMaintenanceRules.INT_MAX) {
      return CacheMaintenanceRules.INT_MAX;
    }
    return value;
  }

  /** 上游 substringBeforeLast(delimiter)：找不到分隔符时返回原串（Kotlin 同名语义） */
  private static substringBeforeLast(text: string, delimiter: string): string {
    const index: number = text.lastIndexOf(delimiter);
    if (index < 0) {
      return text;
    }
    return text.substring(0, index);
  }
}
