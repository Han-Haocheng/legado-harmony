# misc-m4-web —— 其余逻辑根批 M-4：B 档 5 件（AssetsWeb / 3 个 WebSocket / KtorServer）

来源：任务卡 #741（承接侦察 #708 `.tmp-work/misc-inventory.md` §2 批 M-4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品分支 `feat/issue-741-misc-m4`，基线 `origin/main @ 3409a135`（2027-01-02）。
上游源码前缀为 `app/src/main/java/io/legado/app/`，本 case 产品落点覆盖 `web/**`（前缀 `entry/src/main/ets/`）。

## 被测面（5 上游文件 / 514 行 + 平台层 2 文件；11 场景 / 113 项）

| # | 上游文件 | 行 | 档 | 产品 .ets | golden 场景 / 项数 |
|---|---|---:|---|---|---|
| 1 | `web/utils/AssetsWeb.kt` | 44 | B | `web/utils/AssetsWeb.ets`（rootPath 默认/覆盖、路径规整、MIME 7 分支） | s01 / 24 |
| 2 | `web/socket/BookSourceDebugWebSocket.kt` | 63 | B | `web/socket/BookSourceDebugWebSocket.ets` | s02 3 + s03 5 + s04 8 = 16 |
| 3 | `web/socket/RssSourceDebugWebSocket.kt` | 58 | B | `web/socket/RssSourceDebugWebSocket.ets` | s05 / 6 |
| 4 | `web/socket/BookSearchWebSocket.kt` | 124 | B | `web/socket/BookSearchWebSocket.ets` | s06 13 + s07 1 = 14 |
| 5 | `web/KtorServer.kt` | 225 | B | `web/KtorServer.ets`（含 `web/HttpServer.ets` 升级层 + `service/WebService.ets` 接线） | s08 27 + s09 10 + s10 1 = 38 |
| 补 | （平台替身，无上游对照） | — | B | `web/socket/WebSocketProtocol.ets`（RFC 6455 握手/帧编解码）+ `web/socket/WebSocketSession.ets` | s11 / 15 |

合计 **11 场景 / 113 项**：

- s01（24 项）：AssetsWeb MIME 12 条（html/HTM/js/css/ico/jpg/PNG/svg/data.json/noext/带点目录/file.txt）+ getInputStream 6 组读取（`index.html` / `//assets//app.js` 折叠 / 缺失→null / `../../etc/passwd` 原样规整 / 空 rootPath 保持 web / 自定义 root `custom/`）+ 每组后的 opened 路径账。
- s02（3 项）：书源调试非 JSON 文本帧 → send `数据必须为Json格式` + close(1000,`调试结束`) + break（第二帧不再处理）；JSON 数组 `[1,2]` 走同一 else 分支；starts/cancels 账。
- s03（5 项）：tag/key 空串/缺键/纯空白 5 种 → send `cannot_empty` 资源基值 + close(1000,`调试结束`) + break。
- s04（8 项）：事件流（Message/InfoSource/TocSource/Completed：`!isSourcePayload` 才推、terminal 关闭）+ second_frame_invalid（首帧非 terminal 后继续读帧，第二帧非法 JSON 触发错误串+关闭，finally 取消首会话）+ missing_then_found（查不到源不启动 Debug、继续读下一帧）+ Gson 数值/布尔强转（`{"tag":123,"key":true}` → `book:123|true`）。
- s05（6 项）：RSS 调试非 JSON；空白 tag；事件流（Message/SearchSource/ContentSource/Error）；JSON 数组静默忽略后命中 rs1；starts/cancels 账。
- s06（13 项）：搜索非 JSON、空白 key、缺 key（后两者 `cannot_empty` + close(NORMAL,`Search finish`)）；happy 路径 2 帧 Progress（重复 bookUrl 去重）→ GSON.toJson 文本逐字对拍 + Finished 关闭；两连搜（sentBookUrls 清空重发、resume 计数 2、reads 序 search_scope/match_mode ×2）；Started+Finished 无 Progress；异常路径 close 码 1011（原因文本未入 golden，见下）。
- s07（1 项）：JSON 数组静默忽略后继续处理 `{"key":"after"}` 并按 Finished 关闭。
- s08（27 项）：13 个无体 POST 路由 + `/addLocalBook` 单列 + 12 个 GET 路由的 status / 响应 JSON / 控制器调用日志；未知 POST → 404；GET 多值 query。
- s09（10 项）：静态兜底 `/`（补 index.html）、`/index.html`、`/assets/app.js`（MIME 逐字）、缺失 → 404；`/cover` 无 path 走 BookController.getCover；POST/GET 控制器抛错 → `{"isSuccess":false,"errorMsg":"boom"}`（data 键省略）；`/addLocalBook` 空 multipart → 400 文本；multipart 成功（fileName 表单 + 文件部件）→ data=true + savedFileName。
- s10（1 项）：`startWebSocket` 注册的 3 个路由：`/bookSourceDebug,/rssSourceDebug,/searchBook`。
- s11（15 项）：RFC 6455 参考对拍——accept key 3 例（含 RFC §1.3 样例 `dGhlIHNhbXBsZSBub25jZQ==` → `s3pPLMBiTxaQ9kYGzzhZRbK+xOo=`）、101 响应报文 hex、未掩码文本帧、掩码 `Hello`（RFC §5.7 样例 `818537fa213d7f9f4d5158`）、126/127 长度分支头、关闭帧负载（1000+`bye`）、3 帧拼接解码（帧数/consumed/逐帧 opcode·fin·masked·payload hex）、未掩码客户端帧 error、半帧 partial（1 帧 / consumed 11）。

