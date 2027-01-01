# lib-a1-selectitem —— lib 批 A1：SelectItem 纯数据类

来源：任务卡 #712（承接侦察 #693 `.tmp-work/lib-inventory.md` §2.2）；上游 pin
`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；产品基线 `origin/main` `d1d1dc0`（2027-01-02）。
上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 证据边界

- golden 由闭包内上游 Kotlin 真身 1 文件（`lib/dialogs/SelectItem.kt`，13 行）经 kotlinc 编译执行产出
  （9 场景 / 38 项）；闭包无 stub、无 `manual-extractions`、无外部依赖（`manualExtractions: null`）。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`），证明产品 ETS 语义与本案
  harness 边界语义一致，**不等于**与原 Android 实现等价，**也不是** ArkTS 运行时等价。
- JSON 形状场景（`s06`）用被测类真实声明字段的反射遍历 + harness 内联 JSON 序列化断言键名/键序
  （`title` → `value`）；不引入真实 Gson 依赖，Gson 的 Unsafe 反射反序列化不在覆盖范围。
- 上游 `data class` 由编译器生成的 `equals` / `hashCode` / `copy` / `component1` / `component2` 未在源码中显式声明，
  本端沿用 `lib/mobi` 既有口径（`FdstHeader.ets` 头注）只转写源码显式字段与 `toString()`；上述生成成员不在 golden 覆盖内。
- 产品文件当前无 import 调用点（上游调用方 8 文件均未移植/未接线）；按 AGENTS §4.2 登记为「1:1 面待接线死码」，
  不在本卡写域内接线。上游消费方 `ReadAloud.ets#parseSelectItemValue` 的手写 JSON 解析留待接线卡（替换即删除）。

## 范围（上游 1 文件 / 13 行）

| 上游（`lib/dialogs/` 下） | 行 | 档 | 产品落点 | 证据 |
|---|---:|---|---|---|
| `SelectItem.kt` | 13 | A | `lib/dialogs/SelectItem.ets` | golden s01–s09（38 项） |

### 形态映射

| 上游 | 产品 | 说明 |
|---|---|---|
| `data class SelectItem<T>(val title: String, val value: T)` | `export class SelectItem<T>` + `readonly title: string` / `readonly value: T` + 构造参数 `(title, value)` | 字段名/字段序/构造参数序逐字对齐；`readonly` 对应 `val` |
| `override fun toString(): String = title` | `toString(): string { return this.title; }` | 返回 title 本体 |

### 闸门判定

- 3c 外部库闸：0 个外部依赖符号（上游文件只有 `@Suppress("unused")`，无 import）。
- 3d 自研耦合闸：`manualExtractions = 0`（无 stub/边界符号）；不命中。
- ROI v3：body 13 行 < 80 → 门 A/B 均不过（自动转写通道不适用）；属「不过 ROI 的单件小切片，不是自动化样本」。
- golden 可直接本地跑：`gen-golden --lang jvm` exit 0、`stable=true`、`runs=2`。

## 场景表（9 场景 / 38 项）

| 场景 | 项 | 断言 |
|---|---|---|
| `s01_string_value` | 2 | `SelectItem<String>` 字段 `title,value` / toString / 字符串模板 / JSON 形状 |
| `s02_int_value` | 4 | `SelectItem<Int>` 正数 / 0 / 负数；字段 / toString / JSON 形状 |
| `s03_nullable_value` | 3 | `SelectItem<String?>` 的 `value=null` 与空串 |
| `s04_title_edges` | 6 | title 为空串 / 空格 / 两侧空白 / 换行 / 制表 / CRLF |
| `s05_unicode_title` | 5 | title 中文 / emoji 代理对 / NUL / 引号与反斜杠 / 纯 ASCII |
| `s06_json_shape` | 6 | 反射字段序 + JSON 形状：字符串 / 数字 / null / 转义 / 布尔 / 字段名表 |
| `s07_string_conversion` | 4 | `toString()` 与 title 相等 / 直接调用 / 模板 / 拼接前缀 |
| `s08_value_identity` | 5 | `value` 原引用保持：identity=true、list 变更前后长度、title 不变 |
| `s09_instances` | 3 | 两实例同值仍非同一引用；字段互不影响 |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/lib-a1-selectitem --refs refs --json --timeout 180000

# 单步（在仓根执行）
node cases/lib-a1-selectitem/src/prepare.mjs --refs refs
node --experimental-strip-types cases/lib-a1-selectitem/src/scenarios.ts
apk2hap verify-fidelity --golden cases/lib-a1-selectitem/golden.json --actual out/case/lib-a1-selectitem/actual.json --json
node scripts/gate-harmony-slice.mjs --case lib-a1-selectitem --no-cache --json

# 单 stage 重跑（golden 已入库；如需复证 gen-golden 稳定，可另指 --out）
apk2hap gen-golden --lang jvm --src refs/lib-a1-selectitem/closure --main refs/lib-a1-selectitem/closure/Main.kt --out out/case/lib-a1-selectitem/golden-gen --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=38`；`apk2hap case` 三 stage PASS。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/lib-a1-selectitem/golden.json` | `376c04b995dc5ae9543b95a2d372b4c561982165bf43008f31ba5ce281b6a9d3` |
| `cases/lib-a1-selectitem/actual.json` | `895e74619ea5703e2b4a8382aaef0ac31a1059492f3467ec78438004a2b990a5` |
| `cases/lib-a1-selectitem/harness/Main.kt` | `b6d0268f19ac14b33d60504c9cf88049c3a25850edda7302152b60d41a5359b9` |
| `cases/lib-a1-selectitem/src/prepare.mjs` | `8224d09b4222c75d30fd451eeab951f26a1d9cafd2628554e0aef3454a403a04` |
| `cases/lib-a1-selectitem/src/scenarios.ts` | `ada1f4ea3d060f89eeae1c4cf9f07b29964816874c2ebca69591647d24f745fd` |
| `cases/lib-a1-selectitem/case.json` | `836ef2bc6ca8559d71ad8ffd370c5a6bd7e14ad1a713c4d12a5e8c2e98d3ae95` |
| `entry/src/main/ets/lib/dialogs/SelectItem.ets` | `6654e683155a0b8308026add5ea71cfda1617d6ce1284e5ea74afd68438a8382` |

上游闭包 blob 钉：`SelectItem.kt` = `7e70918f00300b23942df02cb1679f50d2676f8c9156b439d27c6beb63e0f653`（由 prepare.mjs 逐文件断言）。

## 转写面（重要）

- 本切片闭包 1 文件 = 被测主体 `SelectItem.kt`，已按同路径落盘 `lib/dialogs/SelectItem.ets`；无未转文件。
- 产品侧接线不在本卡写域：`SelectItem.ets` 目前 0 外部 import（1:1 面待接线死码）；
  `model/audio/ReadAloud.ets` / `help/audio/ReadAloudEngineCatalog.ets` 的手写 SelectItem JSON 形状解析仍保留，
  `lib/dialogs/` 下其余 4 个 Android 对话框构造器属 D 档平台替身域（侦察 #693），不属本卡。

## 未验证风险

1. 产品 `.ets` 未接入导入图，未跑 ArkTS 全量构建/可达性（本卡四门禁不含 build；接线由后续卡负责）。
2. golden 只覆盖源码显式字段与 `toString()`；data class 生成的 `equals` / `hashCode` / `copy` / `component1` / `component2` 未验证。
3. JSON 形状由反射字段序 + harness 序列化断言，非真实 Gson 序列化字节级对拍；真实 Gson 反序列化（无无参构造）不在 38 项内。
