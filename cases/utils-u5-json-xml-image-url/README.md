# utils-u5-json-xml-image-url（逻辑层 1:1 · utils 批 U5：JSON/XML/图片/URL 6 文件）

来源：任务卡 #670（侦察 #615 / `.tmp-work/utils-inventory.md` §3 批 U5）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；产品分支 `feat/issue-670-utils-u5`。
上游路径前缀 `app/src/main/java/io/legado/app/utils/`（另加 `model/analyzeRule/CustomUrl.kt`），产品路径前缀 `entry/src/main/ets/utils/`。

## 被测面（6 文件 / 682 行 + 依赖 CustomUrl.kt 48 行）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `GsonExtensions.kt` | 233 | `GsonExtensions.ets` | `INITIAL_GSON` / `GSON` / `GSONStrict`、`fromJsonObject<T>` / `fromJsonArray<T>`（String 与 InputStream 入口，Stream 拆名 `fromJsonObjectFromStream` / `fromJsonArrayFromStream`）、`writeToOutputStream`、`StringJsonDeserializer` / `IntJsonDeserializer` / `MapDeserializerDoubleAsIntFix` |
| `JsonExtensions.kt` | 68 | `JsonExtensions.ets` | `jsonPath`（`ParseContext` / `ReadContext`）、`readString` / `readBool` / `readInt` / `readLong`、`getString` / `getInt` / `getFloat` / `getBoolean`、`jsonString` |
| `InfoMap.kt` | 55 | `InfoMap.ets` | `InfoMap(sourceUrl)`：CacheManager 键 `infoMap_<sourceUrl>` 载入/保存；`save(time, need)` / `saveNow` / 无参 `get()`→`getMap()` / `set` / `get(key)` / `put` / `remove` / `putAll` / `containsKey` / `containsValue` / `size` / `entries` / `keys` / `values` / `isEmpty` / `clear` |
| `JsoupExtensions.kt` | 78 | `JsoupExtensions.ets` | `Element.textArray` / `findNS` / `findNSPrefix` / `List<Element>.toElements`（拆名自由函数 `toElements`）+ `appendNormalisedText` / `preserveWhitespace` / `lastCharIsWhitespace` |
| `ImageUtils.kt` | 73 | `ImageUtils.ets` | `ImageUtils.decodeBytes` / `decodeStream`（重载拆名）/ `skipDecode` / `getRuleJs`、`ByteArrayInputStream` |
| `UrlUtil.kt` | 175 | `UrlUtil.ets` | `replaceReservedChar` / `getFileName` / `getFileNameFromAnalyzeUrl`（重载拆名）/ `getSuffix`；`registerUrlHeadProvider` / `registerUrlRecordLogProvider` |
| `CustomUrl.kt`（上游依赖，闭包真身） | 48 | `model/analyzeRule/CustomUrl.ets`（既有产品文件，仅随本 case 重放） | `getUrl()`（`UrlUtil.getSuffix` 与 `toString` 依赖） |

## 转写面（步 11b，重要）

- 6/6 目标文件全部转写；闭包另含上游 `CustomUrl.kt`（`UrlUtil` 的上游依赖）。
- `GsonExtensions.ets`：ArkTS 无反射/TypeToken，`fromJsonObject<T>` / `fromJsonArray<T>` 只做 JSON.parse + Map 数值修复（`MapDeserializerDoubleAsIntFix.read`）+ null 元素过滤；GSON 的 6 个规则实体 jsonDeserializer 注册为空操作（由各实体 static fromJson/parse 承载，不在本 case 宣称覆盖）。
- `JsonExtensions.ets`：Jayway JsonPath 以最小子集（`$` / `$.a.b` / `$['k']` / `$[n]`）替代；`ReadContext.readX` 为同名方法，`JsonObject` getter 为同文件自由函数（首参 `Record<string,Object|null>`）。
- `JsoupExtensions.ets`：节点类型用 `lib/jsoup/Dom.ets` 的 `DomNode`（`Element` → `DomNode`、`Elements` → `DomNode[]`）；`select("*|tag")` / `select("[^xmlns:]")` 在本地 css-select 无对应选择器，按等价规则 DFS 实现，不另建 DOM。
- `ImageUtils.ets`：`BaseSource.evalJS` → `SourceScopeEvaluator.evalSourceJs(jsLib, getKey(), null, jsStr, extraJson)`（extra = `{sourceCtx, book, result, src}`）；`decode(inputStream)` 先把流读尽为字节数组作为 result 绑定（上游把 InputStream 对象本身绑进 JS）。
- `UrlUtil.ets`：`java.net.URL` / `URLDecoder` / `HttpURLConnection` / `Koin` / `BuildConfig.DEBUG` 全部走平台替身（见 known-deviations 与下节）。

