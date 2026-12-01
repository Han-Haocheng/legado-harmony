/**
 * 上游 domain/usecase/BackupRestoreUseCase.kt（15 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/BackupRestoreGateway.kt 未移植。这里声明同名端口，gateway 落地后换成 import。
 */
export interface BackupRestoreGateway {
  backup(path: string | null, mode: string): Promise<void>;

  restoreLocal(uri: string): Promise<void>;
}

export class BackupRestoreUseCase {
  private readonly gateway: BackupRestoreGateway;

  constructor(gateway: BackupRestoreGateway) {
    this.gateway = gateway;
  }

  async backup(path: string | null, mode: string): Promise<void> {
    await this.gateway.backup(path, mode);
  }

  async restoreLocal(uri: string): Promise<void> {
    await this.gateway.restoreLocal(uri);
  }
}
