import { ReadRecordIdentity } from './ReadRecordIdentity';

/** 上游 `enum class ReadRecordAliasAction { MERGE, KEEP }` */
export enum ReadRecordAliasAction {
  MERGE = 'MERGE',
  KEEP = 'KEEP'
}

/**
 * 逐项取自上游 `data/entities/readRecord/ReadRecordAliasDecision.kt`（33 行）。
 *
 * 持久化格式：每行 `<key>\u0001<merge|keep>`，key 是 ReadRecordIdentity.key(bookName, author)。
 * 上游 `ReadRecordAliasDecision.decode(line, key)` 只认同 key 的行，非法内容返回 null。
 */
export class ReadRecordAliasDecision {
  private static readonly SEPARATOR: string = '\u0001';

  /** 上游 key(bookName, author) */
  static key(bookName: string, author: string): string {
    return ReadRecordIdentity.key(bookName, author);
  }

  /** 上游 encode(key, action) */
  static encode(key: string, action: ReadRecordAliasAction): string {
    return key + ReadRecordAliasDecision.SEPARATOR + action.toLowerCase();
  }

  /** 上游 decode(line, key)：键不匹配或内容非法返回 null */
  static decode(line: string, key: string): ReadRecordAliasAction | null {
    const prefix: string = key + ReadRecordAliasDecision.SEPARATOR;
    if (!line.startsWith(prefix)) return null;
    const tail: string = line.substring(prefix.length);
    if (tail === 'merge') return ReadRecordAliasAction.MERGE;
    if (tail === 'keep') return ReadRecordAliasAction.KEEP;
    return null;
  }

  /** 上游 removeForKey(lines, key)：删掉同 key 的旧决定行 */
  static removeForKey(lines: string, key: string): string {
    const prefix: string = key + ReadRecordAliasDecision.SEPARATOR;
    const kept: string[] = [];
    for (const line of lines.split('\n')) {
      if (line.length > 0 && !line.startsWith(prefix)) kept.push(line);
    }
    return kept.join('\n');
  }
}
