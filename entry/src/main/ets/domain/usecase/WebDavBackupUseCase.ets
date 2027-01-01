import { WebDavBackup } from '../model/WebDavBackup';
import { WebDavBackupGateway } from '../gateway/WebDavBackupGateway';

/**
 * 上游 domain/usecase/WebDavBackupUseCase.kt（41 行）的 1:1 落地。
 *
 * 网关：canonical domain/gateway/WebDavBackupGateway.ets（上游 7 个成员；内联副本已删）。
 * 注意上游每个操作前都先 syncConfig()（配置来自设置库，可能被用户在别处改过），顺序不要合并。
 */
export class WebDavBackupUseCase {
  private readonly webDavBackupGateway: WebDavBackupGateway;

  constructor(webDavBackupGateway: WebDavBackupGateway) {
    this.webDavBackupGateway = webDavBackupGateway;
  }

  get isJianGuoYun(): boolean {
    return this.webDavBackupGateway.isJianGuoYun;
  }

  async refreshConfig(): Promise<void> {
    await this.webDavBackupGateway.syncConfig();
  }

  async test(): Promise<boolean> {
    await this.webDavBackupGateway.syncConfig();
    return this.webDavBackupGateway.test();
  }

  async backup(): Promise<void> {
    await this.webDavBackupGateway.syncConfig();
    await this.webDavBackupGateway.backup();
  }

  async getBackupNames(): Promise<string[]> {
    await this.webDavBackupGateway.syncConfig();
    return this.webDavBackupGateway.getBackupNames();
  }

  async getLatestBackup(): Promise<WebDavBackup | null> {
    await this.webDavBackupGateway.syncConfig();
    return this.webDavBackupGateway.getLatestBackup();
  }

  async restore(name: string): Promise<void> {
    await this.webDavBackupGateway.syncConfig();
    await this.webDavBackupGateway.restore(name);
  }
}
