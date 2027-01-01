# utils-u6-network-cache-log-thread（逻辑层 1:1 · utils 批 U6：网络/缓存/日志/线程 8 文件）

来源：任务卡 #686（侦察 #615 / `.tmp-work/utils-inventory.md` §3 批 U6）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；产品分支 `feat/issue-686-utils-u6`。
上游路径前缀 `app/src/main/java/io/legado/app/utils/`，产品路径前缀 `entry/src/main/ets/utils/`。

## 被测面（8 文件 / 1,499 行）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `NetworkUtils.kt` | 303 | `NetworkUtils.ets` | `isAvailable`、`encodedQuery`/`encodedForm`、`getAbsoluteURL(String?, String)`、`getBaseUrl`、`getSubDomain`/`getSubDomainOrNull`（PSL）、`getDomain`、`getLocalIPAddress`、`isIPv4Address`/`isIPv6Address`/`isIPAddress`；**同 PR 收口**：`service/source/BookSourceUtils.ets` 整文件迁入并删除，`service/source/engine/Utils.ets` 的 `getAbsoluteURL`/`resolveUrl`/`normalizePath` 删除 |
| `ACache.kt` | 783 | `ACache.ets` | `ACache.get`/`getByDir`、`ACacheManager`（容量/条数淘汰 + 最近使用表）、`ACacheUtils`（日期头解析/清除/过期）、`put`（String/JSONObject/JSONArray/ByteArray）、`putSerializable/putBitmap/putDrawable`、`getAsString/getAsBinary/getAsJSONObject/getAsJSONArray/getAsBitmap/getAsDrawable/getAsObject`、`file/remove/clear`；**同 PR 收口**：`help/CacheManager.ets` 文件段删除改走本文件 |
| `LogUtils.kt` | 148 | `LogUtils.ets` | `TIME_PATTERN`、`logger`（JulLogger `Legado`）、`init(cacheDir)`（logs/ + 7 天与 `.lck` 清理）、`d`/`dLazy`/`e`、`upLevel`、`getCurrentDateStr`、`logDeviceInfo`、`printOnDebug` |
| `DebugLog.kt` | 53 | `DebugLog.ets` | `BUILD_DEBUG`/`isBuildDebug`、`DebugLog.e(tag, throwable)`、`e/d/i/w(tag, msg, throwable?)`（DEBUG 门控 + hilog） |
| `AsyncFileHandler.kt` | 18 | `AsyncFileHandler.ets` | `AsyncFileHandler.publish`（isLoggable → globalExecutor → FileHandler.publish）；随带 `LogRecord`/`Formatter`/`LogHandler`/`FileHandler`/`JulLogger` 最小替身 |
| `HandlerUtils.kt` | 49 | `HandlerUtils.ets` | `MainHandler`/`TimeoutMainHandler`、`buildMainHandler`、`isMainThread`、`runOnUI`、`runOnIO`、`uptimeMillis`/`executeIo`/`executeGlobal` + 6 个注入位 |
| `Debounce.kt` | 129 | `Debounce.ets` | `Debounce<T>(wait,maxWait,leading,trailing,func)`、`invoke/cancel/flush/pending`、`debounce()` 工厂 |
| `Throttle.kt` | 16 | `Throttle.ets` | `Throttle<T> : Debounce<T>(wait, wait, leading, trailing, func)`、`throttle()` 工厂 |

## 转写面（步 11b，重要）

- 8/8 目标文件全部转写；无额外上游文件进入闭包（`isAbsUrl`/`isDataUrl` 用同包 stub，真实实现已由 `cases/utils-u4-string-ext-convert` golden 覆盖）。
- 平台替换（B 档，可证/失效范围写进 `docs/known-deviations.md` U6 节与下表「证据边界」）：
  - `NetworkUtils`：ConnectivityManager → `@kit.NetworkKit` connection；`java.net.URL` → `parseBaseUrl`/`resolveRelative`（含 Java 空 authority 丢 `//` 序列化）；`getLocalIPAddress` → `string[]`（默认网络 IPv4 非回环）；`printOnDebug` 静默、`AppLog.put` → `Logger.info`。
  - `ACache`：`File` → 路径 + `@kit.CoreFileKit fileIo`；`org.json` → `Record/Object[]`；Bitmap/Drawable/Serializable → 字节透传（`putBitmap/putDrawable/putSerializable`）；`appCtx.cacheDir/filesDir` → `registerAppCacheDirs`；`Process.myPid` → `registerPidProvider`；构造里的异步扫描线程 → 同步扫描（`js-host-cache-f1` 产品无竞争）。
  - `LogUtils`/`AsyncFileHandler`：`java.util.logging` → 同名最小替身（`JulLogger/LogHandler/FileHandler/AsyncFileHandler/LogRecord/Formatter`，LEVEL_ALL/OFF/WARNING/INFO/FINE 与 JDK 实测一致）；`init(ctx)` → `init(cacheDir: string | null)`；`SimpleDateFormat` → `formatDate` 数值 token 子集；`recordLog` → `registerRecordLogProvider`；设备信息 → `registerDeviceInfoProvider` 快照；`globalExecutor` → `executeGlobal`。
  - `DebugLog`：`android.util.Log` → hilog；`BuildConfig.DEBUG` → `BUILD_DEBUG=false` + `registerBuildDebugProvider`。
  - `HandlerUtils`/`Debounce`/`Throttle`：Handler/Looper → `MainHandler`（setTimeout）+ 注入位；`SystemClock` → `uptimeMillis()`；IO 调度 → `registerIoExecutor`；`operator invoke()` → 具名 `invoke()`；`CoroutineScope` 接收者去掉。
