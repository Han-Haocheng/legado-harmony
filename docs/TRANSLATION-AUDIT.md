# 鸿蒙端「翻译产物 vs 手写实现」盘点报告

- 审计对象：`harmony/entry/src/main/ets/`（89 个 .ets / 21,297 行，wc -l 口径）
- 审计方式：逐文件读头部与结构 → 认定上游 .kt → 与 `.refs/*-case` 的 golden 产物做 sha256 / 文本比对 → 统计
- 纪律：只读代码 + 只写本文件；未改动任何 .ets；未执行 git 命令
- 结论时间：2026-11-10

---

## 0. 结论摘要

1. **翻译纪律在纯算法层执行得很彻底**：47 个文件 / 12,986 行（61.0%）可归为逐行翻译产物，覆盖 8 个模块组、7,671 行有据可查的上游切片；其中 **40 个文件能在仓库内找到同源 golden 产物**（18 个 sha256 逐字节相同，22 个仅差 import 后缀），全部 golden 保真度 100%。
2. **剩余风险集中在三条没有被 golden 覆盖的手写链路**：备份/恢复 885 行、EPUB 解析 571 行、本地导入 241 行。它们对应的上游是 `help/storage/`（2,296 行）、`model/localBook/EpubFile.kt`（433 行）+ epublib（78 文件 / 13,902 行 Java）、`ui/book/import/`（1,610 行）—— 是本端唯一「上游有实现、本端有实现、但两边没有对照证据」的区域。
3. **证据链不在仓库里**：`.refs/` 被根 `.gitignore` 的 `\.*/` 规则排除，golden 生成器 `tools/arkts-port` 在仓库外。新克隆的机器无法复跑任何一条门禁。
4. **两处账实不符需要处理**：`domain/ContentChunker.ets` + `domain/TranslationModels.ets`（317 行）已翻译、已门禁，但仓内**没有任何消费方**；`model/ReplaceRule.ets` 与门禁产物存在**行为级差异**（`isValid` 改用 `compileRuleRegex`），且未重跑 golden。
5. **数据层有一处明确缺口**：`model/BookChapter.ets` 只落了 5 个字段（上游 18 个主构造参数），缺 `isVolume` / `tocLevel` / `wordCount` / `start` / `end` 等 13 项 —— 这是上游 `BookHelp.hasContent` 一类逻辑至今无法翻译的直接原因。

---

## 1. 分类口径

| 类别 | 判定标准 | 本次核对手段 |
|---|---|---|
| **翻译产物** | 能找到上游 .kt 对应文件；且能给出同源 golden 证据（或程序化生成的数据表） | 文件头 `// Kotlin 源:` 声明 → 上游行数核对 → case 产物 sha256/文本比对 |
| **适配层** | 为翻译产物提供平台能力（fileIo / TextDecoder / RDB / preferences / picker / DI 装配），本身不承载上游算法 | 读实现体，确认是平台 API 调用与数据映射 |
| **手写实现** | 上游有对应功能，本端按功能重写；无逐行对应，无 golden | 读结构与方法清单，与上游同名模块逐项比对 |
| **平台专属** | 上游无对应物（ArkUI 组件、文本测量、Ability 生命周期、导航宿主） | 上游为 Compose/Android 专有 API，或纯平台入口 |

**边界判定说明（与任务清单的三处差异，均已按功能而非称呼归类）：**

- `service/localBook/Charsets.ets`（143 行）：任务清单把 `service/localBook/` 记作 5 文件翻译产物；本报告把该目录的 4 个逻辑文件计入翻译，把 `Charsets.ets` 计入适配层 —— 它是 `util.TextDecoder` 封装的平台解码器（case README 亦标注「手写平台解码器」）。
- `service/RegexCompat.ets`（49 行）：随 `ReplaceRuleEngine` 一起交付，但它是 Java→JS 正则方言桥（策略由 50 条真实规则的实测得出），不是上游翻译，计适配层。
- `service/BookContentAdapter.ets`（268 行）：内含两处上游逻辑的逐行转写（`Book.getUseReplaceRule` / `getReSegment`、规则作用域过滤），但主体是「实体 → 管线接口」的接线层，计适配层，在 §4 单独标注。

---

## 2. 总账

| 类别 | 文件 | 行 | 占文件 | 占行 | 与上游关系 |
|---|---:|---:|---:|---:|---|
| **翻译产物** | 47 | 12,986 | 52.8% | 61.0% | 8 组上游切片共 7,671 行（可核实部分）；40 个文件有同源 golden 产物 |
| **适配层** | 22 | 2,412 | 24.7% | 11.3% | 无上游算法；承 25 实体 → 6 张表、平台文件/编码/DI |
| **手写实现** | 6 | 1,786 | 6.7% | 8.4% | 上游约 4,500 行功能（备份恢复/EPUB/导入/搜索/章节实体），**无 golden** |
| **平台专属** | 14 | 4,113 | 15.7% | 19.3% | 上游为 Compose/Android，无逐行对应物 |
| **合计** | **89** | **21,297** | 100% | 100% | |

### 2.1 按目录分布

| 目录 | 文件 | 行 | 类别构成 |
|---|---:|---:|---|
| `reader/` | 22 | 5,597 | 全翻译产物（layout 6 / model 14 / style 2） |
| `service/`（含 `epub/`、`localBook/`） | 30 | 8,740 | 翻译 18 / 适配 7 / 手写 4 / 平台 1 |
| `view/` | 9 | 2,935 | 全平台专属（ArkUI） |
| `data/` | 15 | 1,272 | 全适配层（RDB / preferences） |
| `model/` | 7 | 1,369 | 翻译 6 / 手写 1（`BookChapter.ets`） |
| `domain/` | 2 | 317 | 全翻译产物（**无消费方**） |
| `pages/` | 1 | 990 | 平台专属（ArkUI 宿主 + 编排） |
| `common/` | 2 | 38 | 平台专属 |
| `entryability/` | 1 | 39 | 平台专属 |
| **合计** | **89** | **21,297** | |

### 2.2 翻译规模倍率

翻译产物 12,986 行 / 上游可核实切片 7,671 行 = **1.69×**。膨胀来源是 ArkTS 的语言限制，不是逻辑增量：禁 `data class`（每个类要手写 `Options` + `Patch` + `copy` + `equals`）、禁 `Partial`、禁 `enum`（改类 + 静态实例）、禁 `Record`/索引签名（改 `Map`）、禁函数表达式（闭包改类方法）。`reader/model/ReaderPage.ets`（1,519 行 ← 449 行）是最极端的样本（3.4×）。

---

## 3. 翻译产物（47 文件 / 12,986 行）

### 3.1 `reader/` — 分页与排版内核，22 文件 / 5,597 行

上游：`app/src/main/java/io/legado/app/feature/reader/core/**`（21 个 .kt）。其中 `layout/ParagraphDecoration.kt` 在上游不存在同名文件，是 `pag-exp` 为编译切片自建的**类型抽取桩**（20 行）。

