# cases/js-host-cookie-f2 —— L3 cookie 宿主面 golden（A2-F2）

Goal: #183（书源 JS 解析 → A2 L3 宿主对象面，方法族 2：cookie）。

## 1. 被测对象与边界

- 实现：`entry/src/main/ets/help/http/CookieStore.ets` 新增同步面 `getCookieSync/getKeySync/replaceCookieSync`
  （复用既有 `cookieToMap/mapToCookie` 纯函数 + `cookieMemoryCache` 内存图，**不建第二实现**）；
  异步面（http 栈 `setCookie/replaceCookie/getCookie/removeCookie`）原样保留。
- 接线：`JsHostBridge` 方法 `getCookie(tag[,key])`（上游 JsExtensions.getCookie L428-435）+
  `JsPurePrelude` 注入 `java.getCookie`。
- replay 通道：`.ets → .ts`（import type 改写 + CookieManager/async 面不进闭包）+ shim，Node 26 直跑。
- 判据：`verify-fidelity` verdict=PASS / fidelityPct=100 / totalItems=9；阳性对照 = 篡改 1 向量必须 FAIL。

## 2. golden 向量 → 上游出处（人工推导，非 kotlinc 执行产物）

| 向量（场景内行） | 上游依据（@ 2e2c63c） |
|---|---|
| s1 cold 空 | CookieStore.kt getCookie L41-68：getCookieNoSession 空 + session 空 → 空串 |
| s2 replaceCookieSync 冷启动直写 | CookieStore.kt L30-39：oldCookie 空 → setCookie |
| s3 replaceCookieSync 命中合并 | CookieStore.kt L30-39：cookieMap.putAll(incoming) |
| s4 >4096 随机裁剪（单键确定性） | CookieStore.kt L57-66：ck.length > 4096 循环裁键 |
| s5 会话覆盖持久同名键 | CookieManager.kt L81-83 getSessionCookie + mergeCookiesToMap（session 在后 putAll 覆盖）|
| s6 getKeySync 命中/缺省 | CookieStore.kt L70-75：合并后取单键 ?: "" |
| s7 空 url/cookie no-op | CookieStore.kt L30-32：TextUtils.isEmpty return |
| s8 fire-and-forget 持久化可见 | CookieStore.kt L19-28 setCookie（内存图先写，DB 落库异步）→ getCookieNoSession 内存命中 |

golden 修正记录（修推导笔误，不改判据）：s5 会话键形——getSubDomain 返回 eTLD+1（example.com），
场景初版误用 `www.example.com` 当键形，修正为 eTLD+1（与上游 CookieManager.getSessionCookie 键形一致）。

## 3. 本批缺口（1:1 缺口语明，失效范围写清）

1. **DB 兜底腿不可同步**：getCookieSync/getKeySync 只读内存图（cookieMemoryCache）；上游内存 miss 后落库读。
   失效范围：进程内 http 栈写过的 cookie 都在内存图上（js 可见）；冷启动直读 DB 的预热是设备接线项。
2. **trim 不回写存储**：上游裁剪后经 removeCookie 持久化；本端同步面只裁剪本次返回（避免同步回调 DB 写）。
3. **Worker 线程本地**：宿主同步面跑在 JS Worker，内存图是该线程的 MemoryCache 实例；主线程写不自动可见
   （与 CacheManager 同款线程边界，设备接线归 A3/E 类接线批次）。
4. **WebView 注入面不搬**：上游 CookieStore 的 @JavascriptInterface 方法面（WebView 内 JS 调用）平台无对应，
   JS 可见面只有 java.getCookie(tag[,key])。

## 4. 为什么不是 kotlinc golden

上游 CookieStore 依赖 Room（appDb.cookieDao）+ okhttp Cookie 实体 + android.webkit.CookieManager——
闭包无法脱离 Android 运行时独立执行（kotlinc 通道在本环境不可用，资源约束：串行）。本 case 用
「上游语义人工推导 + 产品 .ets→.ts 重放对拍」通道，向量逐条带上游 file:line（§2）。等价性证据为
**弱化形态**（声明见 §3），设备侧回归由 Lead 构建树门禁兜底。


## 证据边界

js-host-cookie-f2 证据边界：golden = 上游 CookieStore.kt 同步面语义人工推导 oracle + 产品 CookieStore.ets→.ts 重放对拍（9 向量）——**不等于**与原 Android 实现等价；
js-host-cookie-f2 失效范围见 §3（DB 兜底腿不可同步 / trim 不回写 / Worker 线程本地内存图 / WebView 注入面不搬）；设备回归项由 Lead 构建树门禁兜底。

## 复现

```bash
node cases/_shared/runner.mjs --case js-host-cookie-f2
apk2hap verify-fidelity --golden cases/js-host-cookie-f2/golden.json --actual out/js-host-cookie-f2/actual.json --key scenario --items pages --field text --json
node cases/js-host-cookie-f2/poison.mjs
```

golden.json sha256: 33abca2bbc3b88354c88339d05b4f100062d6ac202f7fd3bc85258e53a69f648

