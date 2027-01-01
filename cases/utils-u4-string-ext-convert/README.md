# utils-u4-string-ext-convert（逻辑层 1:1 · utils 批 U4：字符串扩展 / 转换 / 配置 / 缓存 / 协程 5 文件）

- 来源：任务卡 #650（侦察 #615 / `.tmp-work/utils-inventory.md` §3 批 U4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；产品分支 `feat/issue-650-utils-u4`。
- 上游前缀 `app/src/main/java/io/legado/app/utils/`，产品前缀 `entry/src/main/ets/utils/`；闭包另含 `constant/AppPattern.kt`（dataUriRegex / fileNameRegex2 / regexCharRegex 真身常量）。

## 被测面（5 文件 / 403 行）

| 上游文件 | 行 | 产品 .ets | 转写函数 |
|---|---:|---|---|
| `StringExtensions.kt` | 208 | `StringExtensions.ets` | safeTrim / isContentScheme / toEditable / parseToUri / isUri / isAbsUrl / isDataUrl / isJson / isJsonObject / isJsonArray / isXml / isTrue / isHex / splitNotBlank / splitNotBlankRegex / cnCompare / memorySize / isChinese / toStringArray / escapeRegex / encodeURI / normalizeFileName / escapeForJs / parseIpsFromString / quoteReplacementJs |
| `ConvertExtensions.kt` | 130 | `ConvertExtensions.ets` | ConvertUtils.GB/MB/KB、toInt(Any)、toIntFromBytes、toFloat、toString(Array,tag)、formatFileSize、toStringFromStream、hexString |
| `ConfigurationExtensions.kt` | 13 | `ConfigurationExtensions.ets` | Configuration / sysConfiguration / isNightMode / UI_MODE_NIGHT_* |
| `TTSCacheUtils.kt` | 15 | `TTSCacheUtils.ets` | TTSCacheUtils.clearTtsCache + registerTtsCacheDirs |
| `CoroutineExtensions.kt` | 37 | `CoroutineExtensions.ets` | TimeoutCancellationException / withTimeoutAsync / withTimeoutOrNullAsync |

ArkTS 无重载，拆名与替身入口：`splitNotBlank(regex)` → `splitNotBlankRegex`；`toInt(ByteArray)` → `toIntFromBytes`；`toString(InputStream,charset)` → `toStringFromStream`；`Int.hexString` → `hexString(value)`；扩展属性 `Configuration.isNightMode` → `isNightMode(configuration)`；`sysConfiguration` → `sysConfiguration()` + `registerSysConfiguration(provider)`；`appCtx` → `registerTtsCacheDirs(externalProvider, cacheProvider)`。

## 转写面（步 11b，重要）

- 已转 5/5 目标文件；`StringExtensions.kt` 全函数在册，其中 `toEditable` / `parseToUri` 仅提供最小字符串/Editable 替身（不进 golden 矩阵）。
- `ConvertExtensions.kt` 未转写段：`toBitmap(bytes,width,height)`、`toDrawable(bytes)`、`Int.dpToPx/spToPx`、`Float.dpToPx/spToPx`（android.graphics.Bitmap/BitmapFactory/Drawable/Resources 与 android.util.TypedValue 无同步等价物；按 B 档拆段留 C/device 工序，不在本 case 宣称有 golden 覆盖）。
- `cnCompare` 的 37 场景矩阵不在此重复：复用 `cases/cn-compare-golden`（本批把其 replay 从「登记表达式」改为直接 import 产品 `StringExtensions.ets#cnCompare`，golden 仍取上游 pin 真身，37/37 全等）。

## 证据边界

golden 由 manual-extractions 的替身边界产出（清单见下节），只证明本矩阵内行为与 stub 语义一致；不声称与原 Android 运行时行为逐项一致。

## golden 与重放

