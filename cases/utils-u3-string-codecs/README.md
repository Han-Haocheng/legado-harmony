# utils-u3-string-codecs（逻辑层 1:1 · utils 批 U3：字符串/编解码/输入探测 6 文件）

来源：任务卡 #631（侦察 #615 / `.tmp-work/utils-inventory.md` §3 批 U3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点分支 `feat/issue-631-utils-u3`。上游路径前缀 `app/src/main/java/io/legado/app/utils/`，产品路径前缀 `entry/src/main/ets/utils/`。

## 被测面（6 文件 / 595 行）

| 上游文件 | 行 | 产品 `.ets` | 函数与行为 |
|---|---:|---|---|
| `StringUtils.kt` | 388 | `StringUtils.ets` | `dateConvert` / `formatFriendlyDate` / `toFirstCapital` / `halfToFull` / `fullToHalf` / `chineseNumToInt` / `stringToInt` / `isContainNumber` / `isNumeric` / `wordCountFormat(Int)` / `wordCountFormatText(String?)` / `trim` / `repeat` / `removeUTFCharacters` / `compress` / `unCompress`（`Result<String>` → `StringResult`） |
| `EncoderUtils.kt` | 51 | `EncoderUtils.ets` | `escape` / `base64EncodeText`（上游 `base64Encode(String,Int)`）/ `base64Encode(ByteArray,Int)` / `base64Decode` / `base64DecodeToByteArray`（flags DEFAULT/NO_PADDING/NO_WRAP/CRLF/URL_SAFE） |
| `InputStreamExtensions.kt` | 25 | `InputStreamExtensions.ets` | `isJson(InputStream?)` / `contains(InputStream?, str)`（流接口结构化替身；`String?.isJson` 依赖暂在私有 `stringIsJson`） |
| `JsURL.kt` | 41 | `JsURL.ets` | `JsURL(url, baseUrl?)` 的 `host` / `origin`（照抄上游 `${mUrl}` 模板串 bug）/ `pathname` / `searchParams`（`URLDecoder.decode`） |
| `IntentType.kt` | 30 | `IntentType.ets` | `from(path)` / `fromUri(uri.toString())` / `fromFile(file.absolutePath)` 后缀→MIME 表（含上游 `mp3→video/*`、`mp4→audio/*` 写法） |
| `RandomColor.kt` | 60 | `RandomColor.ets` | `RandomColor(alpha, lower, upper)` 无参默认 `(255,80,200)` / `build()` / alpha·lower·upper 夹取（照抄不封底/不封顶细节） |

## 异名收口（§5.1 替换即删除，同 PR）

| reuse-index id | canonical | 同 PR 删除/改接 |
|---|---|---|
| `stringUtils` | `utils/StringUtils.ets#StringUtils` | `help/book/BookHelp.ets` 的 chnMap/fullToHalf/chineseNumToInt/stringToInt/javaParseInt/NullPointerException/NumberFormatException 副本删除；`service/localBook/Utils.ets` 的 `wordCountFormat`/`formatWordCount` 删除；`model/webBook/BookInfo.ets` 的 `wordCountFormatText`/`isNumericText` 删除；`BookHelp` / `BookInfo` / `BookList` / `JsHostBridge` / `BookCacheMaintenanceRepositoryImpl` / `TextFile` 改引本文件 |
| `encoderUtils` | `utils/EncoderUtils.ets#EncoderUtils` | 新建；`android.util.Base64` flags 语义纯逻辑实现，StringUtils.compress/unCompress 复用 |
| `inputStreamExtensions` | `utils/InputStreamExtensions.ets#isJson` | 新建；`String?.isJson` 由私有 `stringIsJson` 暂承（待 U4 StringExtensions 收口） |
| `jsUrl` | `utils/JsURL.ets#JsURL` | 新建；与 `JsPurePrelude.ets` 的 QuickJS 内部 `__jsUrl` 分属不同运行时（后者不可 import ArkTS） |
| `intentType` | `utils/IntentType.ets#IntentType` | 新建；android Uri/File 退化为字符串入口 |
| `randomColor` | `utils/RandomColor.ets#RandomColor` | 新建；`Color.argb`/`Random` 平台替身 |

受影响既有 case（同 PR，sha 钉刷新 + 依赖补齐）与复跑见下文「受影响既有 case」。

## 期望数字（实测 @ 本分支，32 场景 / 218 项）

