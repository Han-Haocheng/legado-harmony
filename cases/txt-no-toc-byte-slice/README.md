# txt-no-toc-byte-slice — TXT 无 TOC 长章节按字节切

- 层归属：**逻辑层**（上游 `TextFile.analyzeRange`：无目录规则时的按字节切章算式）。
- 上游：`app/src/main/java/io/legado/app/model/localBook/TextFile.kt:374-497`。`analyzeRange(fileStart, fileEnd)` 负责「无目录」分章：以 `bufferSize=512000` 分块，
  以 `maxLengthWithNoToc * bytesPerChar` 为「一章的字节上限」，从上限处向后找换行定为章尾；
  末尾不足 100 字节的余量并进上一章；`maxLengthWithNoTocBytes`：`UTF-8=3` / `GB*=2` / `UTF-16*=2` / 其余 `1`。
- 实现：`entry/src/main/ets/model/localBook/TextFile.ets` `analyzeRange`（`:375-478`）与 `maxLengthWithNoTocBytes`（`:484-497`）。
- 与规则分章的关系：规则分章 `analyze(pattern, volumePattern)`（含长章节递归拆分）**不在本 case**，由 #329 的 `txt-toc-rule-selector` 与既有 `testdata/textfile`（19 场景）覆盖；本 case 只钉无目录分支。

## 证据边界（必读）

**本案证明「岗位产品代码在该 oracle 场景集上逐值一致」，不等于与原 Android 实现等价。**

- golden 由 `src/oracle.mjs`（按上游语义**独立手写**的参考实现、不复用产品实现）经 `gen-golden --lang js-ts` 两次 stdout 逐字节一致校验后冻结；actual 由 `cases/_shared/runner.mjs` 把**岗位产品文件复制成 `.ts`**（只换 import 后缀）后在 Node 上离线重放。两条路径独立，比对面是 `results[{case,value}]`。
- **已覆盖（离线可判）**：BOM / 非 BOM 入口分支、`bufferStart=3` 预读、多窗口推进、换行边界查找、末尾余量并章（`bufferStart<=100` 与 `toc` 为空两条）、字数换算与章字段（title / start / end / wordCount / isVolume）。
- **未覆盖（必须设备定论或另案）**：真实文件流（`LocalBook.getBookInputStream` 的 `FileInputStream` / `SAF` 语义）、`EncodingDetect.getEncode` 统计式编码探测、`book.upKind` 显示串、超 512000 字节的多 block 推进（本 case 用 `window` 旋钮把同一算式缩到可离线规模）。
- **边界替身口径**（`src/stub-*.ts`，都在转写面外）：`InputStream`（内存字节流，等价 `bis.read/skip/available` 契约）、`CharsetCodec`（`TextDecoder(ignoreBOM=true)` + `UTF-8` 逐字节推进的 GB* 反推表）、`KRegex` / `wordCountFormat` / `md5Encode16` / `Book` / `BookChapter`。替身失效范围 = 平台编码器与真实文件流本身。

## 判据结果（2026-12-15 实测）

| 项 | 值 |
|---|---|
| 门禁判定 | **PASS** |
| 保真读数 | 100 % |
| 逐项比对 | **89 / 89**（无可比项数为 0 的情况） |
| 场景对齐 | 15 / 15 |
| `missingScenarios` | **0** |
| `gen-golden` 稳定性 | 两次 stdout 逐字节一致（`stable=true`） |

> 口径注：**fidelity 100%（89/89 项、15/15 场景）**。

## 场景（15 / 89 项）

| # | charset | window | maxChars | 文本 | 覆盖点 |
|---|---|---|---|---|---|
| s01 | UTF-8 | 8 | 1 | `a…g\n` 重复 | `bytesPerChar=3` 的多章切分与换行边界 |
| s02 | UTF-8 | 20 | 1 | 同 s01 | 单窗口内多章 |
| s03 | UTF-8 | 8 | 1000 | 同 s01 | 上限远大于输入 → 落到末尾章分支 |
| s04 | UTF-8 | 8 | 1 | 同 s01 + BOM | BOM 入口（`bufferStart=0, curOffset=3`） |
| s05 | UTF-8 | 8 | 1 | 无换行长 ASCII | 找不到换行 → `end=length` 回退 |
| s06 | UTF-8 | 10 | 1 | `tail\n + x20` | 末尾余量 > 100 → 产尾章 |
| s07 | UTF-8 | 10 | 50 | 同 s06 | 末尾余量 <= 100 → 并进上一章 |
| s08 | GBK | 8 | 1 | 中文混排 | `bytesPerChar=2` 换算 |
| s09 | GBK | 20 | 1 | 同 s08 | 换算 + 多章窗口 |
| s10 | UTF-16 | 8 | 1 | 同 s01 | `UTF-16*=2` 分支（解码按 UTF-16 承载） |
| s11 | UTF-8 | 16 | 1 | 同 s01 | 窗口 16 的块边界推进 |
| s12 | UTF-8 | 8 | 1 | 空文件 | `toc` 为空兜底章 |
| s13 | UTF-8 | 8 | 1 | 同 s01，`fileStart=2,fileEnd=40` | 非 0 起点（递归拆分调用的入参形态） |
| s14 | UTF-8 | 8 | 1 | 纯中文 | 多字节字符的章尾边界 |
| s15 | UTF-8 | 8 | 2 | 同 s01 | `maxChars` 换算（2 × 3 = 6 字节上限） |

## 转写面（重要）

| 文件 | 面 | 状态 |
|---|---|---|
| `TextFile.ets#analyzeRange` | 逻辑层 1:1（上游 `TextFile.kt:374-455`） | **有 golden**（本 case） |
| `TextFile.ets#maxLengthWithNoTocBytes` | 逻辑层 1:1（上游 `:459-477`） | **有 golden**（本 case，四个编码族） |
| `TextFile.ets#analyze(pattern, ...)` | 逻辑层 1:1（规则分章 + 长章节递归拆分） | 不在本 case：#329 的 `txt-toc-rule-selector` + `testdata/textfile` |
| `TextFile.ets#getContent` / 缓冲区换载 | 逻辑层 1:1 | 不在本 case：`testdata/textfile` `s16/s19` 覆盖 |
| `EncodingDetect.getEncode` 探测 | 平台/统计面 | **无 golden**：探测结果以旋钮注入，设备定论 |

## 复现（cwd = 仓根）

```bash
"$APK2HAP_BIN" case --case txt-no-toc-byte-slice --refs refs --json
node scripts/gate-harmony-slice.mjs --case txt-no-toc-byte-slice --json
```

## 固定产物

| 文件 | 说明 |
|---|---|
| `golden.json` | oracle 产物冻结（15 场景 / 89 项），`prepare` 校验后落库 |
| `replay-plan.json` | `cases/_shared/runner.mjs` 的复制/替换清单（产品 `TextFile.ets` 只换 6 条 import 后缀） |
| `src/oracle.mjs` | 独立参考实现（上游算式语义，不复用产品实现） |
| `src/scenarios.ts` | 两侧共用的场景表（只描述输入） |
| 产品真身 | `TextFile.ets` sha256 `5c936135…fc0c38e`（`prepare` 断言） |