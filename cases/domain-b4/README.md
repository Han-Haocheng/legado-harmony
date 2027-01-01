# domain-b4 —— domain 批 4：读写 UseCase 6 件（6 文件 / 485 行）

来源：任务卡 #652（侦察表 `.tmp-work/domain-inventory.md`，来自 #603）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品基线 `origin/main` `6019218`（2027-01-02）。上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 证据边界

- golden 由闭包内上游 Kotlin 真身 10 文件（6 目标 usecase + `BookContentProcessEngine` / `BookContentProcessModels` /
  `BookshelfAutoGroup` / `BookshelfAutoGroupGateway`）经 kotlinc 编译执行产出；18 条边界 stub（实体、仓储/网关接口、
  GSON/MD5Utils/NetworkUtils/WebBook、kotlinx.coroutines 调度、Book.migrateTo 记录钩子、ReadRecord ui 模型）只经
  `manual-extractions.json` 内联 content 注入，闭包目录自身干净。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 只改 import 后缀、`@kit.ArkTS`→stub、
  接口 import→`import type`）；证明的是产品 ETS 语义与本案 stub 边界语义一致，**不是** ArkTS 运行时等价，
  也不代表与原 Android 实现等价。
- 替身可证范围：GSON stub 覆盖 `TextProcessAnchor` / `TextProcessAction` 的 JSON 写出（null 字段不写）与解析；
  `MD5Utils.md5Encode` 用 Java MessageDigest 计算同一 MD5；`NetworkUtils.getBaseUrl` 逐字采用上游逻辑；
  `WebBook` 两个 await 入口与 `Book.migrateTo` 用记录钩子捕获调用参数；`BookSourcePart.getBookSource` 按 URL 查表（可注入抛错）。
- 替身失效范围：Gson 的键序/复杂嵌套、真实 UUID 随机性、Room/文件/网络实现、AppModule 装配与真实数据层缺口实现。
- 未验证项：整棵产品树的 ArkTS 编译/可达性由 Lead 的统一构建门禁另测；本 case 的 6 场景 128 项只覆盖 Node 重放面。

## 上游 → 产品对照（6 文件 / 485 行）

| 上游文件（`domain/` 下） | 行 | 产品 `.ets` | 形态映射 |
|---|---|---|---|
| `usecase/readRecord/GetReadRecordOverviewUseCase.kt` | 176 | `usecase/readRecord/GetReadRecordOverviewUseCase.ets` | 归位（旧 `ui/book/readRecord/ReadRecordOverviewUseCase.ets` 删除）；ui 模型沿用 `ui/book/readRecord/ReadRecordModels.ets`；`operator invoke`→`invoke`；java.time→本地日期工具 |
| `usecase/RelocateMarkingTargetUseCase.kt` | 46 | `usecase/RelocateMarkingTargetUseCase.ets` | 嵌套 `Candidate`/`Target`/`Match`→顶层 `RelocateMarkingCandidate`/`RelocateMarkingTarget`/`RelocateMatch` |
| `usecase/VerifyBookmarkTargetUseCase.kt` | 52 | `usecase/VerifyBookmarkTargetUseCase.ets` | sealed interface + data object/data class→抽象基类 + 4 个子类（`BookmarkTargetVerdict*`），`kind` 保留变体名 |
| `usecase/ApplyBookshelfAutoGroupPlanUseCase.kt` | 60 | `usecase/ApplyBookshelfAutoGroupPlanUseCase.ets` | suspend→async；`require`→`throw new Error(msg)`；data class `copy`→逐字段复制 |
| `usecase/SaveBookContentProcessUseCase.kt` | 71 | `usecase/SaveBookContentProcessUseCase.ets` | B1：`Result<T>`→Promise reject；GSON→JSON.stringify（null 不写）；Uuid→`util.generateRandomUUID`；常量按字面量 + 上游锚 |
| `usecase/AddBookUseCase.kt` | 80 | `usecase/AddBookUseCase.ets` | B2：数据层缺口走构造注入端口（见下节）；`currentSettings` 属性→`currentSettings()`；`matches`→全串匹配 helper |

## AddBook 数据层缺口（写域外，按接口注入 + 登记）

产品树内缺口均不在本批写域（`data/**` / `entry/src/main/ets/domain/model` 实体），按构造注入端口交付；接线时由装配层提供适配：