| 项 | 数字 |
|---|---|
| 场景 / 项 | 32 场景 / 218 项（s16 拆 valid/invalid 两个场景） |
| gen-golden | exit 0（工具内部跑两次逐字节一致才落盘）；goldenSha256=`060293035f1fcebc2cc8bbe00ab78f4373c700e6f666877a250f336d6704da99` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`（218/218 项、32/32 场景）、`missingScenarios=0`、`totalItems=218` |
| case.ts（3 stage） | prepare/replay/fidelity 全 PASS（fail=0 skip=0），读数见本卡回报 |

## 场景表（32 场景 / 218 项）

| # | 场景 | 项 | 断言 |
|---|---|---:|---|
| 01 | `s01_half_to_full` | 6 | ASCII 可见字符/空格→全角；中文/空串/全角空格边界 |
| 02 | `s02_full_to_half` | 4 | 全角字母数字/全角空格→半角；中文不动 |
| 03 | `s03_to_first_capital` | 5 | 首字母大写、多字母串、中文/数字保留 |
| 04 | `s04_chinese_num_to_int` | 9 | 一千零二十五/一千二/十二/五万/三亿/非法字符→-1（含 Int 32 位溢出链） |
| 05 | `s05_string_to_int` | 8 | 十进制、空白、全角、中文数字、负数、非法、空串、null→-1 |
| 06 | `s06_contain_number` | 4 | 含数字/不含/空/全角数字 |
| 07 | `s07_numeric` | 7 | 整数、负号、加号、字母、空、全角、尾部换行（全串匹配不吃换行） |
| 08 | `s08_word_count_int` | 9 | 0/负/阈值 10000/10001/16777217（float32 + HALF_EVEN） |
| 09 | `s09_word_count_str` | 8 | 数字串、非数字、空、全角、负数字串（上游 `-123` 属 isNumeric）、null |
| 10 | `s10_trim` | 6 | ASCII 空白、全角空格、纯空格（上游返回末字符）、tab/newline、NUL 边界 |
| 11 | `s11_repeat` | 5 | 正数/空串/1/0/-1 |
| 12 | `s12_remove_utf` | 6 | `\\uXXXX` 解码、大写十六进制、非法 `\\uZZZZ` 原样、null |
| 13 | `s13_gzip_roundtrip` | 4 | 上游 bug 照抄：compress 只产 10 字节 gzip 头（b64=`H4sIAAAAAAAA/w==`）、roundtrip 恒 failure；空串直接 success |
| 14 | `s14_date_convert` | 4 | 与当前时刻无关分支（12 小时制 0 点→`yyyy-MM-dd`；其它→远日期 `yyyy-MM-dd`；非法→""） |
| 15 | `s15_format_friendly_date` | 3 | 远日期/非法串都回原串 |
| 16 | `s16_uncompress_valid` | 4 | 真 gzip（JVM GZIPOutputStream / Node gzipSync）→unCompress 成功并还原文本（含空串） |
| 17 | `s16_uncompress_invalid` | 5 | 非 base64、合法 base64 非 gzip、空串、10 字节头、非法字符 → failure |
| 18 | `s17_base64_encode_text` | 12 | NO_WRAP/DEFAULT/NO_PADDING/URL_SAFE/CRLF、100 字符换行（\n 与 \r\n）、NO_WRAP+CRLF、空串、中文 |
| 19 | `s18_base64_encode_bytes` | 6 | 0..255 全字节 + hello + 空，四组 flags（含 76 列换行） |
| 20 | `s19_base64_decode_bytes` | 11 | 标准/URL_SAFE/含换行空白/空串；非法长度/非法字符→throws |
| 21 | `s20_base64_decode_text` | 5 | hello/中文/空/`YQ==` 与非法→throws（UTF-8 解码） |
| 22 | `s21_base64_roundtrip` | 4 | 0..255/hello/中文/空 编码再解码逐字节相等 |
| 23 | `s22_is_json` | 15 | 短输入 + 128 字节缓冲区两种读法（含 200/300 字节、长 JSON、非 JSON），record 长度+布尔 |
| 24 | `s23_is_json_null` | 1 | null 流 → false |
| 25 | `s24_stream_contains` | 9 | 字面、正则 `\\d+`、锚点、中文、换行、重复量词、大小写类 |
| 26 | `s25_stream_contains_null` | 1 | null 流 empty → false |
| 27 | `s26_jsurl_full` | 13 | 完整 URL（host/origin/pathname/searchParams），含端口/URL 编码/重复 key/`file:`/userinfo/非法输入 |
| 28 | `s27_jsurl_base` | 6 | 相对解析（`b?z=9`/`/root`/`?q=2` 按 Java URL 裁 base 末段/绝对覆盖/`c`/带端口 base） |
| 29 | `s28_intent_type` | 25 | 25 条路径（含 null/无后缀/大写/尾点/`dir/`/多点/tar.gz）确表 |
| 30 | `s29_intent_type_uri_file` | 4 | Uri/File 入口等价于字符串入口 |
| 31 | `s30_random_color` | 8 | alpha 夹取/通道范围/`upper<=lower` 抛错/`build` 抛错的确定性面 |
| 32 | `s31_random_color_default` | 1 | 默认构造 (255,80,200) 200 次采样稳定性 |

行文本约定：`esc()` 把 `\`、`"`、<0x20 或 >=0x7f 的 code unit 转义成 `\\`、`\"`、`\uXXXX`（纯 ASCII，与 JVM 默认编码/locale 无关）。

