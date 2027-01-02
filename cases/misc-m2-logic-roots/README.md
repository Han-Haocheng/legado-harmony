# misc-m2-logic-roots —— 其余逻辑根批 M-2：A 档 8 件（枚举 / 异常 / Theme 常量 1:1 golden）

来源：任务卡 #727（承接侦察 #708 `.tmp-work/misc-inventory.md` §2 批 M-2）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品分支 `feat/issue-727-misc-m2`，基线 `origin/main @ ac88ce4`（2027-01-02）。
上游源码前缀为 `app/src/main/java/io/legado/app/`，本 case 产品落点覆盖 `constant/`、`base/`、`exception/` 三域（前缀 `entry/src/main/ets/`）。

## 被测面（8 文件 / 105 行 / 514 项）

| # | 上游文件 | 行 | 产品 .ets | golden 场景 / 项数 |
|---|---|---:|---|---|
| 1 | `constant/ReadTipType.kt` | 36 | `constant/ReadTipType.ets`（21 个 Int 常量 0..20） | s01_read_tip_type / 21 |
| 2 | `constant/SourceType.kt` | 16 | `constant/SourceType.ets`（book=0 / rss=1） | s02_source_type / 2 |
| 3 | `constant/Theme.kt` | 4 | `constant/Theme.ets`（enum Dark/Light/Auto） | s03_theme / 8 |
| 4 | `base/LegacyUiConfiguration.kt` | 18 | `base/LegacyUiConfiguration.ets`（Policy 4 值 + hasPlatformNightModeChanged） | s04 / 6 + s05 / 440 |
| 5 | `exception/ConcurrentException.kt` | 7 | `exception/ConcurrentException.ets`（waitTime） | s06_exceptions / 37 合计 |
| 6 | `exception/EmptyFileException.kt` | 5 | `exception/EmptyFileException.ets` | 同上 |
| 7 | `exception/InvalidBooksDirException.kt` | 3 | `exception/InvalidBooksDirException.ets` | 同上 |
| 8 | `exception/NoStackTraceException.kt` | 16 | `exception/NoStackTraceException.ets`（无栈基类） | 同上 |

合计 **6 场景 / 514 项**：
- s01 21 项：`ReadTipType` 21 个常量按上游声明顺序逐项 `NAME=VALUE`（含 `tipTotalProgress1`、`tipWholeBookPageAndProgress` 等非直觉名）。
- s02 2 项：`SourceType.book=0`、`SourceType.rss=1`（`@IntDef(book, rss) annotation class Type` 注解不落）。
- s03 8 项：`Theme` 枚举成员顺序 / ordinal / name / valueOf 反查。
- s04 6 项：`LegacyUiConfigurationPolicy` 成员顺序 / ordinal / name。
- s05 440 项：`hasPlatformNightModeChanged(themeMode, previousUiMode, newUiMode)` 真值表 = 4 个 themeMode（`"0"`/`"1"`/`"2"`/`""`）× 11 个 previousUiMode（含 `null`）× 10 个 newUiMode，覆盖位掩码 0x30 与未知高位位。
- s06 37 项：`NoStackTraceException` / `EmptyFileException` / `InvalidBooksDirException` / `ConcurrentException` 的 message、simpleName、继承链（isNSE / isException）、构造后与 `fillInStackTrace()` 后的 stack 尺寸、`fillInStackTrace()` 返回自身、cause==null，以及 `ConcurrentException.waitTime`（100 / 0 / -5）与 message 透传。

## 同 PR 收口（§5.1 替换即删除）

- `help/config/ReadBookConfig.ets`：删除内联 `ReadTipType` 类（原 :6-32），改引 `constant/ReadTipType.ets`；`view/ReaderView.ets` 同步改 import 来源。
- `help/source/BaseSourceExtensions.ets`：删除内联 `SOURCE_TYPE_BOOK/RSS`，改引 `constant/SourceType.ets`；`data/repository/manga/MangaReaderDataRepository.ets`、`MangaReaderActionRepository.ets` 删除内联 `SOURCE_TYPE_BOOK` 并改引（两文件同时把 `NoStackTraceException` import 改到 `exception/`）。
- `service/localBook/import/Models.ets`：删除内联 `NoStackTraceException` / `EmptyFileException` 两段；`service/localBook/Utils.ets`：删除内联 `EmptyFileException`。全仓 import 改指 `exception/NoStackTraceException.ets` / `exception/EmptyFileException.ets`（含 `exception/ContentEmptyException.ets`、`exception/TocEmptyException.ets`、`model/localBook/{LocalBook,TextFile}.ets`、`service/localBook/import/{ImportArchive,ImportPlatform}.ets` 等 20+ 文件）。
- `help/ConcurrentRateLimiter.ets`：删除内联 `ConcurrentException` 类，改引 `exception/ConcurrentException.ets`（help 批 H2 的 concurrentRateLimiter 族只保留限流器本体）。
- `model/CacheBookModel.ets`：`isConcurrentException(error)` 的 `error.name === 'ConcurrentException'` 约定删除，改为 `error instanceof ConcurrentException`（`readonly waitTime` 真实字段可用）。
- `docs/facts/reuse-index.json`：新增 8 族（readTipType / sourceType / themeEnum / legacyUiConfiguration / noStackTraceException / emptyFileException / invalidBooksDirException / concurrentException），并更新 concurrentRateLimiter 族备注。
- 四档登记（平台替身口径：NoStackTraceException 的 Error 基类 + `stack=''` 复现不收集栈；SourceType 的 `@IntDef Type` 不落；Theme 同名异物消歧）待 d-deviation 车道补入 `docs/known-deviations.md`（本卡写域不含该文件）。

