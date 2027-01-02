# help-h6-update（逻辑层 1:1 · help 其它域批 H6：AppReleaseInfo + AppUpdate + AppUpdateGitHub）

来源：任务卡 #753（侦察 #698 批 H6 · case help-h6-update）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-753-help-h6`，被测 update 三件，落点 `entry/src/main/ets/help/update/`（上游 `app/src/main/java/io/legado/app/help/update/`）。

## 被测面（3 目标文件 + 2 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `AppReleaseInfo.kt` | 140 | `help/update/AppReleaseInfo.ets` | AppReleaseInfo / **AppVariant（canonical 归位）** / AppProduct（tag + current）/ GithubRelease / Asset / selectCompatibleAssets（ABI 优先级 + 产品标记过滤 + 旧包回退）/ gitReleaseToAppReleaseInfo / assetToAppReleaseInfo（Instant → 毫秒） |
| `AppUpdate.kt` | 25 | `help/update/AppUpdate.ets` | AppUpdate.gitHubUpdate（惰性入口）/ UpdateInfo（顶层类 AppUpdateUpdateInfo）/ AppUpdateInterface |
| `AppUpdateGitHub.kt` | 361 | `help/update/AppUpdateGitHub.ets` | checkVariant / endpoint / getLatestRelease / getManifestReleases / getManifestRelease / fetchManifest / getApiReleases / parseReleaseList / getReleaseByTag / findManifestRelease / getApiReleaseByTag / getGithubApiBody / addGithubApiHeaders / check / checkNow / resolveLatest / SemVer / versionCompare / githubApiException |
| `AppUpdateEndpoint.kt` | 46 | 产品 `help/update/AppUpdateEndpoint.ets`（H1 已落真身） | 上游依赖（渠道枚举 + manifestUrls + mirror 前缀）；不改动 |
| `exception/NoStackTraceException.kt` | 16 | 产品 `exception/NoStackTraceException.ets`（既有真身） | 上游依赖（错误类型） |

## 复用核对

- `constant/AppConst.ets` 的 M-3 最小 `AppVariant` 枚举（上游声明在 help/update/AppReleaseInfo.kt:19-25）→ 本批归位 canonical 到 `help/update/AppReleaseInfo.ets#AppVariant`，`AppConst` 改 import 并 re-export，旧枚举副本删除（§5.1 禁两套）。
- 受影响 case `misc-m3-logic-roots`：`prepare.mjs` 刷新 AppConst.ets 钉、重放树补拷 AppReleaseInfo.ets（含 deviceInfo 同形替身）；golden 不变，复跑 PASS。
- 产品树无 AppUpdate / AppReleaseInfo / AppUpdateGitHub 既有实现（仅 AboutContract/AboutSheets/AboutViewModel 的类型注释引用未移植的 AppUpdate.UpdateInfo——不在本卡写域，未改）。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 5 个上游 pin 文件（AppReleaseInfo / AppUpdate / AppUpdateGitHub / AppUpdateEndpoint / NoStackTraceException），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；14 场景 / 104 项 |
| golden sha256 | `574d958b930ce1f5ccc48a1824116bff933707aae2ddee5f785ce732df214786` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（104/104 项、14/14 场景）、`missingScenarios=0`、`totalItems=104` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 6 条（AppReleaseInfo / AppUpdate / AppUpdateGitHub / AppUpdateEndpoint / NoStackTraceException / CoroutineExtensions） |

## 场景表（14 场景 / 104 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s01_variant_product | 3 | AppVariant 成员序 OFFICIAL=0..UNKNOWN=3；AppProduct entries CORE:core/COMIC:comic；current=CORE（core 构建） |
| s02_asset_fields | 5 | Asset 字段访问器与 isValid（4 组）；JSON 解析全字段；缺字段（apkUrl/contentType/createdAt 空串、downloadCount/id=0、state 空串、isValid=false） |
| s03_select_abi | 7 | 7 组 supportedAbis 的 ABI 优先级（arm64 → armeabi-v7a → x86_64 → armeabi → x86，大小写不敏感、非法资产过滤、无匹配回落无 ABI 包） |
| s04_product_filter | 6 | core/comic/null 过滤、旧包无标记原样返回、大小写标记、全无标记时保留 |
| s05_release_to_info | 6 | JSON→GithubRelease→AppReleaseInfo：variant 分流、createdAt=资产 created_at 毫秒、body=null→note 空串、默认 supportedAbis、多 ABI 计数 |
| s06_release_no_assets | 2 | assets=null → NoStackTraceException「获取新版本出错」；空资产列表 → 0 项 |
| s07_instant | 6 | Instant 解析（UTC / 小数毫秒 / +08:00 偏移）、variant=beta、非法格式抛错 |
| s08_version_compare | 14 | SemVer 13 组比较（主/次/修订、预发布、数字段、长度、v 前缀、_ 分隔）+ 非法版本抛错原文 |
| s09_github_api_exception | 12 | 403/429：Retry-After（含负值）、额度用尽（Retry-After 非法 + reset、UTC/Asia-Shanghai 格式化、无 reset）、其它受限；404/500 detail（正常/坏 JSON/空白/空体）；异常类名；Headers 大小写查找 |
| s10_variant_routing | 9 | checkVariant 四分支（official/beta/all/未知回落 appInfo）与对应清单 URL/结果；ALL 双清单按资产 createdAt 降序选最新 |
| s11_manifest_selection | 11 | 预发布不匹配→镜像命中（viaMirror 包装 downloadUrl、双 URL 记录）；首地址 IO 异常吞成 null→镜像；清单资产无效→API 回落；非 2xx→API；已是最新版本；版本号非法被跳过 |
| s12_api_variants | 10 | beta 列表过滤 isPreRelease；ALL = 列表 + /latest 合并去重；ALL latest 解析失败吞掉；beta/官方列表解析失败前缀「解析失败 」；API 403 文案；空 body「获取新版本出错」；API 请求头 Accept/X-GitHub-Api-Version |
| s13_get_release_by_tag | 9 | tag 含 beta 走 beta 通道先、镜像包装 downloadUrl；非 beta 走 official 通道；API /tags/{tag} 兜底（含请求头）；API 404 → null；无可用资产 → null |
| s14_check_coroutine | 4 | AppUpdate.gitHubUpdate 非空；AppUpdateGitHub.check(scope) 与接口 check 的 Coroutine 结果；CancellationException 不被吞、原样外抛 |

