import { ReadingProgress } from '../model/ReadingProgress';

/**
 * 上游 domain/usecase/UploadReadingProgressUseCase.kt（13 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/ReadingProgressGateway.kt 未移植。本文件只声明上传侧用到的
 * uploadProgress；getProgress / isConfigured / ensureConfigured 的读取侧声明在 GetReadingProgressUseCase.ets。
 * 两处端口都是同一个上游接口的投影，gateway 落地后合并为一条 import。
 */
export interface ReadingProgressGateway {
  uploadProgress(progress: ReadingProgress): Promise<number | null>;
}

export class UploadReadingProgressUseCase {
  private readonly readingProgressGateway: ReadingProgressGateway;

  constructor(readingProgressGateway: ReadingProgressGateway) {
    this.readingProgressGateway = readingProgressGateway;
  }

  /** 返回云端记录时间戳（上游 `Long?`），null 表示上传失败。 */
  async execute(progress: ReadingProgress): Promise<number | null> {
    return this.readingProgressGateway.uploadProgress(progress);
  }
}
