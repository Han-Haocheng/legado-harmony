# analyze-rule-m2-basics —— model 批 M-2：CustomUrl 与 QueryTTF

来源：任务卡 #642（侦察 #632 `.tmp-work/model-inventory.md` §2.1 / §4 M-2）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点分支 `feat/issue-642-model-m2`。上游路径前缀 `app/src/main/java/io/legado/app/model/analyzeRule/`，
产品路径前缀 `entry/src/main/ets/model/analyzeRule/`。

本 case 只承接 M-2 清单中的 CustomUrl 与 QueryTTF 两件；同批的 RuleDataInterface / RuleData 由既有
`cases/book-detail-wave2-models` 就地续接（该 case 已扩到 12 场景 / 37 项），按 §5.1 不另建第二份。

## 被测面（2 文件 / 1,103 行）

| 上游文件 | 行 | 产品 `.ets` | 覆盖要点 |
|---|---:|---|---|
| `CustomUrl.kt` | 48 | `CustomUrl.ets` | URL 逗号+JSON 属性解析、`putAttribute` 链式与 null 删除、`getUrl` / `getAttr` / `toString` |
| `QueryTTF.java` | 1055 | `QueryTTF.ets` | 文件头/表目录、name/head/cmap(0/4/6)/loca(短/长)/maxp/glyf 解析、简单/复合字形轮廓、Unicode↔glyph 双向映射、`isBlankUnicode` |

## 场景表（7 场景 / 46 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| `s01_custom_url_plain` | 3 | 无属性 URL：`getUrl` 原样、属性表空、`toString` 原样 |
| `s02_custom_url_attr` | 4 | `url , {"a":"1"}`：逗号前为 URL、属性 key/value 与 pretty JSON 的 `toString` |
| `s03_custom_url_put_attr` | 4 | `putAttribute` 返回同一实例、数字值、`null` 删除、剩余单键输出 |
| `s04_custom_url_invalid_nested` | 7 | 坏 JSON 仍剥离 URL、无 `{` 不切分、嵌套对象/数组的缩进序列化 |
| `s05_queryttf_maps` | 16 | 字体 A：format0/4/6 的 glyphId、unicode→轮廓串（简单/复合/重复标志）、`getGlyfById` 空位 |
| `s06_queryttf_reverse_blank` | 7 | 字体 A：轮廓反查 Unicode、缺失返回 0、12 个空白码点真值与 7 个非空白码点假值 |
| `s07_queryttf_long_loca` | 5 | 字体 B（`indexToLocFormat=1`）：长 loca 读取、映射与空位 |

字体夹具由本案 harness 与 replay 内嵌的 base64 字节构造（A=634 字节、B=280 字节；构造规格见 `harness/Main.kt` 注释），
不依赖宿主字体文件或绝对路径。

## 期望数字（2027-01-02 实测，本分支）

- gen-golden：exit 0、`runs=2`、`stable=true`、goldenSha256 `bf20cba8e535f73a9ddfc7c6730ac1a86dae7008ce450a1a0ce96f61957ff527`。
- verify-fidelity：`verdict=PASS`、`fidelityPct=100`（46/46 项、7/7 场景）、`missingScenarios=0`、`totalItems=46`。
- `apk2hap case`：prepare / replay / fidelity 三 stage PASS、fail 0 / skip 0。

## 证据边界

- golden 由 pin commit 的两个上游真身文件（`CustomUrl.kt` + `QueryTTF.java`）经 kotlinc/javac 编译执行产出；
  外部边界经 `manual-extractions.json` 内联：共享 `cases/_shared-stubs/gson/*`（24 个 Java）、
  `stubs/GsonBridge.kt`（GSON / fromJsonObject）、`stubs/AnalyzeUrlParam.kt`（paramPattern）、`stubs/Keep.java`。
  **golden 基于这些 stub，不等于与原 Android 实现等价**。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（prepare 只改扩展名落到 `.tmp/tree`，Node `--experimental-strip-types`）；
  证明的是 ETS 语义与本案 stub 语义一致，**不是 ArkTS 运行时等价**（ArkTS 编译与运行由 Lead 统一验证）。
- CustomUrl：真实 GSON 的 pretty 文本由共享 gson stub 给出；多 key 的 `toString` 依赖 HashMap 迭代序，本 case 不作为断言项
  （只断言单 key 的 `toString` 与排序后的 `getAttr` 键值）。坏 JSON 走 `JSON.parse` 失败返回 null 的同一可证面。
