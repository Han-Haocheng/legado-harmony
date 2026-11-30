import { BookSourceCheckGateway } from '../gateway/BookSourceCheckGateway';

/**
 * 上游 domain/usecase/BookSourceCheckUseCases.kt（8 行，文件里只有 StartBookSourceCheckUseCase 一个类）
 * 的 1:1 落地。
 *
 * 网关已落地（domain/gateway/BookSourceCheckGateway.ets，含 Status/Failure/Result/State 四个值类型），
 * 本文件不再自带临时端口，直接 import——与上游 usecase 只依赖 domain.gateway 的结构一致。
 */

export class StartBookSourceCheckUseCase {
  private readonly gateway: BookSourceCheckGateway;

  constructor(gateway: BookSourceCheckGateway) {
    this.gateway = gateway;
  }

  /** 上游 `suspend operator fun invoke(sourceIds: Set<String>, keyword: String)` */
  async invoke(sourceIds: Set<string>, keyword: string): Promise<void> {
    await this.gateway.check(sourceIds, keyword);
  }
}