## 证据边界

- golden 由 **pin commit 的 6 个上游 `.kt` 真身字节**经 kotlinc 编译执行产出（`gen-golden` 内部两次运行逐字节一致才落盘）。
  外部边界只在 `manual-extractions.json` 内联的 6 个替身 + 5 条注解剥离：
  - `android.text.TextUtils.isEmpty` → null/长度 0 判空；
  - `android.util.Base64` → 按 flags 语义实现（DEFAULT/NO_PADDING/NO_WRAP/CRLF/URL_SAFE，76 列换行、解码忽略空白/4 对齐）；
  - `android.net.Uri`（只提供 toString）、`android.graphics.Color`（只提供 argb 打包）；
  - `io.legado.app.utils.printOnDebug()`（空实现，上游 LogUtils 日志面）；
  - `io.legado.app.utils.isJson()`（StringExtensions.kt:42，U4 文件，InputStreamExtensions.isJson 的唯一外部依赖）；
  - 注解 `SuppressLint`/`Keep` 经 replacements 机械剥离（不 stub 注解）。
  **golden 基于这些 stub，不等于与原 Android 实现等价**。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（`prepare.mjs` 改 import 后缀、把 `@kit.ArkTS` 的 `util.TextDecoder` 换为目录内
  `__kit_arkts.ts`），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**（未在 ArkTS 引擎执行）。
  产品侧额外复制依赖：`utils/Charsets.ets`、`help/http/Zlib.ets`（`StringUtils.unCompress` 用其 `gunzip`），均列入产品 sha 钉。
- 覆盖缺口 / 已知差异（逐条）：
  1. `StringUtils.dateConvert`/`formatFriendlyDate`：只覆盖与当前时刻无关分支（远日期/非法串）；「今天/昨天/N 天前」依赖运行时时钟未入矩阵；`SimpleDateFormat` 只实现 yyyy/MM/dd/HH/mm/ss 且按本机时区/默认 locale。
  2. `StringUtils.compress`：照抄上游「未 finish gzip 就取输出流」→ 只产 10 字节头；与 JDK 真实压缩输出的逐字节一致性、`GZIPInputStream` 多成员/超长流行为不在矩阵内。
  3. `StringUtils.toFirstCapital`：空串抛错（上游 `substring(0,1)`）只按代码语义保留，因上游 golden harness 不再触发异常分支而未被行覆盖；`uppercase(Locale.getDefault())` 在 TS 侧为区域无关 `toUpperCase()`（测试字符集内无差异）。
  4. `StringUtils.removeUTFCharacters`：只测 `\\uXXXX` 4 位十六进制；超 BMP 代理对逐 code unit 替换的行为不在矩阵内。
  5. `EncoderUtils`：Android 解码器对非法字符/缺填充/超长换行行的宽容边界未逐字符对拍；`base64Decode` 的 UTF-8 解码与非法字节替换只测合法 UTF-8 输入。
  6. `InputStreamExtensions.isJson`：矩阵含 128 字节缓冲区/两次读/尾部旧值语义；`String?.isJson` 的 golden 取自内联替身（与上游 7 行一致），产品侧私有 `stringIsJson` 同逻辑，待 U4 收口。`contains` 的 Java `Scanner` 与 JS `RegExp` 正则方言差异（`\\Q`、`\\p`、Unicode 类等）未覆盖。
  7. `JsURL`：`java.net.URL.toString()` 归一化差异（`file:///` → `file:/`）已由矩阵避开（改用 `file://localhost/...`），故未覆盖 Java file URL 归一化；`?query` 相对 spec 的裁末段行为按 Java 实测对齐；IPv6/点段/userinfo 归一化未覆盖。
  8. `IntentType`：android.net.Uri 解析/编码与 Windows 路径分隔符不在矩阵内（Android/Linux 恒 `/`）。
  9. `RandomColor`：随机源不可注入（上游每次 build `new Random()`），golden 只断言 alpha 字节、通道范围与非法入参抛错；具体 RGB 数值与分布不在矩阵内。
