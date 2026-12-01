/**
 * MangaGoogleTranslationException —— 上游 MangaGoogleTranslator.kt L49-51 的内部异常。
 * 带上传入失败的原文，调用方不必回看整页就能定位；消息截断到前 24 个字符（与上游 take(24) 一致）。
 * 单独成文件是因为 ArkTS 一个文件只能有一个默认导出链、而它被 translator 与上层共用。
 */
export class MangaGoogleTranslationException extends Error {
  readonly text: string;

  constructor(text: string, cause: Object) {
    super('Google translation failed for \"' + text.substring(0, Math.min(24, text.length)) + '\"');
    this.name = 'MangaGoogleTranslationException';
    this.text = text;
    (this as MangaExceptionWithCause).cause = cause;
  }
}

interface MangaExceptionWithCause {
  cause?: Object;
}