## 证据边界

- golden 由 **pin commit 的 7 个上游 `.kt` 真身字节**（6 目标 + `CustomUrl.kt`）经 kotlinc 编译执行产出（`gen-golden` 内部跑两次 stdout 逐字节一致才落盘）。外部库与平台边界只在 `manual-extractions.json` 内联/引用注入（55 个 stub 文件），闭包自身不预置 stub：
  - `com.google.gson` 24 个文件全部复用 `cases/_shared-stubs/gson/`（共享桩 README 已登记支持矩阵与不支持项；**golden 不等价于真实 Gson 运行时**，尤其 Map 内 null 序列化、List 元素 raw-type 适配器匹配与真实 Gson 有差异，矩阵已避开这些分歧输入）；
  - `com.jayway.jsonpath` 5 个类（`Option`/`Configuration`/`JsonPath`/`ParseContext`/`ReadContext`）：最小路径子集 + read 类型映射（语义按 json-path 3.0.0 真身探针对齐，探针输出见下）；
  - `org.jsoup` 11 个类（`internal.StringUtil`、`nodes.*`、`select.*`）：可手工构造的 DOM 树 + `*|tag` / `[^xmlns:]` / `*` 三个选择器（语义按 jsoup 1.16.2 真身探针对齐）；
  - `com.script.ScriptBindings`、`org.koin.core.context.GlobalContext`、`androidx.annotation.Keep`、`io.legado.app.BuildConfig` / `constant.AppLog` / `constant.AppPattern` / `domain.gateway.OtherSettingsGateway` / `model.analyzeRule.AnalyzeUrl` / `help.CacheManager` / `data.entities.(BaseSource,Book,BookSource,RssSource)` / `data.entities.rule.*`（6 个规则实体最简字段 + companion jsonDeserializer）与 `io.legado.app.utils.splitNotBlank`（StringExtensions.kt:88-91 的字面量重载替身，JsoupExtensions 唯一同包依赖；闭包未引入完整 StringExtensions.kt）。
  **golden 基于上述 stub，不等于与原 Android/Gson/JsonPath/jsoup 运行时逐项等价**。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（`prepare.mjs` 改 import 后缀 + 平台模块替换为 `entry/src/main/ets/__stubs/` 下的同形替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**（未在 ArkTS 引擎执行；ArkTS 侧编译/可达性由产品门禁另行覆盖）。
- 真身探针（2026-01-02，用于对齐 stub 语义，不进 case 依赖）：
  - json-path 3.0.0（/opt/android-sdk/gradle caches + asm/slf4j）：`read(path, String/Bool/Int/Long)` 的类型映射实测（String 对标量 tostring、对象/数组 null；Int/Long 截断并解析数字字符串、非数字字符串抛 MappingException；Boolean 仅布尔可读）。
  - jsoup 1.16.2：HTML 模式 pre/textarea/title `Tag.preserveWhitespace()=true`、XML 模式全 false；XML `tagName()` 保留前缀（`d:response`）；`findNSPrefix` 遇 `id="DAV:"` 抛 StringIndexOutOfBoundsException。
  - gson 2.11.0：真实 Gson 序列化 Map 跳过 null 值、List 保留 null 元素（矩阵据此避开了共享替身差异输入）。