| 鸿蒙文件 | 行 | 上游 .kt | 上游行 |
|---|---:|---|---:|
| `layout/ReaderPaginator.ets` | 1,638 | `layout/ReaderPaginator.kt` | 1,075 |
| `layout/ChineseLineBreaker.ets` | 431 | `layout/ChineseLineBreaker.kt` | 283 |
| `layout/ReaderLayoutMath.ets` | 88 | `layout/ReaderLayoutMath.kt` | 45 |
| `layout/ReaderTextShaper.ets` | 84 | `layout/ReaderTextShaper.kt` | 22 |
| `layout/ReaderColumnMode.ets` | 39 | `layout/ReaderColumnMode.kt` | 24 |
| `layout/ParagraphDecoration.ets` | 119 | （pag-exp 自建类型桩） | 20 |
| `model/ReaderPage.ets` | 1,519 | `model/ReaderPage.kt` | 449 |
| `model/ReaderTipValue.ets` | 236 | `model/ReaderTipValue.kt` | 98 |
| `model/ReaderEmphasisUnderlineRun.ets` | 162 | `model/ReaderEmphasisUnderlineRun.kt` | 53 |
| `model/ReaderPageColorTransform.ets` | 153 | `model/ReaderPageColorTransform.kt` | 78 |
| `model/ReaderNineSliceLayout.ets` | 152 | `model/ReaderNineSliceLayout.kt` | 116 |
| `model/ReaderPageContentClip.ets` | 124 | `model/ReaderPageContentClip.kt` | 125 |
| `model/ReaderTextBackgroundRun.ets` | 117 | `model/ReaderTextBackgroundRun.kt` | 81 |
| `model/ReaderImageDrawLayout.ets` | 89 | `model/ReaderImageDrawLayout.kt` | 80 |
| `model/ReaderBookmarkBadge.ets` | 78 | `model/ReaderBookmarkBadge.kt` | 41 |
| `model/ReaderUnderlineRun.ets` | 66 | `model/ReaderUnderlineRun.kt` | 39 |
| `model/ReaderImageCachePolicy.ets` | 57 | `model/ReaderImageCachePolicy.kt` | 41 |
| `model/ReaderTipRowLayout.ets` | 29 | `model/ReaderTipRowLayout.kt` | 21 |
| `model/ReaderBackgroundAlpha.ets` | 11 | `model/ReaderBackgroundAlpha.kt` | 4 |
| `model/ReaderTipColor.ets` | 7 | `model/ReaderTipColor.kt` | 5 |
| `style/ReaderCharacterStyle.ets` | 257 | `style/ReaderCharacterStyle.kt` | 113 |
| `style/ReaderBackgroundBounds.ets` | 141 | `style/ReaderBackgroundBounds.kt` | 87 |
| **小计** | **5,597** | | **2,880** |

- **接线状态：已接线**（测量出口 2026-12-15 #366 W1 改为 `feature/reader/core/layout/ParagraphMeasurer.ets`，旧 `service/TextLayoutService.ets` 已整文件删除）。`view/ReaderView.ets` 直接调用 `ReaderPaginator.paginateBlocks`，`ParagraphMeasurer` 提供「文本 → 已测量 block」的平台测量。
- **门禁**：`.refs/pag-exp` 16 场景 / 62 页 / `pageFidelityPct=100`；22 个文件与 `.refs/pag-exp/ts/**` 文本逐字相同（仅 import 后缀差异，归一化后 `diff` 为空）。
- **缺口**：该组没有 reachability 报告（其它组都有），也无 `verify-fidelity` 的 items 级门禁（比对脚本 `cmp.mjs` 是按页文本比对，不是字节比对）。

### 3.2 `domain/` — 271 + 46 行

| 鸿蒙文件 | 行 | 上游 .kt | 上游行 | 门禁 |
|---|---:|---|---:|---|
| `ContentChunker.ets` | 271 | `domain/model/ContentChunker.kt` | 200 | `.refs/chunker-case`：8 场景 100%；差分 319 例 + BMP 77,834 例全等 |
| `TranslationModels.ets` | 46 | `domain/model/TranslationModels.kt`（TextChunk 部分） | 66 | 同上，sha256 与 case 产物相同 |

- **接线状态：无消费方（死代码）**。全仓只有这两个文件互相引用（`ContentChunker.ets` ↔ `TranslationModels.ets`），阅读链路走的是 `ReaderPaginator`。317 行 + 一套完整门禁目前没有运行时收益。
- 处置建议：要么在后续「长章节切块 / 预排版」需求里接线，要么在 docs 中标记为「未接线」，避免下一个人误判为已生效。

### 3.3 `service/` 核心 — 5 文件 / 2,013 行

| 鸿蒙文件 | 行 | 上游 .kt（切片） | 上游行 | 门禁 |
|---|---:|---|---:|---|
| `ChapterLocator.ets` | 474 | `help/book/BookHelp.kt` 1011–1145 切片，+ `StringUtils`（128）/+ `AppPattern`（10）/+ `JaccardSimilarity`（40） | 161 | `.refs/bookhelp-case/batch1`：220 场景 / 1,053 页 100% |
| `ContentHelp.ets` | 891 | `help/book/ContentHelp.kt`（抽取 633） | 664 | `.refs/contenthelp-case`：15 场景 100%，差分 141,072 例 0 差异 |
| `ContentProcessor.ets` | 398 | `help/book/ContentProcessor.kt`（抽取 270） | 417 | `.refs/contentprocessor-case`：27 场景 × 4 字段 100% |
| `MixedContentSegments.ets` | 118 | `help/book/MixedContentSegments.kt`（抽取 73） | 113 | 同上（随 ContentProcessor 门禁） |
| `ReplaceRuleEngine.ets` | 132 | `replace-exp/src/Main.kt`(applyRules) + `kotlin.text.Regex.replace` 的 JVM 语义 | — | `.refs/replace-exp`：15 场景 100% |

- **接线**：`ChapterLocator` 由 `pages/Index.ets` 调用（已替换原手写 `relocateChapterIndex` 31 行 + `commonPrefixLength` 8 行）；`ContentProcessor` 由 `view/ReaderView.ets`、`service/BookSearchService.ets`、`service/BookContentAdapter.ets` 三处调用；`ReplaceRuleEngine` 由 `ContentProcessor` 使用。
- **平台边界（已在 case 文档中逐条声明，不是遗漏）**：`@js:` 替换（Rhino）、超时看门狗、简繁词典、jsoup 富文本解析、Room 用户编辑/划线、LocalBook 呈现投影。这些在鸿蒙端被显式降级或抛出，未静默伪造。
- **与门禁产物的唯一差异**：`ReplaceRuleEngine.ets` 把 `compileRuleRegex` 抽到 `service/RegexCompat.ets`（import 路径变化），其余逐行相同。
- **风险提示**：`ContentProcessor.ets` 含一处**有意偏离上游**的行为（`stripLiteralImageTags`：正文里的字面 `<img ...>` 被剥成空串，因鸿蒙暂无图片渲染通道）。这是产品决策，但 golden 不覆盖它，任何正文抽取回归都可能被这一层掩盖。

### 3.4 `service/localBook/` — 4 文件 / 999 行（第 5 个文件计适配层）

| 鸿蒙文件 | 行 | 上游 .kt | 上游行 |
|---|---:|---|---:|
| `TextFile.ets` | 544 | `model/localBook/TextFile.kt` | 519 |
| `Utils.ets` | 286 | `utils/{StringUtils,MD5Utils,Utf8BomUtils}.kt` 最小集 | — |
| `Models.ets` | 115 | `data/entities/{Book,BookChapter,TxtTocRule}.kt` 最小集 | — |
| `TxtTocRuleSelector.ets` | 54 | `model/localBook/TxtTocRuleSelector.kt` | 66 |

- **门禁**：`.refs/textfile-case` 19 场景 / 142 页 / 24,892 B，TS 与 ETS 各自 100%，三方 sha256 相同；4 个文件与 case `ets/` 产物 sha256 相同。
- **接线**：`TextFile.ets` 由 `service/TxtFileAdapter.ets` 驱动，`TxtBookParser.ets` 做章节映射。

### 3.5 `service/epub/` — 8 文件 / 2,704 行

