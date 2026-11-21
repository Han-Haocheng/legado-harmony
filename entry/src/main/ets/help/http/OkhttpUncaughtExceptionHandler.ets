/**
 * 上游 help/http/OkhttpUncaughtExceptionHandler.kt 逐行对应。
 *
 * 上游把 OkHttp Dispatcher 线程的未捕获异常写进 AppLog（否则线程池里的异常会被直接吞掉）。
 * ArkTS 的线程模型没有 Thread.setUncaughtExceptionHandler；平台对应物是 errorManager
 * （@ohos.app.ability.errorManager，API 18+）。这里保留同一个收尾函数，注册动作交给宿主（App 启动时
 * 一次性注册，不做长时监听），注册代码见注释 ——help/http 层不主动注册，避免 Worker 里注册监听器。
 *
 * 宿主注册方式（App.ets，API 18+）：
 *   errorManager.on('error', { onerror: (err: BusinessError) => {
 *     OkhttpUncaughtExceptionHandler.uncaughtException(err.name, err);
 *   } });
 */
import { Logger } from '../../utils/AppLog';

export class OkhttpUncaughtExceptionHandler {
  static uncaughtException(threadName: string, error: Object): void {
    let detail: string = '';
    try {
      detail = JSON.stringify(error);
    } catch (e) {
      detail = String(error);
    }
    Logger.error('Okhttp Dispatcher中的线程执行出错 [' + threadName + '] ' + detail);
  }
}