- 重载拆名：`d(tag,lazyMsg)` → `dLazy`；`ACache.get(File,...)` → `getByDir`；`ACache.put(Serializable/Bitmap/Drawable)` → `putSerializable/putBitmap/putDrawable`；`getAbsoluteURL(URL?)` 重载内部化为 `ResolvedBase`。

## 证据边界

- golden 由 **pin commit 的 8 个上游 `.kt` 真身字节**经 kotlinc 编译执行产出（`gen-golden` 内部跑两次 stdout 逐字节一致才落盘：`stable=true`、`runs=2`）。平台/第三方边界只在 `manual-extractions.json` 注入（37 个 stub 文件）：android.* / okhttp PublicSuffixDatabase（仅测试域名用到的 11 条规则，真实 8318 规则 PSL 在产品）/ org.json（`JsonStub` 最小解析器）/ koin / splitties / io.legado.app.*；**golden 基于上述 stub，不等于真实 Android 运行时等价**。
- `js-host-cache-f1` 产品无竞争说明：上游 `ACacheManager` 构造里 `Thread { 扫描目录 }.start()` 与紧接着的 `put` 存在竞态（同一目录 + `countLimit=1` 时 `e1` 偶发被删）；golden harness 在 `ACache.get(dir11, …, 1)` 后 `Thread.sleep(200)` 等扫描线程结束（矩阵唯一计数淘汰场景），产品替身为同步扫描，故无此竞态；该差异登记于 `docs/known-deviations.md`。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（`prepare.mjs` 改 import 后缀 + `@kit.NetworkKit/@kit.CoreFileKit/@kit.ArkTS/@kit.PerformanceAnalysisKit` 替换为 `__stubs` 同形替身；文件 IO 走 `node:fs` 真实临时目录），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**（ArkTS 侧编译/可达性由产品门禁另行覆盖）。
- 假时钟/假 Handler 在 golden（`android.os.SystemClock/Handler/Looper/SystemClock` stubs）与 replay（`HandlerUtils` 注入位 + `FakeMainHandler`）逐算法同构（due 升序 + seq 并列序）；`drainDue` 最多 1000 步。

## 期望数字（实测 @ 本分支，26 场景 / 232 项）

| 项 | 数字 |
|---|---|
| 场景 / 项 | 26 场景 / 232 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`（两次 stdout 逐字节一致）；goldenSha256=`62047c5638a896d0f2709833d6f326b03333a532a3436a3b7bdac953d38d2b38` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`（232/232 项、26/26 场景）、`missingScenarios=0`、`totalItems=232` |
| case.ts（3 stage） | prepare / replay / fidelity 全 PASS（pass=3、fail=0、skip=0） |

## 场景表（26 场景 / 232 项）

