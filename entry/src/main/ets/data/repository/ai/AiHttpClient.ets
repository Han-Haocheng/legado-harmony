/**
 * 上游 `data/repository/ai/AiHttpClient.kt`（25 行）逐行转写。
 *
 * 上游：从共享 okHttpClient 派生 AI 专用客户端 —— 连接超时保留，**读超时与 callTimeout 置 0（不超时）**，
 * 因为 AI 生成可能在下一个 token 到达前停几分钟；结束流靠关闭 response（本端是 SseCall.cancel -> destroy）。
 * 请求级 timeoutMillis（页面/后台任务）存在时再派生一个带超时的客户端。
 *
 * 平台差异：@ohos.net.http 的 readTimeout 上限是 300000ms（5 分钟），没有 0=不超时 的语义；
 * 这里用 300000 顶上并记录差异。callTimeout=0 在本端 OkHttpClient 里表示「不做竞速超时」，与上游一致。
 */
import { OkHttpClient, OkHttpClientBuilder } from '../../../help/http/OkHttpClient';
import { HttpHelper } from '../../../help/http/HttpHelper';
import { AiGenerateRequest } from '../../../domain/model/AiModels';

/** 平台 readTimeout 上限 */
export const AI_MAX_READ_TIMEOUT_MS: number = 300000;

let cached: OkHttpClient | null = null;

/** 上游 internal val aiOkHttpClient by lazy */
export function aiOkHttpClient(): OkHttpClient {
  const existing: OkHttpClient | null = cached;
  if (existing !== null) {
    return existing;
  }
  const builder: OkHttpClientBuilder = HttpHelper.okHttpClient().newBuilder();
  builder.connectTimeout(15000);
  builder.readTimeout(AI_MAX_READ_TIMEOUT_MS);
  builder.writeTimeout(60000);
  // 0 = 不做 callTimeout 竞速（上游 callTimeout(0, MILLISECONDS)）
  builder.callTimeout(0);
  const client: OkHttpClient = builder.build();
  cached = client;
  return client;
}

/** 上游 AiGenerateRequest.httpClient()：请求级超时（1s..10min）派生客户端 */
export function httpClientFor(request: AiGenerateRequest): OkHttpClient {
  const timeout: number | null = request.timeoutMillis;
  if (timeout === null) {
    return aiOkHttpClient();
  }
  if (timeout < 1000 || timeout > 600000) {
    throw new Error('AI request timeout out of range: ' + timeout.toString());
  }
  const builder: OkHttpClientBuilder = aiOkHttpClient().newBuilder();
  const readTimeout: number = timeout > AI_MAX_READ_TIMEOUT_MS ? AI_MAX_READ_TIMEOUT_MS : timeout;
  builder.readTimeout(readTimeout);
  builder.callTimeout(timeout);
  return builder.build();
}
