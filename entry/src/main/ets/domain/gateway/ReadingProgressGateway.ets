/**
 * ReadingProgressGateway —— 上游 domain/gateway/ReadingProgressGateway.kt（22 行，5 个成员）逐项复刻。
 *
 * 形态差异（仓内 Flow→Promise 统一口径）：
 *  - val isConfiguredFlow: Flow<Boolean> -> isConfiguredFlow(): Promise<boolean> 一次性快照；
 *    另加 subscribeIsConfigured(listener) 让订阅方拿到「后到的初始化成功」（补齐上游 Flow 的变更语义）。
 *    只读一次 isConfiguredFlow 会停在旧快照，需要跟随变化的调用方必须用 subscribeIsConfigured。
 *  - suspend fun -> Promise。
 *
 * 落在 domain/gateway/ 而不是像此前那样在两个 usecase 文件里各声明一份同名 interface：
 * ArkTS 是名义类型（无结构化类型），两个同名同形状的 interface 互不兼容，
 * 一份声明才能让实现类同时满足读取侧与上传侧两个 usecase。
 */
import { ReadingProgress } from '../model/ReadingProgress';

export interface ReadingProgressGateway {
  /** 上游 val isConfigured: Boolean —— 只看本地是否配了 WebDAV 账号，不触发网络 */
  readonly isConfigured: boolean;

  /** 上游 val isConfiguredFlow: Flow<Boolean>（本端为快照，见文件头） */
  isConfiguredFlow(): Promise<boolean>;

  /** isConfiguredFlow 的订阅形态（替代 Flow.collect；返回取消订阅函数） */
  subscribeIsConfigured(listener: (ready: boolean) => void): () => void;

  /** 上游 suspend fun ensureConfigured()：补齐缺失的云端配置（幂等；已初始化成功时为 no-op） */
  ensureConfigured(): Promise<void>;

  /** 上游 suspend fun getProgress(name, author): ReadingProgress? */
  getProgress(name: string, author: string): Promise<ReadingProgress | null>;

  /** 上游 suspend fun uploadProgress(progress): Long?（返回上传时刻；失败 null） */
  uploadProgress(progress: ReadingProgress): Promise<number | null>;
}
