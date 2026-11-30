import { ReadingProgress } from '../model/ReadingProgress';
import { ReadingProgressGateway } from '../gateway/ReadingProgressGateway';

/**
 * 上游 domain/usecase/UploadReadingProgressUseCase.kt（13 行）的 1:1 落地。
 *
 * 端口来自 domain/gateway/ReadingProgressGateway.ets（唯一声明处，实现是
 * data/repository/WebDavReadingProgressRepository.ets）。此前本文件与
 * GetReadingProgressUseCase.ets 各声明一份同名 interface，ArkTS 名义类型下两份互不兼容，
 * 已合并成一份 import。
 */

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
