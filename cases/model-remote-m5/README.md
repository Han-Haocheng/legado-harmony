# model-remote-m5 —— model 批 M-5：远程 / 气泡源 / 缓存执行器（5 文件 / 1,374 行）

来源：任务卡 #678（侦察 #632 `.tmp-work/model-inventory.md` §2.4 / §2.6 / §4 M-5）；上游 pin
`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）；产品落点分支
`feat/issue-678-model-m5`。上游路径前缀 `app/src/main/java/io/legado/app/model/`，
产品路径前缀 `entry/src/main/ets/model/`。

## 被测面（5 文件 / 1,374 行）

| 上游文件 | 行 | 产品 `.ets` | 档 | 覆盖要点 |
|---|---:|---|---|---|
| `remote/RemoteBook.kt` | 30 | `model/remote/RemoteBook.ets` | A | 主构造/data class 字段默认值、`isDir`、`fromWebDavFile` 的扩展名与 `isOnBookShelf`、无点文件名回退原串 |
| `remote/RemoteBookManager.kt` | 37 | `model/remote/RemoteBookManager.ets` | B | 5 个抽象方法名/参数形状（Kotlin 反射归一 suspend 的 Continuation 参数后 vs 产品源码解析）；`Uri`→string、`suspend`→Promise |
| `remote/RemoteBookWebDav.kt` | 93 | `model/remote/RemoteBookWebDav.ets` | B | `init`/`makeAsDir`、列目录筛选（目录/书/压缩包）、取单书与空、下载前保存位置先于网络检查、content/file 两路上传、`CustomUrl` 回写 `origin`、删除 |
| `ParagraphBubbleSource.kt` | 238 | `model/ParagraphBubbleSource.ets` | B | 原生 `dp:` 解析与文本选项优先级、`bubble://` scheme 解码、强制气泡 `style=TEXT`/`type`/`click` 元数据、内嵌 SVG（base64/百分号）、`isParagraphComment` |
| `CacheBookModel.kt` | 976 | `model/CacheBookModel.ets` | B | Host 注入、队列计数/诊断、`addRequest` 优先级与暂停解除、`downloadNext` 内容/图片/跳过/重试退避/ConcurrentException、整书与单章暂停恢复、阅读器 `download`/`downloadAwait`、pending read request 合并 |
| `analyzeRule/CustomUrl.kt`（接线依赖） | 48 | `model/analyzeRule/CustomUrl.ets` | A | `RemoteBookWebDav.upload` 直接 import 并 `putAttribute("serverID", ...)`；golden 用 pin 的 CustomUrl.kt 真身，产品回放用已落 CustomUrl.ets |

