import { ReadingProgress } from '../model/ReadingProgress';
import { ReadingProgressGateway } from '../gateway/ReadingProgressGateway';

/**
 * 上游 domain/usecase/GetReadingProgressUseCase.kt（26 行）的 1:1 落地。
 *
 * 端口来自 domain/gateway/ReadingProgressGateway.ets（唯一声明处，实现是
 * data/repository/WebDavReadingProgressRepository.ets）。此前本文件与
 * UploadReadingProgressUseCase.ets 各声明一份同名 interface，ArkTS 名义类型下两份互不兼容，
 * 已合并成一份 import。
 * isConfiguredFlow 在上游是 `Flow<Boolean>`（可用性变更流）；按「Flow→Promise」口径本端是
 * 一次性快照，需要跟随变化的 UI 请用 gateway.subscribeIsConfigured（订阅真实变更）。
 */

export class GetReadingProgressUseCase {
  private readonly readingProgressGateway: ReadingProgressGateway;

  constructor(readingProgressGateway: ReadingProgressGateway) {
    this.readingProgressGateway = readingProgressGateway;
  }

  /** 上游 `val isConfigured: Boolean get() = gateway.isConfigured` */
  get isConfigured(): boolean {
    return this.readingProgressGateway.isConfigured;
  }

  /** 上游 `val isConfiguredFlow: Flow<Boolean>`（本端为快照，见文件头说明） */
  async isConfiguredFlow(): Promise<boolean> {
    return this.readingProgressGateway.isConfiguredFlow();
  }

  /** 补齐缺失的云端配置（幂等；已初始化成功时为 no-op）。 */
  async ensureConfigured(): Promise<void> {
    await this.readingProgressGateway.ensureConfigured();
  }

  async execute(name: string, author: string): Promise<ReadingProgress | null> {
    return this.readingProgressGateway.getProgress(name, author);
  }
}
