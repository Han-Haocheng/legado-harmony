# cn-compare-golden（1:1 逻辑面 · cnCompare 中文序 golden 等价证据）

对应 issue #544（backend-gap-audit C/D⑦）：cnCompare 中文排序比较补 golden。

## 被测物与产品对应

- **golden 侧（上游真身）**：`app/src/main/java/io/legado/app/utils/StringExtensions.kt` 的
  `fun String.cnCompare(other: String)`（:97-104，pin 2e2c63c3）。golden 由 **JVM 执行该文件在 pin 的真实字节**产出，
  不是替身执行。
- **actual 侧（产品登记实现）**：本仓产品端把 cnCompare 登记为 C 类偏差（Intl.Collator('zh-Hans-CN') 本地近似，
  见 `entry/src/main/ets/data/repository/BookshelfRepositoryImpl.ets` 文件头）。本 case 的 replay 用**同一表达式**
  `new Intl.Collator("zh-Hans-CN")` 重放 37 场景，为该登记补等价证据；产品树零改动。

## 期望数字（2026-12-26 实测 @ 本仓 e9dbabb + 上游 pin 2e2c63c3）

| 项 | 数字 |
|---|---|
| 场景 / 项 | 37 场景 / 37 项（每场景 1 行） |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=5f0c8693d61725a9b910a967eaff611ccdfe44625a9c004f3fee578e3e9fb8a8` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`、`sameItems=37/37`、`missingScenarios=0`、`totalItems=37` |

## 复现

cwd=仓根；上游工作副本须在 pin 上，或 `APK2HAP_UPSTREAM_ROOT` 指向 pin 副本：

```bash
apk2hap case --case cases/cn-compare-golden --refs refs --json
```

## 场景矩阵（37，单源 cases/cn-compare-golden/gen.scenarios.mjs）

按 issue #544 四类边界设计，全部走同一 `cnCompare` 路径：

| 类 | 场景 | 断言 |
|---|---|---|
| 多音字（读音不变式） | s04 长安/长期、s05 音乐/快乐、s06 行长/银行、s33 成都/重庆、s39 成都/全都、s40 什么/什锦、s41 处理/到处 | 任一候选读音下比较号相同，双引擎同号 |
| 全半角 | s07 Ａ/A、s08 ａ/a、s09 １/1、s10 ＠/@、s38 ：/: | 全角 > 对应半角（zh tailoring） |
| 繁简 | s12–s19（傳國麵復於醜後裡 vs 简体） | 同音简繁同序 |
| 拼音核/声调/混排/其它 | s01/s02 空、s11 数字vs汉字、s23–s25 妈麻马骂、s27 间隔号、s28 书名号、s29 大小写、s30/s31 章节号、s32/s35–s37 城市与姓氏、L2 姓氏排序、L3 声调序排序 | 排序键与序逐项 |

## 证据边界（替身可证范围 / 失效范围；manual-extractions 7 个 stub）

闭包（extract-closure minimal，4 文件）未解析面全 external，按包落替身：

| 替身 | 可证范围 | 失效范围 |
|---|---|---|
| `android.icu.text.Collator` → `java.text.Collator(Locale.CHINA)`（RuleBasedCollator，JVM CLDR zh 拼音序） | zh 拼音主序（与 android.icu zh 同源）；矩阵 37 场景双引擎同号已实证 | ICU 版本相关 tailoring 细节；引擎分歧样本（见下节） |
| `android.icu.util.ULocale` | 常量 SIMPLIFIED_CHINESE 传递 | 无（纯载体） |
| `android.os.Build`（SDK_INT 固定 24 ≥ N） | 使上游走 android.icu 分支（Android API ≥ 24 生产常态） | API < 24 的 java.text 分支（现代设备不可达） |
| `android.annotation.SuppressLint` / `android.net.Uri.fromFile` / `android.text.Editable` / `androidx.core.net.toUri` | 仅承载可编译面，成员体不被 cnCompare 调用 | 无（未调用） |

## 双引擎对拍记录（实测，2026-12-26；替身引擎 java.text.Collator(CHINA) vs 产品引擎 Intl.Collator('zh-Hans-CN')）

以下样本实测**不同号**，属 C 类偏差失效范围，**不入矩阵**（ golden 与 actual 各按自家引擎产号，等价声明只覆盖
矩阵内 37 场景的同号实证）：

- `重庆/重量`：替身 +1（chai<zhong 主导）vs 产品 −1（chóng-qìng 拼音核主导）——多音字重音取向不同。
- 拉丁与汉字先后：`AI书屋/爱看`、`C语言/程序`、`Zoo/动物园`：替身 −1（拉丁在前）vs 产品 +1（汉字在前）。
- 空格权重：`"a b"/"ab"`：替身 +1 vs 产品 −1。
- 列表级：城市表（重庆落位）与书架混合表（拉丁块位置）整表顺序不同。

矩阵内样本（拼音核、声调序、繁简、全半角、章节号）双引擎实测全部同号，故 fidelity=100%。

## 两口径声明

本 case 证明的是「**同源判定**」：37 场景上 golden（上游真身执行）与 actual（产品登记 Collator 表达式）
判定一致。**不是**「两引擎逐字节相等」——引擎分歧样本已实测并在上节列明；整面等价仍以
`docs/known-deviations.md` 的 C 类偏差登记为准，本 case 是它的量化证据。

## 输出形状

每场景一行 `{"text": "cmp|[左]vs[右]|±1/0"}` 或 `{"text": "sorted|a>b>c"}`；行文本经 esc 转
`\\uXXXX`（纯 ASCII，与 JVM 默认编码/locale 无关，实测本沙箱 LANG 缺失时裸中文会被 JVM 打成 `?`），
harness render 侧按 JSON 契约转义、replay 侧经 JSON.stringify 解码后等值。