- golden 由 pin commit 的 6 个上游 `.kt` 字节经 kotlinc 编译执行产出（`gen-golden` 两次 stdout 逐字节一致）；边界只在 `manual-extractions.json` 内联的 18 个替身 + 2 条注解剥离：
  android.icu.Collator/ULocale（转 java.text.Collator(CHINA)）、android.net.Uri、android.text.Editable、androidx.core.net.toUri、android.os.Build(VERSION/VERSION_CODES)、android.graphics.Bitmap/BitmapFactory/Drawable/BitmapDrawable、android.content.res.Resources/Configuration、android.util.DisplayMetrics/TypedValue、splitties.init.appCtx、io.legado.app.utils.FileUtils（调用记录器）、kotlinx.coroutines（suspendCoroutine/Thread 子集）、io.legado.app.help.coroutine.Coroutine。
- 产品 replay 跑 `.tmp/tree` 下由 `prepare.mjs` 复制的真身 .ts（5 目标 + Charsets + kt/KtText + InputStreamExtensions）；两处边界替换：Charsets 的 `@kit.ArkTS` → `__kit_arkts.ts`，TTSCacheUtils 的 `./FileUtils` → `__fileutils_recorder.ts`（与 golden 的 FileUtils stub 同形）。这是 Node 侧 ETS 语义重放，不是 ArkTS 运行时等价。
- 读数：golden sha256 `e708dc6b20a10c82165eb2e5ea1f4ebb1f8453c38e6ed5a26444be58d0252fdc`；`verify-fidelity` verdict=PASS、fidelityPct=100、sameItems=287/287、missingScenarios=0、totalItems=287（29 场景 / 287 项）；case 三 stage PASS。

## 覆盖缺口与已知差异

1. `StringExtensions.encodeURI`：按 Kotlin 逐 Char 编码，孤立代理项走 JVM UTF-8 的 `?`（%3F），emoji 为 %3F%3F；矩阵含 emoji/中文/%/#/?/换行/é，未覆盖 >BMP 组合的其它代理边界。
2. `parseIpsFromString`：只接受 IPv4 字面量；域名/DNS 解析、IPv6、Java 多种数字简写不在矩阵（上游 `InetAddress.getByName` 在替身中按解析失败过滤）。
3. `isTrue`：照抄上游未转义 `.`（`0a0`/`0 0` 也判 false，矩阵有 0a0/0 0 项）；`splitNotBlank` 覆盖空串分隔符与负 limit 抛错，未覆盖多分隔符同位置并列的优先序边界。
4. `ConvertExtensions.toInt/toFloat`：数值入参按 ArkTS number 文本（Int 语义）；Kotlin Double `toString` 的 `.0` 尾差、Float.parseFloat 的非十进制/超长小数边界不在矩阵；toFloat 以 float32 位型对拍（含 NaN/±Infinity/hex float/subnormal）。
5. `toStringFromStream`：只测 UTF-8 与 \n / \r / \r\n / 结尾无换行；GBK 等非 UTF-8 编码与 IOException 半途失败不在矩阵（异常分支按上游 runCatching 吞掉）。`formatFileSize` 只覆盖 < 2^50（上游 units 数组仅 5 档，超界抛 `ArrayIndexOutOfBoundsException`）。
6. `ConfigurationExtensions`：golden 用 stub appCtx 推 config；产品未注入 provider 时返回 uiMode=0。`TTSCacheUtils`：FileUtils 被替换为调用记录器，真实文件删除/EBUSY 不在矩阵。`CoroutineExtensions`：golden 的协程 stub 为最小子集；不验证真实取消传播、block 抛非超时异常路径与调度时刻。

## 异名收口（§5.1 替换即删除，同 PR）

- `StringExtensions.ets`：删除 BookshelfRepositoryImpl.cnCompare/COLLATOR、InputStreamExtensions 私有 stringIsJson、WebDavUtils.normalizeFileName、ContentProcessor.escapeRegex、HtmlFormatterDependencies.isDataUrl、BookSourceRepositoryImpl.splitGroupNames、SourceScheduler.isTrue、RssSourceImporter 四谓词、RssSource.splitNotBlank、ReplaceRuleRepositoryImpl.splitGroups、MangaReaderActionRepository.isAbsUrl/isTrue（含 FALSE_PATTERN）、TTS.splitNotBlankLines 副本，全部改引 canonical。
- `ConvertExtensions.ets`：删除 service/localBook/import/Utils.ets 的 formatFileSize/formatHash2；help/book/BookExtensions.ets 改引 ConvertUtils.formatFileSize。
- 尚未收口（跨 case 依赖多或跨车道，登记在 `docs/facts/reuse-index.json#stringExtensions.note`）：BookSource.ets 的 splitGroupNames/isJsonArrayText、service/source/engine/Utils.ets 的 splitNotBlank/isJsonText、domain/usecase/ImportBookshelfUseCase.ets 的 isAbsUrl/isJsonArray（domain 车道）。

