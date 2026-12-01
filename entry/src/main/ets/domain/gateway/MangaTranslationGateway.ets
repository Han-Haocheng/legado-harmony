import {
  MangaTranslationGlobalSettings, MangaTranslationPage, MangaTranslationProgress,
  MangaTranslationResult, MangaTranslationSettings
} from '../model/manga/MangaTranslation';

/**
 * MangaTranslationGateway —— 上游 domain/gateway/MangaTranslationGateway.kt（33 行，15 个方法）逐项复刻。
 *
 * 形态差异：方法型 Flow -> Promise 快照（globalSettings/useGlobalSettings/settings）；suspend -> async；
 * Map<String, String> -> Map<string, string>；回调参数 progress: (MangaTranslationProgress) -> Unit 用函数类型表达；
 * 上游带默认值的参数（translate 的 force: Boolean = false）在接口里写成必填并在注释标注默认值。
 *
 * 上游注释（语义要保留）：
 *  - storedSettings：未经产物降级的存储值——界面用它说明「保存过的端侧选择在当前产物里不可用」，
 *    不要拿它驱动运行或缓存；
 *  - recompose：只用已存文本/锚点做 SMART 或 PATCH 组合，**从不调用 AI 服务**；
 *  - clearAll：删掉每本书的已译位图与中间产物，设置与词表保留。
 */
export interface MangaTranslationGateway {
  /** 上游 fun globalSettings(): Flow<MangaTranslationGlobalSettings> */
  globalSettings(): Promise<MangaTranslationGlobalSettings>;

  /** 上游 suspend fun updateGlobal(transform: (MangaTranslationGlobalSettings) -> MangaTranslationGlobalSettings) */
  updateGlobal(transform: (settings: MangaTranslationGlobalSettings) => MangaTranslationGlobalSettings): Promise<void>;

  /** 上游 fun useGlobalSettings(bookUrl: String): Flow<Boolean> */
  useGlobalSettings(bookUrl: string): Promise<boolean>;

  /** 上游 suspend fun setUseGlobalSettings(bookUrl: String, enabled: Boolean) */
  setUseGlobalSettings(bookUrl: string, enabled: boolean): Promise<void>;

  /** 上游 fun settings(bookUrl: String): Flow<MangaTranslationSettings> */
  settings(bookUrl: string): Promise<MangaTranslationSettings>;

  /** 上游 suspend fun storedSettings(bookUrl: String): MangaTranslationSettings（未降级的存储值） */
  storedSettings(bookUrl: string): Promise<MangaTranslationSettings>;

  /** 上游 suspend fun update(bookUrl: String, transform: (MangaTranslationSettings) -> MangaTranslationSettings) */
  update(bookUrl: string,
    transform: (settings: MangaTranslationSettings) => MangaTranslationSettings): Promise<void>;

  /** 上游 suspend fun glossary(bookUrl: String): Map<String, String> */
  glossary(bookUrl: string): Promise<Map<string, string>>;

  /** 上游 suspend fun setGlossary(bookUrl: String, terms: Map<String, String>) */
  setGlossary(bookUrl: string, terms: Map<string, string>): Promise<void>;

  /** 上游 suspend fun cached(page: MangaTranslationPage): MangaTranslationResult? */
  cached(page: MangaTranslationPage): Promise<MangaTranslationResult | null>;

  /** 上游 suspend fun translate(page, force: Boolean = false, progress: (MangaTranslationProgress) -> Unit) */
  translate(page: MangaTranslationPage, force: boolean,
    progress: (progress: MangaTranslationProgress) => void): Promise<MangaTranslationResult>;

  /** 上游 suspend fun recompose(page, progress)：只用已存文本/锚点组合，不调用 AI 服务 */
  recompose(page: MangaTranslationPage,
    progress: (progress: MangaTranslationProgress) => void): Promise<MangaTranslationResult>;

  /** 上游 suspend fun clearPage(page: MangaTranslationPage) */
  clearPage(page: MangaTranslationPage): Promise<void>;

  /** 上游 suspend fun clear(bookUrl: String) */
  clear(bookUrl: string): Promise<void>;

  /** 上游 suspend fun clearAll()：清所有书的译文产物，设置与词表保留 */
  clearAll(): Promise<void>;
}
