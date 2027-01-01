# readaloud-http-tts-catalog —— HTTP TTS 目录解析器（readaloud 批 9，#585）

backend-gap-audit A② 批 9（上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）。被测对象：
`help/readaloud/speech/HttpTtsCatalogParser.ets`（A 档纯逻辑 1:1）。

## 1. 上游 pin 到本端落点（HttpTtsCatalogParser）

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/speech/HttpTtsCatalogParser.kt（163 行） | help/readaloud/speech/HttpTtsCatalogParser.ets（292 行） | 1:1 + golden；Gson JsonParser/JsonElement → JSON.parse + 显式类型判定 helper |
| domain/model/readaloud/HttpTtsCatalogDraft.kt（结构） | model/audio/ReadAloudTypes.ets（已有 canonical：HttpTtsCatalogDraft / HttpTtsSpeakerDraft / HttpTtsEmotionDraft，本批复用） | 复用，不写第二份 |
| help/readaloud/speech/HttpTtsCatalogExporter.kt（42 行，export 方向） | help/readaloud/speech/HttpTtsCatalogExporter.ets（既有文件，本批不动） | 同目录相邻能力，存在但不重叠（export 与 parse 无重复实现） |

删除：无（解析器此前仓内无实现，`grep HttpTtsCatalogParser` 仅命中 INVENTORY 条目；未新增重复解析副本）。
新增产品文件仅 1 个：`entry/src/main/ets/help/readaloud/speech/HttpTtsCatalogParser.ets`。

## 2. 场景表（9 场景 / 27 页）

| # | 场景 | 断言 |
|---|---|---|
| 01 | 平铺 speakers + tags 过滤 | `speakerName/toneID` 直取；tags 保留字符串与非空数字/布尔原样（Gson primitive asString），丢弃 null/对象/数组/空白 |
| 02 | 分组 speakers 拼接顺序 | 平铺项整体在前、分组项在后；组内非对象、缺 toneID 的条目跳过 |
| 03 | 字段别名与空串回落 | `name/speakerName` 与 `toneID/toneId/tone_id`、`emotionName/name` 与 `emotionTag/tag/value`；首个别名为空白串时回落到下一别名 |
| 04 | 去重保留首次出现 | 平铺 + 分组拼接后按 toneID / emotionTag distinctBy，重复项只留首次 |
| 05 | elements 单对象与非数组形态 | 单个对象包成一层；原语/空白/无关键字对象给空目录 |
| 06 | 缺字段与非标量坏 JSON 回退 | 空对象、坏 JSON、非标量字段、顶层数组/null/字符串、语法错误、空串一律空草稿且不抛 |
| 07 | parseList 数组同序与非对象元素 | 顶层数组逐项解析保序；非对象元素（字符串/数字/null）给空草稿 |
| 08 | parseList 非数组退化与边界 | 顶层对象 → 单元素数组；JSON null → 一个空草稿；原语 → 一个空草稿；坏 JSON/空串 → 空数组；`[1,2]` → 两个空草稿 |
| 09 | null 字段与重复 speaker | `speakersJson:"null"` 解析为空目录；同 toneID 重复 speaker 只留首条 |

## 3. golden 证据

- 生成命令：`apk2hap gen-golden --lang js-ts --main cases/readaloud-http-tts-catalog/src/golden-harness.mjs --out out/case/readaloud-http-tts-catalog/golden --json`
  → exit 0、`stable=true`、`runs=2`、`goldenSha256=cda38c2e416ee35e94c9adaa77671a6efb3ae90fa4f1b81490906040a669d835`。
- 对拍：`apk2hap case --case cases/readaloud-http-tts-catalog --json` → pass 3 / warn 0 / fail 0 / skip 0；
  `verify-fidelity` → `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=27`（27 页 / 9 场景）。
- 向量来源：按上游 HttpTtsCatalogParser.kt 的 Kotlin 语义逐分支人工核对后冻结（非 kotlinc 执行产物）。

## 4. 文件锚（改动后必须同步更新）

- 产品钉 3 枚硬编码在 `cases/readaloud-http-tts-catalog/src/prepare.mjs`（HttpTtsCatalogParser / ReadAloudTypes / SettingsEnums）。
- `golden.json` sha256：`cda38c2e416ee35e94c9adaa77671a6efb3ae90fa4f1b81490906040a669d835`。
- 产品 sha 变更后必须重跑本 case；行为改变则按「行为已变」重产 golden 并刷新钉值与本文数字。

## 5. 证据边界（替身可证/失效范围）

- **无平台替身（纯逻辑 A 档）**：被测文件不 import 任何 @kit.*；case 仅将 .ets 复制为 .ts 并把相对 import 改后缀、展开 enum。
- **Gson JsonParser → JSON.parse（语义差异，档 4 等价替代）**：可证 = 严格 JSON 文本、对象/数组/标量/JSON null/非法文本的分类与上游 JsonElement 分支一致、readString 只认标量、firstNonBlank 只认标量 asString、distinctBy 首次保留；失效 = Gson 对重复键、超长数字精度、宽松语法（注释/无引号键）等非标准输入的宽容边界，以及本 case 未构造的极端类型混合输入。
- **golden 边界**：向量是按上游 Kotlin 语义人工推导的冻结向量（非 kotlinc 编译执行），fidelity 100%（27/27 项、9/9 场景）只证明产品在 9 场景/27 页与这些向量逐字节一致，不证明任意输入与 Android 运行时等价。
- **未覆盖**：HTTP 源导入调用方（HttpTtsRepository / MultiTts 导入链路）接线、数据库落库、真机 ArkTS 运行时。本 case 的目录载荷全部取自内联 fake source 对象（fakeResponses 惯例：无真实网络与数据库）。

## 6. 转写面（重要）

本批只转写 `HttpTtsCatalogParser.kt` 一个文件（163 行）。同目录 `HttpTtsCatalogExporter.ets` 是既有产物、不在本批改动；本批**未转且无 golden 覆盖**：`HttpTtsAudioSynthesizer.kt`、`HttpTtsSynthesisLimiter.kt`、`HttpTtsEmotionMapper.kt`（分别在既有 case http-tts-request / http-tts-synthesis-limiter 或他批覆盖，不属本批）、`SystemTtsFileSynthesizer.kt`（同批另一 case readaloud-system-tts-synth）。导入/同步调用方不在本批范围。

## 7. 复现

命令在仓库根执行（apk2hap 为全局 CLI；本机位于 `$HOME/.local/bin/apk2hap`，未入 PATH 时先导出）。

```bash
node cases/readaloud-http-tts-catalog/src/prepare.mjs
node --experimental-strip-types cases/readaloud-http-tts-catalog/src/scenarios.ts
apk2hap gen-golden --lang js-ts --main cases/readaloud-http-tts-catalog/src/golden-harness.mjs --out out/case/readaloud-http-tts-catalog/golden --json
apk2hap verify-fidelity --golden cases/readaloud-http-tts-catalog/golden.json --actual out/case/readaloud-http-tts-catalog/actual.json --json
apk2hap case --case cases/readaloud-http-tts-catalog --json
node scripts/gate-harmony-slice.mjs --case readaloud-http-tts-catalog --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```