| 鸿蒙文件 | 行 | 上游来源 | 上游行 |
|---|---:|---|---:|
| `BlockNewline.ets` | 1,079 | jsoup 1.16.2 `Element.prettyPrint()`（上游间接依赖，无同名 .kt） | — |
| `TextProjectionExtensions.ets` | 601 | `utils/TextProjectionExtensions.kt` | 80 |
| `TextProjection.ets` | 357 | `domain/model/TextProjection.kt` | 178 |
| `HtmlEntities.ets` | 277 | commons-text 1.15.0 `UNESCAPE_HTML4`（252 条，程序化生成） | — |
| `HtmlFormatterDependencies.ets` | 195 | `AnalyzeUrl.kt:799` + `NetworkUtils.kt:180`（boundary 切片） | — |
| `HtmlFormatter.ets` | 156 | `utils/HtmlFormatter.kt`（EPUB 链 55 行切片） | 245 |
| `LocalBookSemanticHtml.ets` | 32 | `model/localBook/LocalBookSemanticHtml.kt:24-34` | 442 |
| `JsoupEntities.ets` | 7 | jsoup 1.16.2 `Entities` 表（2,125 + 106 条，生成） | — |

- **门禁（三层）**：`.refs/htmlformatter-case` batch1 106 场景 106/106 全等（TS 与 ETS 产物同字节）；`.refs/epub-case/l1` 55 场景 × 2 分支 = 110 items 100%；`.refs/epub-blocknewline-case` 247 场景 247/247 100%（TS 696 行 / ETS 1,079 行）。
- **集成冒烟**：`.refs/epub-integration-smoke` 用真实 EPUB（pg1342/pg1661/pg7337）34 章，正文 34/34 逐字相等。
- **接线**：`service/EpubBookParser.ets:176 loadChapterContent` 走 `prettyPrintBlockNewlines → plainText`。

### 3.6 `model/` — 6 文件 / 1,356 行（数据层）

| 鸿蒙文件 | 行 | 上游 .kt | 上游行 | 主构造参数 → 本端字段 | 缺失 |
|---|---:|---|---:|---|---:|
| `ReadConfig.ets` | 694 | `help/config/ReadBookConfig.kt` | 1,066 | 109 → 146 | 0 |
| `Book.ets` | 486 | `data/entities/Book.kt` | 515 | 35 → 62 | 0 |
| `ReplaceRule.ets` | 81 | `data/entities/ReplaceRule.kt` | 119 | 13 → 13 | 0 |
| `Bookmark.ets` | 33 | `data/entities/Bookmark.kt` | 28 | 9 → 9 | 0 |
| `BookGroup.ets` | 32 | `data/entities/BookGroup.kt` | 99 | 8 → 8 | 0 |
| `TxtTocRule.ets` | 30 | `data/entities/TxtTocRule.kt` | 31 | 7 → 7 | 0 |

（字段数由本次审计用括号配平解析主构造逐项核对，脚本见附录 B。）

- **接线**：全部被 `data/*RepositoryImpl`、`service/BackupService`、`view/*` 使用。
- **证据等级：C（只有字段比对，没有 golden）**。字段名/类型/默认值/DB 列语义（snake_case、`group`→`group_id`、`order`→`order_num`）没有任何自动化门禁；`Book` 的 `originType`/`coverPath` 兼容字段与 `origin`/`type`/`coverUrl` 的互推只有代码注释，没有测试。
- **采用的 `ReplaceRule.ets` 偏离门禁产物**（见 §8.2）。

---

## 4. 适配层（22 文件 / 2,412 行）

| 文件 | 行 | 胶水对象 | 上游对应 |
|---|---:|---|---|
| `data/DbHelper.ets` | 222 | RDB 建库、6 张表、旧库回填、14800017 重建 | `data/AppDatabase.kt`（489 行 / 25 实体） |
| `data/BookRepositoryImpl.ets` | 321 | books 表整行读写、`origin`/`type`/`coverUrl` 互推 | `data/dao/BookDao.kt` |
| `data/SettingsRepositoryImpl.ets` | 144 | preferences 存整包 ReadConfig JSON + 旧逐字段键镜像 | `help/config/AppConfigStore` / `ReadBookConfig` |
| `data/ChapterRepositoryImpl.ets` | 113 | chapters 表 CRUD | `data/dao/BookChapterDao.kt` |
| `data/ReplaceRuleRepositoryImpl.ets` | 104 | replace_rules 表 CRUD | `data/dao/ReplaceRuleDao.kt` |
| `data/BookGroupRepositoryImpl.ets` | 93 | book_groups 表 CRUD | `data/dao/BookGroupDao.kt` |
| `data/BookmarkRepositoryImpl.ets` | 91 | bookmarks 表 CRUD | `data/dao/BookmarkDao.kt` |
| `data/TxtTocRuleRepositoryImpl.ets` | 60 | txt_toc_rules 表 CRUD | `data/dao/TxtTocRuleDao.kt` |
| `data/*Repository.ets`（7 个接口） | 124 | 仓储契约 | 上游直接依赖 DAO，无接口层 |
| `service/TxtFileAdapter.ets` | 412 | fileIo 流、`detectCharset`、目录规则、8MB 窗口缓存、规则归一化 | `LocalBook.getBookInputStream`、`EncodingDetect.getEncode`(97)、`txtTocRuleDao` |
| `service/BookContentAdapter.ets` | 268 | `Book/BookChapter → BookLike/ChapterLike`；规则作用域过滤（按上游 DAO SQL 口径）；**含 2 处逐行转写** | `Book.getUseReplaceRule/getReSegment` + `ReplaceRuleDao` |
| `service/AppServices.ets` | 155 | 组合根：单例装配、parser 选择、DB 初始化 | 上游 Koin `appModule` |
| `service/localBook/Charsets.ets` | 143 | `util.TextDecoder` 编解码器（`ignoreBOM=true` 对齐 JVM） | 平台编解码 |
| `service/TxtBookParser.ets` | 99 | 章节字节偏移映射、规则串归一化 | `BookChapter` 模型差异适配 |
| `service/RegexCompat.ets` | 49 | Java→JS 正则方言三级策略（50 条真实规则 50/50 可编译） | 平台正则差异 |
| `service/BookParser.ets` | 14 | 解析器契约（目录 + 正文） | `BaseLocalBookParse` |
| **小计** | **2,412** | | |

**适配层的三处非等价替换（应作为后续门禁目标）：**

1. `TxtFileAdapter.detectCharset`：上游 `EncodingDetect.getEncode`（97 行，ICU4J 统计检测）→ 本端 BOM + 解码试错启发式（约 30 行）。textfile-case 把 `detectCharset` 作为 boundary 参数注入并**跳过**，所以这条路径没有 golden。GBK/GB18030/Big5/UTF-16 混排文件是回归高发区。
2. `DbHelper`：上游 25 实体 → 本端 6 张表。缺表意味着 `BackupService` 只能导入「鸿蒙端有对应模型」的类别（见 §5.1）。
3. `BookContentAdapter`：把上游写在实体方法与 DAO SQL 里的过滤逻辑搬进调用方，属于「为避免两处漂移而集中」的接线，但它自己也在漂移（`chineseConverterType=0`、`adaptSpecialStyle=false`、`replaceEnableDefault=true` 三个开关按「关闭」硬接线）。

---

## 5. 手写实现（6 文件 / 1,786 行，按值得翻译排序）

