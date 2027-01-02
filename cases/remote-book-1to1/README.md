# remote-book-1to1 —— 远程书 1:1 依赖补齐（#795，父卡 #785）

来源：任务卡 #795（#791 分析拆出的前置 P1，unblocks #791 `book.importRemote`）。上游 pin
`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）；本端分支 `feat/issue-795-remote-book-1to1`。

## 被测面（产品真身 15 文件，prepare.mjs 逐文件 sha 钉）

| 上游 | 本端产品文件 | 覆盖要点 |
|---|---|---|
| `data/repository/RemoteBookRepository.kt:33-130` | `data/repository/RemoteBookRepository.ets` | `getWebDav`（三段回落）/ `createWebDav` / `getDefaultBookWebDav` / `loadBooks` / `downloadBook` / `importRemoteBookToShelf`（origin 回写 + save）/ `refreshLocalBook` / `syncBookFromRemote` / `uploadBook` 与错误文案 |
| `data/entities/Server.kt:46-55` | `data/entities/Server.ets` | `getWebDavConfig()`：仅 `WEBDAV` 解析 config 为 `WebDavConfig(url,username,password)`；null/坏 JSON/数组/非 WEBDAV → null |
| `help/book/BookExtensions.kt:295-300` | `help/book/BookExtensions.ets` | `getRemoteUrl(book)`：`webDav::` 前缀剥除，否则 null |
| `model/analyzeRule/AnalyzeUrl.kt:141,279,918,1037-1043` | `model/analyzeRule/AnalyzeUrl.ets` | `UrlJsonOptions.serverID` 字符串/数字/空/非法解析；`AnalyzeUrl.serverID` 实例可读；与 method/query 组合 |
| `help/AppWebDav.kt:92,124-163` | `help/AppWebDav.ets` | `upConfig()`：check → makeAsDir(root/bookProgress/books/background) → `RemoteBookWebDav.create(rootWebDavUrl + "books/", auth)`；Unconfigured/Failed 清 `defaultBookWebDav`；配置未变早退 |
| `lib/webdav/Authorization.kt:24-31` | `help/webdav/Authorization.ets` | 次构造由调用方以 `WebDavConfig` 字段构造（无构造重载，口径登记在文件头；本 case 经 RemoteBookRepository 追 `Basic` 认证用户名/密码） |
| 接线依赖（不改逻辑） | `model/remote/{RemoteBook,RemoteBookManager,RemoteBookWebDav}.ets`、`model/analyzeRule/CustomUrl.ets`、`constant/BookType.ets`、`utils/{StringExtensions,Charsets}.ets`、`utils/kt/KtText.ets`、`exception/NoStackTraceException.ets` | `importRemoteBookToShelf` 的 `webDavTag + CustomUrl(remoteBook.path).putAttribute("serverID", …)` 原文、`RemoteBookWebDav.create` 的 init makeAsDir、`isContentScheme`/`pathOf` |

## 场景表（7 场景 / 68 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_server_getWebDavConfig` | 8 | 正常/`null`/坏 JSON/非 WEBDAV/`{}`/缺字段/数组/JSON null |
| `s02_book_getRemoteUrl` | 5 | 正常剥前缀/本地/仅前缀/非 webDav::/非首段前缀 |
| `s03_analyzeurl_serverID` | 9 | 字符串/数字/带空白/空串/缺省/非数字/负数；与 POST、GET?query 组合 |
| `s04_appwebdav_upConfig` | 12 | 初始 Idle；Unconfigured 清空；Ready 的 6 步调用序（root/bookProgress/books/background + RemoteBookWebDav init 再 books）；defaultBookWebDav rootBookUrl/auth/serverID；配置未变 0 调用同引用；check 失败 → Failed 文案+清 null+重试重跑；makeAsDir 失败 → Failed 清 null；成功后再清账号 → Unconfigured |
| `s05_repository_webdav_chain` | 13 | remoteUrl serverID 命中；缺失回落 remoteServerId；再回落 defaultBookWebDav；无 remoteUrl / serverID=-1 / 坏 config / 非 WEBDAV 类型；createWebDav 命中/缺失/坏 config；getDefaultBookWebDav 非空/null |
| `s06_repository_import_chain` | 7 | loadBooks null/given path；downloadBook 原样返回；importRemoteBookToShelf origin 原文（serverID 42 与 null）+ 导入回调/save 回调；导入空 → null 且不 save |
| `s07_repository_book_ops` | 14 | refreshLocalBook 非本地/本地无 remoteUrl/无 webDav 抛「webDav没有配置」/远书缺失置 loc_book/content vs file uri/bookUrl/lastCheckTime/未更新；syncBookFromRemote 三段抛错 + 成功继承 durChapterIndex/Pos/order/group + 导入空抛「导入失败」；uploadBook 无 webDav 抛错 + upload 调用 + lastCheckTime 刷新 |

