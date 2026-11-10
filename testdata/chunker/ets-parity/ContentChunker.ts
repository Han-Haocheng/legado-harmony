// Kotlin 源: .refs/chunker-case/src/io/legado/app/domain/model/ContentChunker.kt（200 行）
// 逐行等价转写：类名/方法名/局部变量名/分支顺序/边界判断与 Kotlin 一一对应，
// 未合并分支、未做优化、未改默认参数（maxCharsPerChunk = 3000）。
//
// 与 JVM 语义对齐的 5 处（Kotlin 标准库行为，换成 TS 惯用写法会静默偏航，故显式实现）：
//   1. CharSequence.isBlank()：Kotlin = 空串或「每个 Char 都 isWhitespace」
//      （Character.isWhitespace || Character.isSpaceChar）。所以 U+00A0(NBSP) / U+2007 / U+202F /
//      U+3000 算空白，U+FEFF(BOM) / U+200B / U+0085 不算。JS 的 String.trim() 恰好在这几个码点上
//      反过来（trim 去掉 U+FEFF、不去 U+001C..U+001F），因此按码点显式判定，不用 trim()。
//   2. String.replace("\r\n", "\n")：字面量全局替换（无正则语义）。用 split/join 实现，
//      避免 replace(RegExp) 的 $ 展开语义混进来。
//   3. String.split("\n\n")：Kotlin 保留尾部空串，只有源串为空时返回 emptyList()。
//      JS 的 split 对非空串等价（尾部空串同样保留），空串单独返回 []。
//   4. 逐 Char 遍历（splitOversizedParagraph）：Kotlin 的 Char 是 UTF-16 code unit，故用
//      charAt(i) 按下标遍历；for..of 是 code point 语义（会吞掉孤立代理项），不能用。
//   5. StringBuilder：TS 用 string 拼接表达（append -> 加号拼接、length 同名、
//      isEmpty/isNotEmpty -> length === 0 / length > 0、StringBuilder(x) -> 直接赋 x）。

import { TextChunk } from "./TranslationModels.ts";

/**
 * Kotlin object ContentChunker 的等义实现（ArkTS 支持类 + 静态方法，用静态类承载 Kotlin 单例）。
 */
export class ContentChunker {
  /**
   * Kotlin listOf('。', '！', '？', '.', '!', '?', '；', ';', 换行)。
   * ArkTS 没有 Char 类型，单字符用长度为 1 的 string 承载（成员判定见 splitOversizedParagraph）。
   */
  private static readonly sentenceDelimiters: string[] = ['。', '！', '？', '.', '!', '?', '；', ';', '\n'];

  static chunk(text: string, maxCharsPerChunk: number = 3000): TextChunk[] {
    if (ContentChunker.isBlank(text)) {
      return [];
    }

    const normalizedText: string = ContentChunker.replaceAll(text, "\r\n", "\n");
    const paragraphs: string[] = ContentChunker.splitLiteral(normalizedText, "\n\n")
      .filter((it: string) => !ContentChunker.isBlank(it));
    if (paragraphs.length === 0) {
      return [];
    }

    const chunks: TextChunk[] = [];
    let currentChunk: string = "";
    let currentParagraphIndices: number[] = [];
    // Kotlin 里这个计数只写不读（上游遗留），逐行转写时原样保留，不改语义。
    let currentChunkParagraphCount: number = 0;

    for (let paragraphIndex = 0; paragraphIndex < paragraphs.length; paragraphIndex++) {
      const paragraph: string = paragraphs[paragraphIndex];
      if (currentChunk.length === 0) {
        currentChunk = currentChunk + paragraph;
        currentParagraphIndices.push(paragraphIndex);
        currentChunkParagraphCount = 1;
      } else if (currentChunk.length + paragraph.length + 2 <= maxCharsPerChunk) {
        currentChunk = currentChunk + "\n\n" + paragraph;
        currentParagraphIndices.push(paragraphIndex);
        currentChunkParagraphCount++;
      } else {
        if (currentChunk.length > 0) {
          chunks.push(new TextChunk(chunks.length, currentChunk, currentParagraphIndices.slice()));
        }
        currentChunk = paragraph;
        currentParagraphIndices = [paragraphIndex];
        currentChunkParagraphCount = 1;
      }
    }

    if (currentChunk.length > 0) {
      chunks.push(new TextChunk(chunks.length, currentChunk, currentParagraphIndices.slice()));
    }

    const result: TextChunk[] = [];
    for (let i = 0; i < chunks.length; i++) {
      const chunk: TextChunk = chunks[i];
      if (chunk.content.length > maxCharsPerChunk) {
        // Kotlin result.addAll(splitOversizedChunk(chunk, maxCharsPerChunk))
        const oversized: TextChunk[] = ContentChunker.splitOversizedChunk(chunk, maxCharsPerChunk);
        for (let j = 0; j < oversized.length; j++) {
          result.push(oversized[j]);
        }
      } else {
        result.push(chunk);
      }
    }

    // Kotlin: result.mapIndexed { index, chunk -> chunk.copy(index = index) }
    return result.map((chunk: TextChunk, index: number) => chunk.copy({ index: index }));
  }

