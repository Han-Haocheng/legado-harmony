# utils-u2-formatters-encoding（逻辑层 1:1 · utils 批 U2：时间/异常/编码/BOM/UUID/导出 6 文件）

来源：任务卡 #624（侦察 #615 / `.tmp-work/utils-inventory.md` §3 批 U2）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点分支 `feat/issue-624-utils-u2`。上游路径前缀 `app/src/main/java/io/legado/app/utils/`，产品路径前缀 `entry/src/main/ets/utils/`。

## 被测面（6 文件 / 148 行）

| 上游文件 | 行 | 产品 `.ets` | 函数与行为 |
|---|---:|---|---|
| `ReadRecordTimeFormatter.kt` | 13 | `ReadRecordTimeFormatter.ets` | `formatReadDuration(millis)`：天/小时/分钟/秒中文拼接，全空落 `0秒` |
| `TimeUtils.kt` | 38 | `TimeUtils.ets` | `Long.toTimeAgo()` → `toTimeAgo(time)`：秒/分/时/天/周/月/年前后（Float32 运算链） |
| `ThrowableExtensions.kt` | 18 | `ThrowableExtensions.ets` | `stackTraceStr` / `asIOException()`（保留本地 `stackTraceStrOf`） |
| `Utf8BomUtils.kt` | 37 | `Utf8BomUtils.ets` | `removeUTF8BOM(String)` / `removeUTF8BOMBytes(ByteArray)` / `hasBom` |
| `UuidExtensions.kt` | 11 | `UuidExtensions.ets` | `nameUuidFromBytes`（MD5 + v3 版本位/变体位）；本地辅助 `nameUuidFromString` |
| `CustomExportUtils.kt` | 31 | `CustomExportUtils.ets` | `enableCustomExport()` / `verificationField(text)` |

## 异名收口（§5.1 替换即删除，同 PR）

| reuse-index id | canonical | 同 PR 删除/改接 |
|---|---|---|
| `readRecordDuration` | `utils/ReadRecordTimeFormatter.ets#formatReadDuration` | `ui/book/readRecord/ReadRecordFormatter.ets` 内联实现与无调用静态 `formatReadDuration` 删除；`formatDuration` 对齐上游改为委托 |
| `throwableStackTrace` | `utils/ThrowableExtensions.ets#stackTraceStr` | `utils/StackTraceStr.ets` 整文件删除；`model/Debug.ets`、`model/webBook/RelatedBooks.ets` import 改引本文件 |
| `utf8Bom` | `utils/Utf8BomUtils.ets#Utf8BomUtils` | `help/http/EncodingDetect.ets` 的 `Utf8BomUtils` 类与 `service/localBook/Utils.ets#hasBom` 删除；`OkHttpUtils.ets`、`model/localBook/TextFile.ets` 改 import |
| `nameUuid` | `utils/UuidExtensions.ets#nameUuidFromBytes` | `utils/Crypto.ets` 的 `nameUuidFromBytes`/`nameUuidFromString`/`utf8Encode` 迁出（Crypto 只留 SHA-256）；3 个 repository 改 import；UTF-8 复用 `utils/Charsets.ets` |
| `customExportField` | `utils/CustomExportUtils.ets#verificationField` | 新建；上游 Koin 取网关在本端走 `SettingsGateways.bookExport.currentSettings` |

受影响既有 case 钉（同 PR）：`txt-no-toc-byte-slice`（TextFile 钉刷新 + replay-plan 补 `./stub-utf8bom.ts` + stub-utils 去重）、`debug-session-event-kind`（Debug.ets 钉刷新）、`b3-repoimpl-wave1`（补 `service/localBook/Utils.ets` 显式钉）。

## 期望数字（实测 @ 本分支，11 场景 / 138 项）

| 项 | 数字 |
|---|---|
| 场景 / 项 | 11 场景 / 138 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=02bb150fed2268d5878e68745ed09d730e6f7332a9feb6ea99a77f1b4748ac37` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`（138/138 项、11/11 场景）、`missingScenarios=0`、`totalItems=138` |
| case.ts | prepare / replay / fidelity 三 stage PASS，fail 0 / skip 0 |

## 场景表（11 场景 / 138 项）