- **产品接线状态**：`StringUtils`/`EncoderUtils`/`InputStreamExtensions`/`JsURL`/`IntentType`/`RandomColor` 已落 `entry/src/main/ets/utils/**`；其中 `StringUtils`/`EncoderUtils` 已被产品 import（`BookHelp`/`BookInfo`/`BookList`/`JsHostBridge`/`BookCacheMaintenanceRepositoryImpl`/`TextFile`/`Charsets`/`Zlib`），其余 4 件为 1:1 面待接线死码（上游调用方在未迁的 UI/下载/JS 桥面），按 1:1 面登记，**不宣称已进入可达图**。
- 转录面：6/6 个目标文件全部转写，无未转目标文件；闭包仅含 6 个目标 `.kt` + harness。

## 受影响既有 case（同 PR 刷新并复跑）

| case | 变更 | 复跑 |
|---|---|---|
| `txt-no-toc-byte-slice` | `TextFile.ets` 钉刷新（`1b1c7273…`）；`replay-plan.json` 增 `../../utils/StringUtils` → `./stub-stringutils.ts` 与 stub 文件 | 见回报读数 |
| `txt-toc-rule-selector` | 复制 `service/localBook/Utils.ets`（已删 wordCountFormat）→ 无引用变化，复跑确认 | 见回报读数 |
| `b3-repoimpl-wave1` | `service/localBook/Utils.ets` 钉刷新（`11f9e50b…`）；补 `BookCacheMaintenanceRepositoryImpl.ets`/`StringUtils.ets`/`EncoderUtils.ets`/`help/http/Zlib.ets` 钉；COPY_SET 增 3 个新 utils 依赖 | 见回报读数 |
| `b3-repoimpl-wave2` | `BookHelp.ets` 钉刷新（`b95ef084…`）；补 `StringUtils.ets`/`EncoderUtils.ets`/`help/http/Zlib.ets` 钉；COPY_SET 增 3 个新 utils 依赖 | 见回报读数 |

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
# 1) 产品 sha 钉 + 上游闭包（pin blob）+ 产品 .ets→.ts 重放树
node cases/utils-u3-string-codecs/src/prepare.mjs --refs .tmp-work/refs
# 2) golden（写入 out/case 后拷回 cases/utils-u3-string-codecs/golden.json）
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/utils-u3-string-codecs/closure --main .tmp-work/refs/utils-u3-string-codecs/closure/Main.kt --manual-extractions cases/utils-u3-string-codecs/manual-extractions.json --out out/case/utils-u3-string-codecs/golden --json
# 3) 重放 + 保真
node --experimental-strip-types cases/utils-u3-string-codecs/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/utils-u3-string-codecs/golden.json --actual out/case/utils-u3-string-codecs/actual.json --json
# 4) 三 stage 自验（PATH 需含 apk2hap）
PATH="$HOME/.local/bin:$PATH" $APK2HAP_BIN case --case cases/utils-u3-string-codecs --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/utils-u3-string-codecs/golden.json` | `060293035f1fcebc2cc8bbe00ab78f4373c700e6f666877a250f336d6704da99` |
| `cases/utils-u3-string-codecs/actual.json` | `6fdde126171954e45c9d05a2324dafd14058f427371bfb187600863c82405e81` |
| `cases/utils-u3-string-codecs/harness/Main.kt` | `2438f771692366a62cda1f26b4b4e0dbecf5710219011d745c5a0fb89826b69c` |
| `cases/utils-u3-string-codecs/manual-extractions.json` | `0384770e575775644cbd9265074b6c8474ad60a7fd739bcd491870ff0a44ec95` |
| `cases/utils-u3-string-codecs/src/prepare.mjs` | `a1879243e6424a5ff30859c893b6fc7dd5c38c3fddf16476c767757315759c77` |
| `cases/utils-u3-string-codecs/src/scenarios.ts` | `57502742e437f5ca0724bc248fc43b7d184c964cfdbbe76c9811ee2b2efec443` |
| `cases/utils-u3-string-codecs/case.json` | `0c3155a46d0ce1286aaf55fdeab54c6041b3e854db6bd48fa05fd8c1a66ed71a` |

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | prepare / replay / fidelity 3 stage |
| `src/prepare.mjs` | 产品 sha 钉 + pin blob 闭包 + `.ets→.ts` 重放树（含 `@kit.ArkTS` 边界替身） |
| `harness/Main.kt` | JVM golden 驱动（32 场景 / 218 行） |
| `src/scenarios.ts` | 产品 `.ets` 重放（逐场景同构） |
| `manual-extractions.json` | 6 个边界替身 + 5 条注解剥离（内联 content） |
| `golden.json` / `actual.json` | 冻结 golden 与本次重放产物 |