  private static splitOversizedChunk(chunk: TextChunk, maxCharsPerChunk: number): TextChunk[] {
    const result: TextChunk[] = [];
    const paragraphs: string[] = ContentChunker.splitLiteral(chunk.content, "\n\n");
    let currentSubChunk: string = "";
    let currentParagraphIndices: number[] = [];
    let subChunkIndex: number = chunk.index * 100;

    for (let idx = 0; idx < paragraphs.length; idx++) {
      const paragraph: string = paragraphs[idx];
      if (paragraph.length > maxCharsPerChunk) {
        if (currentSubChunk.length > 0) {
          // Kotlin: TextChunk(subChunkIndex++, ...) —— 先取旧值，再自增。
          result.push(new TextChunk(subChunkIndex++, currentSubChunk, currentParagraphIndices.slice()));
          currentSubChunk = "";
          currentParagraphIndices = [];
        }
        // Kotlin result.addAll(splitOversizedParagraph(...))：subChunkIndex 传值后才 += 100。
        const splitParagraphs: TextChunk[] = ContentChunker.splitOversizedParagraph(
          paragraph,
          ContentChunker.getOrElse(chunk.paragraphIndices, idx, idx),
          subChunkIndex,
          maxCharsPerChunk
        );
        for (let j = 0; j < splitParagraphs.length; j++) {
          result.push(splitParagraphs[j]);
        }
        subChunkIndex += 100;
      } else if (currentSubChunk.length + paragraph.length + 2 <= maxCharsPerChunk) {
        currentParagraphIndices.push(ContentChunker.getOrElse(chunk.paragraphIndices, idx, idx));
        if (currentSubChunk.length > 0) {
          currentSubChunk = currentSubChunk + "\n\n";
        }
        currentSubChunk = currentSubChunk + paragraph;
      } else {
        if (currentSubChunk.length > 0) {
          result.push(new TextChunk(subChunkIndex++, currentSubChunk, currentParagraphIndices.slice()));
        }
        currentSubChunk = paragraph;
        currentParagraphIndices = [ContentChunker.getOrElse(chunk.paragraphIndices, idx, idx)];
      }
    }

    if (currentSubChunk.length > 0) {
      result.push(new TextChunk(subChunkIndex, currentSubChunk, currentParagraphIndices.slice()));
    }

    return result;
  }