| # | 场景 | 项 | 断言 |
|---|---|---:|---|
| 01 | `s01_encoded_query` | 15 | encodedQuery 15 输入（字母数字/空格 `+` `%XX`/坏 `%`/中文/保留字符集） |
| 02 | `s02_encoded_form` | 17 | encodedForm 17 输入（`*-._` 保留、`~`/`é`/`=`/`&`/`/` 需编码、`%2f` 合法） |
| 03 | `s03_ip_predicates` | 18 | isIPv4/isIPv6/isIP：null/空/合法/越界/前导 0/缩写/端口前缀 IPv6/zone id/映射地址 |
| 04 | `s04_url_parts` | 18 | getBaseUrl（null/大小写/端口/非 http）+ getSubDomain/getSubDomainOrNull（PSL：com/com.cn/co.uk/org.cn/IP/大小写/非法）+ getDomain |
| 05 | `s05_absolute_url` | 24 | getAbsoluteURL：空/绝对/协议相对/绝对路径/`../`/`.`/query+fragment/`data:`（含/不含 base64）/`javascript:`/带逗号 base/非法 base/空 authority `http://` |
| 06 | `s06_available` | 9 | isAvailable：无网/WIFI/移动/以太网/VPN/蓝牙-only/空能力/能力 null/WIFI+蓝牙 |
| 07 | `s07_cache_string` | 10 | ACache 字符串 put/get/覆盖/缺键/`file(key)`/remove/removeMissing/clear |
| 08 | `s08_cache_expiry` | 8 | 手工过期头 → null 且文件删除；未来头 → 值；saveTime=60 头条形状；saveTime=0 原样；字节过期/未过期头 |
| 09 | `s09_cache_json` | 8 | JSONObject/JSONArray put/getAsJSONObject/getAsJSONArray/raw；坏 JSON→null；空数组/空对象类型互斥 |
| 10 | `s10_cache_binary` | 10 | ByteArray 读写 hex；Bitmap/Drawable 字节通路（stub compress/draw/decodeByteArray）；raw→getAsBitmap；空字节→null；字节 TTL 头形状 |
| 11 | `s11_cache_evict` | 5 | maxCount=1 条数淘汰（e1 被逐、e2 保留、目录文件数）；clear 后读回 null |
| 12 | `s12_debug_log` | 4 | DEBUG=false 零输出；true 时 e/d/i/w 级别+tag+msg；`e(msg,throwable)`/`e(throwable)` 带栈（含消息/多行） |
| 13 | `s13_async_file_handler` | 4 | 自定义 Formatter 写文件（INFO+WARNING+null）；Level.OFF 不写；isLoggable(null)=false；isLoggable(INFO)=true |
| 14 | `s14_log_utils_capture` | 3 | logger 名 `Legado`；isLoggable(INFO)/FINE；d/dLazy/e 消息与级别经 capture handler |
| 15 | `s15_log_date` | 5 | getCurrentDateStr：TIME_PATTERN/yyyy/M-d H:m:s/yyyy-MM-dd/SSS 5 个形状 |
| 16 | `s16_log_device_info` | 11 | logDeviceInfo 10 行（MANUFACTURER/BRAND/MODEL/SDK_INT/RELEASE/WebViewUserAgent/packageName/heapSize 正则/versionName/versionCode）+ lineCount=11 |
| 17 | `s17_log_init_files` | 7 | init：7 天过期 `old.log` 与 `x.lck` 删除、`ok.log` 保留；recordLog=false 不落盘；upLevel 后 2 行格式匹配；`.txt` 计数 1；externalCacheDir=null 不挂 handler |
| 18 | `s18_handler_run` | 6 | isMainThread；runOnUI 主线程直执行/工作线程入队后 drain；runOnIO 主线程经 IO 调度/工作线程直执行 |
| 19 | `s19_debounce_basic` | 5 | trailing 防抖：invoke@0/@50、drain@1100（重排到 1150）、drain@1150 触发、flush 返回缓存结果 |
| 20 | `s20_debounce_leading` | 5 | leading=true：首调立即触发、@30 返回缓存、drain@1100 重排、@1130 trailing 二次触发、flush |
| 21 | `s21_debounce_maxwait` | 10 | maxWait=150：@0/@50/@70 后 @1150 触发一次；flush；另一实例 @1000/@1150 走 maxing 分支双定时器 → @1150 drain n=1、@1250 drain n=3 |
| 22 | `s22_debounce_cancel_flush` | 7 | cancel 清队列与状态、flush 空、推进不触发、重新 invoke、flush 立即触发、再推进无额外触发 |
| 23 | `s23_debounce_trailing_false` | 6 | leading=true/trailing=false：只触发一次；leading=false/trailing=false：永不触发 |
| 24 | `s24_debounce_clock_back` | 3 | 时钟回拨（timeSinceLastCall<0）触发 shouldInvoke 分支 |
| 25 | `s25_throttle` | 10 | Throttle 时间线 @1000/@1050/@1100/@1200/@1250/@1300；属性 maxWait=wait；throttle() 工厂类型/触发/@2050 |
| 26 | `s26_debounce_factory` | 4 | debounce() 工厂默认属性（maxWait=-1/leading=false/trailing=true）与自定义属性/首调 |

