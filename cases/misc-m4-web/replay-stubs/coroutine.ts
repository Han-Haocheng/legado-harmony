// 重放边界替身：help/coroutine/Coroutine 的 CoroutineScope / CancellationException
export class CoroutineScope {
  readonly name: string;
  constructor(name: string = '') { this.name = name; }
}
export class CancellationException extends Error {
  constructor(message: string = 'Job was cancelled') { super(message); this.name = 'CancellationException'; }
}
