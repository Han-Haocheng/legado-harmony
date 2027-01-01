# case: mobi-b34 —— lib/mobi 批 B3+B4（INDX/索引实体 + 分节/目录实体）

> **证据边界（先读这条）**：golden 由闭包内上游 Kotlin 真身（13 文件）经 kotlinc 编译执行产出；
> 唯一内联边界替身是 `android.util.SparseArray`（TreeMap 升序 key，只满足编译期类型与 s06/s07 契约行）；
> replay 执行的是由产品 `.ets` 转出的 `.ts`（Node strip-types），只证明 ETS 语义，
> **不等于原 Android 运行时等价**，也不代表 ArkTS 编译器/真机运行时等价。

来源：卡 #604（#590 侦察报告 `.tmp-work/mobi-inventory.md` 的 B3+B4 切片）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（HapeLee/legado-with-MD3）。

## 闭包与产品对照

| 项 | 值 |
|---|---|
| 闭包 | 13 文件 / 114 行（B3 62 + B4 52），显式清单由 prepare.mjs 就位到 `${refs}/mobi-b34/closure` |
| 产品 | `entry/src/main/ets/lib/mobi/entities/` 新增 13 个 `.ets`（纯数据类） |
| harness | `cases/mobi-b34/harness/Main.kt`（Kotlin；13 场景 / 63 项） |
| 重放 | `cases/mobi-b34/src/replay.ts`，动态 import `.tmp/tree` 里转出的产品真身 |

| 上游（`app/src/main/java/io/legado/app/lib/mobi/`） | 行数 | 产品（`entry/src/main/ets/lib/mobi/`） | 说明 |
|---|---|---|---|
| `entities/IndxHeader.kt` | 16 | `entities/IndxHeader.ets` | 12 字段（magic + 11 个 Int） |
| `entities/TagxHeader.kt` | 7 | `entities/TagxHeader.ets` | 3 字段 |
| `entities/TagxTag.kt` | 8 | `entities/TagxTag.ets` | 4 字段 |
| `entities/Ptagx.kt` | 8 | `entities/Ptagx.ets` | `valueCount`/`valueBytes` 必填可空（上游无默认值） |
| `entities/IndexTag.kt` | 6 | `entities/IndexTag.ets` | `List<Int>` → `Array<number>` |
| `entities/IndexEntry.kt` | 9 | `entities/IndexEntry.ets` | `SparseArray<IndexTag>` → `Map<number, IndexTag>`（B 档替身） |
| `entities/IndexData.kt` | 8 | `entities/IndexData.ets` | `SparseArray<String>` → `Map<number, string>`（B 档替身） |
| `entities/Skeleton.kt` | 9 | `entities/Skeleton.ets` | 5 字段 |
| `entities/Fragment.kt` | 9 | `entities/Fragment.ets` | 5 字段 |
| `entities/KF8Pos.kt` | 6 | `entities/KF8Pos.ets` | 2 字段 |
| `entities/KF8Resource.kt` | 7 | `entities/KF8Resource.ets` | 3 字段 |
| `entities/NCX.kt` | 14 | `entities/NCX.ets` | 10 字段；`var children` 可写、默认 null；其余可空字段无默认值 |
| `entities/TOC.kt` | 7 | `entities/TOC.ets` | `subitems` 默认 null |

## 替身四档登记（可证 / 失效范围）