| # | 文件 | 行 | 实现的功能 | 上游 .kt（行） | 可行性 | 预估 | 优先级 |
|---|---|---:|---|---:|---|---:|---|
| 1 | `service/BackupExporter.ets` + `service/BackupService.ets` | 350 + 535 | 备份导出（ZIP 布局 / JSON 逐类落盘）与 Android 备份包导入（6 类 + 旧单文件 JSON） | `help/storage/Backup.kt`(439)、`Restore.kt`(681)、`BackupConfig.kt`(496)、`BookRestorePlanner.kt`(228)、`ImportOldData.kt`(369) | **可翻译（核心）+ 需适配（IO）** | 5–7 人日 | **P0** |
| 2 | `service/EpubBookParser.ets` | 571 | EPUB 容器 → OPF → spine/NCX/nav 目录 → 正文 → 封面/作者 | `model/localBook/EpubFile.kt`(433) + epublib（78 文件 / 13,902 行 Java） | **需适配**（目录算法可翻译；DOM 层不可） | 7–10 人日 | **P0** |
| 3 | `service/ImportService.ets` | 241 | picker → 复制入沙箱 → 解析目录 → 入库 → 去重 / 回滚 | `ui/book/import/local/ImportBookViewModel.kt`(868)、`model/localBook/LocalBook.kt`(671)、`LocalBookImportPlanner.kt`(42)、`ImportChunks.kt`(29) | **需适配**（planner/chunks 可翻译） | 2–3 人日 | P1 |
| 4 | `service/BookSearchService.ets` | 76 | 书内搜索：逐章取正文 → indexOf → 上下文截取 | `ui/book/searchContent/SearchContentViewModel.kt`(295)、`data/repository/SearchContentRepository.kt`(364) | **需适配** | 1 人日 | P2 |
| 5 | `model/BookChapter.ets` | 13 | 章节实体：5 字段 | `data/entities/BookChapter.kt`(179) | **可翻译**（纯数据） | 0.5 人日 | **P1（前置）** |
| **合计** | | **1,786** | | **约 4,500 行** | | **15–21 人日** | |

### 5.1 备份 / 恢复（885 行，最值得翻译）

**现状。** `BackupExporter` 实现了上游备份包的**目录布局与文件命名**（`backupFileNames` 逐字对照），并显式列出 `UNSUPPORTED` 类别而不是静默跳过；`BackupService` 反向解析该 ZIP（`books.json / bookGroup.json / bookmark.json / readConfig.json / replaceRule.json / txtTocRule.json`），外加旧版单文件 JSON。两者都写于这套 ZIP 布局被 golden 固定之前，**没有任何对照测试**。

**为什么值得翻译。**

- 上游这部分是**纯数据管道**：`Restore.kt` 681 行里只有 `DocumentFile`/`toUri`/`withTransaction` 三层平台壳，其余是 JSON → 实体的字段归一化与幂等策略；`BookRestorePlanner.kt` 228 行是**完全纯函数**（`BookMatchKey` → booksToUpdate/Insert/Delete）。
- 本端已经踩过一次真实事故：`harmony/docs/KNOWN-ISSUES.md` §1 记录覆盖安装导致 14800017 建库失败并删库重建 —— 说明「格式/配置对不上」在本端不是理论风险。
- 这是**用户数据单点**：字段漏归一 = 静默丢数据，且用户往往在换机时才发现。

**做法建议。** golden 口径用上游真代码：以 `appDb` 导出的真实备份包（本机有 `/mnt/webdav/legado/backup2026-11-09.zip`）为输入，跑 `Restore.doRestore` 的纯切片（去掉 `DocumentFile`/Room），断言 6 类实体的**字段全集 + 默认值 + 顺序**；把 `BookRestorePlanner` 作为独立纯函数翻译并单列 golden（228 行，收益最高）。写库仍留适配层。

**风险与边界。** 上游支持 25 类实体（含书源/RSS/主题/TTS/词典/阅读记录/划线），鸿蒙端只有 6 张表；翻译只能覆盖「本端有的类别」，`UNSUPPORTED` 清单要随翻译同步维护。`BackupConfig.kt` 496 行的「备份哪些类别 / 是否备份阅读配置」设置项在本端还没有对应设置 UI。

### 5.2 EPUB 解析（571 行，第二大）

**现状。** 自建 `container.xml → OPF → manifest/spine → NCX/nav` 解析器（`walkXml` + `XmlSink` 回调式，无 DOM），正文走已翻译的 `BlockNewline → plainText`。缺上游的：目录算法（`parseMenu`/`parseFirstPage`，含首章嗅探 + 卷名判定 + tocLevel）、`getImage`、`getPresentation`、`upBookInfo` 的元数据分支。

**为什么值得翻译。**

- 上游 `getChapterList + parseFirstPage + parseMenu` 约 130 行是**纯数据变换**（epub-case 评估：输入是 TOC/spine 模型，输出是 `BookChapter[]`），可以完整 golden；而本端现在的目录逻辑没有对照证据，`sniffTitle` 是启发式重写。
- 它的正文链已经 100% 保真，**目录层是这条链上唯一非保真的环节** —— 修这一层能把整条 EPUB 阅读路径的确定性补齐。

**为什么不能整文件翻译。** `EpubFile.kt` 的 `getBody`（183-234）依赖 jsoup 的 `parse/serialize/select` 与 DOM 级 HTML 修复；epublib（78 文件 / 13,902 行 Java）依赖 `org.w3c.dom` + `ParcelFileDescriptor` + SAX + xmlpull。这两层必须留平台侧或自造 parser（`.refs/source-engine/ASSESSMENT.md` 已把「自造 HTML+CSS 选择器引擎」列为被低估的最大新工作）。

**做法建议。** 只翻目录层（约 130 行 → 预计 320 行 ArkTS），golden 用 epublib 侧真实解析结果 + 10 本真实 EPUB（`.refs/epub-blocknewline-case/corpus/real/` 已有 185 个 xhtml 与 10 本书，可直接复用）。DOM 层另立「自造 HTML 解析」专项，不与本项混做。

**风险。** 现阶段还无法获取 `tocLevel`/`isVolume`（`BookChapter.ets` 无字段），所以 §5.5 是前置项。此外正文链路实测 **97 ms/章（旧实现 1.0 ms）**，真机未测（见 §8.7）。

### 5.3 本地导入（241 行）

**现状。** `ImportService` 做：picker 多选 → 复制进 `filesDir/books` → 按扩展名选解析器 → 建 `Book/BookChapter` 行 → 失败回滚（删库行 + 删文件）→ `nextTopOrder` 排序。上游对应的是 `ImportBookViewModel`（868 行，含扫描/分类/冲突/进度/取消）与 `LocalBookImportPlanner`（42 行）+ `ImportChunks`（29 行）（分块落库策略）。

**可行性判定。** 只有 `LocalBookImportPlanner` + `ImportChunks`（71 行）与 `LocalBook.kt` 里的「目标路径推导 / 重名去重 / 章节落库批次」是可翻译的纯逻辑；picker、沙箱复制、回滚是平台适配，上游也无对应物。

**建议。** 翻译 71 行 planner/chunks，替换本端 `nextTopOrder` + 复制回滚的手写策略；`ImportBookViewModel` 的扫描/进度不翻（本端没有批量导入 UI）。

### 5.4 书内搜索（76 行）

**现状。** 逐章 `loadChapterContent → ContentProcessor.getContent → indexOf`，命中截 24 字上下文，上限 80 条。上游 `SearchContentRepository` 有「跳过规则 / 结果去重 / 章节内分页 / 大小写与全半角归一」，`SearchContentViewModel` 有「搜索前净化开关、结果跳转定位」。

**判定。** 需适配：真正的搜索算法很小，但本端是「边搜边读正文」，上游是「先建索引/批量」。翻译价值主要在**规则一致性**（本端已经在做：与阅读页共用同一份规则与开关）。

**建议。** P2，1 人日：只把「归一化 + 去重 + 命中排序」三段按上游对齐，并加 1 个 golden（同一本书、同一关键词，断言命中章节/偏移）。

### 5.5 章节实体（13 行，成本最低的前置项）

**现状。** 5 字段（`bookUrl/index/title/url/endPos`），上游 18 个主构造参数。缺失：`isVolume`、`tocLevel`、`baseUrl`、`isVip`、`isPay`、`resourceUrl`、`tag`、`wordCount`、`start`、`end`、`startFragmentId`、`endFragmentId`（13 项）。

**影响。** 直接阻断上游逻辑的翻译：`BookHelp.hasContent` 的卷名判定、`BookChapter.getDisplayTitle`（已搬进 `ContentProcessor`）、`isChapterImageCacheComplete`、目录层级展示。

