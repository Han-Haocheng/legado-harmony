/**
 * cases/backup-restore-repository/stub-recorder.ts —— 替身调用记录器（只在 case 内，不进产品树）。
 *
 * 作用：让「仓储有没有转发、转发给谁、参数是什么顺序、有没有顺手写第二份落库」变成可断言的读数。
 * APP_CTX 是替身上下文哨兵：产品仓储取 AppModule.context，这里必须逐字比对这个哨兵值，
 * 才能证明「取的是 DI 里的进程内上下文」而不是别的（见 README 期望值推导 A1/A4）。
 */
export const APP_CTX: string = 'app-ctx:sentinel';

export interface StubCall {
  mod: string;
  name: string;
  args: unknown[];
}

export const calls: StubCall[] = [];

export function record(mod: string, name: string, args: unknown[]): void {
  calls.push({ mod, name, args });
}

export function reset(): void {
  calls.length = 0;
}
