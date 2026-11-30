/**
 * 逐行取自上游 `data/entities/readRecord/ReadRecordIdentity.kt`（27 行）。
 * `Regex("[\\p{Z}\\s]+")` 在这里换成逐字符判定：JS 的 `\\s` 与 Java 的 `\\s` 语义不同
 * （JS 含 U+FEFF），直接写 `/[\\p{Z}\\s]+/u` 会改变折叠集合。这里按 Java 口径显式列出
 * `[\\p{Z}\\s]` 的码点集合，结果与上游逐字符一致（见 README §3 边界 5）。
 */
export class ReadRecordIdentity {
  static bookName(value: string): string {
    return ReadRecordIdentity.normalize(value);
  }

  static author(value: string): string {
    return ReadRecordIdentity.normalize(value);
  }

  /** 上游 key(bookName, author)：跨恢复/合并流程复用的稳定身份键（\u0000 分隔，两端先规范化） */
  static key(bookName: string, author: string): string {
    return ReadRecordIdentity.bookName(bookName) + '\u0000' + ReadRecordIdentity.author(author);
  }

  private static normalize(value: string): string {
    const out: string[] = [];
    let pendingSpace = false;
    for (let i = 0; i < value.length; i++) {
      const ch = value.charAt(i);
      if (ReadRecordIdentity.isSpace(ch)) {
        pendingSpace = out.length > 0;
        continue;
      }
      if (pendingSpace) {
        out.push(' ');
        pendingSpace = false;
      }
      out.push(ch);
    }
    return out.join('');
  }

  /** `[\\p{Z}\\s]` 的 Java 口径：ASCII 空白 + Unicode Z 类分隔符 */
  private static isSpace(ch: string): boolean {
    const code = ch.charCodeAt(0);
    if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d || code === 0x20) {
      return true;
    }
    if (code === 0x00a0 || code === 0x1680 || code === 0x2028 || code === 0x2029
      || code === 0x202f || code === 0x205f || code === 0x3000) {
      return true;
    }
    return code >= 0x2000 && code <= 0x200a;
  }
}
