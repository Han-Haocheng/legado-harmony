# utils-u1-pure-extensions（逻辑层 1:1 · utils 批 U1：纯函数基础扩展 5 文件）

来源：任务卡 #618（侦察 #615 / `.tmp-work/utils-inventory.md` §3 批 U1）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点分支 `feat/issue-618-utils-u1`。上游路径前缀 `app/src/main/java/io/legado/app/utils/`，产品路径前缀 `entry/src/main/ets/utils/`。

## 被测面（5 文件 / 170 行）

| 上游文件 | 行 | 产品 `.ets` | 函数与行为 |
|---|---:|---|---|
| `BookChapterExtensions.kt` | 8 | `BookChapterExtensions.ets` | `BookChapter.internString()`：title/bookUrl 写回（ArkTS string 为原始值，无 interning 对象身份可观测差异） |
| `ByteArrayExtensions.kt` | 45 | `ByteArrayExtensions.ets` | `ByteArray.indexOf(pattern,start,stop)`（KMP）+ `computeFailure` |
| `CollectionExtensions.kt` | 66 | `CollectionExtensions.ets` | `fastSum`（Float32 逐步舍入）/ `fastBinarySearch` / `fastBinarySearchBy` / `removeLastElement` / `move` |
| `MapExtensions.kt` | 32 | `MapExtensions.ets` | `has(map,key,ignoreCase)` / `get(map,key,ignoreCase)` / `getOrPutLimit(map,key,maxSize,default)` |
| `SvgBitmapSizePolicy.kt` | 19 | `SvgBitmapSizePolicy.ets` | `SvgBitmapSize` / `SvgBitmapSizePolicy.fitWithin(sourceW,sourceH,maxW,maxH)` |

另：`NoSuchElementException` 就近声明在 `CollectionExtensions.ets`（只服务 `removeLastElement` 空表抛错）：`utils/kt/KtErrors.ets` 是跨 case 共享依赖（`readaloud-bgm-store` 使用但未钉 sha），改它会触发别 case 的未钉依赖漂移；本批写域仅 `utils/**`，故不改共享文件。

## 期望数字（实测 @ 本分支，11 场景 / 164 项）