| # | 替身（位置） | 档 | 可证范围 | 失效范围 |
|---|---|---|---|---|
| 1 | golden 闭包内联 stub `android.util.SparseArray`（`manual-extractions.json` → `stubs/android/util/SparseArray.java`，TreeMap 升序） | B 平台替身（证据侧） | `put/get/size/keyAt/valueAt`、同 key 覆盖、缺失键 null、按 key 升序迭代（s06/s07 共 24 行） | 真实 Android SparseArray 实现未执行（删除压缩/容量/GC 行为、`append` 等未覆盖）；stub 语义只按 Android 文档口径本地复现 |
| 2 | 产品 `IndexEntry.tagMap: Map<number, IndexTag>`、`IndexData.cncx: Map<number, string>`（替代 `SparseArray`） | B 平台替身（产品侧） | 数字 key 的 set/get、覆盖写、缺失键 undefined、`size`、升序 key 列表（s06/s07 与 golden 同值） | 依赖 SparseArray 内部数组布局或 GC 的行为不保证；ArkTS 无 Android SparseArray 对象与 finalizer；真实 Android 运行时未对拍 |
| 3 | Kotlin `List<T>` → ArkTS `Array<T>`（`IndexTag.tagValues`、`IndexEntry.tags`、`IndexData.table`、`NCX.pos`、`NCX.children`、`TOC.subitems`） | A 语言库重写 | 读写与遍历结果一致（s05/s06/s07/s12/s13） | 上游 List 的只读视图语义（ArkTS Array 可变）不在契约内；未实现 `copy`/`componentN` |
| 4 | 默认值 `NCX.children = null`、`TOC.subitems = null` 用构造参数默认值复现；`NCX.children` 由 Kotlin `var` 映射为可写字段 | A 语言重写 | 省略末参得 null（s12 default、s13 a/c）；构造后改写 children 读回（s12 mutate-before/after/null） | data class 自动生成的 `equals/hashCode/toString/copy` 未转 |
| 5 | Kotlin `data class` 生成成员（equals/hashCode/toString/copy/componentN）未转 | 证据缺口（非替身） | 本域 34 文件内只作字段容器，无结构相等/拷贝消费者（13 场景覆盖字段构造与读取） | 若 B5/B6 出现结构相等、copy 或 componentN 用法，需另补实现与 golden |

## 场景清单（13 场景 / 63 项）

| 场景 | 项数 | 覆盖内容 |
|---|---|---|
| `s01_indx_header` | 3 | IndxHeader 12 字段构造/读出；负值与 int 极值、空 magic |
| `s02_tagx_header` | 2 | TagxHeader 3 字段（空串、负数、65535） |
| `s03_tagx_tag` | 3 | TagxTag 4 字段（255、65535、bitmask/controlByte 极值） |
| `s04_ptagx` | 5 | Ptagx：valueCount/valueBytes 的 null 组合（双非空、count null、bytes null、双 null）与负值 |
| `s05_index_tag` | 4 | IndexTag：tagId + tagValues（非空/空/含负数与 int 极值/单值） |
| `s06_index_entry_sparse_contract` | 12 | IndexEntry：label/tags 读出；tagMap 的 put/get/size/缺失键 null/覆盖写/升序 key（含负 key、65536） |
| `s07_index_data_sparse_contract` | 12 | IndexData：table 遍历；cncx 的 put/get/size/缺失键 null/覆盖写/升序 key（-1、65535、65536、131077，含中文值） |
| `s08_skeleton` | 3 | Skeleton 5 字段；空串、引号转义、int 极值 |
| `s09_fragment` | 2 | Fragment 5 字段（selector 含 # 与空串） |
| `s10_kf8_pos` | 2 | KF8Pos 2 字段（0 与 int 极值） |
| `s11_kf8_resource` | 3 | KF8Resource 3 字段（空串、负 id、长 type） |
| `s12_ncx` | 7 | NCX 10 字段：默认 children=null、嵌套 children、全 null 可空项、int 极值、children 可变（before/after/null） |
| `s13_toc` | 5 | TOC label/href/subitems：默认 null、嵌套 subitems（含空列表）、显式 null、引号与 & 转义 |

## 九阶段读数

