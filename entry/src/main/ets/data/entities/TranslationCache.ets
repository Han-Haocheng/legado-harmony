/**
 * TranslationCache — 上游 data/entities/TranslationCache.kt 逐项复刻（7 个字段 + 4 个状态常量 + 3 个派生属性）。
 *
 * 上游是 @Keep 的 data class，落在 .chunks.jsonl 行里（不是 Room 表）：
 * 文件路径已含 bookUrl / chapterIndex / 目标语言，chunkIndex 即行内主键。
 * 因此本端不建表、不配 DAO，只保留 JSON 形状与状态语义。
 *
 * 注解映射：
 *  - @Keep（混淆白名单）：本端无混淆步骤，未搬。
 *  - companion object 的 4 个 const 在本端为 static readonly（名字与值不变）。
 *  - 上游 get isSuccess / isFailed / isPending 派生属性在本端保留为 getter。
 */
export class TranslationCache {
  static readonly STATUS_PENDING: number = 0;
  static readonly STATUS_TRANSLATING: number = 1;
  static readonly STATUS_SUCCESS: number = 2;
  static readonly STATUS_FAILED: number = 3;

  chunkIndex: number = 0;
  originalChunkContent: string = '';
  translatedChunkContent: string | null = null;
  status: number = TranslationCache.STATUS_PENDING;
  errorMessage: string | null = null;
  originalContentHash: string = '';
  provider: string = '';

  get isSuccess(): boolean {
    return this.status === TranslationCache.STATUS_SUCCESS;
  }

  get isFailed(): boolean {
    return this.status === TranslationCache.STATUS_FAILED;
  }

  get isPending(): boolean {
    return this.status === TranslationCache.STATUS_PENDING;
  }
}
