# case: ai-message-parts（S 档切片：AI 消息分片模型）

> **证据边界**：本 case 的 golden 由**真实** kotlinx.serialization-json 1.11.0（上游 `gradle/libs.versions.toml`
> 的 `kotlinxSerializationJson = "1.11.0"`）与 `androidx.annotation` 一起编译、运行**上游原文件**产出：
> 闭包内无 stub、`manualExtractions` 为空、`unresolvedReferences` 为空。这一点比 stub 驱动的切片更强
> ——序列化语义来自真库而不是替身。
> 但它证明的是「TS 转写与**该版本 kotlinx.serialization 在 11 个 harness 场景下的输出**逐字节一致」，
> **不等于**与原 Android 实现在任意输入下等价：代理对/Emoji、重复键、超范围数字、`\u` 之外的非法转义、
> `U+007F` 等边界字符的转义策略、以及非 11 个场景覆盖的字段组合都未验证。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `app/src/main/java/io/legado/app/domain/model/AiMessageParts.kt`（178 行） |
| 闭包 | `minimal`：**1 文件**（include 1 / coupled 0，includeLoc 178 / coupledLoc 0）；3b 无需清理（未收进 `tools/`） |
| 闭包 unresolved | 3 个 **external** 符号：`kotlinx.serialization.json.Json` / `.Serializable` / `.SerialName`（不缩根也全是外部库） |
| 边界 stub | **0 个**（不是 stub 驱动：依赖用真实 jar） |
| 外来依赖 | kotlinx-serialization-json 1.11.0 + core 1.11.0 + androidx.annotation（本机 gradle 缓存）+ 随 kotlinc 分发的 serialization 编译器插件；经 PATH shim 注入（`prepare.mjs` 生成到 `out/case/ai-message-parts/bin`） |
| 场景 | 11 个（空消息 / 纯文本 / 多 part 顺序 / 6 种 part 类型边界 / 重复 part / 5000 字超长 / null 与空串 / 往返幂等 + 旧格式迁移 + 异常输入 / 审批态分类 / 审批态序列化 / 转义与非 ASCII） |
| 转写产物 | `src/aiMessageParts.ts`（840 行）+ `src/replay.ts`（389 行） |
| 期望数字 | fidelity **100%（11/11 项、11/11 场景）**；adapt 残留 **0**；case.ts `pass=true counts={pass:5,warn:0,fail:0,skip:0}` |

## 复现

