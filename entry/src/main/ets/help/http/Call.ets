/**
 * okhttp Call + RealInterceptorChain 的用点子集逐行转写。
 *
 * 上游对应点：
 *  - OkHttpUtils.kt: Call.await() = suspendCancellableCoroutine + enqueue + invokeOnCancellation{cancel()}
 *  - OkHttpUtils.kt: newCallResponse 里 response?.close() / call.await() / response.isSuccessful
 *  - okhttp RealInterceptorChain: 每次 proceed 复制 index+1；同一链对象第二次 proceed 抛异常
 *
 * 上游两个入口（execute 阻塞 / enqueue 回调）在本端合并成 execute()/await() 两个 async 方法：
 * @ohos.net.http 只有 Promise 形态，没有阻塞 API，execute() 也只能是异步的。
 * 取消语义保持一致：cancel() 之后 await() 抛 IOException('Canceled')；已经在飞的平台请求无法中断
 * （engine 没有 abort 通道），只是把结果丢弃 —— 这是平台差异，记录在此。
 */
import { Request } from './Request';
import { Response } from './Response';
import { Interceptor, Chain } from './Interceptor';
import { IOException, SocketTimeoutException } from './IOException';

/** Call 需要的客户端快照（避免 Call 直接依赖 OkHttpClient 造成循环 import） */
export class CallConfig {
  readonly interceptors: Interceptor[];
  readonly connectTimeoutMs: number;
  readonly writeTimeoutMs: number;
  readonly readTimeoutMs: number;
  readonly callTimeoutMs: number;

  constructor(interceptors: Interceptor[], connectTimeoutMs: number, writeTimeoutMs: number,
    readTimeoutMs: number, callTimeoutMs: number) {
    this.interceptors = interceptors;
    this.connectTimeoutMs = connectTimeoutMs;
    this.writeTimeoutMs = writeTimeoutMs;
    this.readTimeoutMs = readTimeoutMs;
    this.callTimeoutMs = callTimeoutMs;
  }
}

export class Call {
  private readonly configValue: CallConfig;
  private readonly requestValue: Request;
  private canceled: boolean = false;

  constructor(config: CallConfig, request: Request) {
    this.configValue = config;
    this.requestValue = request;
  }

  request(): Request {
    return this.requestValue;
  }

  isCanceled(): boolean {
    return this.canceled;
  }

  cancel(): void {
    this.canceled = true;
  }

  connectTimeoutMs(): number {
    return this.configValue.connectTimeoutMs;
  }

  readTimeoutMs(): number {
    return this.configValue.readTimeoutMs;
  }

  writeTimeoutMs(): number {
    return this.configValue.writeTimeoutMs;
  }

  /** 上游 Call.await()（enqueue + suspendCancellableCoroutine）的等价实现 */
  async await(): Promise<Response> {
    return this.execute();
  }

  /** 上游 Call.execute() 的等价实现 */
  async execute(): Promise<Response> {
    if (this.canceled) {
      throw new IOException('Canceled');
    }
    const chain = new RealInterceptorChain(this, this.configValue.interceptors, 0,
      this.requestValue);
    const timeout: number = this.configValue.callTimeoutMs;
    if (timeout <= 0) {
      return chain.proceed(this.requestValue);
    }
    return this.awaitWithCallTimeout(chain, timeout);
  }

  /** callTimeout：赢得竞速的一方决定结果；超时后 call 标记取消并抛 SocketTimeoutException */
  private async awaitWithCallTimeout(chain: RealInterceptorChain,
    timeoutMs: number): Promise<Response> {
    let timer: number = -1;
    const timeoutPromise: Promise<Response> = new Promise<Response>(
      (resolve: (value: Response) => void, reject: (reason: Object) => void) => {
        timer = setTimeout(() => {
          this.cancel();
          reject(new SocketTimeoutException('timeout ' + timeoutMs.toString() + 'ms'));
        }, timeoutMs);
      });
    try {
      return await Promise.race([chain.proceed(this.requestValue), timeoutPromise]);
    } finally {
      if (timer !== -1) {
        clearTimeout(timer);
      }
    }
  }
}

export class RealInterceptorChain implements Chain {
  private readonly callValue: Call;
  private readonly interceptors: Interceptor[];
  private readonly index: number;
  private readonly requestValue: Request;
  private ready: boolean = false;

  constructor(call: Call, interceptors: Interceptor[], index: number, request: Request) {
    this.callValue = call;
    this.interceptors = interceptors;
    this.index = index;
    this.requestValue = request;
  }

  request(): Request {
    return this.requestValue;
  }

  connectTimeoutMillis(): number {
    return this.callValue.connectTimeoutMs();
  }

  readTimeoutMillis(): number {
    return this.callValue.readTimeoutMs();
  }

  writeTimeoutMillis(): number {
    return this.callValue.writeTimeoutMs();
  }

  async proceed(request: Request): Promise<Response> {
    if (this.ready) {
      throw new Error('network interceptor must call proceed() exactly once');
    }
    this.ready = true;
    if (this.index >= this.interceptors.length) {
      throw new Error('index out of range');
    }
    const next = new RealInterceptorChain(this.callValue, this.interceptors,
      this.index + 1, request);
    const interceptor: Interceptor = this.interceptors[this.index];
    return interceptor.intercept(next);
  }
}