## 平台替身与证据边界（update 三件 · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H6」）

- `AppReleaseInfo.ets`：`Build.SUPPORTED_ABIS` → 默认读 `@ohos.deviceInfo.abiList`（逗号分隔），可经 registerSupportedAbisProvider 注入；`BuildConfig.MANGA_LOCAL_ENGINE` → core 口径 false，可经 registerMangaLocalEngineProvider 注入（comic）；Gson 反射 + @SerializedName → `GithubRelease.fromJson/fromJsonOrNull/fromJsonArray` + `Asset.fromJsonObject` 手写绑定（缺字段：boolean false、数值 0、字符串 null/空串）；`Instant.parse` → parseInstantMillis（ISO-8601 instant 形状校验 + Date.parse，非法抛错）。
- `AppUpdate.ets`：嵌套 `AppUpdate.UpdateInfo` → 顶层 `AppUpdateUpdateInfo`；lazy getter → 静态 getter（首次访问读 AppUpdateGitHub.INSTANCE，避开循环初始化）。
- `AppUpdateGitHub.ets`：Koin → SettingsGateways.other；`Coroutine.async` → `Coroutine.create(scope, DISPATCHER_IO, DEFAULT, DISPATCHER_MAIN, ...)`；`withTimeoutOrNull/withTimeout` → `utils/CoroutineExtensions.withTimeoutOrNullAsync/withTimeoutAsync`；`okHttpClient.newCallResponse` → `OkHttpUtils.newCallResponse(HttpHelper.okHttpClient(), 0, null, ...)`；`ZoneId` 参数 → `zoneOffsetMinutes: number | null`（null=系统时区，数值=固定偏移分钟；格式化用 UTC getters/本地 getters）；Kotlin object → 静态方法类 + `INSTANCE` 适配单例。
- **可证范围**：s01–s14（解析/选包/SemVer/异常文案/清单与镜像路由/API 回落/合并去重/tag 反查/取消传播）。
- **失效范围**：真实网络请求与超时（withTimeout* 的墙钟计时未进 golden；stub 中 withTimeout 同步执行）；okhttp/OkHttpClient 真实拦截器与重试；Gson 反射对畸形类型的细节；`AppUpdate.gitHubUpdate` 的真实懒求值时序；UI 接线（About 更新页等未改引）。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（shared Gson + GithubRelease/Asset 适配器 / AppConst / OtherSettingsGateway+Koin / Coroutine 同步 stub / kotlinx.coroutines withTimeout* 同步 stub / okhttp3 最小替身 / help.http 队列 / Build+BuildConfig / Keep）。**golden 基于 stub，不等于真实 Android 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（AppReleaseInfo / AppUpdate / AppUpdateGitHub / AppUpdateEndpoint / NoStackTraceException / CoroutineExtensions 产品真身；@ohos.deviceInfo / constant/AppConst / Coroutine / SettingsGateways / HttpHelper / OkHttpUtils 同形替身；AppVariant 枚举机械展开为常量对象），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

3/3 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h6-update/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h6-update/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h6-update/golden.json --actual out/case/help-h6-update/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/update/AppReleaseInfo.ets` | `ee4e94989c56d2453b84956cb2826a139c03a2fb16c535191e209302b34b1fae` |
| `entry/src/main/ets/help/update/AppUpdate.ets` | `b683f5039e36b2dd408d8745a63094f85a2fe64654a7928c23a4fcf3b484bded` |
| `entry/src/main/ets/help/update/AppUpdateGitHub.ets` | `dd0b01a5375da7540db1fbec6e4c672156f66e3aa02035ab0a9f2606a146e485` |
| `cases/help-h6-update/golden.json` | `574d958b930ce1f5ccc48a1824116bff933707aae2ddee5f785ce732df214786` |
| `cases/help-h6-update/actual.json` | `1624198b992bb14e0072cf247751aded920f1a90600338c4364f993114c0ed15` |
| `cases/help-h6-update/harness/Main.kt` | `d2764b2eaddcedb5482bc04dbd0d0dd6558b080a4908b3ac7e71b5636de39bd9` |
| `cases/help-h6-update/src/scenarios.ts` | `9f4ab718088cf0296cded4b21d11b68180cbf972a20c9b6ebcbb0f463a243009` |
| `cases/help-h6-update/src/prepare.mjs` | `b88dc9927a5117db1dc3754a162059e250a00d000fa2c01a3a0a155e64082d9c` |
