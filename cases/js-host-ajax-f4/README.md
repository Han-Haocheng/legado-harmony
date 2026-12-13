# cases/js-host-ajax-f4 —— L3 网络宿主面 golden（A2-F4）

Goal: #183（书源 JS → A2 L3 宿主对象面，方法族 4：ajax/connect/get/post/head + 显式未接线族）。

## 1. 被测对象与边界

- 实现：`service/jsengine/JsSyncHttpClient.ets`（可注入同步后端接口 + registry，零 @kit 依赖）+
  `JsHostBridge` dispatch `ajax/connect/get/post/head`（失败语义对齐上游：ajax 失败返回错误文本、
  connect 失败 body=错误文本）+ `JsPurePrelude` 注入 `java.ajax/connect/get/post/head` 与显式未接线族
  （ajaxAll/webView/getVerificationCode/downloadFile/cacheFile → notWired 可读报错）。
- post 参数序照上游：post(urlStr, **body**, headers[, timeout])。
- replay：prelude 字符串 vm 沙箱（协议层）+ JsSyncHttpClient 模块直放（registry/解包语义）。
- 判据：verify-fidelity verdict=PASS / fidelityPct=100 / totalItems=6；阳性对照生效。

## 2. golden 向量 → 上游出处（人工推导，非 kotlinc 执行产物）

| 向量 | 上游依据（@ 2e2c63c） |
|---|---|
| s1 java.ajax=body-of:URL | L107-135：ajax → getStrResponse().body |
| s2 列表取首 | L112-114：url is List → firstOrNull |
| s3 connect {url,body,status} | L180-218：connect → StrResponse 字段访问 |
| s4 post body-first | L556-560：post(urlStr, body, headers) |
| s5 ajaxAll 显式 notWired | 上游存在本批未接线族 → 显式报错不静默 |
| s6 registry + 失败语义 | ajax 失败返回错误文本（stackTraceStr 位）/connect 失败 body=error |

## 3. 本批缺口（1:1 缺口语明，失效范围写清）

1. **同步网络后端未接线**：JsSyncHttpClient 为可注入接口，设备侧接线（候选设计：子 worker + Atomics
   握手 / 原生同步栈）归 F4b。未注入时 java.ajax/connect 显式抛「L3 未实现: 同步网络后端」——
   失效范围：JS 规则网络请求在本批后不可用（显式报错，非静默）。
2. **AnalyzeUrl 链未透传**：上游 ajax 经 AnalyzeUrl（header/并发率/cookieJar/重定向）；本端同步面
   直接 method+url+headerJson+timeout 四参，AnalyzeUrl 集成随接线批次落。
3. **jsoup Connection.Response 方法面未全带**：宿主信封只含 {url, body, status}；上游还有
   headers/cookieJar 等访问器。
4. **ajaxAll/ajaxTestAll/webView/startBrowser 等**：显式 notWired（设备 UI/WebView/并发面依赖）。
5. **Worker 线程本地**：registry 为线程本地实例（与 CacheManager/CookieStore 同边界）。

## 4. 为什么不是 kotlinc golden

上游网络面依赖 OkHttp/AnalyzeUrl/Android 运行时，闭包不可独立执行（kotlinc 通道串行约束）。
「上游语义人工推导 + prelude/registry 重放对拍」，向量逐条带上游 file:line（§2）。等价性证据为
**弱化形态**——不等于与原 Android 实现等价；设备侧回归由 Lead 构建树门禁兜底。

## 证据边界

js-host-ajax-f4 证据边界：golden = 上游 JsExtensions.kt 网络面语义人工推导 oracle + prelude/registry
重放对拍（6 向量）——**不等于**与原 Android 实现等价；js-host-ajax-f4 失效范围见 §3（同步后端未接线 /
AnalyzeUrl 链未透传 / Connection.Response 方法面不全 / 未接线族显式报错）；设备回归项由 Lead 构建树门禁兜底。

## 复现

```bash
node cases/_shared/runner.mjs --case js-host-ajax-f4
apk2hap verify-fidelity --golden cases/js-host-ajax-f4/golden.json --actual out/js-host-ajax-f4/actual.json --key scenario --items pages --field text --json
node cases/js-host-ajax-f4/poison.mjs
```

golden.json sha256: 447256a428319d3714d30ba3b33acf33cdef182868904b7d9cfc30b8274546f4
