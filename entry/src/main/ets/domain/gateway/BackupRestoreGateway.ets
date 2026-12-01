/**
 * BackupRestoreGateway —— 上游 domain/gateway/BackupRestoreGateway.kt（6 行，2 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；String? -> string | null。
 */
export interface BackupRestoreGateway {
  /** 上游 suspend fun backup(path: String?, mode: String) */
  backup(path: string | null, mode: string): Promise<void>;

  /** 上游 suspend fun restoreLocal(uri: String) */
  restoreLocal(uri: string): Promise<void>;
}
