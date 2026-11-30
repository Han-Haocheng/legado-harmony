/**
 * AppLocaleGateway —— 上游 domain/gateway/AppLocaleGateway.kt（14 行，5 个成员）逐项复刻。
 *
 * 形态差异：StateFlow<String> -> readonly 属性 + subscribe 回调；三个同步 fun -> Promise。
 */
export interface AppLocaleGateway {
  /** 上游 val currentLanguage: String */
  readonly currentLanguage: string;

  /** 上游 val language: StateFlow<String>（本端 getter + subscribe） */
  readonly language: string;

  /** 上游 fun setLanguage(language: String) */
  setLanguage(language: string): Promise<void>;

  /** 上游 fun synchronizeFromPlatform() */
  synchronizeFromPlatform(): Promise<void>;

  /** 上游 fun migrateLegacyLanguage(language: String) */
  migrateLegacyLanguage(language: string): Promise<void>;

  /** 语言变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
