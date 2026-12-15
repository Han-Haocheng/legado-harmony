/**
 * @ohos.net.http 的「标准方法 → method 枚举」与「扩展方法 → customMethod」判定（纯函数，零 import）。
 *
 * 依据（本机 SDK 原文，两条 d.ts 同版本一致）：
 *  - /opt/deveco-sdk/HarmonySDK/26.0.1/openharmony/ets/api/@ohos.net.http.d.ts:1927-2012
 *    export enum RequestMethod { OPTIONS="OPTIONS", GET, HEAD, POST, PUT, DELETE, TRACE, CONNECT, PATCH }；
 *  - 同文件 :84 : method?: RequestMethod（可选，平台缺省 GET）；
 *  - 同文件 :401-416 : customMethod?: string（@since 23），注释原文
 *    「Custom request method. For example, when the WebDAV extension protocol is implemented,
 *      customMethod has a higher priority than method.」
 *    官方文档《通过HTTP发起WebDAV请求》（API 23 起）六个示例（PUT / GET / MKCOL / DELETE /
 *    COPY / MOVE / PROPPATCH）**只给 customMethod、不给 method**。
 *
 * 为什么单列一个模块：旧的 OhosHttpEngine.toOhosMethod 走 `default -> http.RequestMethod.GET`，
 * 于是 PROPFIND / MKCOL 会被平台当成 GET 发出去（issue #349 的根因）。这段判定必须是可复算的
 * 纯函数，由 cases/webdav-multistatus 在 Node 侧直接跑（证据边界见该 case 的 README）。
 */

/** 平台 RequestMethod 能表达的标准方法（顺序照 d.ts:1936-2011 的枚举声明） */
export const STANDARD_HTTP_METHODS: string[] = [
  'OPTIONS', 'GET', 'HEAD', 'POST', 'PUT', 'DELETE', 'TRACE', 'CONNECT', 'PATCH'
];

/**
 * 上游 okhttp 的 method 一律大写；空串按平台缺省 GET 处理（HttpRequestOptions.method 缺省值）。
 * 不改 URL、不校验方法名字符（与 okhttp Request.Builder.method 的宽松度一致）。
 */
export function normalizeMethod(method: string | null): string {
  const trimmed: string = method === null ? '' : method.trim();
  if (trimmed.length === 0) {
    return 'GET';
  }
  return trimmed.toUpperCase();
}

/** true = 走 RequestOptions.method（标准路径）；false = 必须走 RequestOptions.customMethod */
export function isStandardMethod(method: string | null): boolean {
  const normalized: string = normalizeMethod(method);
  for (let i = 0; i < STANDARD_HTTP_METHODS.length; i++) {
    if (STANDARD_HTTP_METHODS[i] === normalized) {
      return true;
    }
  }
  return false;
}