| 项 | 数字 |
|---|---|
| 场景 / 项 | 11 场景 / 164 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=2abb88afba6a61ff4df831bdc66b51200b111c51e23ddf75c14e29ed7376ca09` |
| verify-fidelity | `verdict=PASS`、`fidelityPct=100`（164/164 项、11/11 场景）、`missingScenarios=0`、`totalItems=164` |
| case.ts | prepare / replay / fidelity 三 stage PASS，fail 0 / skip 0 |

## 场景表（11 场景 / 164 项）

| # | 场景 | 项 | 断言 |
|---|---|---:|---|
| 01 | `s01_book_chapter_intern` | 6 | 中文/同值/空串/重复调用/代理对 emoji/前后空格：字段写回后值逐字保持 |
| 02 | `s02_byte_array_index_of` | 16 | 默认窗口命中/未命中、空数据、空 pattern 空窗口、自重叠、KMP 回退（`abababc`/`aabaaab`/`ABCABCABD`/`mississippi`）、含 0 字节 |
| 03 | `s03_byte_array_index_of_windows` | 21 | start/stop 窗口（stop 独占）：start 截断、stop 截断、start>stop 空区间、空窗口、跨界 pattern 不匹配 |
| 04 | `s04_collection_fast_sum` | 12 | 以 IEEE 754 binary32 位模式输出：空表、精确值、0.1+0.2、三步舍入、极小/极大、Infinity 溢出、-0.0、大数吃掉小数（1e7+1） |
| 05 | `s05_collection_binary_search` | 22 | 命中/未命中返回 `-(low+1)`、fromIndex/toIndex、空区间、重复元素取 mid、字符串列表、三条异常文案与校验顺序 |
| 06 | `s06_collection_binary_search_by` | 16 | compareValues 的 null 序（null 最小）、数值/字符串 key、非空 selector、null key、from/to 透传与异常 |
| 07 | `s07_collection_remove_move` | 11 | removeLastElement 返回尾元素并缩短、空表抛 `NoSuchElementException:List is empty.`；move 先删后插（8 组下标准确） |
| 08 | `s08_map_has_get` | 18 | 大小写敏感/不敏感、默认 false、缺键、空表、数值 V、Latin-1 `É/é` |
| 09 | `s09_map_get_or_put_limit` | 12 | 命中不调 default、size<maxSize 才存、满额仍返回值、maxSize=0/负值、null 值存在性、重复未存键每次都调 default |
| 10 | `s10_svg_bitmap_size` | 10 | 等比例缩小、单维限制、放大不超原图、floor 与 1px 下限（含 `1x100` 缩到 `1x50`） |
| 11 | `s11_svg_bitmap_size_edges` | 20 | 源 0/负；maxWidth/maxHeight null/0/负=不限制；空/负/超大/非整倍尺寸；`fit(3,7,2,2)=1x2`（7*(2/7) 的 IEEE double floor 结果，上游真身同值） |

行文本约定：`show()` 把非 ASCII/控制字符转 `\uXXXX`（保持纯 ASCII，与 JVM 默认编码/locale 无关）；fastSum 行输出 `in=各元素位模式 bits=和位模式`（8 位小写 hex）。

## 证据边界

- golden 由 **pin commit 的 5 个上游 `.kt` 真身字节**经 kotlinc 编译执行产出；唯一替身是 `BookChapter` 类型载体
  （`manual-extractions.json` 内联 `data_entities_BookChapter.kt`，只保留 `title`/`bookUrl` 两字段），
  仅用于让 `BookChapterExtensions.kt` 编译与构造入参；**golden 基于该 stub，不等于与原 Android 实现等价**。
- replay 跑的是产品 `.ets` 复制出的 `.ts`（`prepare.mjs` 只改 import 后缀；Node `--experimental-strip-types`）。
  它证明的是**产品 `.ets` 与上游真身在本矩阵逐项同值**；**不是 ArkTS 运行时等价**（未在 ArkTS 引擎跑），
  也**不证明**与上游完整实体/Android 平台行为等价。
- 未覆盖 / 已知差异（逐条）：
  1. `ByteArrayExtensions.indexOf`：空 pattern 且 `start < stop` 时上游在 `pattern[0]` 抛 `ArrayIndexOutOfBoundsException`，本端保留抛错语义（`RangeError`，错误类型属内部实现允许不同），该输入不进矩阵；`start/stop` 越界（上游同样抛错）与 data 为负字节（JVM 符号位）未覆盖，矩阵用 0..127 字节值与 Uint8Array。
  2. `CollectionExtensions.move`：越界下标的异常类/文案（上游 removeAt/add 的 JDK 侧文案）未复刻也未进矩阵；`fastBinarySearchBy` 的 `K : Comparable<K>` 在 ArkTS 类型面收敛为 `number | string`，其他 Comparable 类型无 golden 覆盖；`fastSum` 以 `Math.fround` 逐次模拟 float32 加法（测试位模式与 JVM 真身逐位一致，但未穷举全部 2^32 位模式）。
  3. `MapExtensions`：`ignoreCase` 用逐 char 的 upper→lower 比较复刻 JVM；特殊 Unicode 折叠（`İ`、`ß`、代理对）未覆盖；同一 Map 存在多个大小写不敏感命中键时结果取决于迭代顺序（JVM HashMap vs JS Map 顺序不同），矩阵每个 Map 至多一个命中键。
  4. `BookChapterExtensions.internString`：ArkTS string 无对象身份，无法观测 `String.intern()` 的引用同一性；矩阵只断言字段值写回与幂等。
  5. `SvgBitmapSizePolicy.fitWithin`：double 运算顺序与上游一致（`maxW / sourceW` 等），但极端大整数（>2^53）未覆盖。
- 转录面：5/5 个目标文件全部转写，无未转目标文件；闭包只含 5 个目标 `.kt` + harness，不消费其他上游文件（没有闭包子集缺口）。

## 复现

复现环境与 CLI 说明见 docs/facts/case-readme-standard.md §1。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
# 1) 产品 sha 钉 + 上游闭包（pin blob）+ 产品 .ets→.ts 重放树
node cases/utils-u1-pure-extensions/src/prepare.mjs --refs .tmp-work/refs
# 2) golden（写入 out/case 后拷回 cases/utils-u1-pure-extensions/golden.json）
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/utils-u1-pure-extensions/closure --main .tmp-work/refs/utils-u1-pure-extensions/closure/Main.kt --manual-extractions cases/utils-u1-pure-extensions/manual-extractions.json --out out/case/utils-u1-pure-extensions/golden --json
# 3) 重放 + 保真
node --experimental-strip-types cases/utils-u1-pure-extensions/src/scenarios.ts
"$APK2HAP_BIN" verify-fidelity --golden cases/utils-u1-pure-extensions/golden.json --actual out/case/utils-u1-pure-extensions/actual.json --json
# 4) 三 stage 自验
"$APK2HAP_BIN" case --case cases/utils-u1-pure-extensions --refs .tmp-work/refs --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/utils-u1-pure-extensions/golden.json` | `2abb88afba6a61ff4df831bdc66b51200b111c51e23ddf75c14e29ed7376ca09` |
| `cases/utils-u1-pure-extensions/actual.json` | `5c1d529750cbd19945d8607ccfdc949d1482d23bde9dfd33032bb5ad2522e7bf` |
| `cases/utils-u1-pure-extensions/harness/Main.kt` | `6cb5c8c17fd9cd66cdfd4818b62a2b93ac4c7eef2987c13301729f2ba54bf3bb` |
| `cases/utils-u1-pure-extensions/manual-extractions.json` | `705d912d7b38acb4b393efb3689d09b59b6edd3d52a15b6f8a2e699a4d48268f` |
| `cases/utils-u1-pure-extensions/src/prepare.mjs` | `ead1135148165ad8d2d66057d5f7ec269a9c2c291c136ca0daf8f1fad8952e05` |
| `cases/utils-u1-pure-extensions/src/scenarios.ts` | `1fd7392d94782c008dd2d9945d38928123be09856e47be5fb028f53f4b558fc3` |
| `cases/utils-u1-pure-extensions/case.json` | `d3f1e99095ad39961b21b4802d11df591efab6a1ab5b5115e48c4c2754b53a7d` |

## 文件

| 文件 | 作用 |
|---|---|
| `case.json` | prepare / replay / fidelity 3 stage |
| `src/prepare.mjs` | 产品 sha 钉 + pin blob 闭包 + `.ets→.ts` 重放树 |
| `harness/Main.kt` | JVM golden 驱动（11 场景 / 164 行） |
| `src/scenarios.ts` | 产品 `.ets` 重放（逐场景同构） |
| `manual-extractions.json` | `BookChapter` 边界替身（内联 content） |
| `golden.json` / `actual.json` | 冻结 golden 与本次重放产物 |