- QueryTTF：TTF 夹具是自造最小字体，覆盖表解析与字形映射路径；format 2/8/10/12（上游 switch default 直接忽略）、
  截断/损坏缓冲区的异常面、真实字体大表的性能面均未覆盖。`floatToString` 只按本案出现过的 0.0 / 1.0 级比例断言，
  极小比例的 Kotlin Float 指数文本形态未覆盖。
- 产品死码登记：`CustomUrl.ets` / `QueryTTF.ets` 目前未被产品树其它文件 import（消费方 RemoteBookWebDav / CacheManager
  属后续批次），**不宣称已进入可达图**。`RuleData` / `RuleDataInterface` 已由 10 个产品文件 import 并删除 AnalyzeRule.ets 内联。

## 转写面（重要）

- **CustomUrl**：`GSON.fromJsonObject` → `JSON.parse`（失败或非对象 → null）；`GSON.toJson(Map)` → 本文件 `gsonToJson`
  按 GSON pretty 格式输出（2 空格缩进、`: `、对象键插入序）；`AnalyzeUrl.paramPattern` → 文件内同字面量正则 `/\s*,\s*(?=\{)/`；
  `Map<String, Any>` → `Map<string, Object | null>`（JSON null 值可落表）。
- **QueryTTF**：`java.nio.ByteBuffer` 大端读取 → 文件内 `BufferReader`（`Uint8Array` + 手写整数读取，`getInt` 同有符号语义）；
  私有嵌套类 → 模块级同名类；`HashMap/LinkedList` → `Map`/数组；`@Keep` 注解不搬；
  复合字形 `Float.toString` → `floatToString`（整数值补 `.0`）；`BufferReader.position()` 无参重载未被上游调用，只保留 `position(index)`。
- **AnalyzeByXPath 缺口（B 档，不转）**：`AnalyzeByXPath.kt` 155 行依赖 `org.seimicrawler.xpath.JXDocument/JXNode`（本仓 lib 0 命中），
  且产品 `AnalyzeRule.ets` / `AnalyzeUrl.ets` 目前对 XPath 规则显式抛 `UnsupportedRuleModeException`；
  XPath 引擎选型未定前不做替身、不计 golden 覆盖，留待单开 B 卡裁定。
- **未转文件**：本批 5 文件中 4 件已落地（CustomUrl / QueryTTF 在本 case；RuleDataInterface / RuleData 在
  `book-detail-wave2-models`），`AnalyzeByXPath.kt` 按上条缺口登记，不宣称有 golden 覆盖。

## 复现

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
node cases/analyze-rule-m2-basics/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/analyze-rule-m2-basics/closure \
  --main .tmp-work/refs/analyze-rule-m2-basics/closure/Main.kt \
  --manual-extractions cases/analyze-rule-m2-basics/manual-extractions.json \
  --out out/case/analyze-rule-m2-basics/golden --json
node --experimental-strip-types cases/analyze-rule-m2-basics/src/scenarios.ts
"$APK2HAP_BIN" case --case cases/analyze-rule-m2-basics --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/analyze-rule-m2-basics/golden.json` | `bf20cba8e535f73a9ddfc7c6730ac1a86dae7008ce450a1a0ce96f61957ff527` |
| `cases/analyze-rule-m2-basics/harness/Main.kt` | `8bc733f5dab8d89d6cb8a5b94744a0a7d7e443e97f6554942a6100a8c5affd20` |
| `cases/analyze-rule-m2-basics/src/scenarios.ts` | `cb0cd931b19d8b8a7905122f5fcc238e17c1016529144902436a8c3f6be51f4a` |
| `cases/analyze-rule-m2-basics/src/prepare.mjs` | `18eaf0f719666c02ae67a80feafff4dde4505bde348874c3f914c9e987b56228` |
| `cases/analyze-rule-m2-basics/manual-extractions.json` | `bbd3e4d7743f307a90f7656d4fd5bb85b3329027b3b1935585e5a29b8be165aa` |
| `cases/analyze-rule-m2-basics/case.json` | `fee5245b2e708dcacabb3d67ced0f6ac74a7acb1d11a4424bab3a8701ef22f46` |
