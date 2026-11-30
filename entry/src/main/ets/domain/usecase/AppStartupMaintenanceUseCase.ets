/**
 * 上游 domain/usecase/AppStartupMaintenanceUseCase.kt（12 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/AppStartupGateway.kt 未移植。这里声明同名端口，gateway 落地后换成 import。
 */
export interface AppStartupGateway {
  deleteNotShelfBooks(): Promise<void>;
}

export class AppStartupMaintenanceUseCase {
  private readonly appStartupGateway: AppStartupGateway;

  constructor(appStartupGateway: AppStartupGateway) {
    this.appStartupGateway = appStartupGateway;
  }

  async deleteNotShelfBooks(): Promise<void> {
    await this.appStartupGateway.deleteNotShelfBooks();
  }
}