## 期望数字（本分支实测）

- `node cases/remote-book-1to1/src/prepare.mjs`：`{"ok":true,"productPins":15,"treeFiles":15}`
- `node --experimental-strip-types cases/remote-book-1to1/src/scenarios.ts`：`{"scenarios":7,"items":68}`
- `apk2hap verify-fidelity --golden cases/remote-book-1to1/golden.json --actual out/case/remote-book-1to1/actual.json --json`：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`sameItems=68/totalItems=68`、`sameScenarios=7/7`
- `apk2hap case --case cases/remote-book-1to1 --json`：prepare / replay / fidelity 三 stage PASS、fail 0 / skip 0

## 证据边界（必读）

- **不是 Kotlin 真身 golden**：本 case 属 js-ts 模式（先例 `repoimpl-wave1`）：被测产品 .ets 按原目录树复制成 .ts 由 Node 直跑，
  期望值在 `src/scenarios.ts` 行内按上游源码逐条硬断言（`row(...)` 里的 expected 字面量），`golden.json` 是冻结语料，
  用于 `verify-fidelity` 防漂移。不宣称与 Android 运行时等价；真实 WebDAV 网络/SAF/Room 落库不在本 case。
- 平台边界替身（B 类，可证/失效范围）：

| 替身 | 可证范围 | 失效范围 |
|---|---|---|
| `WebDavStubState` + `WebDav`（src/stubs.ts） | `check`/`makeAsDir`/`listFiles` 等的调用顺序与 URL 拼装（root/bookProgress/books/background） | 真实 HTTP/MKCOL/PROPFIND 字节与认证；`WebDav.ets` 本体由既有 webdav 系 case 覆盖 |
| `RemoteBookWebDav` 的 getRemoteBook/downloadRemoteBook/upload 在 s07 用原型替换记录调用 | `RemoteBookRepository` 的编排、错误文案、字段继承与 origin 回写 | `RemoteBookWebDav` 本体行为（由 `model-remote-m5` + 本 case s04 init 覆盖）；真实平台端口（`RemoteBookWebDavPlatform`）未注入，未在 case 内触发 |
| `AppWebDav.of` 的 `BackupSettingsGateway` 替身 | `snapshotConfig` 读到的 url/account/password/dir 与状态机 | DataStore 持久化/订阅回调/真实 UI 状态 |
| `@kit.ArkTS` kit-arkts.ts（Base64Helper / TextDecoder） | `Authorization` 的 Basic 用户密码字段、`Charsets` UTF-8 解码 | 平台编码器边界（非 ASCII 用户名截断/非法序列），由既有 `Authorization` 相关 case 与 utils 系覆盖 |
| `Service.localBook.import.ImportFiles.pathOf` 替身（2 行，去 `file://`） | `refreshLocalBook` 的 content/file 两路 bookUrl 赋值 | 真实 `ImportFiles.ets` 落盘/URI 解析；目录选择 UI 不在本卡 |
| `ServerDao` 假实现（Map） | `getWebDav` 的三段回落与 dao.get 调用序（s05 记录 `42` / `999,7`） | Room/SQLite 读写与 schema；servers 表 CRUD 由既有 `RemoteBookScreen` 相关面覆盖 |
| `importFiles`（异步 `Promise<Book[]>`）/ `saveBook` 注入端口 | 调用点参数（下载 uri / 同 book 引用）、空导入返回 null、save 调用次数 | 真实 `LocalBook.importFiles` 落库桥（#796 已装配 `RemoteBookImportBridge`）与 `Book.save()` 的 `applyTagGroupRulesForBook` 副作用（未接，见下） |

## 未覆盖 / 未验证（不宣称）

