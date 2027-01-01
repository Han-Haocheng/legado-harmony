import { AppStartupGateway } from '../gateway/AppStartupGateway';

/**
 * AppStartupMaintenanceUseCase —— 上游 domain/usecase/AppStartupMaintenanceUseCase.kt（12 行）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）。委托目标 = domain/gateway/AppStartupGateway（已落地），
 * 不再内联同名端口。
 */
export class AppStartupMaintenanceUseCase {
  private readonly appStartupGateway: AppStartupGateway;

  constructor(appStartupGateway: AppStartupGateway) {
    this.appStartupGateway = appStartupGateway;
  }

  /** 上游 suspend fun deleteNotShelfBooks() */
  async deleteNotShelfBooks(): Promise<void> {
    await this.appStartupGateway.deleteNotShelfBooks();
  }
}
