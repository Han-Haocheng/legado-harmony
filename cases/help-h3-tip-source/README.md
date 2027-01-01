# help-h3-tip-source（逻辑层 1:1 · help 其它域批 H3：CustomTipPlaceholder + SourceConfig）

来源（help-h3-tip-source）：任务卡 #728（侦察 #698 / `.tmp-work/help-inventory.md` §3/§4 批 H3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品分支 `feat/issue-728-help-h3`（help-h3-tip-source）。上游路径前缀 `app/src/main/java/io/legado/app/help/config/`，产品路径前缀 `entry/src/main/ets/help/config/`。

## 被测面（2 目标文件）

| 上游文件 | 行 | 产品 .ets | 函数与行为 |
|---|---:|---|---|
| `CustomTipPlaceholder.kt` | 70 | `help/config/CustomTipPlaceholder.ets` | 12 个页眉/页脚占位符（token/key/labelRes）+ `extractPlaceholders`（`{` 到其后第一个 `}` 的非空串，未闭合忽略）+ `isValid`（全部命中 validKeys） |
| `SourceConfig.kt` | 44 | `help/config/SourceConfig.ets` | `setBookScore` 差量更新源分并写书分、`getBookScore`/`getSourceScore`、`removeSource` 按 origin 前缀删除 |

## 判据读数（本分支实测）

| 项 | 读数 |
|---|---|
| 闭包 | 2 个上游 pin 文件（CustomTipPlaceholder / SourceConfig），0 个 stub 在闭包内 |
| golden | `gen-golden` exit 0、`stable=true`、`runs=2`；9 场景 / 56 项 |
| golden sha256 | `764f7ddcba55b6bf7a7a311af49448e33062a90cf709985ef32d7eaefdf4701f` |
| fidelity | `verdict=PASS`、`fidelityPct=100`（56/56 项、9/9 场景）、`missingScenarios=0`、`totalItems=56` |
| case | prepare / replay / fidelity 三 stage PASS |
| 产品依赖钉 | `prepare.mjs` 2 条（CustomTipPlaceholder / SourceConfig） |

## 场景表（9 场景 / 56 项）

| 场景 | 项 | 断言 |
|---|---:|---|
| s1_tokens_keys_labels | 12 | 12 个占位符 token|key|label 声明顺序 |
| s2_extract_basic | 3 | 多占位符提取、空模板、纯文本 |
| s3_extract_edges | 7 | 嵌套 `A{B{C}}D`、未闭合、空花括号、相邻、重复、`}{A}` |
| s4_is_valid | 9 | 空/纯文本/单/多/未知/混合/未闭合/小写/带空格 key |
| s5_score_flow | 6 | 首次 5 分、改 3 分差量、第二本书累加源分 |
| s6_zero_negative | 6 | 0 分、负分差量、负→正差量 |
| s7_missing | 2 | 缺失书分/源分返回 0 |
| s8_remove_prefix | 6 | removeSource(o3) 同时清 o3 与 o30，o4 保留 |
| s9_empty_origin | 5 | 空 origin 只清 SourceConfig 命名空间，其它键保留 |

## 平台替身与证据边界（help-h3-tip-source · 平台替身档 4，登记见 `docs/known-deviations.md`「help 批 H3 四档登记」）

- `CustomTipPlaceholder.ets`：Kotlin enum class 带属性 → ArkTS 类 + 静态常量实例 + 只读字段；`@StringRes labelRes: Int` → `Resource`（`$r('app.string.placeholder_*')`，产品 string.json 已有 12 条）；`values()` → 静态 `values()`。**可证范围**：s1–s4（token/key/label 名、提取、校验）；**失效范围**：真实资源打包与多语言解析（labelRes 按资源 id 语义，不验证运行时 Resource 解析）。
- `SourceConfig.ets`：`appCtx.getSharedPreferences("SourceConfig")` → 全仓统一 AppConfigStore，键统一加 `SourceConfig:` 前缀以复现独立 SP 文件隔离（removeSource 只删该前缀下 origin 前缀键，不会清空其它设置）；`edit {}` → putInt/remove。**可证范围**：s5–s9（差量/前后缀/空 origin 隔离）；**失效范围**：按上游裸键名读写 SourceConfig SP 的备份/迁移路径不存在（产品备份未覆盖该 SP）。
- **golden 边界**：golden 由 pin `2e2c63c3` 的 2 个上游 Kotlin 文件经 kotlinc 编译执行；边界 stub 只在 `manual-extractions.json`（@StringRes / Context + SharedPreferences 内存实现 + androidx edit / appCtx / R.string.placeholder_*）。**golden 基于 stub，不等于真实 Android 运行时等价。**
- **replay 边界**：replay 跑产品 `.ets` 复制出的 `.ts`（AppConfigStore / ConfigPrefs 为内存同形边界替身），证明的是**本矩阵逐项同值**，**不是 ArkTS 运行时等价**。

## 转写面

2/2 目标文件全部转写，无未转文件。

## 复现

```bash
node cases/help-h3-tip-source/src/prepare.mjs --refs refs
node --experimental-strip-types cases/help-h3-tip-source/src/scenarios.ts
apk2hap verify-fidelity --golden cases/help-h3-tip-source/golden.json --actual out/case/help-h3-tip-source/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/CustomTipPlaceholder.ets` | `866c3d20c9482ac0cb621d3a59b0ec139068686dfcd90c6f6e8246556210cc8e` |
| `entry/src/main/ets/help/config/SourceConfig.ets` | `419a1f51bcd73fd4805cbdaf100eb7b9b65d92d08ea1de7a8bc5db758b033342` |
| `cases/help-h3-tip-source/golden.json` | `764f7ddcba55b6bf7a7a311af49448e33062a90cf709985ef32d7eaefdf4701f` |
| `cases/help-h3-tip-source/actual.json` | `bfe6a32a95ef7cdcb80df48a9322a63d0a783d8030f1e3044b82d67f77e4b661` |
| `cases/help-h3-tip-source/harness/Main.kt` | `892d0c06a11aca8357ed98b2373f741beb31f95927df95efc248de88a5ed0329` |
| `cases/help-h3-tip-source/src/scenarios.ts` | `7e8431dc1522390b6d023fc0b5b036f2d4772396365c1f1b06e916e9f39ecd82` |
| `cases/help-h3-tip-source/src/prepare.mjs` | `28a63c5d755b6369aab9ce074b832477e32db71e9eea148b640f447cd49d5c27` |