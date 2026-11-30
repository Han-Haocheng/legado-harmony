/**
 * TranslationTargetLanguage —— 上游 TranslationConstants.targetLanguages 里 `"zh" to "简体中文"` 的元素。
 *
 * 本仓没有 Kotlin Pair（见 docs/known-deviations.md「API 映射约定」：Pair -> 具名类），
 * 因此把「语言码 + 显示名」提升为具名类；字段顺序与上游 to 的两侧一致（first=code, second=displayName）。
 */
export class TranslationTargetLanguage {
  /** 上游 Pair.first（语言码，如 zh / en） */
  readonly code: string;
  /** 上游 Pair.second（显示名，如 简体中文） */
  readonly displayName: string;

  constructor(code: string, displayName: string) {
    this.code = code;
    this.displayName = displayName;
  }
}
