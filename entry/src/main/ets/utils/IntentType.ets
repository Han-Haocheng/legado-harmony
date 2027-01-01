/**
 * 上游 utils/IntentType.kt（30 行）1:1 落地：后缀/URI → MIME 类型映射。
 *
 *   object IntentType {
 *       fun from(uri: Uri): String = from(uri.toString())
 *       fun from(file: File): String = from(file.absolutePath)
 *       fun from(path: String?): String { ...后缀小写后查表... }
 *   }
 *
 * 平台边界（档 4 替身）：android.net.Uri / java.io.File 在 ArkTS 无同名类，
 *  - fromUri(uriText) 对应 from(uri: Uri)：调用方把 Uri.toString() 的结果传进来；
 *  - fromFile(filePath) 对应 from(file: File)：调用方把 file.absolutePath 传进来；
 *  - from(path) 本体保持逐行：先 substringAfterLast('/') 取文件名，再 substringAfterLast('.', '') 取后缀，
 *    lowercase() → 小写；表映射照抄上游（含 mp3→video/* 与 mp4→audio/* 的上游写法）。
 * ArkTS 无同名重载：三个入口按 from / fromUri / fromFile 命名。
 */

function substringAfterLast(text: string, delimiter: string, missingDelimiterValue: string): string {
  const idx: number = text.lastIndexOf(delimiter);
  if (idx < 0) {
    return missingDelimiterValue;
  }
  return text.substring(idx + delimiter.length);
}

export class IntentType {
  /** 上游 IntentType.from(uri: Uri)：Uri.toString()。 */
  static fromUri(uriText: string): string {
    return IntentType.from(uriText);
  }

  /** 上游 IntentType.from(file: File)：File.absolutePath。 */
  static fromFile(filePath: string): string {
    return IntentType.from(filePath);
  }

  /** 上游 IntentType.from(path: String?)。 */
  static from(path: string | null): string {
    let suffix: string | null = null;
    if (path !== null) {
      const name: string = substringAfterLast(path, '/', path);
      suffix = substringAfterLast(name, '.', '').toLowerCase();
    }
    if (suffix === 'm4a' || suffix === 'mp3' || suffix === 'mid' || suffix === 'xmf' ||
      suffix === 'ogg' || suffix === 'wav') {
      return 'video/*';
    }
    if (suffix === '3gp' || suffix === 'mp4') {
      return 'audio/*';
    }
    if (suffix === 'jpg' || suffix === 'gif' || suffix === 'png' || suffix === 'jpeg' || suffix === 'bmp') {
      return 'image/*';
    }
    if (suffix === '' || suffix === 'txt' || suffix === 'json' || suffix === 'log') {
      return 'text/plain';
    }
    if (suffix === 'apk') {
      return 'application/vnd.android.package-archive';
    }
    return '*/*';
  }
}