| 阶段 | 读数 |
|---|---|
| 1 耦合分析 | 复用 #590 侦读取数：13 文件中仅 IndexEntry/IndexData 命中 `android.util.SparseArray` 1 个平台符号，其余为纯 Kotlin 数据类 |
| 2 环境预检 | `apk2hap-cli 0.2.1`（build `a6161aa012bb`）、`kotlinc-jvm 2.4.21`（JRE 27.0.1.1） |
| 3 最小闭包 | prepare 实测 `files=13 / totalLines=114 / stubsInClosure=false`（显式清单，不跑 extract-closure） |
| 4 边界 stub | `manual-extractions.json`：1 个 inline stub（`android/util/SparseArray`），0 replacements |
| 5 harness | 13 场景 / 63 项；输入为字面量与列表常量，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、runs=2、stable=true；sha256 `517e224b420f6fb353a9aa042dca02cbf6de218fb9b590a18404996b274feeef` |
| 7 转写 | 产品 13 个 `.ets`（13 文件 1:1）；未新增语言库替身文件 |
| 8 重放 | 13 场景 JSON 数组（`actual.json` 落 out/，不入库） |
| 9 保真 | verdict=PASS、fidelityPct=100（63/63 项、13/13 场景）、missingScenarios=0、totalItems=63 |

## 转写面（重要）

- B3 7 文件 + B4 6 文件全部转写，无闭包子集裁剪；未转文件 0。
- 产品侧未新增语言库替身文件（`Map`/`Array` 为 ArkTS 内建）；`SparseArray` 真实实现未转（B 档替身，见登记 #1/#2）。
- 未覆盖：真实 Android `SparseArray` 行为、JVM/data class 生成成员（equals/hashCode/toString/copy/componentN）。

## 与本端实现的关系（写域与后续接线）

- 本批只落 `lib/mobi/entities/` 13 个纯数据类；`MobiBook`/`KF8Book` 等在 B5/B6，尚未 import 本批文件，按 AGENTS §4.2 属待接线（死码登记），本批不跑 hvigor/reach（批次验证口径）。
- 现有导入闸口 `ImportService` 的 MOBI 显式拒绝（#345）未改；解除拒绝与产品接线另卡。
- 四档替身见上节表格；`docs/known-deviations.md` 归 Lead 统一并册，不属本批写域。

## 复现

```bash
mkdir -p .tmp-work/refs
node cases/mobi-b34/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/mobi-b34/closure --main .tmp-work/refs/mobi-b34/closure/Main.kt --manual-extractions cases/mobi-b34/manual-extractions.json --out out/case/mobi-b34/golden --json
node --experimental-strip-types cases/mobi-b34/src/replay.ts > out/case/mobi-b34/actual.json
apk2hap verify-fidelity --golden cases/mobi-b34/golden.json --actual out/case/mobi-b34/actual.json --json
apk2hap case --case cases/mobi-b34 --refs .tmp-work/refs --json
```

判据：`apk2hap case` 四 stage 全 PASS；`verify-fidelity` 输出 `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=63`。

## 固定产物 sha256

| 文件 | 行数 | sha256 |
|---|---|---|
| `golden.json`（单行 JSON，13 场景 / 63 项） | 1 | `517e224b420f6fb353a9aa042dca02cbf6de218fb9b590a18404996b274feeef` |
| `harness/Main.kt` | 300 | `f0821e23290f11464fa6f65f716eb0b45c992479c74799fd1ebd35b497366a60` |
| `manual-extractions.json` | 14 | `e72c54985748a5d0c39f1e23d41fb3e23a9524ba688293be6967e0daf902e0f9` |
| `src/prepare.mjs` | 149 | `337c7c6bca7c599ebd499b2540c7f5ea2dd222506ac58ba1421b3a8ab40e887b` |
| `src/replay.ts` | 413 | `3b3ff76d8cc1f1d2ca19f4d2d6fc5a96a8907229af5d52c838e0ae7d1e7eedbc` |
| `case.json` | 118 | `0968f896ba5c15d638b9eccad7a26a80c26e460f814af38563a93cd05671fcf7` |
