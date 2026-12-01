/**
 * 上游 data/repository/WebDavReadingProgressRepository.kt（59 行）的 1:1 落地。
 * 选型说明：上游的仓储类就叫 WebDavReadingProgressRepository，这里直接把它改造成真实实现
 * （implements ReadingProgressGateway），不再另建 ReadingProgressRepositoryImpl ——
 * 两个类同语义只会制造「哪份在跑」的歧义，且 ArkTS 名义类型下多一层转发没有收益。
 *
 * 6 个成员全部委托 help/AppWebDav.ets（本批新建，上游 help/AppWebDav.kt 的进度同步子集）：
 *  - isConfigured       = AppWebDav.isConfigured（纯本地账号密码判断，不触发网络）
 *  - isConfiguredFlow   = AppWebDav.configState == Ready 的快照（Flow→Promise 口径）
 *  - ensureConfigured() = AppWebDav.ensureConfigured()
 *  - getProgress()      = ensureConfigured + AppWebDav.getBookProgress + ReadingProgress 映射
 *  - uploadProgress()   = ensureConfigured + 先取 System.currentTimeMillis 等价物（Date.now），
 *                         AppWebDav.uploadBookProgress(BookProgress) 为 true 才返回该时刻，否则 null
 *
 * 构造函数注入 BackupSettingsGateway（上游走 Koin 注入同一对象），
 * AppWebDav.of() 保证进程内只有一个实例，配置状态与上游 object 单例一致。
 */
import { BookProgress } from '../entities/BookProgress';
import { ReadingProgressGateway } from '../../domain/gateway/ReadingProgressGateway';
import { ReadingProgress } from '../../domain/model/ReadingProgress';
import { BackupSettingsGateway } from '../../domain/gateway/BackupSettingsGateway';
import { AppWebDav } from '../../help/AppWebDav';

export class WebDavReadingProgressRepository implements ReadingProgressGateway {
  private readonly appWebDav: AppWebDav;

  constructor(backupSettingsGateway: BackupSettingsGateway) {
    this.appWebDav = AppWebDav.of(backupSettingsGateway);
  }

  /**
   * 上游 override val isConfigured: Boolean get() = AppWebDav.isConfigured。
   * 上游刻意用「本地是否配了账号」而不是「本次进程内网络是否初始化成功」（后者会让进度同步入口在初始化失败时永久消失）。
   */
  get isConfigured(): boolean {
    return this.appWebDav.isConfigured;
  }

  /** 上游 override val isConfiguredFlow = AppWebDav.configState.map { it == WebDavConfigState.Ready } */
  isConfiguredFlow(): Promise<boolean> {
    return this.appWebDav.isConfiguredFlow();
  }

  /** isConfiguredFlow 的订阅形态（替代上游 Flow.collect） */
  subscribeIsConfigured(listener: (ready: boolean) => void): () => void {
    return this.appWebDav.subscribeIsConfigured(listener);
  }

  /** 上游 override suspend fun ensureConfigured() = AppWebDav.ensureConfigured() */
  async ensureConfigured(): Promise<void> {
    await this.appWebDav.ensureConfigured();
  }

  /** 上游 override suspend fun getProgress(name, author)：先 ensureConfigured，再取并映射 */
  async getProgress(name: string, author: string): Promise<ReadingProgress | null> {
    await this.appWebDav.ensureConfigured();
    const bookProgress: BookProgress | null = await this.appWebDav.getBookProgress(name, author);
    if (bookProgress === null) {
      return null;
    }
    return new ReadingProgress(bookProgress.name, bookProgress.author,
      bookProgress.durChapterIndex, bookProgress.durChapterPos,
      bookProgress.durChapterTime, bookProgress.durChapterTitle);
  }

  /**
   * 上游 override suspend fun uploadProgress(progress): Long?。
   * 上传时刻在调用前取（System.currentTimeMillis 等价物 Date.now），上传成功才返回它。
   */
  async uploadProgress(progress: ReadingProgress): Promise<number | null> {
    await this.appWebDav.ensureConfigured();
    const uploadTime: number = Date.now();
    const bookProgress: BookProgress = new BookProgress();
    bookProgress.name = progress.name;
    bookProgress.author = progress.author;
    bookProgress.durChapterIndex = progress.durChapterIndex;
    bookProgress.durChapterPos = progress.durChapterPos;
    bookProgress.durChapterTime = progress.durChapterTime;
    bookProgress.durChapterTitle = progress.durChapterTitle;
    const uploaded: boolean = await this.appWebDav.uploadBookProgress(bookProgress);
    return uploaded ? uploadTime : null;
  }
}