## 同 PR 收口与复用核对（§5.1）

- `node scripts/find-reuse.mjs` 核对：AssetsWeb / WebSocket / KtorServer / HttpServer 动手前未登记；`docs/facts/reuse-index.json` 登记 7 族（assetsWeb / ktorServer / httpServer / webSocketProtocol / webSocketSession / bookSourceDebugWebSocket / rssSourceDebugWebSocket / bookSearchWebSocket）。
- 替换即删除：旧 `service/web/WebApi.ets`（~490 行，含手写 `mimeOf`、legacy `/get*` 路由、未消费的 `/api/bookshelf|/api/book|/api/bookSource` 与 `/cover?path=` 沙箱代理）**同 PR 删除**；唯一 mime 源改为 `web/utils/AssetsWeb.ets`，路由唯一源改为 `web/KtorServer.ets`，`/cover?path=` 代理并入 `KtorServer.serveCover`，`service/WebService.ets` 改持 `KtorServer`（端口 port + WebSocket 端口 port+1，对齐上游 `WebService.upWebServer`）。
- 唯一 base64 源 = `utils/EncoderUtils.ets`（协议层直接复用，不另写）；唯一 UTF-8 源 = `utils/Charsets.ets`；JSON 校验 = `utils/StringExtensions.ets#isJson`；JSON 编解码 = `utils/GsonExtensions.ets#GSON`。
- `web/HttpServer.ets` 的 WebSocket 升级层：本端写域内补齐（RFC 6455 握手 101 + 帧解码/编码 + ping→pong + 分片拼接 + close 帧），不依赖平台额外能力；协议纯逻辑落 `web/socket/WebSocketProtocol.ets` 并由 s11 产 golden。
- 遗留（不在本卡写域）：`help/DefaultData.ets:448` 注释仍写「读法与 service/web/WebApi.ets 相同」，实际读法未变（rawfile 读取），注释指向待 help 车道更新；`service/web/` 目录已无文件。
- 受影响既有 case：无（`check-case-pin-drift --changed` 选中仅本 case；既有 case 未引用被删 WebApi.ets）。

## 四档登记（平台替身，已写入 `docs/known-deviations.md`「其余逻辑根批 M-4」）