```bash
# 全链：conventions + prepare/golden/replay/fidelity/adapt + adapt 复跑
node harmony/scripts/gate-harmony-slice.mjs --case ai-message-parts --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json

# 只跑本 case 的 stage 清单（工具为全局 CLI，仓内无副本；--case 直接给 case 目录）
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
"$APK2HAP_BIN" case --case "/mnt/d/Project/legado-with-MD3/harmony/cases/ai-message-parts" --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json --timeout 600000
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

闭包自举由 `prepare` 阶段负责：在**全新空 refs 目录**下它会就地跑
`extract-closure --root <repo>/app --entry src/main/java/io/legado/app/domain/model/AiMessageParts.kt`，
抽取失败即 exit 2（fail-closed，不拿半成品闭包产 golden）。

## ROI 实测（decision-rules §3，工具=transcribe-pack summary）

| 项 | 值 | 来源 |
|---|---|---|
| closureFiles | **1**（include 1 + coupled 0） | extract-closure `totals.files` |
| autoLines | **1** | transcribe-pack `summary.autoLines`（agentLines 169、auto 1 / agent 8 槽、blockedFiles 0） |
| harnessLines | **328** | `harness/Main.kt` 实测行数（pack 按 basename 排除 Main.kt） |
| stubCount | **0** | 无 stub，依赖走真实 jar |
| manualPointCount | **9** | transcribe-pack `summary.manualPoints` |
| setupCost | 328 + 20×0 + 15×9 = **463** | 公式 harnessLines + 20×stub + 15×manualPoint |
| 门 A（自动转写） | **不过**：autoLines 1 < 40；coverage 1/178 = 0.6% < 30% | 不承诺自动转写 |
| 门 B（证据投资） | **过**：body 178 ≥ 80；evidenceCost/body = 328/178 = 1.84 ≤ 2.0；stubFiles 0 ≤ 2×includeFiles | 人工/语义转写 + golden 取证通道成立 |

- 门 A 不过的直接原因：本文件 178 行里只有 1 行命中 Android 等价映射（`androidx.annotation.Keep`，
  还是 `manual-only`），其余全是纯 Kotlin 领域模型 + kotlinx.serialization —— 该系数组合（30%/40/20/15）
  对「零 Android API 的纯逻辑文件」系统性判死，属已知未校准区间（`facts/roi-calibration.md` 的反例族）。
- 本切片的做法按门 B 走：不承诺自动转写，用 golden 逐分支取证。

## 映射清单（transcribe-pack androidApis 1 条）

| 平台符号 | 用途 | 映射 | 类别 |
|---|---|---|---|
| `androidx.annotation.Keep` | 8 处类/枚举保留标记 | 无对应（`kind=none`）：纯编译期保活标记，ArkTS 侧无 ProGuard 语义，import 可直接删 | **manual-only** |

kotlinx.serialization 的 8 个符号（`Json` / `JsonBuilder.ignoreUnknownKeys` / `.explicitNulls` /
`.encodeDefaults` / `.classDiscriminator` / `encodeToString` / `decodeFromString` / `@Serializable`+`@SerialName`）
在 arkts-query 里 n=0（无 ArkTS 等价 API），因此全部按「手写编解码对齐真库输出」处理，不做映射替换。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `golden.json` | `d880ac23d37b88167a46c01f8d2cf3ad82a05bbc066b1f00ebb375ab6424b31a` |
| `actual.json` | `a41804c787d6a8ed946a023e3fb33121b66db433c91bacc67210e9bcd2d9d5b8` |
| `harness/Main.kt` | `015d3643ac333a126e46e5a7ba75445701ab9ff3b7348a9b6fe52c53652612b3` |
| `src/aiMessageParts.ts` | `867ab34d5fa468c14a16daae8fdbc3883bff49370f80d3f9ecabe1371064e8d2` |
| `src/replay.ts` | `005c0a7b36b183d9cdb7dff7f8f3dce66f06a79ff616340d0f276d91b2e2b6c7` |
| `prepare.mjs` | `bb8a3a61163566ee391f581ab9f87804959e9d3cddd411f4ba6b1b3672120a34` |
| `gen-golden.sh` | `b7068d77fe030e5909a70cce44980c1f9e2b601bed605d04411c15979c34b57e` |
| `case.json` | `b86cc2f7ee4b895582f05684b4f845499fcc3775283611d8b0464a558185c530` |

复验 golden 是否失效：把 `gen-golden` 重跑到临时 `--out`（不覆盖现有 golden），与本表 sha256 比对。

## 语义要点（TS 侧必须与真库一致）

1. **判别字段在最前**：`{"type":...}` 由 `classDiscriminator="type"` 产生，且**排在对象第一个键**；
   6 个子类型的 `@SerialName` 是 `text` / `reasoning` / `tool` / `book_result` / `tool_call` / `tool_result`。
2. **encodeDefaults=true**：`output=""`、`approvalState="auto"`、`rawType="tool_call"` 即使等于默认值也照写。
3. **explicitNulls=false**：`metadata` 与 `BookResult` 的 5 个可空字段为 null 时**整个键省略**；
   空串 `""` 是值，会写成 `"metadata":""`（s07：null 与空串在 JSON 里形状不同）。
4. **ignoreUnknownKeys=true**：多出来的键被丢弃且不报错（s08 `zzz:1` 归一化后消失）。
5. **decode 的吞异常语义**：`isBlank()` 直接返回空列表；解析/形状错误（非法 JSON、顶层是对象、
   缺必填字段、`text:null`、未知 `type`）一律 `runCatching` → 空列表，**不抛给调用方**。
6. **migrateLegacy**：`tool_call` → `Tool(toolCallId=id, toolName=name, input=arguments, output="", approvalState 保留, rawType 保留, metadata=null)`；
   `tool_result` → `Tool(toolCallId=callId, input="", output=content, approvalState=AUTO, rawType="tool_call")`；
   注意 `tool_result` 的 `rawType` 回落到默认 `tool_call`（s08 的 `legacy.pair.normalized` 是这条的证据）。
7. **textContent / reasoningContent**：只取同类 part、`"\n\n"` 连接、再 `trim()`；`reasoningContent`
   再过一次 `takeIf { isNotBlank() }` 才可能返回 null。
8. **trim/isBlank 用 Kotlin 的空白集**（`Char.isWhitespace || isSpaceChar`），不是 JS 的 `\s`：
   `U+00A0`（NBSP）与 `U+202F` 在 Kotlin 里算空白，两侧结果必须一致。
9. **pending/executable**：先按 `output.isBlank()` 过滤，再比 `approvalState`；
   `PENDING` → pending；`APPROVED/DENIED/ANSWERED`（`canResumeExecution()` 为真）→ executable；
   `AUTO` 既不是 pending 也不是 executable（s09 全 5 态 × 4 条判据）。
10. **转义**：`"` / `\` / `\b` / `\f` / `\n` / `\r` / `\t` 走短转义，其余 `U+0020` 以下写 `\u00XX`；
    非 ASCII 原样输出（s11 的 124 字节是这条的逐字节证据）。