| # | 场景 | 项 | 断言 |
|---|---|---:|---|
| 01 | `s01_format_read_duration` | 20 | 0/1/999ms、分/时/天边界、四段拼接、负数落 `0秒`、epoch 级大值 |
| 02 | `s02_to_time_ago_past` | 22 | 过去方向 5秒…3年；60/3600/86400/604800/2628000/31536000 秒阈值两侧（X.5 秒留 500ms 时钟余量） |
| 03 | `s03_to_time_ago_future` | 9 | 未来方向 `后` 字与 5秒/1分钟/2分钟/1小时/1天/1周/1月/1年 |
| 04 | `s04_stack_trace_str` | 6 | 栈非空优先、空栈回 `localizedMessage`、双空回 `noErrorMsg`、空白串不被判空、换行/中文转义 |
| 05 | `s05_as_io_exception` | 4 | `IOException` 类名、message 透传（含空串/中文/分隔符）、cause 指向原异常且为新实例 |
| 06 | `s06_utf8_bom_string` | 12 | 前导 BOM 剥离、3 字节纯 BOM 不剥、双 BOM 只剥一层、中段 BOM 不动、孤立代理项写 `?` |
| 07 | `s07_utf8_bom_bytes` | 13 | 字节版剥/BOM 保留长度与内容、引用同一性（有 BOM 新拷贝、无 BOM 原引用）、`size > 3` 边界、hasBom 五组 |
| 08 | `s08_name_uuid_from_bytes` | 10 | 空/ASCII/中文/长文本/0..15/全 0xFF/单字节/64 字节序列的 UUID v3 输出 |
| 09 | `s09_name_uuid_from_string` | 6 | 本地 `nameUuidFromString` 对齐上游 `nameUuidFromBytes(text.toByteArray(UTF_8))`（含孤立代理项写 `?`） |
| 10 | `s10_enable_custom_export` | 6 | 开关与 `exportType == 1` 的六组组合（含 0/2/-1） |
| 11 | `s11_verification_field` | 30 | 单值/区间/多段/前导零/越界序为真；空串、缺段、多连字符、空白、换行、全角与阿拉伯数字等为假 |

行文本约定：`show()` 把非 ASCII/控制字符转 `\uXXXX`（保持纯 ASCII，与 JVM 默认编码/locale 无关）；布尔输出 `true`/`false`。

## 证据边界

- golden 由 **pin commit 的 6 个上游 `.kt` 真身字节**经 kotlinc 2.4.21 编译执行产出。外部边界只在 `CustomExportUtils`：
  `manual-extractions.json` 内联 3 个最小替身（`BookExportSettings` 只留 `enableCustomExport`/`exportType` 两字段、
  `BookExportSettingsGateway` 只留 `currentSettings`、`org.koin.core.context.GlobalContext` + `Koin.get<T>()` 可注入网关）。
  **golden 基于这些 stub，不等于与原 Android 实现等价**。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（`prepare.mjs` 调 import 后缀并换两处运行期边界：`@kit.ArkTS` 的
  `util.TextDecoder` → 目录内 `__kit_arkts.ts`（Node 全局 TextDecoder）、`SettingsGateways` → `__stub_settings_gateways.ts`）。
  它证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**（未在 ArkTS 引擎执行）。
- 未覆盖 / 已知差异（逐条）：
  1. `ReadRecordTimeFormatter`：JVM `Long` 64 位与 JS `number` 的 2^53 精确整数范围不同；矩阵最大输入 1.7e12，超 2^53 的毫秒值与 Long 溢出未覆盖。
  2. `TimeUtils.toTimeAgo`：真实时钟由各自运行环境提供（`System.currentTimeMillis()` vs `Date.now()`）；矩阵全部用 X.5 秒留 500ms 余量，亚 500ms 的阈值抖动与 Float32 末位舍入分歧不由本矩阵证伪；未来方向 `time < curTime` 双向各测。
  3. `ThrowableExtensions`：JVM `stackTraceToString()` 用自定义 `Throwable` 覆盖 `printStackTrace` 固定，与 ArkTS `Error.stack` 的真实栈文本形态未对拍；JS 无 `localizedMessage`，`message` 空串同时代表 JVM 的 null 与空串，因此「message 非空但 localizedMessage 为 null」的 JVM 独有组合不进矩阵；`asIOException` 的异常类复用 `help/http/IOException.ets`（本地类名/消息一致，cause 以对象属性写入）。
  4. `Utf8BomUtils`：ArkTS 不支持同名重载，字节版改名 `removeUTF8BOMBytes`；字符串版以 `utils/Charsets.ets` 的 JVM 等价 UTF-8 编解码承载（默认字符集按 UTF-8）；矩阵含孤立代理项与双 BOM，但非 UTF-8 默认字符集环境不在范围。
  5. `UuidExtensions`：`kotlin.uuid.Uuid.fromByteArray` 的文本形态（8-4-4-4-12 小写）对照；`nameUuidFromString` 非上游函数，其 golden 行按上游 `nameUuidFromBytes(text.toByteArray(UTF_8))` 取值；非 16 字节摘要不可能出现，未测其他 Uuid 构造。
  6. `CustomExportUtils`：上游经 Koin `GlobalContext` 取网关、本端走 `SettingsGateways.bookExport.currentSettings`（同字段）；replay 用可写 stub 驱动六组设置；Koin 生命周期与 `settings/update` 行为不在替身内；正则全串匹配按 `matches()` 实现（显式断言匹配段长度，尾部换行不吃）。
