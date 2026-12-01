/**
 * 上游 domain/usecase/ShrinkDatabaseUseCase.kt（11 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/DatabaseMaintenanceGateway.kt 未移植。产品侧唯一提到它的地方是
 * ui/config/downloadCacheConfig/DownloadCacheConfigScreen.ets 的 `TODO(DatabaseMaintenanceGateway)：上游 VACUUM`。
 * gate 落地后把这段接口声明换成 import。
 */
export interface DatabaseMaintenanceGateway {
  shrink(): void;
}

export class ShrinkDatabaseUseCase {
  private readonly databaseMaintenanceGateway: DatabaseMaintenanceGateway;

  constructor(databaseMaintenanceGateway: DatabaseMaintenanceGateway) {
    this.databaseMaintenanceGateway = databaseMaintenanceGateway;
  }

  execute(): void {
    this.databaseMaintenanceGateway.shrink();
  }
}
