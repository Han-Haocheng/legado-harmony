/**
 * 书内搜索用的语义正文投影。
 *
 * Kotlin 源: 上游把段落交给 ReaderChapterSourceParser 生成 semanticContent，段末追加 PARAGRAPH_BREAK，
 * 因此结果以 '\n' 结尾（调用方 trimEnd）。这里改为直接调用同一个解析器，不再自己 join——
 * 否则 <usehtml>…</usehtml> / [newpage] 会漏进搜索摘录（批 3.2 打开 adaptSpecialStyle 后的遗留问题）。
 *
 * htmlSemanticTextResolver 传 ReaderHtmlText.htmlToReaderText：解析器对 <usehtml> 段要求非空解析器
 * （Kotlin requireNotNull），不传会抛。
 */
import { ReaderChapterSource, ReaderChapterSourceParser } from "../../feature/reader/core/source/ReaderChapterSource";
import { htmlToReaderText } from "../../feature/reader/core/source/ReaderHtmlText";

export class SemanticChapterBridge {
  static semanticBody(paragraphs: string[], adaptSpecialStyle: boolean): string {
    const source: ReaderChapterSource = ReaderChapterSourceParser.parse(
      0, "", paragraphs, false, adaptSpecialStyle, htmlToReaderText);
    return source.semanticContent;
  }
}
