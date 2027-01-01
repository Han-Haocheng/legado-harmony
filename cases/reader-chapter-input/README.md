# reader-chapter-input —— model 批 M-4：章节输入模型（1 文件）

来源：任务卡 #651（承接 #632 侦察 §2.5 / §4 M-4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。
本案为 M-4 新建切片（原无同名 case）；上游 `model/reader/ReaderChapterInput.kt`(51 行) 此前无任何 golden/产品落盘。

## 证据边界

- golden 由 pin commit 的 `model/reader/ReaderChapterInput.kt`(51 行) 真身经 kotlinc 编译执行产出。
- 边界替身 6 个文件（`manual-extractions.json` 内联注入，闭包目录保持干净）：`Book`、`BookChapter`、
  `BookSource`+`ContentRule`、`ReaderChapterSource`、`BookContent`、`help.book.isLocal` 扩展属性。
- 重放跑的是产品 `ReaderChapterInput.ets`（副本转 `.ts`），其中 `isLocal` 以 `__replay__/BookExtensions.ts` 替身承接；
  证明的是产品实现与本案替身语义一致，**不等于**真实实体（Room `Book` 515 行、`BookSource` 规则解析）行为。
- `BookContent` 字段类型按本端既有 canonical `help/book/ContentProcessor.ets#BookContent` 接口签字，
  其字段名/字段集与上游 `help/book/BookContent.kt` 不完全相同（见下节差异登记）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `model/reader/ReaderChapterInput.kt`（51 行，单文件） |
| 闭包 | `minimal`：1 文件，从 pin commit 的 git blob 就位到 `${refs}/reader-chapter-input/closure` |
| 边界 stub | 6 个（`stubs/*.kt` 为文档镜像；真源为 `manual-extractions.json` 内联 content） |
| 场景 | **3 个场景 / 11 项** |
| 转写产物 | `entry/src/main/ets/model/reader/ReaderChapterInput.ets`(86 行) |
| 期望数字 | fidelity **100%（11/11 项、3/3 场景）**；case 三 stage PASS |

## 上游 → 产品对照（1 文件 / 51 行）

| 上游声明 | 产品落点 | 形态映射 |
|---|---|---|
| `data class ReaderChapterInput`（12 字段） | `ReaderChapterInput` readonly 字段类 | 字段名/顺序/默认值逐字对齐；`castRenderHash = 0`；Long→number |
| `val ReaderChapterInput.isPayable` 扩展属性 | 导出函数 `isPayable(input)` | 判定顺序：非本地 → 书源非空 → payAction 非 null 非空白 → isVip → !isPay |
| `data class ReaderChapterInputWindow`（4 字段） | `ReaderChapterInputWindow`（4 字段默认 null） | 构造参数顺序与默认值对齐 |

### 依赖口径差异登记（第三档：派单口径差异 / 依赖未落）

| 依赖 | 上游 | 本端 | 说明 |
|---|---|---|---|
| `BookContent` | `help/book/BookContent.kt` data class（`textList` / `effectiveContentProcesses` / `presentation`） | `help/book/ContentProcessor.ets#BookContent` 接口（`contents` / `effectiveReplaceRules`） | `help/book/BookContent.kt` 尚未单独移植；本文件只持有该类型引用，不改既有接口。待 BookContent.kt 收口时统一（`contents` vs `textList` 须一并裁） |
| `book.isLocal` | `help/book/BookExtensions.kt` 扩展属性 | `help/book/BookExtensions.ets#isLocal(book)` | 本端 canonical 函数式写法；`Book.isLocal(book)` 同源 |

## 场景表（3 场景 / 11 项）

| 场景 | 项 | 断言 |
|---|---|---|
| `s1_fields` | 2 | 12 字段投影与 `castRenderHash` 默认 0；显式 `castRenderHash=7`、`pageEstimateGeneration=900` 生效 |
| `s2_is_payable` | 7 | 七种判定：全可付=true、本地书=false、无书源=false、payAction=null=false、payAction 空白=false、非 VIP=false、已购买=false |
| `s3_window` | 2 | 默认窗口四字段均 null；显式窗口四个输入按位置保存 |

## 复现

```bash
apk2hap case --case cases/reader-chapter-input --refs .tmp-work/refs --json
node cases/reader-chapter-input/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/reader-chapter-input/closure --main .tmp-work/refs/reader-chapter-input/closure/Main.kt --manual-extractions cases/reader-chapter-input/manual-extractions.json --out out/case/reader-chapter-input/golden --json
node --experimental-strip-types cases/reader-chapter-input/src/scenarios.ts
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `golden.json` | `379f16e7c272fd930e3c3ef818ebafaa40061c71ed01f15c681cb9558ce81116` |
| `harness/Main.kt` | `1a523988b98e4679ce120301d0390fd6e717aead6af454e136e1c29193498de6` |
| `manual-extractions.json` | `173a2e57f9d46777ae9f2f22dc9f589ccb6d6445f33606b47f2f34da48194014` |
| `src/prepare.mjs` | `e73a7371a7c85c3fe0f3c6e13dfb26e42b656302d9de47de65c64513f48638f6` |
| `src/scenarios.ts` | `04f66bff70baa3166fe5c7fa2cad9f6ff1617c76b8d83d79f2fc5155ab2bf5c1` |
| `case.json` | `96cc8b196a4e1fa9fa755e38917fcaebbc1f9e40a64e51ebedb54d2e81b60578` |
| 产品 `ReaderChapterInput.ets` | `83655ad625fe89af05b8c6f843e3d7de23c08ce85c1983eca75a34a69a9ce5b6` |

## 未验证风险

1. 真实 `Book` / `BookSource` / `ReaderChapterSource` 未参与重放（仅字段投影）；`isPayable` 的 payAction 空白判定只按 `trim()` 覆盖。
2. `BookContent` 类型口径差异见上节；若上游 `BookContent.kt` 落地后字段更名，本文件需同步跟随。
3. `ReaderChapterInput` 暂无产品调用方（`ReadBook.kt` 属 M-6 待裁），可达性由 Lead 全量构建复核。
