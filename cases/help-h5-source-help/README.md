# help-h5-source-help（逻辑层 1:1 · help 其它域批 H5：SourceHelp + SourceVerificationHelp）

来源：任务卡 #746（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H5，被测 SourceHelp + SourceVerificationHelp）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-746-help-h5`，本 case 被测 SourceHelp 与 SourceVerificationHelp，落点 `entry/src/main/ets/help/source/`（上游 `app/src/main/java/io/legado/app/help/source/`）。

## 被测面（2 目标文件 + 1 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `SourceHelp.kt` | 175 | `help/source/SourceHelp.ets` | getSource / deleteSource / deleteBookSource(s) / deleteBookSourceParts / deleteRssSource(s) / enableSource / insertBookSource / insertRssSource（18+ 资产 base64 拦截）/ adjustSortNumber（三触发重排） |
| `SourceVerificationHelp.kt` | 144 | `help/source/SourceVerificationHelp.ets` | getVerificationResult（验证码/浏览器分支 + 阻塞等待回填）、startBrowser、checkResult / setResult / getResult / clearResult |
| `BaseSourceExtensions.kt` | 21 | 产品 `help/source/BaseSourceExtensions.ets`（H1 已落） | getSourceType 扩展（SourceVerificationHelp 依赖） |

## 复用核对

- `SourceHelp.deleteBookSource` 原在 `ExploreRepository.deleteSource` 显式抛「未转写」→ 本批改引 `SourceHelp.deleteBookSource(sourceUrl)`；`refreshSourceExploreKinds` 清缓存同批收口。
- BookSourceController / RssSourceController / RssRepositoryImpl / RssSourceImporter 的既有内联删源/落库路径已于接线卡 issue #759 改引并删除内联副本（SourceHelp 删 RSS 源改走 RssRepository 的 DAO 级 `deleteSourceRow` 端口避免回环）。
- `BaseSourceExtensions` 复用 H1 产品真身，不重写。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 3 个上游 pin 文件（SourceHelp / SourceVerificationHelp / BaseSourceExtensions），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；17 场景 / 38 项 |
| golden sha256 | `fb6437b74ca5f08cd8c7059d96ed77c31143d3b4c7ab669a3a5c67ebc08c62cd` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（38/38 项、17/17 场景）、`missingScenarios=0`、`totalItems=38` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 8 条（SourceHelp / SourceVerificationHelp / BaseSourceExtensions / IntentData / SourceConfig / NoStackTraceException / HandlerUtils / SourceType） |