## 已知缺口 / 失效范围（与 known-deviations U6 节同源）

1. **NetworkUtils**：SDK<23 旧 `activeNetworkInfo` 分支未入矩阵；`getLocalIPAddress` 不在矩阵（依赖不可注入的网卡接口）；URL 解析不覆盖 IDN/转义规范化/非 http(s) 特殊协议；相对 `?query` 的 Java 路径怪癖避开矩阵。
2. **ACache**：`ACache.get()` 默认目录（`registerAppCacheDirs` 未注册时抛错）未测；`getAsObject` 对非 Java 序列化字节返回原字节（上游 null）——矩阵不覆盖 Serializable；Bitmap/Drawable 的 PNG 编解码由调用方负责（stub 只验证字节通路）；LRU 同毫秒并列顺序、容量淘汰（只测 countLimit=1）不在矩阵；时钟由真实 `Date.now/system.currentTimeMillis` 驱动（过期靠手工头，不靠等待）。
3. **LogUtils/AsyncFileHandler**：不支持 FileHandler `%g/%u` 模板/XMLFormatter/轮转/编码选项；logger 固定有效级别 INFO；formatDate 不支持文本月份/星期/locale；logDeviceInfo 默认空快照；hilog 落盘格式不等价 Logcat。
4. **DebugLog**：栈文本格式、hilog 格式不等价；默认 release 不输出。
5. **HandlerUtils/Debounce/Throttle**：真实 setTimeout/多线程调度时序与优先级不在矩阵；`isMainThread` 默认 true（worker/taskpool 各自模块实例，跨实例判定失效）；IO/globalExecutor 默认事件循环非真 IO 线程；Core 协程取消/激活语义不搬。
6. **产品接线状态**：8 件均为 1:1 面（NetworkUtils 已有 13 个既有调用方；ACache 经 CacheManager 1 处；LogUtils 等仍待后续接线）；`help/CacheManager.ets` 的 `installCacheRoot` 仍为注入入口（AppModule 不在本批写域）。

## 异名收口（§5.1 替换即删除，同 PR）

- `service/source/BookSourceUtils.ets`（PSL + getBaseUrl/getSubDomain*/isIP*）整文件删除：内容迁入 `utils/NetworkUtils.ets`；5 个调用方（AddBookUseCase、CookieManager、CookieStore、HttpClientInterceptors、WebDav）改引 `utils/NetworkUtils.ets`。
- `service/source/engine/Utils.ets`：删除 `getAbsoluteURL`/`resolveUrl`/`normalizePath`；10 个调用方（MangaChapterPageLoader、BookChapter、WebDav、AnalyzeRule、AnalyzeUrl、Rss、RssParserByRule、BookContent、BookInfo、BookList、SourceScheduler）改引 `utils/NetworkUtils.ets` 的 `getAbsoluteURL`。
- `help/CacheManager.ets`：删除私有 `ADATE01/safeFileName/wrapWithDeadline/parseWithDeadline/ADateEntry/filePathOf/FILENAME_MAX`，文件段改走 `ACache.getByDir(<cacheRoot>/ACache)`（与上游 `ACache.get()` 同名子目录）。
- `docs/facts/reuse-index.json`：登记 8 族（networkUtils / acache / logUtils / debugLog / asyncFileHandler / handlerUtils / debounce / throttle）。
- 未收口：`utils/AppLog.ets`（上游 constant/AppLog.kt 的环形缓冲+hilog UI 门面）与 LogUtils 语义面不同不合并；`help/http/HttpUrl.ets` 的 URL 解析是 HTTP 客户端专用，不在本批 URL 纯函数面（不重复实现 getSubDomain）。

## 受影响既有 case（同 PR 刷新并复跑）

