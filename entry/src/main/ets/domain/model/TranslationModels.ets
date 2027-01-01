// Kotlin 源: app/src/main/java/io/legado/app/domain/model/TranslationModels.kt（上游 pin 2e2c63c3；TextChunk / DictPair / BookDictionary 三段）
// 逐行等价：字段名/字段顺序/构造参数顺序一致（index / content / paragraphIndices）。
//
// ArkTS 无 data class，按 arkts-port rules/arkts-restrictions.md 的写法落成
// 「class + readonly 字段 + 手写 copy(patch)」；Kotlin copy 的可选参数语义用 TextChunkPatch 表达
// （ArkTS 禁 Partial）。源文件里的 @Keep / androidx.annotation.Keep 已在抽取阶段剥离，
// 该注解只影响 R8 保留，对领域逻辑无任何行为。

/**
 * Kotlin TextChunk.copy(...) 的补丁参数：字段可选，未给的字段保持原值
 * （等价于 Kotlin data class copy 的默认参数）。
 */
export interface TextChunkPatch {
  index?: number;
  content?: string;
  paragraphIndices?: number[];
}

/**
 * 与 Kotlin data class TextChunk(val index: Int, val content: String, val paragraphIndices: List<Int>)
 * 字段一一对应。paragraphIndices 在 Kotlin 是只读 List，这里用 number[] 承载，
 * 仅以「整体替换 / toList() 副本」的方式使用（见 ContentChunker 里的 slice 调用）。
 */
export class TextChunk {
  readonly index: number;
  readonly content: string;
  readonly paragraphIndices: number[];

  constructor(index: number, content: string, paragraphIndices: number[]) {
    this.index = index;
    this.content = content;
    this.paragraphIndices = paragraphIndices;
  }

  /**
   * Kotlin chunk.copy(index = ...) 等义实现。
   * 未出现在 patch 里的字段沿用 this 的原值（与 data class copy 默认值一致）。
   */
  copy(patch: TextChunkPatch): TextChunk {
    return new TextChunk(
      patch.index !== undefined ? patch.index : this.index,
      patch.content !== undefined ? patch.content : this.content,
      patch.paragraphIndices !== undefined ? patch.paragraphIndices : this.paragraphIndices
    );
  }
}

/** 上游 domain/model/TranslationModels.kt 的 data class DictPair（工具链侧新增，供词典策略/翻译用例共用） */
export class DictPair {
  readonly original: string;
  readonly translation: string;

  constructor(original: string, translation: string) {
    this.original = original;
    this.translation = translation;
  }
}

/**
 * 上游 domain/model/TranslationModels.kt:19 的 data class BookDictionary(bookUrl, pairs, updatedAt)。
 * 字段名/顺序/默认值与上游一致；copy(pairs, updatedAt) 对应上游 data class copy 的两个可选参数。
 */
export class BookDictionary {
  readonly bookUrl: string;
  /** 上游 List<DictPair> = emptyList()；Gson 反序列化可能为 null，DictionaryRepositoryImpl.mergeDiscoveredPairs 里用 ?: 兜底 */
  readonly pairs: DictPair[];
  readonly updatedAt: number;

  constructor(bookUrl: string, pairs: DictPair[] = [], updatedAt: number = Date.now()) {
    this.bookUrl = bookUrl;
    this.pairs = pairs;
    this.updatedAt = updatedAt;
  }

  /** 上游 data class copy(pairs = ..., updatedAt = ...)：bookUrl 不变 */
  copy(pairs: DictPair[], updatedAt: number): BookDictionary {
    return new BookDictionary(this.bookUrl, pairs, updatedAt);
  }
}
