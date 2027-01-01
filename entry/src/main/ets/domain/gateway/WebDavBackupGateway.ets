import { WebDavBackup } from '../model/WebDavBackup';

/**
 * WebDavBackupGateway —— 上游 domain/gateway/WebDavBackupGateway.kt（14 行，7 个成员）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；上游 val isJianGuoYun: Boolean → readonly 属性。
 */
export interface WebDavBackupGateway {
  /** 上游 val isJianGuoYun: Boolean */
  readonly isJianGuoYun: boolean;

  /** 上游 suspend fun syncConfig() */
  syncConfig(): Promise<void>;

  /** 上游 suspend fun test(): Boolean */
  test(): Promise<boolean>;

  /** 上游 suspend fun backup() */
  backup(): Promise<void>;

  /** 上游 suspend fun getBackupNames(): List<String> */
  getBackupNames(): Promise<string[]>;

  /** 上游 suspend fun getLatestBackup(): WebDavBackup? */
  getLatestBackup(): Promise<WebDavBackup | null>;

  /** 上游 suspend fun restore(name: String) */
  restore(name: string): Promise<void>;
}
