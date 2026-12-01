/**
 * MangaExportNaming —— 上游 data/repository/manga/MangaExportWriter.kt 的**纯逻辑部分**（1:1）。
 *
 * 抽出来的理由（Lead 2026-11-30 裁定方案 B）：导出写 zip 的流式部分不可用鸿蒙能力等证，
 * 但「文件名安全化 / 重名去重 / 按魔数定扩展名 / 条目路径拼接」是不依赖流语义的数据面，
 * 必须逐行 1:1，且可单独做 golden。
 *
 * 上游行号：safeName L129-132、uniqueName L134-141、imageExtension L104-127、
 *          条目路径拼接 L26-41（宽度 maxOf(4, 位数)）。
 */
export class MangaExportNaming {
  /** 文件头嗅探读入的字节数（上游 ByteArray(64)） */
  static readonly HEADER_SIZE: number = 64;

  /**
   * 上游 private fun imageExtension(input: InputStream): String —— 只取「按字节判类型」这段。
   * 调用方负责先读最多 64 字节（含「流无进展」判定，那是 IO 语义不在纯逻辑里）。
   * 无法识别时抛错，消息与上游一致。
   */
  static imageExtension(bytes: Uint8Array): string {
    const size: number = bytes.length;
    const matches = (offset: number, signature: number[]): boolean => {
      if (size < offset + signature.length) return false;
      for (let i = 0; i < signature.length; i++) {
        if ((bytes[offset + i] & 0xff) !== signature[i]) return false;
      }
      return true;
    };
    const text = (offset: number, value: string): boolean => {
      const codes: number[] = [];
      for (let i = 0; i < value.length; i++) codes.push(value.charCodeAt(i));
      return matches(offset, codes);
    };
    if (matches(0, [0xff, 0xd8, 0xff])) return 'jpg';
    if (matches(0, [137, 80, 78, 71, 13, 10, 26, 10])) return 'png';
    if (text(0, 'GIF87a') || text(0, 'GIF89a')) return 'gif';
    if (text(0, 'RIFF') && text(8, 'WEBP')) return 'webp';
    if (text(0, 'BM')) return 'bmp';
    if (text(4, 'ftyp')) {
      const avifAt8: boolean = text(8, 'avif') || text(8, 'avis');
      if (avifAt8) return 'avif';
      // 上游 (16..size-4 step 4).any { text(it, "avif") || text(it, "avis") }
      for (let offset = 16; offset <= size - 4; offset += 4) {
        if (text(offset, 'avif') || text(offset, 'avis')) return 'avif';
      }
    }
    throw new Error('Unsupported or invalid comic image');
  }

  /**
   * 上游 fun safeName(value: String): String —— 1:1。
   * 控制字符与 <>:"/\\|?* 全部换成下划线，截断 100 字符，去首尾空白、去尾部的点与空格，空则 "_"。
   */
  static safeName(value: string): string {
    let out: string = '';
    for (let i = 0; i < value.length; i++) {
      const ch: string = value.charAt(i);
      const code: number = value.charCodeAt(i);
      const isControl: boolean = (code < 0x20) || (code === 0x7f);
      const isIllegal: boolean = '<>:"/\\|?*'.indexOf(ch) >= 0;
      out += (isControl || isIllegal) ? '_' : ch;
    }
    if (out.length > 100) out = out.substring(0, 100);
    out = MangaExportNaming.trimBoth(out);
    // trimEnd('.', ' ')：反复去掉末尾的点与空格（Kotlin trimEnd 会去掉全部命中字符）
    while (out.length > 0) {
      const last: string = out.charAt(out.length - 1);
      if (last === '.' || last === ' ') {
        out = out.substring(0, out.length - 1);
      } else {
        break;
      }
    }
    return out.length === 0 ? '_' : out;
  }

  /**
   * 上游 fun uniqueName(base: String, suffix: String, existing: Set<String>): String —— 1:1。
   * 大小写不敏感比较；冲突时 "base (1)suffix"、"base (2)suffix" …
   */
  static uniqueName(base: string, suffix: string, existing: Set<string>): string {
    let name: string = base + suffix;
    let number: number = 1;
    while (MangaExportNaming.anyEqualsIgnoreCase(existing, name)) {
      name = base + ' (' + number + ')' + suffix;
      number = number + 1;
    }
    return name;
  }

  /** 上游 maxOf(4, 最大 chapterNumber 的位数) */
  static chapterWidthOf(chapterNumbers: number[]): number {
    let maxDigits: number = 0;
    for (const n of chapterNumbers) {
      const len: number = Math.trunc(n).toString().length;
      if (len > maxDigits) maxDigits = len;
    }
    return Math.max(4, maxDigits);
  }

  /** 上游 maxOf(4, 最大 pageNumber 的位数) */
  static pageWidthOf(pageNumbers: number[]): number {
    let maxDigits: number = 0;
    for (const n of pageNumbers) {
      const len: number = Math.trunc(n).toString().length;
      if (len > maxDigits) maxDigits = len;
    }
    return Math.max(4, maxDigits);
  }

  /** 上游 L34-35 的条目路径：「<章号补齐>_<安全章名>/<页号补齐>.<ext>」 */
  static entryPath(chapterNumber: number, chapterTitle: string, pageNumber: number,
    extension: string, chapterWidth: number, pageWidth: number): string {
    const chapterPart: string = MangaExportNaming.padStart(Math.trunc(chapterNumber).toString(), chapterWidth);
    const pagePart: string = MangaExportNaming.padStart(Math.trunc(pageNumber).toString(), pageWidth);
    return chapterPart + '_' + MangaExportNaming.safeName(chapterTitle) + '/' + pagePart + '.' + extension;
  }

  /** 上游 padStart(width, '0') */
  private static padStart(value: string, width: number): string {
    let out: string = value;
    while (out.length < width) out = '0' + out;
    return out;
  }

  private static trimBoth(value: string): string {
    let start: number = 0;
    let end: number = value.length;
    while (start < end && MangaExportNaming.isWhitespace(value.charAt(start))) start++;
    while (end > start && MangaExportNaming.isWhitespace(value.charAt(end - 1))) end--;
    return value.substring(start, end);
  }

  /** Kotlin Char.isWhitespace 的近似（含全角空格） */
  private static isWhitespace(ch: string): boolean {
    return ch === ' ' || ch === '\t' || ch === '\n' || ch === '\r' || ch.charCodeAt(0) === 0x3000;
  }

  private static anyEqualsIgnoreCase(set: Set<string>, name: string): boolean {
    const lowered: string = name.toLowerCase();
    let found: boolean = false;
    set.forEach((item: string) => {
      if (item.toLowerCase() === lowered) found = true;
    });
    return found;
  }
}