| case | 变更 | 复跑 |
|---|---|---|
| `b3-repoimpl-wave1` / `b3-repoimpl-wave2` | prepare 加 `engine/Utils.ets` 钉 | 3/3 PASS |
| `data-d1-api` | prepare 刷新 `engine/Utils.ets` 钉 | 3/3 PASS |
| `domain-b4` | prepare 刷新 AddBookUseCase 钉；BookSourceUtils 依赖改 NetworkUtils + StringExtensions/Charsets/KtText/AppLog 钉与拷贝；加 NetworkKit/PerfKit 替身 | 3/3 PASS |
| `js-host-cookie-f2` | prepare 刷新 CookieStore 钉 + NetworkUtils/依赖钉；replay-plan 换 NetworkUtils 并补 StringExtensions/KtText/Charsets + networkkit shim；case.json upstream 路径改绝对（原相对路径导致 CLI 恒 SKIP） | 4/4 PASS（含 positive-control） |
| `js-host-cache-f1` | prepare 刷新 CacheManager 钉 + ACache 钉；replay-plan 加 ACache + fs shim 双导出/readTextSync/listFileSync/readSync 返回长度；case.json upstream 路径改绝对；README 缺口 3 更新 | 4/4 PASS（含 positive-control，31/31） |
| `manga-data-gateway-wiring` | verify.mjs 刷新 LOADER 钉 | 2/2 PASS |
| `manga-page-source-extract` | prepare 钉改 loader+NetworkUtils；replay-plan 换 NetworkUtils 并补依赖与 3 个 shim；oracle 按 Java 空 authority 序列化修正（`file:///` base → `file:/`）后重产 golden+冻结 | 5/5 PASS（53/53） |
| `readaloud-ai-cast-usecase` / `readaloud-bgm-store` / `readaloud-cast-misc` / `readaloud-cast-store` | prepare 补 BookChapter/engine·Utils 钉；加 `@kit.NetworkKit` 替换与 KitNetwork 替身（bgm/cast-misc/cast-store 自动闭包经 BookChapter 拉入 NetworkUtils） | 各 3/3 PASS |

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
# 1) 产品 sha 钉 + 上游闭包（pin blob）+ 产品 .ets→.ts 重放树（+ __stubs 边界替身）
node cases/utils-u6-network-cache-log-thread/src/prepare.mjs --refs .tmp-work/refs
# 2) golden（写入 out/case 后拷回 cases/utils-u6-network-cache-log-thread/golden.json）
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/utils-u6-network-cache-log-thread/closure --main .tmp-work/refs/utils-u6-network-cache-log-thread/closure/Main.kt --manual-extractions cases/utils-u6-network-cache-log-thread/manual-extractions.json --out out/case/utils-u6-network-cache-log-thread/golden --json
# 3) 重放 + 保真
node --experimental-strip-types cases/utils-u6-network-cache-log-thread/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/utils-u6-network-cache-log-thread/golden.json --actual out/case/utils-u6-network-cache-log-thread/actual.json --json
# 4) 三 stage 自验（PATH 需含 apk2hap）
PATH="$HOME/.local/bin:$PATH" $APK2HAP_BIN case --case cases/utils-u6-network-cache-log-thread --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/utils-u6-network-cache-log-thread/golden.json` | `62047c5638a896d0f2709833d6f326b03333a532a3436a3b7bdac953d38d2b38` |
| `cases/utils-u6-network-cache-log-thread/actual.json` | `eb2505e1fd337b3d6499c5f281d0b6d7e71e7b484e25912629285ee1ae9bcf3b` |
| `cases/utils-u6-network-cache-log-thread/harness/Main.kt` | `b7321a9cdda02cd4f0036fc5aee236e6961e5f5b66dc68cb2fad2022681ea16e` |
| `cases/utils-u6-network-cache-log-thread/manual-extractions.json` | `d9643628ccda8cd6d043147c776e9bed89e7ce2f0722b4989e107a33d9ee64e3` |
| `cases/utils-u6-network-cache-log-thread/src/prepare.mjs` | `4b3aacdfe8079582743276225e5e0cb60af2642f758c6b83f4f1c9a63f318fbe` |
| `cases/utils-u6-network-cache-log-thread/src/scenarios.ts` | `bef382358770d0f5cfcaf419e5c736d119bfea2b881bad6466fd152528cf9003` |
| `cases/utils-u6-network-cache-log-thread/case.json` | `e9fa41d01ec8d356b19cd23344e75b58d9e0e3f26ec6ff11b3e9bfeb2c9b93d0` |

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | prepare / replay / fidelity 3 stage |
| `src/prepare.mjs` | 产品 sha 钉 + pin blob 闭包 + `.ets→.ts` 重放树 + __stubs 边界替身（__fileio/__networkkit_stub/__perf_stub/__kit_arkts） |
| `harness/Main.kt` | JVM golden 驱动（26 场景 / 232 行） |
| `src/scenarios.ts` | 产品 `.ets` 重放（逐场景同构，含 FakeMainHandler/虚拟时钟与文件 IO 直接断言） |
| `manual-extractions.json` + `stubs/` | 37 个边界替身清单与源码（android.* / okhttp PSL / org.json / koin / splitties / io.legado.app.*） |
| `golden.json` / `actual.json` | 冻结 golden 与本次重放产物 |
