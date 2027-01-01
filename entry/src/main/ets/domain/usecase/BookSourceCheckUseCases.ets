import { BookSourceCheckGateway } from '../gateway/BookSourceCheckGateway';

/**
 * 上游 domain/usecase/BookSourceCheckUseCases.kt（8 行，文件里只有 StartBookSourceCheckUseCase 一个类）
 * 逐项复刻。网关已落地（domain/gateway/BookSourceCheckGateway.ets，含 Status/Failure/Result/State 四个值类型），
 * 直接 import，不再自带临时端口。
 *
 * 形态差异：`operator fun invoke` -> 普通方法 invoke（ArkTS 不做 operator 调用约定）；
 * suspend -> async（Promise）。
 */
export class StartBookSourceCheckUseCase {
  private readonly gateway: BookSourceCheckGateway;

  constructor(gateway: BookSourceCheckGateway) {
    this.gateway = gateway;
  }

  /** 上游 suspend operator fun invoke(sourceIds: Set<String>, keyword: String) */
  async invoke(sourceIds: Set<string>, keyword: string): Promise<void> {
    await this.gateway.check(sourceIds, keyword);
  }
}