## 期望数字（实测 @ 本分支，38 场景 / 253 项）

| 项 | 数字 |
|---|---|
| 场景 / 项 | 38 场景 / 253 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`（两次 stdout 逐字节一致）；goldenSha256=`cf281e8669d1cfa297976ecfb28f9990367d7e68903ead084ba8731b8e46d352` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`（253/253 项、38/38 场景）、`missingScenarios=0`、`totalItems=253` |
| case.ts（3 stage） | prepare / replay / fidelity 全 PASS（pass=3、fail=0、skip=0） |

## 场景表（38 场景 / 253 项）

| # | 场景 | 项 | 断言 |
|---|---|---:|---|
| 01 | `s01_map_fix_read` | 6 | MapDeserializerDoubleAsIntFix.read：对象/数组/字符串/数字/负小数（-1.5→-1 照抄）/null |
| 02 | `s02_map_fix_deserialize` | 4 | deserialize 仅对象返回 Map，数组/字符串/null → null |
| 03 | `s03_string_deserializer` | 7 | 字符串/数字/布尔 primitive → asString；null → null；对象/数组 → 紧凑 JSON |
| 04 | `s04_int_deserializer` | 9 | 数字截断（3.9→3、-3.9→-3）；布尔/字符串/null/对象/数组 → null |
| 05 | `s05_from_json_object_map` | 5 | fromJsonObject<Map>：嵌套数字归一（2.0→2）、空对象、坏 JSON、null 输入、`null` 文本失败 |
| 06 | `s06_from_json_array` | 6 | fromJsonArray<Map/String>：null 元素过滤、空数组、坏 JSON、非数组失败、null 输入 |
| 07 | `s07_stream_object` | 3 | fromJsonObject(InputStream)：数字归一、坏 JSON、null 流（解析流为空） |
| 08 | `s08_stream_array` | 3 | fromJsonArray(InputStream)：null 过滤、非数组失败、null 流 |
| 09 | `s09_write_to_output_stream` | 7 | writeToOutputStream：字符串列表 / 含 null 列表（跳过）/ 空列表 / 对象列表 / 嵌套 Map / 单字符串 / 单数字（2 空格缩进） |
| 10 | `s10_strict_gson` | 10 | GSON 与 GSONStrict 对合法 JSON、尾逗号、单引号、无引号键、坏 JSON 的成败 |
| 11 | `s11_initial_vs_gson` | 2 | INITIAL_GSON 与 GSON 同输入输出（newBuilder 保留 Map 适配器） |
| 12 | `s12_read_string` | 13 | readString：字符串/数字/布尔、null/缺失、数组索引、嵌套键、`$['name']`、对象/数组→null |
| 13 | `s13_read_bool` | 4 | readBool：true/false/null/缺失 |
| 14 | `s14_read_int` | 7 | readInt：整/小数截断/负数/数字字符串/缺失、`$['speed']` |
| 15 | `s15_read_int_bad` | 3 | readInt 非数字字符串/布尔 → throws |
| 16 | `s16_read_long` | 5 | readLong：整/小数截断/负数/数字字符串/缺失 |
| 17 | `s17_parse_and_json_string` | 5 | parse 合法对象/数组 → jsonString compact；坏 JSON/空串 → throws；不支持路径 `$.a..b` → null |
| 18 | `s19_jsonobject_get_string` | 10 | getString：字符串/数字→String、布尔/对象/null/缺失→default、显式 default 生效 |
| 19 | `s20_jsonobject_get_int` | 7 | getInt：数字截断、字符串→default、布尔/缺失/null→default |
| 20 | `s21_jsonobject_get_float` | 7 | getFloat：float32 位型（5/1.5/π/16777217/2.5f/默认 0f）十六进制对拍 |
| 21 | `s22_jsonobject_get_boolean` | 6 | getBoolean：布尔取值、数字/缺失/null/字符串→default |
| 22 | `s23_infomap_load` | 10 | InfoMap 载入：字符串/数字/布尔/对象/数组值经 StringJsonDeserializer、缺失/坏 JSON/数组/null 文本→空表、CacheManager.get 键 |
| 23 | `s24_infomap_mutations` | 12 | put 返回值/覆盖、get/remove/contains*/putAll/set 复制语义/clear/keys/values/entries |
| 24 | `s25_infomap_save` | 6 | save(time,need)/saveNow：needSave 翻转、GSON pretty JSON 写入 CacheManager.put（saveTime 透传） |
| 25 | `s26_textarray_html` | 2 | textArray（HTML 模式）：块级换行、br、空白归一化、内联合并；document 与 div 两入口 |
| 26 | `s27_textarray_xml` | 1 | textArray（XML 模式）：全标签非块、br 仍换行、块文本合并 |
| 27 | `s28_preserve_whitespace` | 2 | HTML pre/textarea/title 保留空白；XML 模式不保留、CDATA 原样 |
| 28 | `s29_find_ns` | 6 | findNS：前缀集合命中/多集合/DAV 不命中/href/自含/缺失空 |
| 29 | `s29_find_ns_prefix` | 4 | findNSPrefix：多 xmlns 前缀、不同 URI、缺失空、非 xmlns 属性 id=DAV: 越界抛错照抄 |
| 30 | `s30_to_elements` | 1 | toElements 返回拷贝且元素同一引用 |
| 31 | `s31_decode_bytes` | 13 | ImageUtils.decode(bytes)：BookSource cover/imageDecode、RssSource cover、空白规则原样、null source、echo/reverse/throw/null/非数组、空字节、bindings（book/result/src）与调用/日志计数 |
| 32 | `s32_decode_stream` | 8 | ImageUtils.decode(stream)：固定 hex 规则、空白规则原样同对象、null source、空字节/throw、cover 与 content 规则、RssSource、bindings |
| 33 | `s33_skip_decode` | 10 | skipDecode：BookSource cover/imageDecode 空/null/空白/非空、RssSource、null source |
| 34 | `s34_replace_reserved_char` | 6 | replaceReservedChar：19 字符（`%` 最前）、中文、空串、普通串不变 |
| 35 | `s35_get_suffix` | 18 | getSuffix：大小写/数字/php/无后缀/默认 ""/自定义/query/hash/CustomUrl 属性/双后缀/点尾/非法字符/无斜杠/超长/隐藏文件/5 字符 + 日志计数 |
| 36 | `s36_get_filename_path` | 8 | getFileName 路径分支：子目录/大小写/query/hash/编码路径/ftp/非法 URL→null |
| 37 | `s37_get_filename_head` | 15 | getFileName HEAD 分支：Content-Disposition 引号/无引号/filename* UTF-8/双 filename 取首/空/无 filename/缺 `''`/空格引号、Location 跳转与解码、Content-Disposition 优先、无响应头、请求头透传、recordLog 日志计数 |
| 38 | `s38_get_filename_analyze_url` | 2 | getFileNameFromAnalyzeUrl：路径分支与 HEAD+请求头透传/日志 |

