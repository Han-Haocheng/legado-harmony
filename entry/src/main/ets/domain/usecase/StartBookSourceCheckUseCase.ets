/**
 * 上游 domain/usecase/BookSourceCheckUseCases.kt（8 行，文件里只有 StartBookSourceCheckUseCase 一个类）
 * 的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/BookSourceCheckGateway.kt 未移植（含 BookSourceCheckStatus /
 * BookSourceCheckFailure / BookSourceCheckResult / BookSourceCheckState 与 `state: StateFlow<...>`）。
 * 本用例只用到 check(sourceIds, keyword)，这里先按同名声明端口；gateway 落地后把这段换成 import，
 * 类的构造与调用不变。
 */
export interface BookSourceCheckGateway {
  check(sourceIds: Set<string>, keyword: string): Promise<void>;
}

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