1. `flowLocalBooks()`（上游 `RemoteBookRepository.kt:133-139`，Room `invalidationTrackerFlow("books")` + debounce）本端无 Flow/失效通知通道，保留 TODO，不宣称覆盖。
2. `Book.save()` 的 `applyTagGroupRulesForBook` 标签规则副作用：本端 `saveBook` 注入为 `AppModule.books.update(book)`（导入已 insert，按主键更新），未接标签组规则；待后续卡按上游补齐或登记偏差。
3. `LocalBook.importFiles(uri)` 落库桥已由 #796 装配（`RemoteBookImportBridge`，异步 `Promise<Book[]>`；本 case 的 `importFiles` 替身随之改异步，其余场景与期望值不变）；远程书下载落盘/SAF 目录选择（`defaultBookTreeUri`）与 `RemoteBookWebDavPlatform`/`RemoteBookShelfPort` 平台实现及 AppModule 装配见 #796（`cases/remote-book-wiring`），本 case 不覆盖。
4. `AppWebDav.upConfig` 启动期触发（上游 `App.kt:193-201` 订阅 BackupSettings）已由 #796 在 `AppModule.init` 末尾装配；本 case 仍只覆盖 `AppWebDav` 逻辑本体，不覆盖触发链路。
5. 真实 WebDAV 往返（PROPFIND/MKCOL/PUT/GET、错密码 401 文案由 stub 模拟）、Room 落库、模拟器/真机运行均未验证（Node 重放只证 ETS 语义，PIPELINE 硬性规则 8）。
6. `AnalyzeUrl.serverID` 非法字符串：上游 GSON 解析失败会让整个 UrlOption 丢弃；本端按「该字段 null，其它选项保留」实现（错误处理细节差异，已在产品注释登记）。
7. `Server.getWebDavConfig` 的 `{}`/缺字段：上游 GSON 反射得到字段 null；本端字段类型为 string，缺失按空串（差异见产品注释）。

## 转写面（重要）

- `RemoteBookRepository`：构造器由 `serverDao` 单参改为 `RemoteBookRepositoryDeps`（`serverDao` / `appWebDav` / `remoteServerId` / `importFiles` / `saveBook` 五个组合根端口），对应上游 `appDb` + `AppWebDav` + `AppConfigStore.getLong(PreferKey.remoteServerId)` + `LocalBook.importFiles` + `Book.save`；`suspend fun` → `Promise`；`importFiles` 端口按 #796 落库桥为异步 `Promise<Book[]>`；`Flow` 台账 4 方法沿用既有 `Promise` 形态。
- `AppWebDav`：`defaultBookWebDav` 为公开可变字段；`upConfig` 以 `await RemoteBookWebDav.create(...)` 等价 Kotlin 构造期 `runBlocking makeAsDir`；`exportsWebDavUrl`/`bgWebDavUrl` 两个上游 getter 在本端为私有方法。
- `AnalyzeUrl`：`UrlJsonOptions.serverID` / `UrlRequest.serverID` / `AnalyzeUrl.serverID` 三个承载点；`setServerID` 逻辑在 `parseServerId`。
- `Server`：`WebDavConfig` 顶层导出类；`TYPE` 沿用既有 string `'WEBDAV'` + 新增 `Server.TYPE_WEBDAV` 常量（字段类型不改，避免动 servers 表 schema）。
- `Authorization`：无构造重载，两个上游次构造由 `RemoteBookRepository` 以 `WebDavConfig.url/username/password` 构造替代（文件头已更新）。

## 固定产物 sha256（本分支读数）

```text
731f733775fe283b5f1531dfa905d9a908233bc27f4e4e43dee7d1aca648d86b  cases/remote-book-1to1/case.json
cc1bbdb8ca297cdab13351936d46fd3401b965a262f100ae1eaa895715529081  cases/remote-book-1to1/golden.json
8b34eef1b2ec35334f5ace345299c91d3a303bf86f8af9cc519b1df6b0874090  cases/remote-book-1to1/src/prepare.mjs
365577a0152f5c4761637c474bd463e2ab8a0bf8803bff7c3cc2d39547f6fdc9  cases/remote-book-1to1/src/scenarios.ts
d2510d7f6b1e044718a3ab7fda8c57c6bb3e3c1526c776311ce90f2b37acb07a  cases/remote-book-1to1/src/stubs.ts
caf4ec89158598f5a5a26917be493669c95dcacf2b42936adff9d4e9c60db648  cases/remote-book-1to1/src/kit-arkts.ts
```

产品依赖 15 个文件的 sha 钉见 `src/prepare.mjs` 的 `PINS`（漂移即 prepare fail-closed 退 2）。

## 复现

```bash
node cases/remote-book-1to1/src/prepare.mjs
node --experimental-strip-types cases/remote-book-1to1/src/scenarios.ts
apk2hap verify-fidelity --golden cases/remote-book-1to1/golden.json \
  --actual out/case/remote-book-1to1/actual.json --json
apk2hap case --case cases/remote-book-1to1 --json
```
