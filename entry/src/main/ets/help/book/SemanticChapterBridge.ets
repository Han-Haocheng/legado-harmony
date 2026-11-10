// Kotlin 源: app/src/main/java/io/legado/app/help/book/SemanticChapterBridge.kt（边界替身）
//
// 上游把段落交给 ReaderChapterSourceParser 生成 semanticContent，段末追加 PARAGRAPH_BREAK，
// 因此结果以 '\n' 结尾（调用方 trimEnd）。这里保留这一段语义，其余（图片占位 / ruby / 段首胶囊）未翻译。
export class SemanticChapterBridge {
  static semanticBody(paragraphs: string[], adaptSpecialStyle: boolean): string {
    return paragraphs.join("\n") + "\n";
  }
}
