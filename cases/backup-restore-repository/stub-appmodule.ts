/**
 * cases/backup-restore-repository/stub-appmodule.ts —— di/AppModule.ets 的替身。
 *
 * context = 哨兵值（用于断言仓储转发时传的是 DI 上下文）；其余任何属性访问都会被记进 calls，
 * 于是「仓储里有没有顺手写第二份落库」变成 A 类可断言读数（noDaoWrites 项）。
 */
import { APP_CTX, record } from './stub-recorder.ts';

export const AppModule: Record<string, unknown> = new Proxy(
  { context: APP_CTX },
  {
    get(target: Record<string, unknown>, key: string | symbol): unknown {
      if (key === 'context') {
        return APP_CTX;
      }
      if (typeof key === 'string') {
        record('AppModule', key, []);
      }
      return undefined;
    }
  }
);