## 场景表（18 场景 / 123 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_remote_book` | 6 | 目录/文件主构造字段与 `isDir`；`WebDavFile`→`RemoteBook` 的目录不查书架、文件扩展名/书架命中/未命中、无点回退原串、多后缀取末段 |
| `s02_remote_manager_shape` | 5 | 5 个抽象方法名与参数个数（Kotlin suspend 的 Continuation 参数已归一；非行为证据） |
| `s03_webdav_list` | 9 | `makeAsDir` 调用；8 个 WebDavFile 筛出 6 项（dir/txt/epub/azw3/zip/cbz，排除 jpg/无扩展名）；网络不可用文案 |
| `s04_webdav_get_book` | 3 | 命中字段、缺失 null、网络不可用文案 |
| `s05_webdav_download` | 4 | 无保存位置先于网络报错（文案「没有设置书籍保存位置!」）、无网文案、成功保存 URI、LocalBook 落盘调用（文件名 + 字节） |
| `s06_webdav_upload` | 7 | content:// 上传走字节、file:// 上传走本地路径；两路 `origin = webDav::<putUrl>` + serverID 属性（42 保留 / null 删除）；book.update 调用；无网文案 |
| `s07_webdav_delete` | 2 | 删除 URL 下传；无网文案 |
| `s08_paragraph_native` | 19 | 原生 `dp:` 默认/显式选项、displayText>num>count>text>label 优先级、空 displayText 回退 count、color/status 默认、空白与空 payload、`DP:` 大小写、`isParagraphComment` 的 prefix/type/click/pclick/paragraph 与反例 |
| `s09_paragraph_scheme` | 10 | `bubble://` 百分号解码、num 回退、空 displayText、color、键名大小写不敏感、`+` 不转空格、空 query、`isParagraphComment` 的 scheme prefix |
| `s10_paragraph_forced` | 8 | 强制开关态：SVG base64 / 百分号 SVG、URL 文本参数回退、颜色参数回退、style 非 TEXT 拒绝、无文本拒绝、isParagraphComment、force=false 回 null |
| `s11_cachebook_basic` | 11 | 初始诊断/run/stop/queued/runnable/launchable；`addDownload(range)`/单章/Manual 请求（explicit 事件、map 登记、priority）；`setLoading`；`removeDownload` 命中与未命中；`stop` 清空；空操作返回 false |
| `s12_cachebook_success` | 3 | 两章内容任务成功→图片链任务→stateStore `markSuccess`/total；host success 计数与 chapterCached；队列与任务清零；`onTaskRemoved` |
| `s13_cachebook_skips` | 4 | 缺章跳过并 remove；卷跳过并 emitChapterCached；已缓存图片跳过；hasContent 图片任务成功 |
| `s14_cachebook_retry` | 6 | 连续 3 次失败：failedIndices、重试入队、退避后等待标记、第 3 次耗尽写 AppLog 文案并 remove；ConcurrentException 不记失败且仍重试 |
| `s15_cachebook_pause` | 14 | 运行中整书 pause：running/waiting 转 paused、任务取消、stateStore paused；resume 重排；单章 pause/resume、重复 resume、暂停章 remove、stop 收尾 |
| `s16_cachebook_reader` | 5 | 阅读器 download 成功（finish 参数/state/host/ReadBook 记录）；downloadAwait 成功/普通失败/取消；阅读器 download 失败内容与失败计数 |
| `s17_reader_pending` | 2 | 同一章二次 download 合并 pending 请求；完成时两次 contentLoadFinish（当前 reset/preserve + 合并后 reset/preserve） |
| `s18_merge_pending` | 5 | mergePendingReadRequest 的 5 组布尔组合（reset 取或、preserve 取且、缺省 preserve=true） |

## 期望数字（2027-01-02 本分支实测）

- `gen-golden`：exit 0、`runs=2`、`stable=true`、golden sha256 `0eff453754d1f77095569714fa525e09ced4fe7ed4bf5d51b654bc21c73004c5`。
- `verify-fidelity`：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`sameItems=123/totalItems=123`、`sameScenarios=18/18`。
- `apk2hap case --case cases/model-remote-m5 --refs .tmp-work/refs --json`：prepare / replay / fidelity 三 stage PASS、fail 0 / skip 0。

## CacheBookModel 与既有 CacheBook.ets 的裁归位结论

- 上游是**两个独立文件**：`model/CacheBook.kt`（855 行，object 协调器：taskMap/explicitFifo/startProcessJob）与
  `model/CacheBookModel.kt`（976 行，单书执行器：队列/章节任务/暂停/重试/阅读器下载）。本地既有 `model/CacheBook.ets`
  （397 行，波 3 等价承载）自称对应 `CacheBook.kt`，但其内部 `runQueue/runBook` 简化下载循环与 `CacheBookModel.kt` 的职责重叠；
  它不是 `CacheBookModel.kt` 的承载，也不能直接当 `CacheBookModel.kt` 的重写替代。
- 本批结论：**新增 canonical `CacheBookModel.ets`（`CacheBookModel.kt` 1:1），不重写、不删除 `CacheBook.ets`**，登记为「待协调器接线卡收口」：
  1) `CacheBook.ets` 是产品当前唯一活跃缓存入口（`AppModule.init`、`BookshelfManageController`、`MainShell`、`CacheBookDownloadRepository` 等 10+ 处依赖其静态 API），
     本批写域只含 `model/**` 与 `cases/**`，`AppModule` 等装配点禁碰；
  2) 上游本就将协调器与执行器分文件，1:1 模型面必须允许 `model/**` 下两文件并存（AGENTS §5.1 模型白名单，上游依据即两文件）；
  3) 待后续协调器接线卡把 `CacheBook.ets` 的简化执行循环替换为 `CacheBookModel`（由 `CacheBook` 持 `taskMap`），并删除旧 `runQueue/runBook`；
     本 README 登记该迁移债，不宣称已收口。本 PR 无产品消费者 import `CacheBookModel`，不宣称已进入可达图。