## 受影响既有 case（同 PR 刷新并复跑，全部 PASS）

| case | 变更 |
|---|---|
| `b3-repoimpl-wave1` | 刷新 `Utils.ets` / `BookCacheMaintenanceRepositoryImpl.ets` 钉；补 `Models.ets` + `exception/NoStackTraceException.ets` 钉；COPY_SET 增 exception 文件 |
| `b3-repoimpl-wave2` | 补 `Models.ets` 钉（原 dep-unpinned） |
| `cache-download-repository` | 刷新 `CacheDownloadRepository.ets` 钉 |
| `help-h1-basics` | 刷新 `ReplaceAnalyzer.ets` / `BaseSourceExtensions.ets` / `Models.ets` 钉；补 `constant/SourceType.ets` + `exception/NoStackTraceException.ets` 钉；`scenarios.ts` 改从新 exception 模块取 NSE |
| `help-h2-ratelimit` | 刷新 `ConcurrentRateLimiter.ets` 钉；补 `exception/ConcurrentException.ets` / `NoStackTraceException.ets` 钉与重放树拷贝（删 Models 替身）；`scenarios.ts` 改从新 exception 模块取 ConcurrentException |
| `manga-data-gateway-wiring` | 刷新 `MangaReaderDataRepository.ets` 钉 |
| `manga-reader-sheets` | 刷新 `MangaReaderActionRepository.ets` 钉 |
| `mobi-import-fail-loud` | 刷新 `ImportService.ets` / `Models.ets` 钉；补 exception 钉；`replay-plan.json` 增 `../exception/NoStackTraceException` → `./NoStackTraceException.ts` 与产品文件条目 |
| `model-m3-localbook` | 刷新 `LocalBook.ets` 钉 |
| `model-remote-m5` | 刷新 `RemoteBookWebDav.ets` / `CacheBookModel.ets` / `Models.ets` 钉；PRODUCTS 增 exception 两文件与钉；`scenarios.ts` 的 s14 改用真 `ConcurrentException` 实例（原按 name 伪造） |
| `readaloud-wave1` | 刷新 `ReaderView.ets` 钉（prepare.mjs + verify.mjs） |
| `rss-source-importer` | 刷新 `RssSourceImporter.ets` 钉；补 `Models.ets` + exception 钉；COPY_SET 增 exception 文件 |
| `txt-no-toc-byte-slice` | 刷新 `TextFile.ets` 钉；`replay-plan.json` 增 `../../exception/EmptyFileException` → `./stub-utils.ts` |
| `txt-toc-rule-selector` | 刷新 `Utils.ets` 钉 |

## 证据边界

