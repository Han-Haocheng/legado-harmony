import { BookProgress } from '../entities/BookProgress';
import { ReadingProgress } from '../../domain/model/ReadingProgress';

/**
 * 上游 data/repository/WebDavReadingProgressRepository.kt（59 行）—— 阅读进度同步（WebDAV）仓储。
 *
 * 6 个成员全部委托 help/AppWebDav（本端没有这个模块），另有 Flow<Boolean> 与 System.currentTimeMillis。
 *
 * TODO(缺 help/AppWebDav)：isConfigured / ensureConfigured / getBookProgress / uploadBookProgress /
 *   configState 都没有对应物。
 * TODO(缺 help/WebDavConfigState)：上游 isConfiguredFlow 是 configState.map { it == Ready }。
 * TODO(缺 Flow)：isConfiguredFlow 只能留签名（本端无 Flow），接入时按端口形状补（订阅回调 / Promise 快照）。
 * TODO(缺 domain/gateway/ReadingProgressGateway)：本端 gateway 层只有 BookKnowledgeGateway.ets，故不写 implements。
 *
 * 方法体显式抛「未移植」；不返回 null 冒充「云端没有该书的进度」，也不返回空上传时间冒充成功。
 */
export class WebDavReadingProgressRepository {
  /**
   * 上游 override val isConfigured: Boolean = AppWebDav.isConfigured。
   * 上游刻意用「本地是否配了账号」而不是「本次进程内网络是否初始化成功」（后者会让进度同步入口在初始化失败时永久消失）。
   */
  get isConfigured(): boolean {
    throw new Error('WebDavReadingProgressRepository.isConfigured: help/AppWebDav 尚未移植');
  }

  /**
   * 上游 override val isConfiguredFlow: Flow<Boolean> = AppWebDav.configState.map { it == WebDavConfigState.Ready }
   * TODO(缺 Flow + WebDavConfigState)：预留签名，接入时返回订阅句柄或快照 + 变更通知。
   */

  /** 上游 override suspend fun ensureConfigured() */
  async ensureConfigured(): Promise<void> {
    throw new Error('WebDavReadingProgressRepository.ensureConfigured: help/AppWebDav 尚未移植');
  }

  /** 上游 override suspend fun getProgress(name, author): ReadingProgress?（先 ensureConfigured，再取并映射） */
  async getProgress(_name: string, _author: string): Promise<ReadingProgress | null> {
    throw new Error('WebDavReadingProgressRepository.getProgress: help/AppWebDav.getBookProgress 尚未移植');
  }

  /**
   * 上游 override suspend fun uploadProgress(progress): Long?（返回上传时刻；上传失败返回 null）。
   * 映射关系：ReadingProgress → BookProgress（六个字段同名），成功后返回 System.currentTimeMillis()。
   */
  async uploadProgress(_progress: ReadingProgress): Promise<number | null> {
    throw new Error('WebDavReadingProgressRepository.uploadProgress: help/AppWebDav.uploadBookProgress 尚未移植');
  }
}