## 平台替身登记（B 档，四档口径）

| 替身 | 可证范围 | 失效范围 |
|---|---|---|
| `RemoteBook` 次构造 → `RemoteBook.fromWebDavFile` + `RemoteBookShelfPort` | 扩展名 `substringAfterLast` 与书架命中判定；端口未注入对非目录文件抛错 | `LocalBook.isOnBookShelf` 的真实 BookStore 查询；产品组合根注入点（后续导入链接线） |
| `android.net.Uri` → `string` | 下载返回 URI 串、`content://`/`file://` 分路、`file://` → path | Android Uri 编码/权限/真实 content provider 读流 |
| `RemoteBookWebDav` 的 Koin/OtherSettings/Network/LocalBook/book.update → `RemoteBookWebDavPlatform` | 保存位置先于网络检查、两路上传、`origin` 回写、`updateBook` 调用 | Koin 装配、真实 WebDAV 网络/PROPFIND/PUT、LocalBook 保存位置授权、Room update |
| `WebDav` 网络桩（Kotlin `WebDavStubState` / TS `WebDavStubState`） | 列表过滤、单书、下载字节、上传路径/字节、删除与 makeAsDir 调用序 | 真实 HTTP/DAV 认证、XML 解析、上传流读取 |
| `android.net.Uri.decode` → `uriDecode`（decodeURIComponent，失败回原串） | 正常 UTF-8 百分号解码、`+` 不转空格、空/非法序列回退 | Android Uri.decode 的逐字节容错细节（非法序列可能部分解码，本端整串回退） |
| `android.util.Base64.decode(DEFAULT)` → `util.Base64Helper.decodeSync` + `util.TextDecoder` | 标准 base64 SVG payload 解码；失败回 `Uri.decode` | Android DEFAULT 的换行/URL-safe/非法字符容忍度；@kit.ArkTS 运行时行为（本机只在 Node 桩上重放） |
| `GSON.fromJsonObject<Map<String,String>>` → `JSON.parse` + 仅字符串/数字/布尔 | 选项 JSON 解析、对象/数组/坏 JSON 返回 null | Gson 数字/缺省/异常文本细节；多 key 顺序（Map 访问序） |
| `AnalyzeUrl.paramPattern` | `\s*,\s*(?=\{)` 同字面量 | Kotlin `Regex.find` 的 range 语义（MATCH 首字符）与 JS `exec.index` 语义对照 |
| `ParagraphBubbleRenderer.SCHEME_PREFIX`（M-6 未落） | `bubble://paragraph` 同值常量，`isParagraphComment`/`parse` 识别 | M-6 落地后的真实 Renderer 引用接线；本文件不宣称已接 Renderer |
| `help/coroutine.Coroutine/CompositeCoroutine` → `CacheBookTask`/`Set<CacheBookTask>` | 惰性起始、回调顺序、取消派发 onCancel/onFinally、timeout 注册、pending 手动完成；`s15/s17` 覆盖 | 真实 kotlinx.coroutines 线程调度/取消传播/超时中断；本端取消无法中断底层 Promise，120s timeout 在 Node 重放中需 `process.exit` 收尾 |
| `ReadBook` / `BookHelp` / `AppLog` → `CacheBookPlatformPort` + `Logger` | 当前书判定、contentLoadFinish 参数、downloaded/failed 记数、getContent/countImages、错误日志文案 | M-6 ReadBook 常驻态、BookHelp 图片缓存真实实现、日志持久化 |
| `ConcurrentException` → `instanceof ConcurrentException`（#727 落点 `exception/ConcurrentException.ets` 后改判）；`CancellationException` 仍 `Error.name` 判定 | s14 并发异常不记失败、s16 await 取消返回 "download canceled" | `ConcurrentException` 真实继承链（`NoStackTraceException`）；`CancellationException` 本端无协程库，维持名称约定 |