  private static splitOversizedParagraph(
    paragraph: string,
    paragraphIndex: number,
    startIndex: number,
    maxCharsPerChunk: number
  ): TextChunk[] {
    const result: TextChunk[] = [];
    const sentences: string[] = [];
    let currentSentence: string = "";

    // Kotlin: for (char in paragraph) —— Char 是 UTF-16 code unit，故按下标 + charAt 遍历。
    for (let i = 0; i < paragraph.length; i++) {
      const char: string = paragraph.charAt(i);
      currentSentence = currentSentence + char;
      // Kotlin: if (char in sentenceDelimiters)
      if (ContentChunker.sentenceDelimiters.indexOf(char) >= 0) {
        sentences.push(currentSentence);
        currentSentence = "";
      }
    }
    if (currentSentence.length > 0) {
      sentences.push(currentSentence);
    }

    let currentChunk: string = "";
    // 同 currentChunkParagraphCount：只写不读（上游遗留），原样保留。
    let currentChunkSentences: number = 0;
    let subIndex: number = startIndex;

    for (let i = 0; i < sentences.length; i++) {
      const sentence: string = sentences[i];
      if (currentChunk.length + sentence.length <= maxCharsPerChunk) {
        currentChunk = currentChunk + sentence;
        currentChunkSentences++;
      } else {
        if (currentChunk.length > 0) {
          result.push(new TextChunk(subIndex++, currentChunk, [paragraphIndex]));
          currentChunkSentences = 0;
        }
        if (sentence.length > maxCharsPerChunk) {
          let remaining: string = sentence;
          while (remaining.length > maxCharsPerChunk) {
            result.push(new TextChunk(subIndex++, remaining.substring(0, maxCharsPerChunk), [paragraphIndex]));
            remaining = remaining.substring(maxCharsPerChunk);
          }
          currentChunk = remaining;
        } else {
          currentChunk = sentence;
          currentChunkSentences = 1;
        }
      }
    }

    if (currentChunk.length > 0) {
      result.push(new TextChunk(subIndex, currentChunk, [paragraphIndex]));
    }

    return result;
  }

  static merge(chunks: TextChunk[]): string {
    // Kotlin: chunks.sortedBy { it.index }.joinToString(分隔行) { it.content }
    // sortedBy 是稳定排序；ECMAScript 2019 起 Array.prototype.sort 也保证稳定，
    // 同 index 的元素保持输入顺序，与 Kotlin 一致。
    const sorted: TextChunk[] = chunks.slice();
    sorted.sort((left: TextChunk, right: TextChunk) => left.index - right.index);
    return sorted.map((it: TextChunk) => it.content).join("\n\n");
  }

  // -------------------------------------------------------------------------
  // JVM 语义辅助（Kotlin 标准库等价物；不是新的业务分支）
  // -------------------------------------------------------------------------

  /** Kotlin CharSequence.isBlank()：空串，或每个 Char 都满足 Char.isWhitespace()。 */
  private static isBlank(text: string): boolean {
    if (text.length === 0) {
      return true;
    }
    for (let i = 0; i < text.length; i++) {
      if (!ContentChunker.isWhitespace(text.charCodeAt(i))) {
        return false;
      }
    }
    return true;
  }

  /**
   * Kotlin Char.isWhitespace() 的字符集（JVM: Character.isWhitespace || Character.isSpaceChar）：
   * 空格分隔符 U+0020 / U+00A0 / U+1680 / U+2000..U+200A / U+202F / U+205F / U+3000，
   * 行与段分隔符 U+2028 / U+2029，以及控制空白 U+0009..U+000D、U+001C..U+001F。
   * 明确排除 U+0085(NEL)、U+200B(ZWSP)、U+FEFF(BOM)、U+180E。
   */
  private static isWhitespace(code: number): boolean {
    if (code >= 0x0009 && code <= 0x000D) {
      return true;
    }
    if (code >= 0x001C && code <= 0x001F) {
      return true;
    }
    if (code === 0x0020 || code === 0x00A0 || code === 0x1680) {
      return true;
    }
    if (code >= 0x2000 && code <= 0x200A) {
      return true;
    }
    if (code === 0x2028 || code === 0x2029 || code === 0x202F || code === 0x205F || code === 0x3000) {
      return true;
    }
    return false;
  }

  /** Kotlin String.replace(oldValue: String, newValue: String)：字面量、全局、非正则。 */
  private static replaceAll(text: string, oldValue: string, newValue: string): string {
    return text.split(oldValue).join(newValue);
  }

  /** Kotlin String.split(delimiter: String)：空串 -> []；非空串保留尾部空串（与 JS split 同形）。 */
  private static splitLiteral(text: string, delimiter: string): string[] {
    if (text.length === 0) {
      return [];
    }
    return text.split(delimiter);
  }

  /** Kotlin List.getOrElse(index) { default }：越界时取 default。 */
  private static getOrElse(values: number[], index: number, fallback: number): number {
    if (index >= 0 && index < values.length) {
      return values[index];
    }
    return fallback;
  }
}