| 文件 | 替身 | 可证范围（golden） | 失效范围（未证/不承诺） |
|---|---|---|---|
| `web/utils/AssetsWeb.ets` | Android AssetManager.open → 静态注入 AssetOpener（产品由 KtorServer 构造注入 context.resourceManager.getRawFileContentSync 适配器，未注入返回 null）；InputStream → Uint8Array | s01：路径规整 6 组、MIME 12 例、异常→null、默认/覆盖 rootPath | 真实 rawfile 读取/压缩/编码；多线程共享 opener |
| `web/socket/WebSocketSession.ets` + 三个 socket | Ktor DefaultWebSocketServerSession → WebSocketServerSession（incoming.next()/send/close/CloseReasonCodes 1000·1011）；Flow.collect → DebugSession.subscribe 回调；appDb DAO → AppModule.bookSources/rssSources；Koin lazy → 静态 configure；SettingsRepository.getPreference → getString/getInt；launch(Dispatchers.IO) → 单线程异步 + SearchJob 取消位 | s02–s07：帧/关闭码/错误串/事件推送/去重/请求装配/取消计数/close 1011 | 真实 Ktor 背压与并发连接；多线程协程抢占（取消位仅在事件回调前检查，不等价于协程中断）；异常关闭原因文本（JVM `toString()` 带类名，golden 只断言 1011 码）；`cannot_empty` 未随系统 locale（按资源基值 en） |
| `web/socket/WebSocketProtocol.ets` + `web/HttpServer.ets` 升级层 | Ktor WebSockets 插件 → 自实现 RFC 6455 握手/帧编解码（SHA-1 纯实现，base64/UTF-8 复用产品 util）；HttpServer 新增 registerWebSocket/upgradeWebSocket/feedWebSocket | s11：accept key 3 例、101 报文、文本/掩码/126/127/关闭帧、3 帧解码、未掩码 error、半帧 partial | TLS(wss)、permessage-deflate、非法 UTF-8 1007 校验、真实 TCP 并发与背压（重放不触网）；HttpServer 升级路径的分片/ping 分支未入 golden（仅协议纯函数 + 路由注册在 golden） |
| `web/KtorServer.ets` | embeddedServer/CIO/routing → HttpServer + handleRequest 分派；ContentNegotiation Gson → 手写 JSON（键序 isSuccess/errorMsg/data，null 键省略）；receiveMultipart → 自实现 multipart 字节解析 + 临时文件；respondOutputStream → HttpResponse.bytes；Bitmap→PNG 分支未落地（本端 Bitmap 无像素）；WebService.serve() → no-op；/cover?path= 沙箱代理为本地扩展（旧 WebApi 迁入）；/addLocalBook 委托 BookController.addLocalBook | s08–s10：27 路由响应与调用日志、静态兜底 MIME、错误 JSON、multipart 400/成功、ws 路由表 | 真实 Ktor 反射型实体字段 JSON 序列化（golden 控制器返回字符串数据，未对拍实体/List/Map 嵌套与 HTML 转义差异）；Bitmap→PNG；大文件流式 multipart；真实网络/TLS/并发 |
| `service/WebService.ets` | 前台 Service + 空闲计时 → 应用内静态生命周期（start 启 HTTP+WS 端口、stop 关两端；serve() no-op）；`__api/*` 旧接口删除 | 非切片（无 golden）；路由面由 s08–s10 覆盖 | Android 后台常驻、通知、唤醒锁、磁贴、网络切换重绑 |

## 证据边界

- golden 由 pin commit 的 5 个上游 `.kt` **真身**（AssetsWeb.kt / BookSourceDebugWebSocket.kt / RssSourceDebugWebSocket.kt / BookSearchWebSocket.kt / KtorServer.kt）经 kotlinc 编译执行产出（`gen-golden` 跑两次 stdout 逐字节一致才落盘：`stable=true`、`runs=2`）；s11 由 `harness/Main.kt` 内独立 RFC 6455 参考（JDK MessageDigest/Base64 + 参考帧编解码）产出。
- 边界 stub 只在 `manual-extractions.json` + `cases/misc-m4-web/stubs/`（36 文件）：Android（AssetManager/TextUtils/Bitmap）、androidx datastore Preferences、kotlinx.coroutines（含 flow）、Ktor（http/http.content/websocket/server.application/engine/cio/plugins/contentnegotiation/plugins/cors/routing/request/response/serialization.gson/utils.io）、Koin GlobalContext、splitties appCtx、io.legado.app（R/ReturnData/controllers/appDb/entities/LocalPreferencesKeys/SettingsRepository/gateways/model/usecase/Debug/LocalBook/WebService/utils）。闭包自身不预置 stub。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 重写相对 import 到 `.ts`、边界 import 映射到 `__stubs/*`：AppModule / Debug / Coroutine / SearchBooksUseCase / WebService / controllers / @kit.*；`replay-stubs/` 下 12 个同形替身）。被测 6 个产品文件（AssetsWeb / 3 个 socket / KtorServer / WebSocketProtocol + HttpServer 的 HttpRequest/HttpResponse）全为真身；协作方（Debug、AppModule、SearchBooksUseCase、控制器、WebService、@kit 文件/网络）是边界 stub。证明的是**本矩阵逐项同值**，不是 ArkTS 运行时等价，也不代表 Android 运行时等价。
- 重放恒定性：Kotlin harness 的 `launch` stub 同步执行协程块；Node 侧重放会话每取一帧前让出 100 次微任务，使后台搜索在下一帧前跑完（与同步 launch 同序）。
- 转写面（重要）：5/5 目标文件全部落盘同名 `.ets`（无未转目标文件）。平台新增 `web/socket/{WebSocketSession,WebSocketProtocol}.ets` 为 B 档同形承载；`service/WebService.ets` 改接线；`service/web/WebApi.ets` 删除。
- 未入 golden 的面：`KtorServer.respondReturnData` 的 Bitmap→PNG 分支；`/cover?path=` 沙箱文件读取分支；`/addLocalBook` 临时文件读写细节（仅断言响应与 fileName）；`BookSearchWebSocket` 的 INTERNAL_ERROR 原因文本（仅断言码 1011）；真实网络/并发；`HttpServer` 帧分片/ping-pong 集成路径。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m4-web --refs .tmp-work/refs --json --timeout 180000
node scripts/gate-harmony-slice.mjs --case misc-m4-web --no-cache --json