## 证据边界（必读）

- golden 由 pin commit 的 9 个上游文件（5 目标 + CacheDownloadModels/Queue/StateStore + CustomUrl）加 Kotlin 边界桩（`stubs/` 21 个 Kotlin + 1 个 Keep.java + 共享 Gson 24 个 Java 文件）经 javac/kotlinc 编译执行产出；
  **golden 基于这些 stub，不等于与原 Android 实现等价**。Gson 桩来自 `cases/_shared-stubs/gson`（M-2 同源，只读复用）。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（prepare 改 import 并展开 enum/abstract；Node `--experimental-strip-types`）；
  证明 ETS 语义与本案 stub 语义一致，**不是 ArkTS 运行时等价**（ArkTS 编译/运行由 Lead 统一验证）。
- `s02` 形状断言：Kotlin 反射 `parameterCount` 对 suspend 多计 1 个 `Continuation`，harness 已按 `kotlin.coroutines.Continuation` 末参归一；产品解析按 abstract 方法展开后的函数签名计数。只证形状，不证行为。
- 产品 5 个文件目前均未被产品树其它文件 import（`RemoteBookWebDav` 消费链需 RemoteBookRepository 后续接线；`ParagraphBubbleSource` 消费链需 M-6 LegacyReader/ReadBookController；`CacheBookModel` 需 `CacheBook` 协调器接线）；
  **不宣称已进入可达图**，产品编译由 Lead 统一验证。M-2 已落 `CustomUrl.ets` 仍由本批 `RemoteBookWebDav.ets` import（本批新增唯一消费者）。

## 未覆盖面 / 缺口（不宣称有 golden 覆盖）

1. **超时路径**：`DOWNLOAD_TIMEOUT_MS`（120s）的 `withTimeout` 未做真实 120s 等待；仅证 timeout 注册与 Promise.race 代码路径，长等待/中断语义未覆盖。
2. **真实并发/线程安全**：Kotlin 去掉 `@Synchronized`，本端单线程事件循环；并发多回调交错与真实协程调度不在本 case（平台替身边界）。
3. **CacheBookModel 的未逐分支**：`downloadNext` 中 pause 刚好落在 `getChapter` await 窗口（上游 sync getChapter 无此窗口）；`download` 的 stale `onDownloadSet` 重试分支；阅读器 `download` 的显式取消路径（onCancel）；`startImageCacheTask` 的 paused 分支；`downloadAwait` 中 `ensureChapterImagesCached` 抛 CancellationException 的重抛；`removeDownload` 正在运行（有 task）分支。
4. **图片下载回调**：`saveCachedImagesTask`/`saveCachedImagesAwait` 的 `onProgress` 中间进度回调未被触发（stub 立即成功），只证调用与成功链。
5. **ParagraphBubbleSource 缓存**：`parseCache` 的 512 条 LRU 淘汰、4096 超长直通、开关切换 key 不可直接观测（无公开缓存读数）；只证等价结果，不证淘汰顺序。
6. **非法编码/异常文本**：`Uri.decode` 对非法 percent 序列的 Android 逐字节容错、Gson 对非字符串值的宽松转换、Base64.DEFAULT 对换行的宽容度未覆盖（产品口径见替身说明）。
7. **RemoteBookWebDav 真实网络/DAV**：WebDav 协议 XML、PROPFIND/MKCOL/PUT/DELETE 的真实字节与认证不在本 case（help/webdav 既有 case 覆盖）；本 case 只证编排与顺序。
8. **CacheBook.ets 旧执行器**：见上「裁归位结论」；旧 `runQueue/runBook` 未被本 case 覆盖，其与 CacheBookModel 的统一由后续协调器接线卡收口。

## 转写面（重要）

