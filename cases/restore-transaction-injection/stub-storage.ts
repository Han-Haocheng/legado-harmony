/**
 * cases/restore-transaction-injection/stub-storage.ts —— Restore.ets 重放外依赖的替身（C 类）。
 *
 * Backup / BackupExporter / BackupRestoreLock / BookSourceImport 只被 restore()/restoreUnzipped()
 * （锁、解压、读盘、lastBackup）使用；Restore.apply 路径不触达，触达即响亮失败。
 * BookSourceImportResult 在 RestoreResult 里只作类型位，按 stub-gateway.ts 惯例导出同名类
 * 让具名导入可解析。
 */
const offPath = (what: string): never => {
  throw new Error('stub-storage: ' + what + ' 不在本 case 重放路径（Restore.apply 不做解压/锁/lastBackup/书源导入）');
};

export const Backup = {
  backupPath(): string {
    return offPath('Backup.backupPath');
  },
  zipFilePath(): string {
    return offPath('Backup.zipFilePath');
  },
  writeLastBackup(): Promise<void> {
    return offPath('Backup.writeLastBackup');
  },
};

export const BackupExporter = {
  removeDir(): void {
    offPath('BackupExporter.removeDir');
  },
  removeFile(): void {
    offPath('BackupExporter.removeFile');
  },
};

export const BackupRestoreLock = {
  withLock(): Promise<void> {
    return offPath('BackupRestoreLock.withLock');
  },
};

export const BookSourceImport = {
  importList(): Promise<never> {
    return offPath('BookSourceImport.importList');
  },
};

export class BookSourceImportResult {
  summary(): string {
    return '';
  }
}
