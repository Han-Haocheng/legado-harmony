/**
 * 上游 help/http/OkHttpExceptionInterceptor.kt 逐行对应。
 *
 * 上游：IOException 原样抛（并交给 LocalNetworkBlockedNotifier 判断是否是局域网权限被拦），
 * 其它 Throwable 一律包成 IOException。这样才能保证上层的 `catch (e: IOException)` 抓到所有网络失败。
 */
import { Interceptor, Chain } from './Interceptor';
import { Response } from './Response';
import { IOException } from './IOException';
import { LocalNetworkBlockedNotifier } from './LocalNetworkBlockedNotifier';

export class OkHttpExceptionInterceptor implements Interceptor {
  async intercept(chain: Chain): Promise<Response> {
    const request = chain.request();
    try {
      return await chain.proceed(request);
    } catch (err) {
      if (err instanceof IOException) {
        LocalNetworkBlockedNotifier.onRequestFailed(request.url.hostName(),
          err as IOException);
        throw err;
      }
      const wrapped = new IOException(String(err));
      LocalNetworkBlockedNotifier.onRequestFailed(request.url.hostName(), wrapped);
      throw wrapped;
    }
  }
}