行文本约定：`esc()` 把 `\`、`"`、<0x20 或 >=0x7f 的 code unit 转义成 `\\`、`\"`、`\uXXXX`（纯 ASCII，与 JVM 默认编码/locale 无关；渲染 JSON 时再转义一层，与 U3/U4 同形）。

## 覆盖缺口与已知差异

1. **Gson 替身边界**：golden 的 `com.google.gson` 是 `cases/_shared-stubs/gson` 语义替身而非真实 Gson——Map 内 null 值/数组内 null 的序列化、List 元素项的适配器 raw-type 匹配与真实 Gson 有差异，矩阵已避开这些分歧输入（`fromJsonObject` 输入不含 null 值/数组内 null；`fromJsonArray` 元素对象不含数字；Map/Record 序列化不含 null 值）；产品 toJson 按真实 Gson 口径「Map/Record 跳 null、数组保留 null」，因此与共享替身仅在本矩阵输入上逐项一致。
2. **GsonExtensions**：无反射/TypeToken → `fromJsonObject<T>` / `fromJsonArray<T>` 不按 T 派发字段级适配器；GSON 的 6 个规则实体 jsonDeserializer 注册在本端为空操作；GSONStrict/GSON 都走 JSON.parse（LEGACY_STRICT 的 NaN/Infinity 宽容点不保留）；数字不保留词法（3.0→3）；`null` 文本输入在 golden 因 Kotlin 非空转型失败，产品同步以 NPE-like 失败对齐；`writeToOutputStream` 单测矩阵避开 Double 3.0 类词法差异。
3. **JsonExtensions**：JSONPath 最小子集；readBool 非布尔统一抛 MappingException；readString 对象/数组→null；getInt 溢出/大数、readLong >2^53 精度不覆盖；非 SUPPRESS 配置路径未测（jsonPath 常量固定 SUPPRESS_EXCEPTIONS）。
4. **InfoMap**：真实 CacheManager 磁盘/DB 持久与过期不在矩阵；Map 内 null 值载入未入矩阵（产品 Map<string,string|null> 承载但未对拍）；saveNow 写回 JSON 的 GSON pretty 格式依赖 GsonExtensions 替身口径。
5. **JsoupExtensions**：golden 用手工构造的 DOM 树，不覆盖 htmlparser2/css-select 解析细节；选择器只实现三种；XML 大小写敏感与命名空间解析边界未穷举；preserveWhitespace 只测 1 层祖先（实现按上游 6 层遍历）。
6. **ImageUtils**：JS 引擎为 golden/replay 同形桩（hex:/echo-result/reverse-result/throw/return-string），不验证真实 QuickJS 解密库；decodeStream 的 result 绑定由 InputStream 对象改为读尽的字节数组（失效于依赖流方法/惰性读取的脚本）；Book 绑定为 JSON 投影（方法不可用）；实例为 BookSource/RssSource 的 instanceof 分派（上游 BaseSource 接口 → 本地具体类联合）。
7. **UrlUtil**：URL 解析只覆盖矩阵内 scheme://authority/path 形态；不做点段归一化/IDN/非法字符校验；HEAD 为同步注入 provider（未注入等价连接失败→null）；仅 UTF-8 的 URLDecoder 语义（+→空格）；Content-Disposition 大小写/多值头/尾分号未穷举；`BuildConfig.DEBUG` 恒 false；日志只计条数不进行文本（Logger 带时间戳）。
8. **产品接线状态**：6 件均为 1:1 面待接线死码（上游调用方在未迁的 UI/Glide/Coil/JS 桥/WebDAV 面）；已知同 PR 收口为 `UrlUtil.replaceReservedChar`（AppWebDav 改引 canonical）。`utils/StringExtensions` / `Charsets` / `KtText` / `lib/jsoup/Dom` / `CustomUrl` 为既有产品依赖，仅随本 case 重放并钉 sha。