| 上游调用 | 产品端口（`AddBookUseCase.ets`） | 缺口事实 |
|---|---|---|
| `BookRepository.getBook(bookUrl)` | `AddBookBookRepositoryPort.getBookByUrl` | 产品 `BookRepository` 已有 `getBook(bookUrl)`，适配即可 |
| `BookRepository.getBook(name, author)` | `AddBookBookRepositoryPort.getBookByNameAuthor` | 产品 `BookRepository` 接口无此重载（`BookDaoImpl.getBookByName` 已在） |
| `BookRepository.insert(book)` | `AddBookBookRepositoryPort.insert` | 产品 `insert` 返回 `Promise<number>`，端口同形 |
| `BookRepository.insertChapters(*chapters)` | `AddBookBookRepositoryPort.insertChapters(bookUrl, chapters)` | 产品签名带 `bookUrl`（`BookRepository.ets:44`） |
| `BookRepository.getMinOrder()` | `AddBookBookRepositoryPort.getMinOrder` | 产品已有 |
| `BookSourceRepository.getBookSourceAddBook(baseUrl)` | `AddBookBookSourceRepositoryPort.getBookSourceAddBook` | 产品 `BookSourceRepository` 接口无此方法（`BookSourceDaoImpl.getBookSourceAddBook` 已在） |
| `BookSourceRepository.getHasBookUrlPattern()` | `AddBookBookSourceRepositoryPort.getHasBookUrlPattern` | 产品 `BookSourceRepository` 接口无此方法（`BookSourceDaoImpl.hasBookUrlPattern` 已在） |
| `BookSourcePart.getBookSource()`（同步） | `AddBookSourcePartPort.getBookSource(): Promise` | 产品 `BookSourcePart` 实体无此方法；本端 DAO 为异步 |
| `Book.migrateTo(newBook, toc, replace, convert)` | `AddBookBookMigrationPort.migrateTo` | 产品 `Book` 实体无 `migrateTo`；`MangaReaderActionRepository.migrateTo` 已有等价静态实现，接线时适配 |
| `WebBook.getBookInfoAwait / getChapterListAwait` | `AddBookWebBookPort` | 同 `ChangeBookSourceUseCase` / `RefreshTocUseCase` 的窄口做法 |
| `NetworkUtils.getBaseUrl` | `service/source/BookSourceUtils.ets#getBaseUrl` | 产品无 `utils/NetworkUtils.ets`，README/WebDav 已复用该实现 |

## 平台替身 / 偏差登记（B 档）

- **GSON → JSON 写出**（`SaveBookContentProcessUseCase.ets` 私有 toAnchorJson/toActionJson）：按上游 data class 声明顺序赋键、
  null 字段不写（对齐 Gson 默认 `serializeNulls=false`）；场景按解析后的字段对比（不比较键序）。
- **Uuid.random() → `util.generateRandomUUID(true)`**：本端既有口径（`HighlightRule.ets:10` / `SaveMarkingUseCase.ets:237`）。
- **Result<T> → Promise reject**：对齐 `AiTextGateway` 等既有 Promise 化约定。
- **BookContentProcess 常量**：产品实体未导出 `KIND_AI_CLEAN` / `SOURCE_AI` / `STAGE_CONTENT` / `TARGET_SELECTION` 等常量，按字面量 +
  上游锚使用（与 `BookContentProcessEngine.ets` 同口径）。
- **BookSourcePart.getBookSource 同步→异步**：属平台形态映射（`AddBookSourcePartPort`）。

## 场景表（6 场景 / 128 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s01_read_record_overview` | 35 | DAY/WEEK/MONTH/YEAR/ALL 五周期：totalTime/readingDays/totalBooks/finishedBooks/readingBooks、dailyTimeData 补零、topBooks 前 N、dailyTopBook、allReadTimes/allReadCounts（非法日期过滤与 ALL 口径） |
| 02 | `s02_relocate_marking_target` | 11 | 唯一最优（前后文 +4/+4 分）、平局返回 null、跨候选平局、前后文单价、空白 selectedText、无命中、非重叠出现、emoji UTF-16 位置 |
| 03 | `s03_verify_bookmark_target` | 10 | 源指纹优先于标题、空/空白 storedBookUrl 跳过源校验、target null 跳过标题校验、空白 storedChapterName 跳过、TitleMismatch |
| 04 | `s04_apply_bookshelf_auto_group_plan` | 8 | normalize 组名 trim 截 24、同名组合并、重复/空组丢弃、ignoredBooks 去重且排除已分配、reuseExisting；execute 空组抛错且不调网关 |
| 05 | `s05_save_book_content_process` | 16 | replace/delete 动作、normalize 选中/替换文本、anchor/action JSON 字段、默认/自定义 kind+source+元数据、sortOrder、错误两条（空选中/未变化） |
| 06 | `s06_add_book` | 48 | 新书按源加架（minOrder-1）、已存在 URL 跳过、空行/非法 baseUrl/无斜杠 URL、正则兜底（null/异常/非法正则/子串不匹配/全串匹配）、同书 migrateTo 链路、目录失败与 info 失败被 runCatching 吞掉、无源跳过 |

## 期望值推导（关键条目）