## 受影响既有 case（同 PR 刷新并复跑）

- `cn-compare-golden`：replay 改 import 产品 StringExtensions.ets#cnCompare；prepare 加产品钉 + .tmp/tree；37 场景 PASS。
- `utils-u3-string-codecs`：InputStreamExtensions 钉刷新 + 补 StringExtensions/KtText 钉与复制集；32 场景 PASS。
- `repoimpl-wave1`：BookshelfRepositoryImpl/ReplaceRuleRepositoryImpl 钉刷新 + 补 StringExtensions/Charsets/KtText 复制与钉；bookshelf/规则重放 PASS。
- `b3-repoimpl-wave1` / `b3-repoimpl-wave2`：BookExtensions/Utils 钉刷新 + ConvertExtensions 复制与钉；PASS。
- `mobi-import-fail-loud`：BookExtensions/Utils 钉刷新 + BookExtensions 的 ConvertExtensions import 指 SupportStub（formatFileSize 仅展示面替身）；PASS。
- `rss-source-importer`：RssSourceImporter/RssSource 钉刷新 + StringExtensions/Charsets/KtText 复制与钉；PASS。
- `manga-reader-sheets` / `engine-registry-wiring` / `webdav-backup-chain`：被删副本所在产品文件的钉刷新；PASS。

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
node cases/utils-u4-string-ext-convert/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/utils-u4-string-ext-convert/closure --main .tmp-work/refs/utils-u4-string-ext-convert/closure/Main.kt --manual-extractions cases/utils-u4-string-ext-convert/manual-extractions.json --out out/case/utils-u4-string-ext-convert/golden --json
node --experimental-strip-types cases/utils-u4-string-ext-convert/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/utils-u4-string-ext-convert/golden.json --actual out/case/utils-u4-string-ext-convert/actual.json --json
PATH="$HOME/.local/bin:$PATH" $APK2HAP_BIN case --case cases/utils-u4-string-ext-convert --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/utils-u4-string-ext-convert/golden.json` | `e708dc6b20a10c82165eb2e5ea1f4ebb1f8453c38e6ed5a26444be58d0252fdc` |
| `cases/utils-u4-string-ext-convert/actual.json` | `3c2424290a6d0512dfde501e4035f749d23ec10637e5fe3e7cf43133ea9b24da` |
| `cases/utils-u4-string-ext-convert/harness/Main.kt` | `27cb3378f840458f7744d7752113460fd9bd88e164116abbdeb5243730c7d523` |
| `cases/utils-u4-string-ext-convert/manual-extractions.json` | `4647be052f4c0c0074dfbd3fc914ae4f1203125b31ca972484ca266184fecbd6` |
| `cases/utils-u4-string-ext-convert/src/prepare.mjs` | `67f0f31789d395e4c7f53dc9d57516cd9029c23d44d2bcf75e37b85fb7f97796` |
| `cases/utils-u4-string-ext-convert/src/scenarios.ts` | `3b9735ca38e31883b0cd66d591e4822e356a95d770552d5129c5a4cdd1aa7af5` |
| `cases/utils-u4-string-ext-convert/case.json` | `6400005ab58a4a3204938de454d10cf104fe05103420cfe6b35ae92aeef19189` |

## 文件

- `case.json`：prepare / replay / fidelity 3 stage。
- `src/prepare.mjs`：产品 sha 钉 + pin blob 闭包 + .ets→.ts 重放树（两处边界替身）。
- `harness/Main.kt`：JVM golden 驱动（29 场景 / 287 行）。
- `src/scenarios.ts`：产品 .ets 重放（与 harness 逐场景同构）。
- `manual-extractions.json`：18 个边界替身 + 2 条注解剥离（内联 content）。
- `golden.json` / `actual.json`：冻结 golden 与本次重放产物。