## 转写面（重要）

- **已转**：`AiMessageParts.kt` 全部 178 行的语义 —— 6 个 part 类型、`AiToolApprovalState`、
  `AiMessagePartJson`（encode/decode/migrateLegacy）、4 个扩展函数（textContent / reasoningContent /
  toolParts / pendingToolCalls / executableToolCalls）以及 data class 的结构化相等。
- **未转（且不计入完成度）**：
  1. `androidx.annotation.Keep` 的 8 处注解 —— 编译期保活标记，ArkTS 无对应语义，直接不写；
  2. **kotlinx.serialization 库本体**（编译器插件生成的序列化器、反射式多态派发）—— 不移植，
     改为手写 JSON 编解码；对齐点只到本 README「语义要点」与 11 个场景为止；
  3. 上游 `@Deprecated` 的 `ToolCall` / `ToolResult` 的**构造侧**用途 —— 本文件内它们只被
     `migrateLegacy` 消费，没有别的调用点；转写保留类定义仅为旧数据反序列化。
- **命名偏差（登记备查）**：ArkTS 无嵌套类/命名空间，`AiMessagePart.Text` 等子类型拍平成
  `AiMessagePartText` 等；`object AiMessagePartJson` 用 `class` + `static` 方法；
  `canResumeExecution()` 从枚举成员方法改为模块函数 `canResumeExecution(state)`；
  data class 的 `equals/hashCode` 改为 `partsEqual/partHashCode` 函数（ArkTS 无结构化相等）。

## 未验证风险

- golden 只覆盖 11 个场景的形状；代理对（Emoji，`U+1F600` 这类需要 `\uD83D\uDE00` 的字符）、
  重复键、`\u` 之外非法转义、`U+007F` 的转义策略、以及 `Number`/`Boolean` 出现在字符串字段上的
  报错细节都未逐一取证；手写解析器与真库在这些边界上的分歧属**已知未证伪区**。
- 依赖真实 jar 意味着本 case 可复现性绑定本机环境：`/usr/share/kotlin/lib/kotlinx-serialization-compiler-plugin.jar`
  必须存在，且 gradle 缓存里必须有 1.11.0 的 core/json（`prepare.mjs` 缺任一即 exit 2，不会静默降级）。
  换了 kotlinc 版本或 serialization 版本，golden 需重产并重比对 sha256。
- adapt 残留 0 只表示「adapt-arkts 没有可自动改写的规则命中」，不代表 ArkTS 运行时已验；本 case 没有
  可达性探针（reachability-probe）证据，因为没有产品侧接入点（`harmony/entry` 未接入本切片）。