- **产品接线状态**：`Utf8BomUtils`/`ThrowableExtensions`/`UuidExtensions`/`ReadRecordTimeFormatter` 已被产品 import；`TimeUtils.ets` 与
  `CustomExportUtils.ets` 目前产品内 0 import（上游调用方分别在书架项与管理屏的未迁 UI 面），按 1:1 面登记为待接线死码，**不宣称已进入可达图**。
- 转录面：6/6 个目标文件全部转写，无未转目标文件；闭包仅含 6 个目标 `.kt` + harness。

## 复现

复现环境与 CLI 说明见 docs/facts/case-readme-standard.md §1。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
# 1) 产品 sha 钉 + 上游闭包（pin blob）+ 产品 .ets→.ts 重放树
node cases/utils-u2-formatters-encoding/src/prepare.mjs --refs .tmp-work/refs
# 2) golden（写入 out/case 后拷回 cases/utils-u2-formatters-encoding/golden.json）
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/utils-u2-formatters-encoding/closure --main .tmp-work/refs/utils-u2-formatters-encoding/closure/Main.kt --manual-extractions cases/utils-u2-formatters-encoding/manual-extractions.json --out out/case/utils-u2-formatters-encoding/golden --json
# 3) 重放 + 保真
node --experimental-strip-types cases/utils-u2-formatters-encoding/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/utils-u2-formatters-encoding/golden.json --actual out/case/utils-u2-formatters-encoding/actual.json --json
# 4) 三 stage 自验
"$APK2HAP_BIN" case --case cases/utils-u2-formatters-encoding --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/utils-u2-formatters-encoding/golden.json` | `02bb150fed2268d5878e68745ed09d730e6f7332a9feb6ea99a77f1b4748ac37` |
| `cases/utils-u2-formatters-encoding/actual.json` | `73e1beb86d66013c70ae6848895cdb230f6d015605a1f5fc34e480eece9c563b` |
| `cases/utils-u2-formatters-encoding/harness/Main.kt` | `f1d2de29d475a8bb692a1798eb34198d5d14e23586278505fc06cbbe0e221767` |
| `cases/utils-u2-formatters-encoding/manual-extractions.json` | `8d37fd2a462c63bce5471c0ed4e8b5bb352298230c48ebd37d3ba7f194713847` |
| `cases/utils-u2-formatters-encoding/src/prepare.mjs` | `e738e7ac7f2f528cc5d8e3221950e1a98860042a84ec6f6976066f0686c27c00` |
| `cases/utils-u2-formatters-encoding/src/scenarios.ts` | `b2d73072e24843ecccd4c762e09f0ec30ab676cf435feb105ee035fde0830a26` |
| `cases/utils-u2-formatters-encoding/case.json` | `98a86f1031897f6e0fbd7a718ec969d2af312752167c87f5e709c87c518ad7a3` |

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | prepare / replay / fidelity 3 stage |
| `src/prepare.mjs` | 产品 sha 钉 + pin blob 闭包 + `.ets→.ts` 重放树（含两处平台边界替身） |
| `harness/Main.kt` | JVM golden 驱动（11 场景 / 138 行） |
| `src/scenarios.ts` | 产品 `.ets` 重放（逐场景同构） |
| `manual-extractions.json` | `BookExportSettings` / `BookExportSettingsGateway` / `GlobalContext` 边界替身（内联 content） |
| `golden.json` / `actual.json` | 冻结 golden 与本次重放产物 |
