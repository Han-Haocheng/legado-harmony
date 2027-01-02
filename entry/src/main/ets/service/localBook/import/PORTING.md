# PORTING · 本地书籍导入（service/ImportService + model/localBook + service/localBook/import）

本页只登记「本模块的上游对应物、已知缺口与证据指针」；判据与逐条证据以 `docs/known-deviations.md` 为准（单源 + 指针，§5.1）。

## 1. 模块边界（真身位置）

| 角色 | 本端位置 | 上游 |
|---|---|---|
| 导入流程与后处理（picker → 落盘 → 规划 → 补目录） | `service/ImportService.ets` | `model/localBook/LocalBook.kt` 的调用方（页面/服务入口） |
| 导入规划（逐行翻译：字段推导 / 同名接回 / 分块事务 / 压缩包） | `model/localBook/LocalBook.ets`、`model/localBook/ImportChunks.ets`、`model/localBook/LocalBookImportPlanner.ets` | `model/localBook/LocalBook.kt`、`model/localBook/ImportChunks.kt` |
| 平台装配（12 个边界） | `service/localBook/import/ImportPlatform.ets`（边界表见该文件头） | `src/.../model/localBook/LocalBook.kt` 构造参数 |

上游 Android 源码由 `UPSTREAM.lock` pin，不在本仓内。

## 2. 已知缺口（不在本模块内实现）

| 缺口 | 状态 | 指针 |
|---|---|---|
| PDF 封面回填（#388）：落点 / 挂载点 / 失败分支三处形态差异 | 已实现（#388，**不是缺口**） | 登记：`docs/known-deviations.md`「PDF 封面回填」；证据：`cases/pdf-book-parser/README.md` §5.1（结构断言 17 项，非 golden）；**未验证**：设备侧首页字节落盘读数 |
| MOBI/AZW3（`.mobi/.azw3/.azw`）：上游 `lib/mobi/**`（34 文件 / 1,650 行）已落 `model/localBook/MobiFile.ets`（M-3 / #664） | 已接线（#345 收口）：导入放行 → `MobiBookParser` → `MobiFile`（目录/正文/`upBookInfo`）；**图片通道缺口**：`ReaderView` 的 `imageParser` 联合类型未含 `MobiBookParser`，正文 `recindex:` 图片降级占位（另开卡） | 证据：`cases/mobi-import-wire/README.md`（0 真实样本，验证接线与合成 PDB 解析 smoke）；代码：`service/MobiBookParser.ets`、`service/ImportService.ets`（解析分派）、`di/AppModule.ets#parserOf`、`service/localBook/import/ImportPlatform.ets`（`mobiUpBookInfo`）；缺口读数：`docs/facts/gap-logic-layer.md` §2.1 #2 |

## 3. 证据

- 真书导入的设备读数（TXT/EPUB/PDF 三例、PDF 1334 章缺陷与根因）：`docs/facts/ui-import-real-books.md`。
- 本模块的等价性/验收口径按 `AGENTS.md` §4：导入规划属**逻辑层 1:1 面**，判据是 golden / 与上游可 diff；MOBI 导入接线证据见 `cases/mobi-import-wire/README.md`（接线行为 + 合成 PDB 解析 smoke，0 真实样本）。