- golden 由 pin commit 的 8 个上游 `.kt` **真身**经 kotlinc 编译执行产出（`gen-golden` 跑两次 stdout 逐字节一致才落盘：`stable=true`、`runs=2`）。边界 stub 只有 `androidx.annotation.IntDef` 注解（SourceType.kt 仅 lint 用）与 `android.content.res.Configuration`（`UI_MODE_NIGHT_MASK=0x30`），两者都在 `manual-extractions.json` 内联，闭包自身不预置 stub。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`，`prepare.mjs` 只改相对 import 后缀并机械展开纯值 enum），覆盖 8 个目标文件全部真身、无 case 侧替身；证明的是**本矩阵逐项同值**，**不是** ArkTS 运行时等价，也不代表 Android 运行时等价。
- `NoStackTraceException` 无栈行为的映射：Kotlin `fillInStackTrace()` 置空 `stackTrace`（`stackTrace.size=0`）↔ 本端 `Error.stack === ''`；`is Exception` ↔ `instanceof Error`；`javaClass.simpleName` ↔ `name`。失效范围：JS 引擎在构造 `Error` 时先采集栈再被基类清空，不承诺原生栈帧对象与 JVM `StackTraceElement[]` 逐项等价，也不承诺 `Error.toString()` 的类全限定名（本端 `name` 为简单名）。
- `LegacyUiConfiguration.kt` 的 `internal fun` → 具名导出函数 `hasPlatformNightModeChanged`（ArkTS 无模块内可见性对等物）；`android.content.res.Configuration.UI_MODE_NIGHT_MASK` 复用 `utils/ConfigurationExtensions.ets#UI_MODE_NIGHT_MASK`，不另写第二份常量。
- `Theme` 与 `view/Theme.ets`（本端主题色板类 AppTheme/ThemeColors）同名异物：`constant/Theme.ets` 只承载上游 `constant/Theme.kt` 的 `enum class Theme { Dark, Light, Auto; }`，两者互不相干。
- 未入 golden 的面：`SourceType.kt` 的 `@IntDef` / `annotation class Type`（仅 lint，不落）；`ReadTipType` 的 21 个常量产品调用点（`ReadBookConfig` 六字段默认值、`ReaderView.tipTypeValue()` 分派）只证明常量值一致，调用行为由整树门禁与既有屏点检覆盖；`LegacyUiConfiguration` / `Theme` / `InvalidBooksDirException` 当前产品无消费点。
- 转写面（重要）：8/8 目标文件全部落盘同名 `.ets`；依赖文件 `utils/ConfigurationExtensions.ets`（`LegacyUiConfiguration.ets` 的 import）也在 prepare 树中。`@Suppress("ConstPropertyName")` / `@IntDef` / `annotation class Type` 不落；`internal fun` 导出化；枚举显式赋值 0..3 对齐 Kotlin ordinal。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m2-logic-roots --refs .tmp-work/refs --json --timeout 180000

# 单步（在仓根执行）
node cases/misc-m2-logic-roots/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/misc-m2-logic-roots/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m2-logic-roots/golden.json --actual out/case/misc-m2-logic-roots/actual.json --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=514`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/misc-m2-logic-roots/closure --main .tmp-work/refs/misc-m2-logic-roots/closure/Main.kt --manual-extractions cases/misc-m2-logic-roots/manual-extractions.json --out out/case/misc-m2-logic-roots/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/misc-m2-logic-roots/golden.json` | `f1591920000714b6e9e53ae8b6517306a9dc2d8270ecb93f788e3e3a09dee87a` |
| `cases/misc-m2-logic-roots/harness/Main.kt` | `340de720a98a58b9c125b99451f821c5aa120c102795fa88ba5275c110c0b398` |
| `cases/misc-m2-logic-roots/manual-extractions.json` | `815d4b04b267c6f02dbf49f925ab0836ce83fc6c07af6dc5b1a161610a0d9d8d` |
| `cases/misc-m2-logic-roots/src/prepare.mjs` | `0a2157e5bfbceda214962184512209b2112d0b1b05d7c774f5b89519778729b0` |
| `cases/misc-m2-logic-roots/src/scenarios.ts` | `b543a41fc38fe71c573c967ec579c189ff8f2ccdecfb84d0ec13d8a8355521be` |
| `cases/misc-m2-logic-roots/case.json` | `8affefbb8dd4feb1e44f98afb675b296190ce6f87e34231cb067e68b40f3dd96` |
| `entry/src/main/ets/constant/ReadTipType.ets` | `8bee4657f4373ac0f92004bea0bb3f00268837f7dd09662c820837f1098f72d7` |
| `entry/src/main/ets/constant/SourceType.ets` | `e9de0a97f222324ae96239b5742cc42862cead9cdbc9ff7b5df5c493f523a59c` |
| `entry/src/main/ets/constant/Theme.ets` | `33aac113573fe2c5928a58107d6fb3bbe54d1d8478221398b8436e28d9fdf434` |
| `entry/src/main/ets/base/LegacyUiConfiguration.ets` | `74dfd744968752ecb03cab41406cd118dabcfd43f7175078207efff8eae8fa0a` |
| `entry/src/main/ets/exception/ConcurrentException.ets` | `5d39ed16840b412d65768c42ebc095447babe9c6d1d2c3cc8f6af3c2b5a990f6` |
| `entry/src/main/ets/exception/EmptyFileException.ets` | `01fac92235fb3b4c721f003da0cef3e6f993a04c06af181410677a635bdeeca4` |
| `entry/src/main/ets/exception/InvalidBooksDirException.ets` | `702728a4700922b4fbffc2d8e21d40aa9a94988bbd59cedce2700da241f30e79` |
| `entry/src/main/ets/exception/NoStackTraceException.ets` | `8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b` |
| `entry/src/main/ets/utils/ConfigurationExtensions.ets` | `dd5581c36f1506ffee33b6e1a5ddc2bc4b71485170e873321230b43a51ae0fc3` |