# 单步（在仓根执行）
node cases/misc-m4-web/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/misc-m4-web/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m4-web/golden.json --actual out/case/misc-m4-web/actual.json --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=113`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/misc-m4-web/closure --main .tmp-work/refs/misc-m4-web/closure/Main.kt --manual-extractions cases/misc-m4-web/manual-extractions.json --out out/case/misc-m4-web/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/misc-m4-web/golden.json` | `6b59971925c36d0c00670b89ae9bd63dcc0a2912e1dee9633ef0e2a03c74695f` |
| `cases/misc-m4-web/harness/Main.kt` | `93e4cc375d67ea571700aa39169913f639b5e2969efc04d651a4c50795e5adf3` |
| `cases/misc-m4-web/manual-extractions.json` | `f3549c0774c87615c5fd8f392d765d558d426eee00fcd1caf36ff1a5a71eee21` |
| `cases/misc-m4-web/src/prepare.mjs` | `a75cc2991633ee68124098057982c5fc553f088fde7cb2688a44f83618da8445` |
| `cases/misc-m4-web/src/scenarios.ts` | `4937f3535faa626a7c0708400efdf597bdcc4f2cbc9679da33f9f4c95cd203d3` |
| `cases/misc-m4-web/case.json` | `5791ed2ec6c28089f8039b511962bf1c50df542941681f5034d7f1334129183e` |
| `entry/src/main/ets/web/utils/AssetsWeb.ets` | `e12dfa65c150cf3d73b65fb19ae4c60a7a7b3a7e658b4a4da029ffc83e91aea1` |
| `entry/src/main/ets/web/socket/WebSocketSession.ets` | `81284b8894d38dfca0287ffea2399c39581510211b9fe36c4195328b7d085152` |
| `entry/src/main/ets/web/socket/WebSocketProtocol.ets` | `82563c347f6399cc5be33eae7f44ea8593b8e92ffa8be8dfbe8de635a7f60d78` |
| `entry/src/main/ets/web/socket/BookSourceDebugWebSocket.ets` | `c39e289a1018f1f91ab932e9107612d1cc850aa7203a1ee85d4ea9ccd3e7054c` |
| `entry/src/main/ets/web/socket/RssSourceDebugWebSocket.ets` | `f8e172c591c7984e908e0f102186df7835c9593326613d8fab306be10b3c0af9` |
| `entry/src/main/ets/web/socket/BookSearchWebSocket.ets` | `5080a18921dca94aa247dc242690370aa370e34a60499bb3b017158769e66614` |
| `entry/src/main/ets/web/HttpServer.ets` | `c3c569835949c8a4d2a87c47c6b217865aceb1d34b4436579d88ac845fc5624a` |
| `entry/src/main/ets/web/KtorServer.ets` | `f6856ba7b3e53b9de8a166d68e360e102196adca2a09bb531c6a9e0f877229c5` |
| `entry/src/main/ets/service/WebService.ets` | `0c3bd5e63f50611cd45ae0b1c3e52461fcd71682dcc5ce4afb9771f08ab59146` |