## 场景表（17 场景 / 38 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_get_source | 6 | ReadBook/AudioPlay 快路径命中；书 DAO/RSS DAO；缺省与 null key；type 四分支 |
| s2_delete_source | 3 | 书源：删 key+cache+SourceConfig 前缀+clear；RSS：删源+文章+变量+clear；其它类型无动作 |
| s3_delete_parts | 1 | deleteBookSourceParts(p1,p2)：单事务 tx=1，逐条删+清变量+配置，clear=1 |
| s4_delete_books | 1 | deleteBookSources(b1,b2)：单事务，配置前缀被删 |
| s5_delete_book | 1 | 单条 deleteBookSource：tx=0，删 key/cache/配置，clear=1 |
| s6_delete_rss_sources | 1 | deleteRssSources(r1,r2)：外层单事务 tx=1，逐条 rss+article+cache，clear=1 |
| s7_delete_rss_source | 1 | 单条 deleteRssSource：tx=0，rss+article+cache，clear=1 |
| s8_enable_source | 1 | 书源/ RSS 按类型 enable；其它类型无动作 |
| s9_insert_rss | 2 | 18PlusList base64 命中 18plus.com：只入库 ok 源；toast R1是18+网址,禁止导入. |
| s10_insert_book | 3 | 18+ B1 拦截只入库 B2；toast B1；异步 adjustSortNumber（maxOrder=100000）重排 p1:0,p2:1 |
| s11_adjust_sort | 3 | 无触发 0 次；dup 重排 d1:0,d2:1；min=-100000 重排 m1:0,m2:1 |
| s12_no_browser | 3 | 非浏览器：extras imageUrl/sourceOrigin/sourceName/sourceType；返回 [http://img,CODE1]；结果清空（null） |
| s13_browser | 3 | useBrowser：extras title/url/origin/name/type/saveResult=true/refetch=false/html 透传；返回 [https://final,PAGE1]；默认 startBrowser 为 false/true/null |
| s14_blocked | 3 | 浏览器被禁：getVerificationResult 抛「Blocked: ...」+toast+debug「已阻止书源「源A」打开内置浏览器」且不启动；startBrowser 只 toast 不启动 |
| s15_errors | 1 | null source×2、url 过长×2、主线程调用 → 5 条错误原文 |
| s16_result_helpers | 4 | set/get 带 url；clear 后 null；默认 url=''；check 无结果写入空串（''|''） |
| s17_empty_result | 1 | 空结果串：抛「验证结果为空」并清结果 |

## 平台替身与证据边界（SourceHelp + SourceVerificationHelp · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H5 四档登记」）

- `SourceHelp.ets`：Room 同步 DAO → AppModule Promise 面（bookSourceDao / rssSources / rssArticle / cache）；`runInTransaction` → `AppDatabase.withTransaction`；ReadBook/AudioPlay 全局 → `configureCurrentSources`；18PlusList 资产 → `configure18PlusAsset`（未注入=空集）；toast → `configureToast`；Coroutine.async → fire-and-forget Promise；重载 → 可选 type；vararg → 数组。**可证范围**：s1–s11；**失效范围**：未注入 18+ 资产拦截不生效（产品未携带 18PlusList.txt）、未注入 current-source 快路径恒不命中、真实 RDB 事务/SQL。
- `SourceVerificationHelp.ets`：LockSupport/Thread → VerificationWaiter（Promise）；Pair → JSON [url,result]；Activity/Intent → 可注入 SourceVerificationRouter（未注入 LoggingRouter）；settings gateway 经 SettingsGateways.other；toast → 钩子 + 字面量（产品 string.json base 同值）；putDebug → Logger.info；getTag → sourceTag；isMainThread 复用 HandlerUtils（默认 true）。**可证范围**：s12–s17；**失效范围**：未接线不打开验证码页/浏览器、无人回填永久等待、真实线程模型、多语言字符串、真实内存 LRU 淘汰。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（appDb 同步 DAO+TxStub / AppCacheManager / SourceConfig / Coroutine.async 同步 / ReadBook·AudioPlay / splitties appCtx / MainActivity·VerificationCodeActivity / Koin / OtherSettingsGateway / CacheManager 内存 / IntentData / isMainThread / NoStackTraceException / R·AppLog / EncoderUtils / NetworkUtils / splitNotBlank / SharedJsScope·Scriptable / SourceType / 实体 / BaseSource）。**golden 基于 stub，不等于真实 Android/Room/Activity 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（SourceHelp/SourceVerificationHelp/BaseSourceExtensions/IntentData/SourceConfig/NoStackTraceException/HandlerUtils/SourceType 产品真身；AppModule/AppDatabase/CacheManager+AppCacheManager/AppConfigStore/ConfigPrefs/SettingsGateways/Logger/EncoderUtils/NetworkUtils/StringExtensions/BookSource/RssSource/BookSourcePart/SourceScopeEvaluator 同形替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

2/2 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h5-source-help/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h5-source-help/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h5-source-help/golden.json --actual out/case/help-h5-source-help/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/source/SourceHelp.ets` | `aa548fb88cf2e392d1810b7f62f7a7bd8cc873c3caa9530de630a59557bcdf6d` |
| `entry/src/main/ets/help/source/SourceVerificationHelp.ets` | `ceb97594fd19dfcc92bc970ba41b9a6ebe3fface9ae8fc90b316f94b779cea6e` |
| `cases/help-h5-source-help/golden.json` | `fb6437b74ca5f08cd8c7059d96ed77c31143d3b4c7ab669a3a5c67ebc08c62cd` |
| `cases/help-h5-source-help/actual.json` | `72cda754283f971af7764ff5f7bc44b878da92e82c618c313588e8fb73c98a3f` |
| `cases/help-h5-source-help/harness/Main.kt` | `2e4bf4144344bb0eea143f41dda83f1d3c18a61fcc5893fa37b08357bc5a5039` |
| `cases/help-h5-source-help/src/scenarios.ts` | `5f30d889ee138ecf3b78be71b2ea394f44fc771524a46e397042b820cda01281` |
| `cases/help-h5-source-help/src/prepare.mjs` | `87d06cbd7ee8c8a0c9d63aac40b1b5b53f3d3dd342b14f04d367dbdd6627d104` |
