import { TextChunk } from './TranslationModels';

/**
 * 上游 domain/model/PartialTranslationAssembler.kt（58 行）的 1:1 落地。
 *
 * 翻译进度里「原文 / 已译文混排」的唯一拼装规则：按原始块顺序逐块取——
 * 有译文用译文；否则若 partialChunk 命中且其内容非空就用它；再否则用原文。块间固定分隔 "\n\n"。
 *
 * 自检（输入 → 期望，手算自上游代码；不依赖网络与 UI）：
 *  A. chunks=[(0,"a"),(1,"b")], map={0:"A"}, partial=null                → "A\n\nb"
 *  B. chunks=[(0,"a"),(1,"b")], map={}, partial=(1,"B")                  → "a\n\nB"
 *  C. chunks=[(0,"a"),(1,"b")], map={0:"A",1:"B"}, partial=(1,"IGNORED") → "A\n\nB"（已译文优先于 partial）
 *  D. chunks=[(0,"a"),(1,"b")], map={1:"B"}, partial=(1,"X")             → "a\n\nB"
 *  E. chunks=[], 任意                                                     → ""
 *  F. hasPartialTranslation({}) → false；hasPartialTranslation({0:"A"}) → true
 *  G. progress({0:"A",2:"C"}, 3) → done=2, total=3（按 map 的 size，不是最大下标）
 */
export class PartialChunkTranslation {
  readonly chunkIndex: number;
  readonly accumulatedText: string;

  constructor(chunkIndex: number, accumulatedText: string) {
    this.chunkIndex = chunkIndex;
    this.accumulatedText = accumulatedText;
  }
}

/** 上游 Pair<Int, Int> 的可读替身（done = 已译块数, total = 总块数） */
export class TranslationChunkProgress {
  readonly done: number;
  readonly total: number;

  constructor(done: number, total: number) {
    this.done = done;
    this.total = total;
  }
}

export class PartialTranslationAssembler {
  /**
   * 上游 assemble(originalChunks, translatedMap, partialChunk = null)。
   * 注意：块间分隔符只在「已有内容」时追加，因此首块前没有 "\n\n"。
   */
  static assemble(originalChunks: TextChunk[], translatedMap: Map<number, string>,
    partialChunk: PartialChunkTranslation | null = null): string {
    if (originalChunks.length === 0) {
      return '';
    }
    let result: string = '';
    for (const chunk of originalChunks) {
      let content: string | undefined = translatedMap.get(chunk.index);
      if (content === undefined && partialChunk !== null && partialChunk.chunkIndex === chunk.index
        && partialChunk.accumulatedText.length > 0) {
        content = partialChunk.accumulatedText;
      }
      if (content === undefined) {
        content = chunk.content;
      }
      if (result.length > 0) {
        result += '\n\n';
      }
      result += content;
    }
    return result;
  }

  /** 上游 hasPartialTranslation(translatedMap) */
  static hasPartialTranslation(translatedMap: Map<number, string>): boolean {
    return translatedMap.size > 0;
  }

  /** 上游 progress(translatedMap, totalChunks): Pair<Int, Int> */
  static progress(translatedMap: Map<number, string>, totalChunks: number): TranslationChunkProgress {
    return new TranslationChunkProgress(translatedMap.size, totalChunks);
  }
}
