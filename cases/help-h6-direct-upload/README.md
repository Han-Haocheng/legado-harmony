# help-h6-direct-upload（逻辑层 1:1 · help 其它域批 H6：DirectLinkUpload）

来源：任务卡 #753（侦察 #698 批 H6 · case help-h6-direct-upload）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-753-help-h6`，被测 DirectLinkUpload，落点 `entry/src/main/ets/help/`（上游 `app/src/main/java/io/legado/app/help/`）。

## 被测面（1 目标文件 + 1 上游依赖）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `DirectLinkUpload.kt` | 116 | `help/DirectLinkUpload.ets`（+ `help/DirectLinkUploadTransport.ets` 默认传输） | upLoad（校验 uploadUrl/downloadUrlRule → compress 分支 → 传输 → 删除临时 File → AnalyzeRule 解析下载地址）、defaultRules（3 条内置）、getRule / getConfig / putConfig / delConfig / getSummary / Rule |
| `exception/NoStackTraceException.kt` | 16 | 产品 `exception/NoStackTraceException.ets`（既有真身，本批不改） | 上游依赖（直链上传抛错用的 NoStackTraceException） |

## 复用核对

- `data/repository/UploadRepository.ets` 的 `DirectLinkUploadRepository.upload` 原为 TODO 抛错 → 同 PR 改引 `DirectLinkUpload.upLoad`（替换即删除）。
- `data/repository/OtherConfigAuxiliaryRepositories.ets` 的 `DirectLinkSettingsRepository` 原整类 TODO → 同 PR 落 4 个方法（loadRule/loadDefaultRules/saveRule/testRule）并补 `toDomain`/`toLegacy` 映射。
- `help/DirectLinkUploadTransport.ets` 为新增平台替身文件（`AnalyzeUrl.upload` 在产品 AnalyzeUrl 尚未落地；走 `help/http` 同一条栈的默认传输，可注入覆盖）。

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 2 个上游 pin 文件（DirectLinkUpload.kt / NoStackTraceException.kt），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；11 场景 / 79 项 |
| golden sha256 | `939b37cc222a091b68cbf443239724db8ed0fe2f5966ef3255b062d743669f49` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（79/79 项、11/11 场景）、`missingScenarios=0`、`totalItems=79` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 2 条（DirectLinkUpload.ets / NoStackTraceException.ets） |

## 场景表（11 场景 / 79 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s01_defaults_config | 14 | defaultRules 3 条字段 + toString；getConfig 初值 null；getRule/getSummary 回落 default[0]；putConfig 回读；delConfig 回落；坏 JSON → null |
| s02_validation | 6 | uploadUrl 空/空白 → 上传url未配置；downloadUrlRule 空/空白 → 下载地址规则未配置；校验失败不发请求、不调 AnalyzeRule |
| s03_plain_string | 11 | string 文件 + 默认规则：请求 URL = default[0].uploadUrl；fileName/contentType/kind=string/content 透传；下载规则原文与 setContent(body,url) 参数；无 zip |
| s04_download_blank | 3 | 解析结果空/空白 → 上传失败,<body> |
| s05_compress_string | 8 | compress=true：rules.json.zip / application/zip / bytes=ZIP[rules.json]{"a":1}；zipByteCalls 记录；baseUrl=res.url |
| s06_compress_object | 4 | 对象文件：GSON.toJson 归一化后 {"k":"v","n":3}（zipByte 与上传字节同源） |
| s07_zip_content_type | 7 | contentType=application/zip 时 compress 不生效（名字/类型/内容原样、无 zip 调用） |
| s08_compress_file | 10 | File 输入：externalCache/upload/rule.json.zip 创建 + zipFile 记录 + ZIPFILE 标记内容 + 上传后 zip 删除、输入保留 |
| s09_no_compress_file | 7 | compress=false + File：上传后删除调用方传入 File（上游 mFile.delete() 语义）、输入不存在 |
| s10_transport_error | 4 | 传输抛错原样外抛（IOException）、不删输入、不解析下载规则（analyze.last=null） |
| s11_zip_error_keeps_files | 5 | 压缩分支传输抛错：临时 zip 保留、输入保留、记录 zip 文件名与 kind=file |

## 平台替身与证据边界（DirectLinkUpload · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H6」）

- `DirectLinkUpload.ets`：`appCtx.assets.open(defaultData/directLinkUpload.json)` → 内联上游 JSON 原文 `DEFAULT_RULES_JSON` 再解析（对象逐字一致）；`ACache.get(cacheDir=false)` → `ACache.getByDir(<filesDir>/ACache)`（filesDir 经 configureFilesDir 注入）；`appCtx.externalCache` → cacheDir 经 configureCacheDir 注入；`AnalyzeUrl(url).upload(...)` → 可注入 `DirectLinkUploadTransport`（默认 `HttpDirectLinkUploadTransport` 走产品 help/http 栈）；`AnalyzeRule.setCoroutineContext` → 产品 AnalyzeRule 无该方法（不建模协程上下文；setContent/getString 参数面不变）；`ZipUtils.zipByteArray` 同步 → await（产品返回 Promise）；`File.createFileReplace()` → `FileUtils.createFileWithReplace(path)`；`java.io.File` → `UploadLocalFile`。
- **golden 边界**：golden 由 pin `2e2c63c3` 的上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（shared Gson + Rule 适配器 / AnalyzeRule 脚本 / AnalyzeUrl.upload 脚本 / ACache 内存 / FileUtils / ZipUtils 标记字节 / splitties appCtx / Keep）。**golden 基于 stub，不等于真实 Android 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（DirectLinkUpload + NoStackTraceException 产品真身；AnalyzeRule / ACache / FileUtils / ZipUtils / 上传传输 / ArkTs.util 同形替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。
- **可证范围**：s01–s11（校验、默认规则、配置读写、压缩四分支、响应解析编排、删除语义、异常传播）。
- **失效范围**：`DirectLinkUploadTransport.ets` 默认传输本体（multipart 组包/请求/body 非 JSON 的固定文案）不在 golden 对拍面，等价性未证明；真实网络 IO、超过 8 位小数的压缩产物字节、AnalyzeRule 的真实规则求值（JSONPath/@js）不在本 case 覆盖。

## 转写面

1/1 目标文件全部转写，无未转文件；`DirectLinkUploadTransport.ets` 是新增平台替身（非上游文件）。

## 复现

```bash
node cases/help-h6-direct-upload/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h6-direct-upload/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h6-direct-upload/golden.json --actual out/case/help-h6-direct-upload/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/DirectLinkUpload.ets` | `3913575e4edae6ac529a3d7ed3e6faa0fd93703955d5c1eeb82b56ba98d759a5` |
| `cases/help-h6-direct-upload/golden.json` | `939b37cc222a091b68cbf443239724db8ed0fe2f5966ef3255b062d743669f49` |
| `cases/help-h6-direct-upload/actual.json` | `4e34cb5a0c7e7d416ffa77af07a7f75dbe4249fb87c5bb9e7410a50aac648f2a` |
| `cases/help-h6-direct-upload/harness/Main.kt` | `3732ce560a5612eb9f91f8c7f7e452e3055b8048d7454a8594d8be1fa33ff585` |
| `cases/help-h6-direct-upload/src/scenarios.ts` | `9ef7522d77aeb228c21cb78ce7bc6287c01e104d8eca3e823d989adf64ec0b2a` |
| `cases/help-h6-direct-upload/src/prepare.mjs` | `7a37e22df2a983c309bc1092a7fcb2324ea12da4f94eada4730140829c3c7475` |