**建议。** 0.5 人日：补字段 + `chapters` 表 `ALTER TABLE` + 回填默认值，并作为 §5.1/§5.2 的前置。这是**唯一一个「几十行改动、解锁上游多段逻辑」的项**。

### 5.6 不计入手写、但值得留意的一处

`pages/Index.ets`（990 行）被计入平台专属，但其中约 400 行是**上游 ViewModel 职责**：备份导入导出编排（`doExport/doImportAndroid/doImport`）、书籍增删改与分组、TOC 规则 CRUD、重解析章节（`reparseChapters` 49 行）、规则 CRUD。它没有上游逐行对应，也不该逐行翻译；但 §5.1/§5.3 落地后，这部分应随之收口到 service 层，否则页面会继续充当业务层。

---

## 6. 平台专属（14 文件 / 4,113 行）

| 文件 | 行 | 说明 | 上游对应物 |
|---|---:|---|---|
| `pages/Index.ets` | 990 | ArkUI 首页：书架/阅读/净化/备份/分组/规则的全部页面状态与编排 | Compose `BookshelfScreen.kt`(1,889) + `BookshelfViewModel.kt`(1,436) |
| `view/ReaderView.ets` | 801 | 阅读页：分页渲染、翻页手势、目录/设置/书签面板 | `ReadBookScreen.kt`(1,020) + `ReadBookViewModel.kt`(2,775) + `ReaderCanvasSurface.kt`(3,931) |
| `view/ReplaceRuleView.ets` | 433 | 替换净化规则页 | `ui/replace/ReplaceRuleScreen.kt`(504) |
| `view/BookInfoView.ets` | 401 | 书籍详情页 | `ui/book/info/` |
| `view/BookshelfView.ets` | 366 | 书架列表 | `BookshelfScreen.kt` |
| `view/ShelfSearchView.ets` | 305 | 书架搜索 | `ui/main/bookshelf/search/` |
| `view/TxtTocRuleView.ets` | 212 | TXT 目录规则页 | `ui/book/toc/rule/TxtTocRuleScreen` |
| `view/BookmarkSheet.ets` | 204 | 书签面板 | `ui/book/read/BookmarkSheet` |
| `view/SettingsSheet.ets` | 178 | 阅读设置面板（字号/行距/主题） | `ReadMenuActionDefs.kt`(536) |
| `view/Theme.ets` | 35 | 主题色板 | `ui/theme/` |
| `service/TextLayoutService.ets`（**2026-12-15 已删除**，本行是当时读数） | 111 | 当时为 ArkUI `MeasureUtils.measureText` 逐字测量 + vp→px + 缓存；现由 `feature/reader/core/layout/ParagraphMeasurer.ets` 承接 | 无（上游用 Android `Paint`/`StaticLayout`） |
| `common/Constants.ets` | 20 | 常量（库名、默认字号等） | 无 |
| `common/Logger.ets` | 18 | `hilog` 封装 | `AppLog`（语义不同） |
| `entryability/EntryAbility.ets` | 39 | Ability 生命周期 | 无 |

**判定：不做逐行翻译。** ArkUI 声明式组件与 Compose 的组件模型不同构，逐行翻译会得到「能编译但不符合 ArkUI 约束」的代码。上游这些文件的价值是**状态语义与交互契约**（UDF/MVI），可按页重写、按契约对齐，不属于本报告的翻译范畴。

有两点例外值得单独立项：测量出口（当时的 `TextLayoutService`，2026-12-15 已删并迁至 `feature/reader/core/layout/ParagraphMeasurer.ets`）的策略直接影响分页保真（上游 `ReaderChapterBlockMeasurer.kt` 816 行有更细的字形/行高处理）；`pages/Index` 的编排逻辑应在 §5 落地后下沉。

---

## 7. Golden 证据索引

### 7.1 总表

| # | case 目录 | golden 规模 | 保真度 | 与 harmony 采用版的关系 | 可达性探针 | 等级 |
|---|---|---|---|---:|---|---|
| 1 | `.refs/textfile-case/` | 19 场景 / 142 页 / 24,892 B（sha256 `87c4f672…`） | TS 100% / ETS 100% | 4 文件 sha256 相同（+ `Charsets`） | 74 模块 / 0 错 | A |
| 2 | `.refs/contenthelp-case/` | 15 场景 / 1,380 B（`517165b3…`） | TS 100% / ETS 100%；差分 141,072 例 0 差异 | sha256 相同 | 76 / 0（含阴性对照） | A |
| 3 | `.refs/contentprocessor-case/` | 27 场景 × 4 字段（`102ae540…`） | 4 字段各 100% | `ContentProcessor` / `MixedContentSegments` sha256 相同 | 79 / 0（含阴性对照） | A |
| 4 | `.refs/chunker-case/` | 8 场景 / 1,805 B（`27ed01b1…`） | 100%；差分 319 + BMP 77,834 全等 | sha256 相同 | 无报告 | A（保真）/ —（可达） |
| 5 | `.refs/bookhelp-case/batch1/` | 220 场景 / 1,053 页 / 48,109 B | TS 100% / ETS 100% | `ChapterLocator` sha256 相同 | 88 / 0 | A |
| 6 | `.refs/replace-exp/` | 15 场景（`golden-pages` 15/15 逐字节相同） | 页级 100% | `ReplaceRule` **有行为差异**；引擎仅抽走 RegexCompat | 无报告 | B |
| 7 | `.refs/pag-exp/` | 16 场景 / 62 页 | `pageFidelityPct=100`（62/62） | 22 文件文本相同（归一化 import 后） | 无报告 | B |
| 8 | `.refs/htmlformatter-case/` | batch1 106 场景（TS 与 ETS 均 106/106 全等）；fmt 15 场景 | 106/106；fmt 门禁为 `NO_ITEMS` | 5 文件 sha256 相同 | 82 / 0（含阴性对照） | A（batch1）/ C（fmt） |
| 9 | `.refs/epub-case/l1/` | 55 场景 × 2 分支 = 110 items | 100%（110/110） | 6 文件 sha256 相同 | 83 / 0 | A |
| 10 | `.refs/epub-blocknewline-case/` | 247 场景（32 synth + 30 adv + 185 real） | 100%（247/247） | `BlockNewline` / `JsoupEntities` sha256 相同 | 79 / 0（含两条阴性对照） | A |
| 11 | `.refs/epub-integration-smoke/` | 真实 EPUB 34 章 | 正文 34/34 逐字相等 | 直接跑 harmony 的 .ets 副本 | 0 错 | A（集成） |

**等级定义**：A = 有 golden、有保真数字、采用版与门禁产物可复核地一致；B = 有 golden 但口径/产物与采用版存在差异或非字节级比对；C = 无 golden（只有字段比对或 `NO_ITEMS` 门禁）。

### 7.2 40 个「有同源产物」的文件

- **逐字节相同（18 个翻译 + 1 个适配）**：`service/localBook/{TextFile,Models,Utils,TxtTocRuleSelector}`、`service/localBook/Charsets`、`service/epub/{HtmlFormatter,HtmlEntities,HtmlFormatterDependencies,JsoupEntities,LocalBookSemanticHtml,TextProjection,TextProjectionExtensions,BlockNewline}`、`service/{ContentHelp,ContentProcessor,MixedContentSegments,ChapterLocator}`、`domain/{ContentChunker,TranslationModels}`
- **仅 import 后缀不同（22 个）**：`reader/**` 全部
- **无同源产物（7 个）**：`model/{Book,BookGroup,Bookmark,ReadConfig,ReplaceRule,TxtTocRule}`、`service/ReplaceRuleEngine`

### 7.3 复跑入口

