import { BackupRestoreGateway } from '../gateway/BackupRestoreGateway';

/**
 * BackupRestoreUseCase —— 上游 domain/usecase/BackupRestoreUseCase.kt（15 行）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；String? -> string | null。
 * 委托目标 = domain/gateway/BackupRestoreGateway（已落地）。
 */
export class BackupRestoreUseCase {
  private readonly gateway: BackupRestoreGateway;

  constructor(gateway: BackupRestoreGateway) {
    this.gateway = gateway;
  }

  /** 上游 suspend fun backup(path: String?, mode: String) */
  async backup(path: string | null, mode: string): Promise<void> {
    await this.gateway.backup(path, mode);
  }

  /** 上游 suspend fun restoreLocal(uri: String) */
  async restoreLocal(uri: string): Promise<void> {
    await this.gateway.restoreLocal(uri);
  }
}