- **RemoteBook**：主构造保留 6 参（含默认值）；上游 `constructor(webDavFile)` → `static fromWebDavFile` + `RemoteBookShelfPort`；`LocalBook.isOnBookShelf` 端口化（fail-closed）。
- **RemoteBookManager**：`android.net.Uri` → `string`；`suspend` → `Promise`；`MutableList` → `RemoteBook[]`；ArkTS 抽象类/抽象方法名与参数逐字对齐。
- **RemoteBookWebDav**：构造器 `runBlocking makeAsDir` → `init()` / `static create`；Koin/OtherSettings/NetworkUtils/LocalBook/book.update → `RemoteBookWebDavPlatform`；`WebDav.downloadInputStream/upload(Uri)/upload(path)` → 本地 `download()/upload(Uint8Array)/uploadFile(path)`；上传后 `CustomUrl.putAttribute("serverID", serverID)` 接线。
- **ParagraphBubbleSource**：object → 类静态面；`Spec` → 顶层 `ParagraphBubbleSpec`；`SCHEME_PREFIX` 暂由本文件同值常量承载（M-6 接 Renderer 后改引用）；`GSON`→`JSON.parse`；`Base64`/`Uri.decode`→`util.Base64Helper`+`util.TextDecoder`/`decodeURIComponent`；`AnalyzeUrl.paramPattern`→本地同字面量；LRU 用 Map 访问序。
- **CacheBookModel**：嵌套 `Host`→`CacheBookModelHost`、`Diagnostics`→`CacheBookModelDiagnostics`、`Pair`→`CacheBookQueueCounts`；`Coroutine/CompositeCoroutine`→`CacheBookTask`/`Set<CacheBookTask>`；`ReadBook/BookHelp`→`CacheBookPlatformPort`；`AppLog.put`→`Logger.error`；`ConcurrentException` → `instanceof` 真类（#727 起；`exception/ConcurrentException.ets`）、`CancellationException` 仍按 `Error.name` 判定；重载按 ArkTS 惯例分名：`download(scope, context)`→`downloadNext`、`isPaused(index)`→`isPausedChapter`、`addDownload(index)`+`addDownload(start,end)`→`addDownload(start, end=null)`；私有字段 `isPaused/isLoading/isStopped/waitingRetry`→`*Value`（public 方法名不变）。
- **CustomUrl**（接线依赖，M-2 已落）：本批不改其实现，只作为 `RemoteBookWebDav.upload` 的 import 消费方；golden 使用 pin 的 `CustomUrl.kt` 真身。

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
node cases/model-remote-m5/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/model-remote-m5/closure \
  --main .tmp-work/refs/model-remote-m5/closure/Main.kt --out out/case/model-remote-m5/golden --json
node --experimental-strip-types cases/model-remote-m5/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/model-remote-m5/golden.json \
  --actual out/case/model-remote-m5/actual.json --json
"$APK2HAP_BIN" case --case cases/model-remote-m5 --refs .tmp-work/refs --json
```

> 注：`scenarios.ts` 末尾 `process.exit(0)` 仅用于 Node 重放结束时清掉产品 `CacheBookTask.timeout` 的 120000ms 定时器（ArkTS 环境无「定时器保持进程」问题），不改变任何场景断言。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/model-remote-m5/golden.json` | `0eff453754d1f77095569714fa525e09ced4fe7ed4bf5d51b654bc21c73004c5` |
| `cases/model-remote-m5/harness/Main.kt` | `e4577cf70ee253801ccd274a0a562bb7e2f4026fd7372a03d4696d6249c0f6ff` |
| `cases/model-remote-m5/src/scenarios.ts` | `60e0e79cb4f2dca22f6435ca3207e1f8d847621ec8c44d13d99083e6f6c4c7ae` |
| `cases/model-remote-m5/src/prepare.mjs` | `c288544232295c36a0da8dee862ca918e0481a82f0d8ed63b2f5b0bcca8d10a3` |
| `cases/model-remote-m5/src/replay-stubs.ts` | `f1b3ee3a579ac78c357cc369d833d8262abd967f8b28d8effaf933c170e0783f` |
| `cases/model-remote-m5/case.json` | `1f8a66dfe3e60dd88d160b3b8d23f744057537861861cd3b7b0210991abef419` |