所有门禁都由仓库外的 `tools/arkts-port` 驱动，典型命令（摘自各 case README）：

    node cli/gen-golden.ts --lang jvm --src <case>/src --main <case>/src/Main.kt --out <case>
    node cli/verify-fidelity.ts --golden <case>/golden.json --actual <case>/actual.json
    node cli/adapt-arkts.ts --src ts --out ets --ets --report adapt-report.json
    node cli/reachability-probe.ts --project <repo>/harmony --sdk <repo>/.ohos-sdk/linux \
      --hvigor <repo>/.ohos-tools/node_modules

---

## 8. 审计发现（偏差与风险）

### 8.1 门禁证据不在版本库（结构性问题）

`.refs/` 是本次审计的全部证据来源，但根 `.gitignore` 最后一行 `\.*/` 把它排除；生成器 `tools/arkts-port` 也在仓库外。后果：新克隆的机器**无法复跑任何一条门禁**，`harmony/` 下也没有 `ohosTest`/测试目录（`entry/src` 只有 `main`）。当前「100% 保真」只能靠这份报告与 case README 传递，不构成可持续的 CI 约束。

**建议**：把每个 case 的「golden 摘要（场景数 / 保真 / sha256 / 采用版 hash）+ 复跑命令」落成 `harmony/docs/translation-gates.md`，并把 golden 压成小体积 fixture 入库（几十 KB 量级，不含语料）。

### 8.2 采用版偏离门禁产物（`model/ReplaceRule.ets`）

`.refs/replace-exp/ets/ReplaceRule.ets` 的 `isValid` 是 `try { new RegExp(this.pattern); true } catch { false }`；采用的 `model/ReplaceRule.ets` 改成 `compileRuleRegex(this.pattern) !== null`。这是**正确的产品决策**（否则 Java 内联标志的规则会被判为无效），但它改动了被门禁覆盖的那一个方法，且没有重跑 `replace-exp`。建议为该分支补 1 条 golden（含 `(?i)` 规则的有效性判定），否则「ReplaceRule 100% 保真」这句话不再成立。

### 8.3 已翻译但无消费方（317 行）

`domain/ContentChunker.ets` + `domain/TranslationModels.ets` 全仓无外部引用（只有互相引用）。它有 8 场景 golden 与差分证据，但运行时收益为 0。处置：接线（长章节切块/预排版）或在文件头显式标注「未接线」。

### 8.4 `detectCharset` 是启发式，且明确被 golden 跳过

textfile-case §5 把 `EncodingDetect.getEncode`（97 行，ICU4J 统计检测）作为 boundary 参数注入 —— 意味着 golden **不验证**编码探测。本端 `TxtFileAdapter.detectCharset`（约 30 行）是 BOM + 试解码启发式。GB18030/Big5/UTF-16 无 BOM 的中文 TXT 是高风险输入。建议单独做一个「编码探测」golden（纯字节 → 编码名，上游 97 行可直接抽闭包）。

### 8.5 一个门禁其实是空转（`htmlformatter-case` 的 15 场景）

`.refs/htmlformatter-case/fidelity-flat.log` 明确写着 `保真度: N/A（0 items 可比较）` / `门禁: PASS（NO_ITEMS）` —— golden 是扁平结构、actual 是 `pages[]`，逐项比对没跑，只比了场景名。该 case 真正有效的是 **batch1 的 106 场景**（`out-batch1/golden.json` == `actual-batch1.json` == `actual-batch1-ets.json`，106/106 逐字节相同）。引用证据时应只引 106。

### 8.6 `model/BookChapter.ets` 的字段缺口

18 → 5（缺 13）。这不是「翻译偷懒」，而是历史模型选择（字节偏移定位 + 包内路径定位），但它现在是上游逻辑继续翻译的硬阻塞（卷、层级、字数、富文本锚点）。见 §5.5。

### 8.7 EPUB 正文链的性能未验证

`.refs/epub-integration-smoke/SUMMARY.md` §3：新实现 **97 ms/章**（`prettyPrintBlockNewlines` 4.0 ms + `plainText` 93.4 ms，pg1342 最大章 65 KB），旧 `htmlToText` 1.0 ms/章，**真机未测**。保真 100% 的代价是约 100× 常量时间；打开一本 500 章的书、或在低端机翻页时，这会变成用户可感的卡顿。建议列入 P0 附带项：真机采样（分页首屏 + 章节切换）。

### 8.8 `reader/` 组缺少可达性与 items 级门禁

其它组都有 `reachability-report.json`（74/76/79/82/83/88 模块），`pag-exp` 没有；比对也是按页文本（`cmp.mjs`）而非字节。考虑到它已被 `ReaderView` 真实调用（可达性风险低），但「分页保真」是阅读体验的核心，建议补一次全量可达 + items 级比对。

### 8.9 结论的可复核性

本报告的行数、字段数、hash 结论都是脚本算出来的，但脚本没入库（临时脚本）。建议把 §7.3 的复跑命令与附录 B 的核对脚本一起入库，否则下一次盘点仍要重做一遍。

---

## 9. 建议后续顺序

### P0（2 周内，先把「无证据区」消灭）

1. **`model/BookChapter.ets` 补字段 + 表迁移**（0.5 人日）—— 解锁 §5.1/§5.2 的前置条件，成本最低收益最高。
2. **备份/恢复翻译 + golden**（5–7 人日）—— 用户数据单点；先做 `BookRestorePlanner`（228 行纯函数）与 `Restore` 的字段归一化切片，写库留适配层；用真实备份包做输入。
3. **EPUB 目录算法切片翻译**（2–3 人日）—— 只翻 `getChapterList + parseFirstPage + parseMenu`（约 130 行），golden 复用 `corpus/real/` 的 10 本真书。
4. **真机性能采样**：EPUB 正文 97 ms/章、阅读器分页首屏（0.5 人日）。
5. **把门禁摘要与复跑命令入库**（0.5 人日）：`harmony/docs/translation-gates.md` + 小型 golden fixture。

### P1（2–4 周）

6. **本地导入的 planner/chunks 切片**（71 行 → 2 人日），顺带把 `pages/Index` 的导入编排下沉到 service。
7. **编码探测 golden**（1 人日）：97 行上游 vs 30 行启发式，把差异量化出来，再决定是否换成「抽样 + ICU 规则表」。
8. **`model/` 数据层的序列化 golden**（1–2 人日）：JSON 字段名/默认值/DB 列名，覆盖 `Book` 的兼容字段互推与 `ReadConfig` 的旧名访问器。
9. **`ReplaceRule.ets` 的有效性分支补 golden**（0.5 人日），并把 §8.2 的偏离写进门禁说明。

### P2（按需）

10. **书内搜索对齐**（1 人日）：归一化/去重/排序三段。
11. **`ContentChunker` 接线或标注未接线**（0.5 人日）。
12. **`reader/` 补可达 + items 级门禁**（0.5 人日）。
13. **`BookContentAdapter` 的三个硬接线开关**（1 人日）：接到 `ReadConfig`，去掉「按关闭接线」的临时取舍。

### 明确不建议翻译

- **ArkUI 页面（`view/` 9 文件 2,935 行 + `pages/Index` 990 行）**：与 Compose 不同构，逐行翻译只会产出不符合 ArkUI 约束的代码；应按契约重写。
- **图片通道相关**（`ReaderImageCachePolicy` 已翻译，但 `getImage`/cover 无渲染端）：先有渲染通道再翻。
- **在线书源引擎**：`.refs/source-engine/ASSESSMENT.md` 已评估 —— 4,513 行里仅 36.3% 的源可无 JS 全功能运行，且需要自造 HTML+CSS 选择器引擎与 QuickJS NAPI，必须独立立项，不并入本轮翻译。

---

## 附录 A：全量 89 文件分类表

> 类别：**T** 翻译产物 / **A** 适配层 / **H** 手写实现 / **P** 平台专属

