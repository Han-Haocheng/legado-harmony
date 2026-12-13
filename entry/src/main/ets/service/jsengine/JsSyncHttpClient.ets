/**
 * JsSyncHttpClient — L3 宿主网络面的可注入同步后端（A2-F4，Goal #183）。
 *
 * 上游语义（help/JsExtensions.kt L107-135/L180-218/L504-586 @ 2e2c63c）：
 *  - ajax(url[, callTimeout]): String? —— AnalyzeUrl.getStrResponse().body；失败**不抛**，
 *    返回 it.stackTraceStr（错误文本作为正常返回值）
 *  - connect(urlStr[, header[, callTimeout]]): StrResponse —— 失败返回 StrResponse(url, stackTraceStr)
 *    （body = 错误文本）；header 参数是 JSON 字符串（GSON 解析为 Map）
 *  - get/post/head(urlStr, headers[, timeout]): jsoup Connection.Response
 *
 * 本端线程边界：JS Worker 宿主回调必须同步返回；@ohos http 是 async-only，Worker 线程
 * Atomics.wait 阻塞事件循环会让 Promise 永不完成 → 同步网络必须由**后端注入**承载：
 *  - 设备侧接线（F4b 候选设计：子 worker + Atomics 握手 / 原生同步栈）由 installSyncHttpClient 注入；
 *  - 未注入时宿主面显式 notWired（不做假成功、不静默空串）。
 *
 * 本文件零 @kit 依赖（Node 重放可加载，cases/js-host-ajax-f4 golden 用）。
 */

/** 上游 StrResponse / Connection.Response 在宿主信封里的等价形态（字段访问语义：resp.body / resp.url / resp.status）。 */
export class JsSyncHttpResponse {
  url: string = '';
  body: string = '';
  status: number = 0;
  /** 请求是否成功（transport 层；HTTP 4xx/5xx 仍算 ok=true——上游 StrResponse 不区分，错误文本走 body） */
  transportOk: boolean = true;
  /** transport 失败时的错误文本（上游 stackTraceStr 的等价承载位，进 body） */
  error: string = '';
}

/**
 * 同步 HTTP 后端契约。method ∈ GET/POST/HEAD；headerJson 是 JSON 对象文本（上游 connect 的
 * header 参数原样透传语义）；callTimeoutMs 对应上游 callTimeout（null=默认）。
 * 实现方必须真同步返回（禁止内部 await/then 依赖）。
 */
export interface JsSyncHttpClient {
  request(method: string, url: string, headerJson: string | null, body: string | null,
    callTimeoutMs: number | null): JsSyncHttpResponse;
}

/** 进程内当前后端（Worker 线程本地实例语义，与 CacheManager/CookieStore 同边界）。 */
let currentClient: JsSyncHttpClient | null = null;

export function installSyncHttpClient(client: JsSyncHttpClient | null): void {
  currentClient = client;
}

export function currentSyncHttpClient(): JsSyncHttpClient | null {
  return currentClient;
}

/**
 * 上游 ajax 失败不抛语义的宿主侧解包：transport 失败 → 返回 error 文本（上游 stackTraceStr 位），
 * 成功 → 返回 body。
 */
export function ajaxBodyOf(resp: JsSyncHttpResponse): string {
  if (resp.transportOk) {
    return resp.body;
  }
  return resp.error;
}

/**
 * 上游 connect 失败返回 StrResponse(url, stackTraceStr) 语义的宿主侧解包：
 * 失败 → body = error 文本、url 原样；成功 → body 原文。
 */
export function connectResponseOf(resp: JsSyncHttpResponse): JsSyncHttpResponse {
  const out = new JsSyncHttpResponse();
  out.url = resp.url;
  if (resp.transportOk) {
    out.body = resp.body;
    out.status = resp.status;
  } else {
    out.body = resp.error;
    out.status = resp.status;
  }
  return out;
}
