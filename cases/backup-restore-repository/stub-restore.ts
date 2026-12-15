/**
 * cases/backup-restore-repository/stub-restore.ts —— help/storage/Restore.ets 的调用记录替身。
 *
 * 只实现被仓储调用的 restore(context, uri)；'throw://' 前缀用来观察失败是否透出。
 */
import { record } from './stub-recorder.ts';

export const Restore = {
  async restore(context: unknown, uri: unknown): Promise<void> {
    record('Restore', 'restore', [context, uri]);
    if (typeof uri === 'string' && uri.startsWith('throw://')) {
      throw new Error('restore-failed');
    }
  }
};
