import { ReadingProgress } from '../model/ReadingProgress';

/**
 * 上游 domain/usecase/GetReadingProgressUseCase.kt（26 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/ReadingProgressGateway.kt 未移植。本文件只声明读取侧用到的四个成员
 * （上传侧 uploadProgress 声明在 UploadReadingProgressUseCase.ets）。
 * isConfiguredFlow 在上游是 `Flow<Boolean>`（可用性变更流）；按「Flow→Promise」口径本端先降级成
 * 一次性快照，UI 侧若需要「后到的初始化成功也能刷新状态」必须等 gateway 提供回调/订阅后再改，
 * 现在只读一次会停在旧快照——这是已知的语义缺口，不要当成已对齐。
 */
export interface ReadingProgressGateway {
  readonly isConfigured: boolean;

  isConfiguredFlow(): Promise<boolean>;

  ensureConfigured(): Promise<void>;

  getProgress(name: string, author: string): Promise<ReadingProgress | null>;
}

export class GetReadingProgressUseCase {
  private readonly readingProgressGateway: ReadingProgressGateway;

  constructor(readingProgressGateway: ReadingProgressGateway) {
    this.readingProgressGateway = readingProgressGateway;
  }

  /** 上游 `val isConfigured: Boolean get() = gateway.isConfigured` */
  get isConfigured(): boolean {
    return this.readingProgressGateway.isConfigured;
  }

  /** 上游 `val isConfiguredFlow: Flow<Boolean>`（本端为快照，见文件头 TODO） */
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
