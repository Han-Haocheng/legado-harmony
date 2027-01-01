import { DatabaseMaintenanceGateway } from '../gateway/DatabaseMaintenanceGateway';

/**
 * 上游 domain/usecase/ShrinkDatabaseUseCase.kt（11 行）逐项复刻。
 *
 * 形态差异：上游 execute / gateway.shrink 都是同步 fun；本端 gateway 层统一成 Promise
 * （见 domain/gateway/DatabaseMaintenanceGateway.ets 文件头），故 execute 也返回 Promise 并 await。
 */
export class ShrinkDatabaseUseCase {
  private readonly databaseMaintenanceGateway: DatabaseMaintenanceGateway;

  constructor(databaseMaintenanceGateway: DatabaseMaintenanceGateway) {
    this.databaseMaintenanceGateway = databaseMaintenanceGateway;
  }

  /** 上游 fun execute() */
  async execute(): Promise<void> {
    await this.databaseMaintenanceGateway.shrink();
  }
}
