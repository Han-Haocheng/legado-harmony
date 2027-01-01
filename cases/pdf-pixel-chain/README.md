# pdf-pixel-chain — PDF 逐页像素图 → 正文抽图链（离线可判部分）

- 层归属：**逻辑层**（上游 `PdfFile.getContent` 的正文页块算式 + 本端平台接缝的页号归一/页字节 guard）。
- 上游：
  - `model/localBook/PdfFile.kt:28-31` `PAGE_SIZE = 10`；`:174-191` `getChapterList`；`:136-153` `getContent`。
  - `:193-211` `upBookCover`（首页封面渲染）已由 #388 转写为异步落盘（形态差异见 `docs/known-deviations.md`「PDF 封面回填」节），**不在本 case 判据**：重放不注入 `cacheRoot`，该链在 `coverPathOf` 处早退。
- 实现：`entry/src/main/ets/model/localBook/PdfFile.ets`（M-3 #664 归位后 1:1 真身：`parseChapters` / `loadChapterContent` / `resolveImagePath` / `readImageBytes`）；`service/PdfBookParser.ets` 只剩薄适配器（同 PR 委托）。
- 既有互补 case：`cases/pdf-book-parser`（12 场景 / 178 项，Kotlin harness golden）覆盖同一分章算式；本 case 是**离线重放岗位产品代码**，补齐页图地址归一与页字节 guard 两类接缝记录。

## 证据边界（必读）

**本案证明「岗位产品代码在该 oracle 场景集上逐值一致」，不等于与原 Android 实现等价。**

- golden 由 `src/oracle.mjs`（按上游语义独立手写、不复用产品实现）经 `gen-golden --lang js-ts` 两次 stdout 逐字节一致校验后冻结；actual 由 `cases/_shared/runner.mjs` 把**岗位产品文件复制成 `.ts`**（只换 import 后缀）后在 Node 上离线重放。
- **已覆盖（离线可判）**：章数 `ceil(pageCount/10)` 与 `pageCount>0` 守卫、章字段逐字（`分段_i` / `pdf_i` / index / bookUrl）、正文页块区间与 `<img src="N" >\n` 字节形态、纯数字页号 → `pdf-page://` 地址归一、页字节 guard 的非法输入分支。
- **未覆盖（必须设备定论）**：真页数（`@kit.PDFKit` `loadDocument` → `PARSE_SUCCESS` → `getPageCount`）、页位图字节（`getPage(index).getPagePixelMap()` → `ImagePacker` `image/jpeg`）、封面渲染、`loadDocument` 不可重复调用的 SDK 约束。
- **平台替身口径**：`states` 里 `PdfPageCount` 是边界替身（`src/stub-pdfpagecount.ts`）：`pageCountFromPath` 返回注入的固定页数，`pageBytesFromPath` 返回固定 4 字节。因此 `bytes(...)` 列证明的是「页号解码 → 交给平台层的输入与空值契约」，**不是**真实 PDF 字节。替身失效范围 = 真页数/真字节本身。

## 判据结果（2026-12-15 实测）

| 项 | 值 |
|---|---|
| 门禁 verdict | **PASS** |
| 保真度 | **100%** |
| 一致项 / 可比项 | **89 / 89**（`totalItems>0`，非 `NO_ITEMS`） |
| 全等场景 | 10 / 10 |
| `missingScenarios` | **0** |
| `gen-golden` 稳定性 | 两次 stdout 逐字节一致（`stable=true`） |

> 口径注：**fidelity 100%（89/89 项、10/10 场景）**。

## 场景（10 / 89 项）

| # | pageCount | 覆盖点 |
|---|---|---|
| s01 | 0 | `pageCount>0` 守卫；正文空串；8 条 `path(...)` + 7 条 `bytes(...)` 探针 |
| s02 | 1 | 单页；全探针 |
| s03 | 9 | 不整除边界（1 章 / 9 页） |
| s04 | 10 | **整除边界不是 2 章** |
| s05 | 11 | 2 章；`ctx1` 只有 1 页（`end=min(20,11)=11`） |
| s06 | 20 | 2 章各 10 页；页号 `20` 归一 |
| s07 | 1334 | 134 章；抽验 ch0/1/132/133；页号 `1333` |
| s08 | −1 | 不可用守卫（0 章 / 空串） |
| s09 | −10 | 负值守卫 |
| s10 | 11 | 页号边界 `9` / `10` / `11` 连测 |

## 转写面（重要）

| 文件 | 面 | 状态 |
|---|---|---|
| `PdfBookParser.ets#parseChapters / loadChapterContent` | 数据/逻辑层 1:1（上游 `getChapterList` / `getContent`） | **有 golden**（本 case + `pdf-book-parser` 双覆盖） |
| `PdfBookParser.ets#resolveImagePath` | 平台接缝（上游无此法） | **有 golden**（本端口径固定） |
| `PdfBookParser.ets#readImageBytes` guard | 平台接缝（上游无此法） | **有 golden**（guard 与参数解码；真实字节除外） |
| `service/PdfPageCount.ets` | 平台 API 面（`@kit.PDFKit`） | **无 golden**：设备/模拟器点检 |
| `upBookCover` / `coverPathOf` / `setCacheRoot` 封面链（#388） | 平台接缝（本端自有） | **本案未断言**：重放不注入 `cacheRoot` → `coverPathOf` 返回空串、`upBookCover` 早退；真封面取字节/写盘为设备定论 |

## 复现（cwd = 仓根）

```bash
"$APK2HAP_BIN" case --case pdf-pixel-chain --refs refs --json
node scripts/gate-harmony-slice.mjs --case pdf-pixel-chain --json
```

## 固定产物

| 文件 | 说明 |
|---|---|
| `golden.json` | oracle 产物冻结（10 场景 / 89 项），`prepare` 校验后落库 |
| `replay-plan.json` | `cases/_shared/runner.mjs` 的复制/替换清单 |
| `src/stub-pdfpagecount.ts` 等 `src/stub-*.ts` | 边界替身（实体 / BookParser / 导入路径 / 日志 / 页数） |
| `src/stub-fileio.ts` / `stub-fileutils.ts` / `stub-md5utils.ts` | #388 新增 import 的可解析替身（`@kit.CoreFileKit` / `FileUtils` / `md5Encode16`）；重放不注入 `cacheRoot` → 沿早退分支，三替身均**不被调用**（只保证 Node 重放能解析 import） |
| 产品真身 | `PdfFile.ets` sha256 `7bc0befb…b7784ad3c1` + `PdfBookParser.ets` 适配器 sha256 `f25fcd5f…89d0d77528`（`prepare` 断言；M-3 #664 后基线，重放 fidelity 仍 89/89） |