| 条目 | 期望 | 上游依据 |
|---|---|---|
| s01 `MONTH|stats` | `totalTime:270,readingDays:4,totalBooks:4,finishedBooks:2,readingBooks:2` | `GetReadRecordOverviewUseCase.kt:40-69`（周期按过滤后 details 汇总；finished 三条同时成立；readingCount 与 latestRecords 交集） |
| s01 `ALL|stats` | `totalTime:1699,readingDays:8,totalBooks:8,finishedBooks:3,readingBooks:2` | 同文件 `:25-45`（ALL 不过滤 details；totalTime 用 latestRecords） |
| s01 `YEAR|dailyTimeData` | 12 个月份，`2024-03-01:270` | 同文件 `:92-103`（年按月补零） |
| s02 `c02_tie_ambiguous` | `null` | `RelocateMarkingTargetUseCase.kt:18-19`（最高分不唯一不返回） |
| s02 `c10_emoji_context` | `0:2` | 同文件 `:22-42`（UTF-16 下标 + 前/后文各 +4） |
| s03 `v05_source_precedence` | `SourceChanged|stored=u1` | `VerifyBookmarkTargetUseCase.kt:41-43`（源校验先于标题） |
| s04 `p02.error` | `No applicable grouping plan` | `ApplyBookshelfAutoGroupPlanUseCase.kt:18`（normalized groups 为空 require 失败） |
| s05 `r02_delete.action` | `type=delete|replacement=null|text=null` | `SaveBookContentProcessUseCase.kt:45-49`（替换文本归一为空走 delete） |
| s05 `r04_empty_selected.error` | `Selected text is empty` | 同文件 `:32-35` |
| s06 `a03_baseurl_invalid_skipped` | 3 次 `getBook(url=...)`、仅无斜杠 https 发起 `getBookSourceAddBook` | `AddBookUseCase.kt:30-35` + `NetworkUtils.getBaseUrl` |
| s06 `a04_regex_fallback_match` | 选中 `srcP5`，`srcP6`（子串 `match`）不被选中 | `AddBookUseCase.kt:37-49`（`bookUrl.matches(pattern.toRegex())` 要求全串匹配） |
| s06 `a05_existing_book_migrate` | `Book.migrateTo(old=BookM,new=BookM,toc=3,replace=false,convert=1)` + insert + insertChapters 3 章 | `AddBookUseCase.kt:57-70` |
| s06 `a06_chapter_failure_run_catching` | 第一章目录失败后仍继续，`result=1, progress=1` | 同文件 `:57-77`（`kotlin.runCatching` 吞单条异常） |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/domain-b4 --refs .tmp-work/refs --json --timeout 180000

# 仅当需要重算 golden 时（先跑 prepare，把 pin commit 的 10 文件闭包落到 refs 下）
node cases/domain-b4/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/domain-b4/closure \
  --main .tmp-work/refs/domain-b4/closure/Main.kt \
  --manual-extractions cases/domain-b4/manual-extractions.json \
  --out out/case/domain-b4/golden --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=128`；`apk2hap case` 三 stage PASS。
重算 golden 后把 `out/case/domain-b4/golden/golden.json` 拷回 `cases/domain-b4/golden.json`（提交物是 case 目录这一份）。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/domain-b4/golden.json` | `2853e02755e3aa6656b0b6363214c7022cf40fdf2a6a9b940e60aa9913ca2f32` |
| `cases/domain-b4/harness/Main.kt` | `9b3bec2b1770bce205c324b9e432463722330da8750d0b78e9cc36b83689d0fe` |
| `cases/domain-b4/manual-extractions.json` | `017e5c6e7be74ed1ab52e3a2f8ee1556e6ea2ca8d455064bc274e9fb7483f406` |
| `cases/domain-b4/src/prepare.mjs` | `fe2b8e83a6070db83d144863b1ff014094119f3a416a97211956ffcfb945da67` |
| `cases/domain-b4/src/scenarios.ts` | `6b92f8a17a8389da1d4e80cc3204d8245a93ee45c04d0723f0ac2026cd72fcd8` |
| `cases/domain-b4/case.json` | `33f77e348714a1fc8cca85248a6fb0e99944d3944a3426e1e94f49670e1c725e` |

## 去重与 import 收口（§5.1 替换即删除）

- 删除：`entry/src/main/ets/ui/book/readRecord/ReadRecordOverviewUseCase.ets`（旧位置 188 行）——同 PR 归位到
  `domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets`，不留两套。
- 改 import：`ui/book/readRecord/ReadRecordOverviewScreen.ets:12` 改 import 规范路径；`ui/book/readRecord/verify/check-readrecord-logic.mjs`
  的复制路径与 import 路径同步改；`ui/book/readRecord/README.md` 对照表改规范路径。
- 其余 5 个 usecase 均为新落盘规范路径，未发现既有同名/内联实现（`find-reuse.mjs` 6 项均未登记族；`domain/**` 属 §5.1 白名单）。

## 转写面（重要）

- 6 个目标全部落到同名路径 `.ets`，无未转文件。
- `GetReadRecordOverviewUseCase` 为归位（旧 ui 文件删除），逻辑复用原 188 行实现并纳入本批 golden 对拍；`ReadRecordModels.ets` 留在 ui
  （上游同样把 `ReadPeriod` / `ReadBookRanking` / `ReadRecordOverviewUiState` 定义在 `ui/book/readRecord`）。
- `AddBookUseCase` 的数据层/平台缺口按端口注入并登记（见上节表）；接线与真实仓储实现不在本批写域。
- 未接线说明：除 `GetReadRecordOverviewUseCase` 已被 `ReadRecordOverviewScreen` 引用外，其余 5 件按 1:1 面落盘，产品 UI 调用点接线归后续卡片
  （同 domain 批 1 的交付口径）。