| 文件 | 行 | 类别 | 上游 / 说明 |
|---|---:|:--:|---|
| `domain/ContentChunker.ets` | 271 | **T** | domain/model/ContentChunker.kt:200（无消费方） |
| `domain/TranslationModels.ets` | 46 | **T** | domain/model/TranslationModels.kt:66（无消费方） |
| `model/Book.ets` | 486 | **T** | data/entities/Book.kt:515（35→62 字段） |
| `model/BookGroup.ets` | 32 | **T** | data/entities/BookGroup.kt:99（8→8） |
| `model/Bookmark.ets` | 33 | **T** | data/entities/Bookmark.kt:28（9→9） |
| `model/ReadConfig.ets` | 694 | **T** | help/config/ReadBookConfig.kt:1066（109→146） |
| `model/ReplaceRule.ets` | 81 | **T** | data/entities/ReplaceRule.kt:119（13→13，见 8.2） |
| `model/TxtTocRule.ets` | 30 | **T** | data/entities/TxtTocRule.kt:31（7→7） |
| `reader/layout/ChineseLineBreaker.ets` | 431 | **T** | feature/reader/core/layout/ChineseLineBreaker.kt:283 |
| `reader/layout/ParagraphDecoration.ets` | 119 | **T** | pag-exp 自建类型桩（上游无同名文件） |
| `reader/layout/ReaderColumnMode.ets` | 39 | **T** | feature/reader/core/layout/ReaderColumnMode.kt:24 |
| `reader/layout/ReaderLayoutMath.ets` | 88 | **T** | feature/reader/core/layout/ReaderLayoutMath.kt:45 |
| `reader/layout/ReaderPaginator.ets` | 1638 | **T** | feature/reader/core/layout/ReaderPaginator.kt:1075 |
| `reader/layout/ReaderTextShaper.ets` | 84 | **T** | feature/reader/core/layout/ReaderTextShaper.kt:22 |
| `reader/model/ReaderBackgroundAlpha.ets` | 11 | **T** | feature/reader/core/model/ReaderBackgroundAlpha.kt:4 |
| `reader/model/ReaderBookmarkBadge.ets` | 78 | **T** | feature/reader/core/model/ReaderBookmarkBadge.kt:41 |
| `reader/model/ReaderEmphasisUnderlineRun.ets` | 162 | **T** | feature/reader/core/model/ReaderEmphasisUnderlineRun.kt:53 |
| `reader/model/ReaderImageCachePolicy.ets` | 57 | **T** | feature/reader/core/model/ReaderImageCachePolicy.kt:41 |
| `reader/model/ReaderImageDrawLayout.ets` | 89 | **T** | feature/reader/core/model/ReaderImageDrawLayout.kt:80 |
| `reader/model/ReaderNineSliceLayout.ets` | 152 | **T** | feature/reader/core/model/ReaderNineSliceLayout.kt:116 |
| `reader/model/ReaderPage.ets` | 1519 | **T** | feature/reader/core/model/ReaderPage.kt:449 |
| `reader/model/ReaderPageColorTransform.ets` | 153 | **T** | feature/reader/core/model/ReaderPageColorTransform.kt:78 |
| `reader/model/ReaderPageContentClip.ets` | 124 | **T** | feature/reader/core/model/ReaderPageContentClip.kt:125 |
| `reader/model/ReaderTextBackgroundRun.ets` | 117 | **T** | feature/reader/core/model/ReaderTextBackgroundRun.kt:81 |
| `reader/model/ReaderTipColor.ets` | 7 | **T** | feature/reader/core/model/ReaderTipColor.kt:5 |
| `reader/model/ReaderTipRowLayout.ets` | 29 | **T** | feature/reader/core/model/ReaderTipRowLayout.kt:21 |
| `reader/model/ReaderTipValue.ets` | 236 | **T** | feature/reader/core/model/ReaderTipValue.kt:98 |
| `reader/model/ReaderUnderlineRun.ets` | 66 | **T** | feature/reader/core/model/ReaderUnderlineRun.kt:39 |
| `reader/style/ReaderBackgroundBounds.ets` | 141 | **T** | feature/reader/core/style/ReaderBackgroundBounds.kt:87 |
| `reader/style/ReaderCharacterStyle.ets` | 257 | **T** | feature/reader/core/style/ReaderCharacterStyle.kt:113 |
| `service/ChapterLocator.ets` | 474 | **T** | help/book/BookHelp.kt:1147（1011-1145 切片） |
| `service/ContentHelp.ets` | 891 | **T** | help/book/ContentHelp.kt:664 |
| `service/ContentProcessor.ets` | 398 | **T** | help/book/ContentProcessor.kt:417 |
| `service/MixedContentSegments.ets` | 118 | **T** | help/book/MixedContentSegments.kt:113 |
| `service/ReplaceRuleEngine.ets` | 132 | **T** | replace-exp/src/Main.kt(applyRules) + Regex.replace JVM 语义 |
| `service/epub/BlockNewline.ets` | 1079 | **T** | jsoup 1.16.2 Element.prettyPrint（上游间接依赖） |
| `service/epub/HtmlEntities.ets` | 277 | **T** | commons-text 1.15.0 UNESCAPE_HTML4（252 条，生成） |
| `service/epub/HtmlFormatter.ets` | 156 | **T** | utils/HtmlFormatter.kt:245（EPUB 链切片） |
| `service/epub/HtmlFormatterDependencies.ets` | 195 | **T** | AnalyzeUrl.kt:799 + NetworkUtils.kt:180（boundary 切片） |
| `service/epub/JsoupEntities.ets` | 7 | **T** | jsoup 1.16.2 Entities 表（生成） |
| `service/epub/LocalBookSemanticHtml.ets` | 32 | **T** | model/localBook/LocalBookSemanticHtml.kt:442（24-34） |
| `service/epub/TextProjection.ets` | 357 | **T** | domain/model/TextProjection.kt:178 |
| `service/epub/TextProjectionExtensions.ets` | 601 | **T** | utils/TextProjectionExtensions.kt:80 |
| `service/localBook/Models.ets` | 115 | **T** | data/entities 的 Book/BookChapter/TxtTocRule 最小集 |
| `service/localBook/TextFile.ets` | 544 | **T** | model/localBook/TextFile.kt:519 |
| `service/localBook/TxtTocRuleSelector.ets` | 54 | **T** | model/localBook/TxtTocRuleSelector.kt:66 |
| `service/localBook/Utils.ets` | 286 | **T** | utils 的 StringUtils/MD5Utils/Utf8BomUtils 最小集 |
| `data/BookGroupRepository.ets` | 21 | **A** | 仓储契约接口 |
| `data/BookGroupRepositoryImpl.ets` | 93 | **A** | book_groups 表 RDB |
| `data/BookRepository.ets` | 21 | **A** | 仓储契约接口 |
| `data/BookRepositoryImpl.ets` | 321 | **A** | books 表 RDB / 兼容字段互推 |
| `data/BookmarkRepository.ets` | 24 | **A** | 仓储契约接口 |
| `data/BookmarkRepositoryImpl.ets` | 91 | **A** | bookmarks 表 RDB |
| `data/ChapterRepository.ets` | 15 | **A** | 仓储契约接口 |
| `data/ChapterRepositoryImpl.ets` | 113 | **A** | chapters 表 RDB |
| `data/DbHelper.ets` | 222 | **A** | 建库 6 表 / 旧库回填（上游 AppDatabase.kt:489） |
| `data/ReplaceRuleRepository.ets` | 21 | **A** | 仓储契约接口 |
| `data/ReplaceRuleRepositoryImpl.ets` | 104 | **A** | replace_rules 表 RDB |
| `data/SettingsRepository.ets` | 10 | **A** | 仓储契约接口 |
| `data/SettingsRepositoryImpl.ets` | 144 | **A** | preferences 存整包 ReadConfig JSON |
| `data/TxtTocRuleRepository.ets` | 12 | **A** | 仓储契约接口 |
| `data/TxtTocRuleRepositoryImpl.ets` | 60 | **A** | txt_toc_rules 表 RDB |
| `service/AppServices.ets` | 155 | **A** | 组合根 / 单例装配 |
| `service/BookContentAdapter.ets` | 268 | **A** | 实体→管线接线（含 2 处逐行转写） |
| `service/BookParser.ets` | 14 | **A** | 解析器契约 |
| `service/RegexCompat.ets` | 49 | **A** | Java→JS 正则方言桥（50/50 实测） |
| `service/TxtBookParser.ets` | 99 | **A** | 章节字节偏移映射 |
| `service/TxtFileAdapter.ets` | 412 | **A** | fileIo 流 / detectCharset / 规则归一化 |
| `service/localBook/Charsets.ets` | 143 | **A** | util.TextDecoder 编解码器 |
| `model/BookChapter.ets` | 13 | **H** | 章节实体 5/18 字段（上游 BookChapter.kt:179） |
| `service/BackupExporter.ets` | 350 | **H** | 备份导出（上游 Backup.kt:439） |
| `service/BackupService.ets` | 535 | **H** | Android 备份导入（上游 Restore.kt:681） |
| `service/BookSearchService.ets` | 76 | **H** | 书内搜索（上游 SearchContentViewModel.kt:295） |
| `service/EpubBookParser.ets` | 571 | **H** | EPUB 解析（上游 EpubFile.kt:433 + epublib） |
| `service/ImportService.ets` | 241 | **H** | 本地导入（上游 ImportBookViewModel.kt:868） |
| `common/Constants.ets` | 20 | **P** | 平台常量 |
| `common/Logger.ets` | 18 | **P** | hilog 封装 |
| `entryability/EntryAbility.ets` | 39 | **P** | Ability 生命周期 |
| `pages/Index.ets` | 990 | **P** | ArkUI 首页 + 编排（上游 Compose 屏幕/VM） |
| `service/TextLayoutService.ets`（**2026-12-15 已删除**） | 111 | **P** | 当时为 ArkUI MeasureUtils 逐字测量；现由 `feature/reader/core/layout/ParagraphMeasurer.ets` 承接 |
| `view/BookInfoView.ets` | 401 | **P** | ArkUI 书籍详情页 |
| `view/BookmarkSheet.ets` | 204 | **P** | ArkUI 书签面板 |
| `view/BookshelfView.ets` | 366 | **P** | ArkUI 书架列表 |
| `view/ReaderView.ets` | 801 | **P** | ArkUI 阅读页（调用 ReaderPaginator） |
| `view/ReplaceRuleView.ets` | 433 | **P** | ArkUI 净化规则页 |
| `view/SettingsSheet.ets` | 178 | **P** | ArkUI 阅读设置面板 |
| `view/ShelfSearchView.ets` | 305 | **P** | ArkUI 书架搜索 |
| `view/Theme.ets` | 35 | **P** | 主题色板 |
| `view/TxtTocRuleView.ets` | 212 | **P** | ArkUI TXT 目录规则页 |
| **合计 89 文件** | **21,297** | | |