## 异名收口（§5.1 替换即删除，同 PR）

- `utils/UrlUtil.ets`：`replaceReservedChar` 实现落 canonical；`help/webdav/WebDavUtils.ets` 原 32 行实现删除为转发指针（保留文件避免既有 case replay-plan 缺文件；实现零逻辑），`help/AppWebDav.ets` 改引 `UrlUtil.replaceReservedChar`（`normalizeFileName` 已在 U4 #650 收口到 StringExtensions）。
- 未新增其他副本；`docs/facts/reuse-index.json` 登记 gsonExtensions / jsonExtensions / infoMap / jsoupExtensions / imageUtils / urlUtil 六族（canonical 与上游依据）。
- 未收口的同域候选：仓内既有实体 `fromJson/toJson` 与 JsonExtensions/ GSON 面属 model/data 1:1 白名单，不在本批翻改；`help/webdav/WebDavXml.ets` 的 XML 文本扫描与 JsoupExtensions 的 DOM 扩展语义面不同，不合并（已在 reuse-index note 登记）。

## 受影响既有 case（同 PR 刷新并复跑）

| case | 变更 | 复跑 |
|---|---|---|
| `webdav-backup-chain` | `prepare.mjs` 刷新 AppWebDav 与 WebDavUtils sha 钉；`replay-plan.json` 移除不再被任何重放文件引用的 WebDavUtils（原样复制会暴露其新 import `../../utils/UrlUtil` 为 manifest-gap）；README sha 表同步 | prepare PASS / check PASS（pass=2 fail=0 skip=0） |

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
# 1) 产品 sha 钉 + 上游闭包（pin blob）+ 产品 .ets→.ts 重放树（+ __stubs 边界替身）
node cases/utils-u5-json-xml-image-url/src/prepare.mjs --refs .tmp-work/refs
# 2) golden（写入 out/case 后拷回 cases/utils-u5-json-xml-image-url/golden.json）
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/utils-u5-json-xml-image-url/closure --main .tmp-work/refs/utils-u5-json-xml-image-url/closure/Main.kt --manual-extractions cases/utils-u5-json-xml-image-url/manual-extractions.json --out out/case/utils-u5-json-xml-image-url/golden --json
# 3) 重放 + 保真
node --experimental-strip-types cases/utils-u5-json-xml-image-url/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/utils-u5-json-xml-image-url/golden.json --actual out/case/utils-u5-json-xml-image-url/actual.json --json
# 4) 三 stage 自验（PATH 需含 apk2hap）
PATH="$HOME/.local/bin:$PATH" $APK2HAP_BIN case --case cases/utils-u5-json-xml-image-url --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/utils-u5-json-xml-image-url/golden.json` | `cf281e8669d1cfa297976ecfb28f9990367d7e68903ead084ba8731b8e46d352` |
| `cases/utils-u5-json-xml-image-url/actual.json` | `3e2b49d360093a8a4108ef9caf4eb17e94f0f9af174661f84f106a81ae937d51` |
| `cases/utils-u5-json-xml-image-url/harness/Main.kt` | `313f8276d372a0921232fed69b76759651c02b8c00cc7758f9613066fe0f24e6` |
| `cases/utils-u5-json-xml-image-url/manual-extractions.json` | `dbbe0292585283cba456374d1febcbc77b49aac208c00bafa0da821f687a8383` |
| `cases/utils-u5-json-xml-image-url/src/prepare.mjs` | `d987ec353d60e36858ebb2674bd9b9fd3ee864a6fd0d9ed2d7e8a35d5fdbf849` |
| `cases/utils-u5-json-xml-image-url/src/scenarios.ts` | `b7767f795f3e6c2f902c456ccfa803032f582fc0fbfe57d79cc7a77857e8d640` |
| `cases/utils-u5-json-xml-image-url/case.json` | `48aa26947c82429b1bcb397baf01b3c64f634593dcd6cce5bab88b89a0b13b0b` |

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | prepare / replay / fidelity 3 stage |
| `src/prepare.mjs` | 产品 sha 钉 + pin blob 闭包 + `.ets→.ts` 重放树 + __stubs 边界替身 |
| `harness/Main.kt` | JVM golden 驱动（38 场景 / 253 行） |
| `src/scenarios.ts` | 产品 `.ets` 重放（逐场景同构） |
| `manual-extractions.json` + `stubs/` | 55 个边界替身清单与源码（共享 gson 24 文件外挂 `cases/_shared-stubs/gson/） |
| `golden.json` / `actual.json` | 冻结 golden 与本次重放产物 |
