/**
 * okhttp3.Interceptor / Interceptor.Chain 的用点子集逐行转写。
 *
 * 上游的 5 个拦截器全部只用 chain.request() 与 chain.proceed()：
 *  - OkHttpExceptionInterceptor: chain.proceed(request) + 捕获 IOException
 *  - HttpHelper 的 cacheControlInterceptor / UA 拦截器 / cookie 网络拦截器: request.newBuilder() + proceed
 *  - DecompressInterceptor: request.header("Accept-Encoding") / response.body / response.newBuilder()
 * 所以这里不含 connection()/call()（上游一次都没用），超时读值仍保留以对齐 okhttp 的 Chain 形状。
 *
 * 上游用同步的 intercept(chain): Response；本端平台调用是 Promise，因此签名改成
 * Promise<Response>。调用顺序、异常传播、返回值语义都与上游一致。
 */
import { Request } from './Request';
import { Response } from './Response';

export interface Chain {
  request(): Request;

  proceed(request: Request): Promise<Response>;

  connectTimeoutMillis(): number;

  readTimeoutMillis(): number;

  writeTimeoutMillis(): number;
}

export interface Interceptor {
  intercept(chain: Chain): Promise<Response>;
}