---

## 附录 B：核对方法与可复跑的检查

### B.1 本次审计用到的判据

| 结论 | 判据 | 复核方式 |
|---|---|---|
| 文件属于翻译产物 | 文件头声明上游 .kt，且上游文件存在 | 逐文件读 `sed -n '1,12p'`；上游 `wc -l` |
| 采用版与门禁产物一致 | `cmp -s` / `sha256sum`；或归一化 import 后缀后 `diff` 为空 | 见 §7.2 的三组清单 |
| 保真度数字 | 各 case `README.md` / `ASSESSMENT.md` / 日志 | 均给出可复跑命令（§7.3） |
| 可达性模块数 | `probe-arkts.json` / `reachability-report.json` 的 `probeModules` + `arktsErrors` | 探针会把目标文件临时注入 `harmony/service/` 后全量编译 |
| 数据层字段对齐 | 括号配平解析 Kotlin `data class` 主构造，与 .ets 字段名做差集 | 见 B.2 |
| 接线状态 | 全仓 grep 引用（排除自身） | 见 §3.2 / §8.3 |

### B.2 数据层字段核对脚本（本次用，建议入库）

    python3 - <<'PY'
    import re, os
    UP='/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app'
    OUR='/mnt/d/Project/legado-with-MD3/harmony/entry/src/main/ets'
    pairs=[('data/entities/Book.kt','model/Book.ets'),
           ('data/entities/Bookmark.kt','model/Bookmark.ets'),
           ('data/entities/BookGroup.kt','model/BookGroup.ets'),
           ('data/entities/ReplaceRule.kt','model/ReplaceRule.ets'),
           ('data/entities/TxtTocRule.kt','model/TxtTocRule.ets'),
           ('help/config/ReadBookConfig.kt','model/ReadConfig.ets'),
           ('data/entities/BookChapter.kt','model/BookChapter.ets')]
    def kt_fields(path):
        src=open(path,encoding='utf-8',errors='ignore').read()
        m=re.search(r'data class\s+\w+\s*\(', src)
        if not m: return []
        i=m.end(); depth=1; buf=[]
        while i<len(src) and depth>0:
            c=src[i]
            if c=='(': depth+=1
            elif c==')':
                depth-=1
                if depth==0: break
            buf.append(c); i+=1
        inner=''.join(buf); parts=[]; d=0; cur=[]
        for c in inner:
            if c in '(<[': d+=1
            elif c in ')>]': d-=1
            if c==',' and d==0: parts.append(''.join(cur)); cur=[]
            else: cur.append(c)
        parts.append(''.join(cur))
        names=[]
        for p in parts:
            mm=re.search(r'\b(?:var|val)\s+(\w+)', p)
            if mm: names.append(mm.group(1))
        return names
    def ets_fields(path):
        src=open(path,encoding='utf-8',errors='ignore').read()
        return re.findall(r'^\s{2}(?:readonly\s+)?(\w+)\s*[:=]', src, re.M)
    for kt,ets in pairs:
        k=kt_fields(os.path.join(UP,kt)); e=ets_fields(os.path.join(OUR,ets))
        miss=[x for x in k if x not in e]
        print('%-34s %3d -> %-22s %3d | 缺失 %d' % (os.path.basename(kt),len(k),os.path.basename(ets),len(e),len(miss)))
        if miss: print('   MISSING:', ', '.join(miss[:12]))
    PY

实测输出（本次）：

| 上游 | 参数 | 本端字段 | 缺失 |
|---|---:|---:|---:|
| `Book.kt` | 35 | 62 | 0 |
| `ReadBookConfig.kt` | 109 | 146 | 0 |
| `ReplaceRule.kt` | 13 | 13 | 0 |
| `Bookmark.kt` | 9 | 9 | 0 |
| `BookGroup.kt` | 8 | 8 | 0 |
| `TxtTocRule.kt` | 7 | 7 | 0 |
| `BookChapter.kt` | 18 | 5 | **13** |

### B.3 本报告的已知局限

1. 只覆盖 `harmony/entry/src/main/ets/*.ets`；`resources/`、`module.json5`、构建脚本 不在范围内。
2. 上游行数取当前工作区 `app/src/main/java/io/legado/app/**` 的实际行数；上游若已重构（尤其 `feature/reader/`），映射需重算。
3. 保真度数字来自各 case 的自述证据，本次只抽查了 sha256 / 文件相等 / golden 结构，**未逐条重跑 gen-golden**（生成器在仓库外，且部分 case 需要 kotlinc + 真实 EPUB 语料）。
4. "接线状态"只按静态引用判断，未做运行时验证；`ReaderPage`/`ReaderPaginator` 的真实调用在 `view/ReaderView.ets`，但只在人工导入书后才能观察到。
5. `reference/`、`build/`、`oh_modules/` 等生成目录未纳入统计。
