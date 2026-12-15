/**
 * cases/backup-restore-repository/stub-backup.ts —— help/storage/Backup.ets 的调用记录替身。
 *
 * 只实现被仓储调用的 backupLocked(context, path, mode)；gate 用来观察仓储是否真的 await
 * （先不 resolve，看仓储的 Promise 有没有提前 settle），boom 用来观察失败是否透出。
 */
import { record } from './stub-recorder.ts';

let gate: Promise<void> | null = null;

export function setBackupGate(p: Promise<void> | null): void {
  gate = p;
}

export const Backup = {
  async backupLocked(context: unknown, path: unknown, mode: unknown): Promise<void> {
    record('Backup', 'backupLocked', [context, path, mode]);
    if (mode === 'boom') {
      throw new Error('backup-failed');
    }
    if (gate !== null) {
      await gate;
    }
  }
};
