# cases 登记册（apk2hap 已完成的 S 档切片）

> 本文件由案例产物与实测命令生成，**只读登记**：数字均来自 `cases/<id>/case.json`、`golden.json`、`README.md`
> 与 `apk2hap case --case <abs>/harmony/cases/<id> --refs <abs>/.tmp-work/refs --json` 的实际输出，不含估算。
> **工具形态（2026-11-28）**：apk2hap 已是全局 CLI（`~/.local/bin/apk2hap`，仓内无副本）；外部语料需
> `APK2HAP_CODE_ROOT` 指向自造数据根，见 `docs/facts/apk2hap-tool-feedback.md` P0-1。
> 采集：2026-11-23（首版）；**重算：2026-11-29 全量复核到 53 条**（同日并入 `epub-book-info`，提交 `d06852de7`）——按 `prepare.mjs` 枚举切片、逐份重读
> `golden.json` 的场景数与 `pages` 项数、逐条取 golden 的 sha256 前 8 位；首版 26 条的数字未变。
> 收录范围：`cases/` 下除 `js-ts`、`js-ts-yoga`、`legado` 三个既有非 JVM 案例、以及共享桩库 `_shared-stubs`
> （见文末 ④）之外，**三件齐备**（`prepare.mjs` + `case.json` + `golden.json`）的全部已完成切片；
> `read-record-repository-repair` 已于 2026-11-29 收口入库（提交 `2dcd6659c`），计入本表；本表 53 条 = 门禁池 53 条。

## 登记表

| case id | 层归属 | 上游入口 | 闭包 files/loc | 场景数 | 断言项数 | fidelity | golden sha256 前 8 | adapt 残留 | ROI autoLines/setupCost | diff 阶段 | 备注 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `ai-chat-repository` | 数据面* | `data/repository/AiChatRepository.kt`（135） | 6 / 471† | 13 | 13 | 100% | 49f2f1dc | 0 | 1 / 566 ✗ | 否 | 缩根 `--root app`；9 个边界 stub |
| `ai-message-parts` | 数据面* | `domain/model/AiMessageParts.kt` | — | 11 | 11 | 100% | d880ac23 | 0 | 1 / 463 ✗ | 否 | 缩根 `--root app` |
| `ai-sse-utils` | 数据面* | `data/repository/ai/AiSseUtils.kt`（121） | 14 / 2167‡ | 11 | 11 | 100% | 3ce5c680 | 0 | 74 / 1216 ✗ | 否 | 扣 tools 污染 2 条 359 行；18 stub |
| `ai-task-manager` | 数据面* | `domain/usecase/AiTaskManager.kt`（145）+ AiArtifact（36）+ AiArtifactGateway（24） | 3 / 205‡ | 10 | 32 | 100% | 923f5c75 | 0 | — | 否 | 扣 tools 污染 2 条 40 行；4 stub |
| `book-group-repository` | 数据面 | `data/repository/BookGroupRepository.kt` | — | 10 | 14 | 100% | b69ab73e | 0 | — | 是 | 缩根；M1 数据层第一批 |
| `book-image-file-store` | 数据面* | `help/book/BookImageFileStore.kt`（223）+ coupled BookExtensions（748） | 2 / 971‡ | 16 | 36 | 100% | 48f3a1af | 0 | — | 否 | repo 级 autoConvertible 13.1% < 15% |
| `book-knowledge-repository` | 数据面* | `data/repository/BookKnowledgeRepository.kt`（142） | 4 / 582‡ | 12 | 13 | 100% | a03711ef | 0 | — | 是 | 缩根；含 diff 阶段 |
| `book-source-repository` | 数据面* | `data/repository/BookSourceRepository.kt`（216 / 42 方法）+ BookSourceDao（419）+ AppPattern（76） | 3 / 711† | 16 | 73 | 100% | d3d2f8a4 | 0 | — | 是 | 人写移植（工具口径闭包 21 文件 > ≤20 自动线，按 s-tier 步 3d 处置）；closure-min 14 `.kt`（7 边界桩 + 3 共享桩 + Main.kt）；未覆盖：SourceHelp 删除行为/事务、`cnCompare` 中文分组序 |
| `cache-download-repository` | 数据面* | `model/cache/CacheDownloadRepository.kt`（108） | 9 / 3552‡ | 9 | 9 | 100% | e3fe6a50 | 0 | 0 / 366 ✗ | 否 | 扣 tools 污染 3 条 347 行 |
| `cache-download-state-store` | 数据面* | `model/cache/CacheDownloadStateStore.kt`（162）+ CacheDownloadModels（77） | 2 / 239‡ | 10 | 11 | 100% | da4961fc | 0 | — | 否 | 最早样板（2 文件参照物） |
| `cast-markers` | 数据面 | `feature/reader/core/cast/CastMarkers.kt` | — | 17 | 231 | 100% | caaac135 | — | 0 / — | 否 | 判层第一层（Q2）；ROI 门 A 不过 |
| `cast-syntax-store` | 数据面* | `help/readaloud/cast/CastSyntaxStore.kt` | — | 9 | 9 | 100% | 94b82cdc | 0 | 0 / 286 ✗ | 否 | 缩根；重做已落盘，本轮补登记 |
| `check-book-content-quality-usecase` | 数据面* | `domain/usecase/CheckBookContentQualityUseCase.kt`（188） | 11 / 2466‡ | 13 | 34 | 100% | 77046001 | 0 | — | 是 | 缩根；含 diff 阶段 |
| `chinese-line-breaker` | 数据面 | `feature/reader/core/layout/ChineseLineBreaker.kt` | — | 19 | 205 | 100% | 3008a3c3 | — | 0 / — | 否 | 判层第三层（Q1 算位置），逐行 1:1 |
| `concurrent-rate-limiter` | 数据面* | `help/ConcurrentRateLimiter.kt`（140）+ ConcurrentException（8）+ NoStackTraceException（17） | 5 / 1590‡ | 13 | 13 | 100% | 9484af26 | 0 | 0 / 327 ✗ | 否 | include 3/165 + coupled 2/1425 |
| `coroutine` | 数据面* | `help/coroutine/Coroutine.kt`（254）+ ActivelyCancelException（12）+ LogUtils（148，coupled） | 3 / 414‡ | 12 | 18 | 100% | 33a212a8 | 0 | — | 否 | 扣 tools 污染 4 条 352 行 |
| `default-manga-reader-session` | 数据面* | `data/repository/manga/DefaultMangaReaderSession.kt`（447） | 4 / 655‡ | 12 | 27 | 100% | 5bc01833 | 0 | — | 是 | 缩根；含 diff 阶段 |
| `epub-bom` | 数据面* | `modules/book/src/main/java/me/ag2s/epublib/util/commons/io/ByteOrderMark.java`（Java，203） | — | 10 | 115 | 100% | 662967cb | 0 | 40 / — | 否 | Java 上游；javac golden；stubFiles 0 |
| `epub-book-info` | 数据面* | `model/localBook/EpubFile.kt` 的 `upBookInfo()`（266–292） | 11 / 2706† | 19 | 66 | 100% | bd46026e | 0 | — | 否 | 闭包 11 个真实 Java 源（2706 行）、stub 0；新增 `dc:creator` 读取链（`PackageDocumentMetadataReader.readMetadata` / `readCreators` + `DOMUtil`）；封面/打开链路/JSoup 分支未转写（README §5） |
| `epub-media-types` | 数据面* | `…/epublib/domain/MediaTypes.java` + MediaType.java + util/StringUtil.java（3 Java） | — | 9 | 368 | 100% | 2eda9dac | 0 | 40 / — | 否 | Java 上游 3 文件；javac golden |
| `epub-metadata` | 数据面* | `…/epublib/domain/`（9 Java 文件） | — | 15 | 293 | 100% | 0806cfcd | 0 | 40 / — | 否 | Java 上游 9 文件；javac golden |
| `epub-relator` | 数据面* | `…/epublib/domain/Relator.java`（enum，220 常量） | — | 7 | 921 | 100% | 219e4d64 | 0 | 40 / — | 否 | Java 上游；javac golden |
| `epub-string-util` | 数据面* | `modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java`（Java，305） | — | 12 | 132 | 100% | 77a853ca | 0 | 40 / — | 否 | Java 上游；javac golden |
| `http-tts-synthesis-limiter` | 数据面* | `help/readaloud/playback/HttpTtsSynthesisLimiter.kt` | — | 9 | 12 | 100% | 44f0fcb1 | 0 | — | 否 | 缩根 `--root app` |
| `latest-chapter-scheduler` | 数据面* | `model/LatestChapterTaskScheduler.kt`（126） | 1 / 126‡ | 10 | 17 | 100% | 09ae4de9 | 0 | — | 否 | 扣 tools 污染 1 条 29 行 |
| `local-character-resolver` | 数据面 | `help/readaloud/resolve/LocalCharacterSpeakerResolver.kt` | — | 15 | 29 | 100% | cbfc55d5 | — | 0 / — | 否 | 判层功能侧第一层（Q2） |
| `manga-export-writer` | 数据面* | `data/repository/manga/MangaExportWriter.kt`（142） | 1 / 142‡ | 12 | 33 | 100% | 3f4bada3 | 0 | — | 否 | 单文件闭包 |
| `okhttp-utils` | 数据面* | `help/http/OkHttpUtils.kt`（202）+ StrResponse（89） | 15 / 1939‡ | 18 | 18 | 100% | 2d509d35 | 0 | 0 / 1151 ✗ | 否 | 缩根；19 个边界 stub |
| `pdf-book-parser` | 数据面 | `model/localBook/PdfFile.kt` | — | 12 | 178 | 100% | 0b4ab947 | — | — | 是 | README 明示层归属数据面；PDF 解析 |
| `progress-manager` | 数据面* | `help/glide/progress/ProgressManager.kt`（107） | 5 / 1277† | 11 | 32 | 100% | 502bdeac | 0 | 17 / — | 否 | include 3/134 + coupled 2/1143 |
| `read-aloud-audio-store` | 数据面* | `help/readaloud/playback/ReadAloudAudioStore.kt`（157） | 7 / 1939† | 12 | 37 | 100% | 8dad176d | 0 | 2 / — | 否 | 扣 tools 污染 2 条（README 口径 7 文件） |
| `read-bookmark-delegate` | 数据面* | `ui/book/read/ReadBookmarkDelegate.kt`（187）+ ReaderBookmarkState（60）+ ReaderBookmarkBadge（41） | 11 / 5513‡ | 12 | 15 | 100% | 45f141c9 | 0 | 58 / 971 ✗ | 否 | 缩根；tools 污染 0 |
| `read-record-alias-delegate` | 数据面* | `ui/book/read/ReadRecordAliasDelegate.kt`（104）+ readRecord 实体 3（33/24/16） | 8 / 1936‡ | 12 | 15 | 100% | 9be6d0fd | 0 | 3 / 432 ✗ | 否 | 缩根；tools 污染 0 |
| `read-record-repository-codec` | 数据面* | `data/entities/readRecord/`（9 文件 / 201 行） | — | 5 | 30 | 100% | e5897bdd | 0 | — | 是 | 目录级闭包；Room 注解桩 |
| `read-record-repository-dao-stub` | 数据面* | `data/dao/ReadRecordDao.kt` | — | 4 | 17 | 100% | fdb5434e | 0 | — | 是 | DAO 桩面切片 |
| `read-record-repository-delete` | 数据面 | `data/repository/ReadRecordRepository.kt`（删除族） | — | 7 | 42 | 100% | 9ac4faf5 | 0 | — | 是 | 数据面切片；方法族子集 |
| `read-record-repository-progress-save` | 数据面 | `data/repository/ReadRecordRepository.kt`（保存族） | — | 9 | 46 | 100% | 89497267 | 0 | — | 是 | 数据面切片；方法族子集 |
| `read-record-repository-repair` | 数据面* | `data/repository/ReadRecordRepository.kt`（修复/巡检族） | 7 / 515† | 6 | 6 | 100% | 8ab2cedb | 0 | — | 是 | 17 个方法块逐字节切出（376 行）+ 实体 6/139；merge 三方法已由 `progress-save` 带入、不重复计数 |
| `read-record-repository-stats` | 数据面* | `data/repository/ReadRecordRepository.kt`（统计族） | — | 11 | 28 | 100% | 391a45ca | — | — | 是 | 方法族子集 |
| `read-settings-repository-defaults-a` | 数据面* | `data/repository/ReadSettingsRepository.kt`（默认值 A 组） | — | 2 | 234 | 100% | 24a7fc14 | 0 | — | 是 | 默认值分组 |
| `read-settings-repository-defaults-b` | 数据面* | `data/repository/ReadSettingsRepository.kt`（默认值 B 组） | — | 5 | 244 | 100% | d22ae07c | 0 | — | 是 | 默认值分组 |
| `read-settings-repository-writes` | 数据面 | `data/repository/ReadSettingsRepository.kt`（写路径） | — | 5 | 98 | 100% | 1e774820 | 0 | — | 是 | M1 数据层第一批 |
| `readaloud-segmenter` | 数据面 | `help/readaloud/segment/RuleBasedSpeechSegmenter.kt` | — | 16 | 40 | 100% | 83c18814 | — | 0 / — | 否 | 判层功能侧第一层（Q2） |
| `reader-paginator` | 数据面 | `feature/reader/core/layout/ReaderPaginator.kt` | — | 11 | 291 | 100% | 2f907e80 | — | 0 / — | 否 | 判层第三层（Q1 算位置），逐行 1:1 |
| `reader-session` | 数据面* | `model/ReaderSession.kt`（138）+ `data/entities/BookProgress.kt`（21） | 4 / 2870‡ | 11 | 13 | 100% | b8e0770d | 0 | 0 / 304 ✗ | 否 | coupled 含 ReadBook 2196 |
| `regex-cast-store` | 数据面* | `help/readaloud/cast/RegexCastRuleStore.kt`（317）+ CastPoolModels（67） | 9 / 1892‡ | 11 | 13 | 100% | 16e6d020 | 0 | — | 否 | package-complete 会膨胀到 366 文件 |
| `resolve-bookshelf-conflict-usecase` | 数据面* | `domain/usecase/ResolveBookshelfConflictUseCase.kt` | 13 / 4668† | 12 | 14 | 100% | f2895b14 | 0 | 1 / — | 否 | include 3/339 + coupled 10/4329 |
| `rss-repository` | 数据面* | `data/repository/RssRepository.kt`（160） | 18 / 5840‡ | 18 | 18 | 100% | 70fc45c5 | 0 | 1 / 642 ✗ | 否 | 缩根；tools 污染 0 |
| `rule-big-data-help` | 数据面* | `help/RuleBigDataHelp.kt` | 8 / 2481† | 12 | 31 | 100% | bfb15b5c | 0 | 2 / — | 否 | include 3/227 + coupled 5/2254 |
| `save-marking-usecase` | 数据面* | `domain/usecase/SaveMarkingUseCase.kt`（147） | 6 / 574† | 14 | 42 | 100% | 771b843d | 0 | — | 是 | 人写移植（闭包 22 文件 > ≤20 自动线、manualExtractions 13 命中 3d 硬闸，按 s-tier 步 3d 处置）；编译面 = 落盘 7 − GsonExtensions = 6 上游源 + harness；未覆盖：并发去重、真实 Gson 字节形态、CSPRNG uuid |
| `string-utils` | 数据面 | `utils/StringUtils.kt` | — | 15 | 77 | 100% | 946b2945 | — | 0 / — | 否 | 缩根；判层第一层（Q2） |
| `translation-cache-repository` | 数据面* | `data/repository/TranslationCacheRepositoryImpl.kt`（193） | 9 / 2574‡ | 10 | 10 | 100% | cd961843 | 0 | 3 / 554 ✗ | 否 | 扣 tools 污染 11 条 736 行 |
| `translation-manager` | 数据面* | `model/translation/`（包） | 10 / 3017† | 14 | 36 | 100% | 7749dbf6 | 0 | 21 / — | 否 | include 4/336 + coupled 6/2681 |
| `umd-reader` | 数据面* | `modules/book/src/main/java/me/ag2s/umdlib/umd/UmdReader.java`（9 Java 文件 / 1158 行） | — | 9 | 48 | 100% | f8170c08 | — | 0 / — | 否 | Java 上游；派单给的 lib/umdlib 路径不存在 |
| `whole-book-page-coordinator` | 数据面* | `ui/book/read/pageestimate/`（7 文件包） | 10 / 1649‡ | 12 | 32 | 100% | 4bb98658 | 0 | 56 / 658 ✗ | 否 | 扣 tools 污染 3 条 599 行 |
| **合计 55 条** | **数据面 55**（明示/推定拆分未复核） | — | — | **627** | **4451** | 100%（55/55） | — | 0（46/55 有记录） | 有数字 30（未复核）、门 A 通过 0 | 含 diff **16** | 2026-11-29 复核批 25 条 + 并入 `epub-book-info` 1 条 + 补登记 `read-record-repository-repair` 1 条 + **本轮新增 `book-source-repository` / `save-marking-usecase` 2 条**；前端面 0（`含 diff 16` = 12 条 7 stage + 4 条 6 stage，本轮逐条重数；`ROI 有数字 30` 的分子沿用上轮、**未复核**；明示/推定拆分仍未复核） |

**列口径**

- **层归属**：取各 case README 的判层节（`层归属：` / `判层：` 行）；无明示者按 `arkts-three-layer-spec.md` §2 的 Q1–Q3 推定，标 `数据面*`。
- **golden sha256 前 8**：`sha256sum cases/<id>/golden.json` 的前 8 位，用于识别 golden 版本。
- **场景数 / 断言项数**：`golden.json` 的场景数与该文件内 `pages` 条目总数。
- **闭包 files/loc**：取 `closure-report.json`（或 `closure-min.json`）的 `totals`，**扣掉被 `--root` 索引进来的
  `tools/arkts-port/cases/*/stubs/*` 条目**（备注列给出扣除量，‡ 标记）；无报告的 5 条取各自 README 范围节记载（† 标记）。
- **fidelity**：`verify-fidelity --json` 的 `fidelityPct`（本次全部 100%，`missingScenarios=0`）。
- **adapt 残留**：`out/case/<id>/adapt-report.json` 的 `residuals.length`（本次全部 0）。
- **ROI**：README「ROI 实测」节的 `autoLines / setupCost`；✗ = `autoLines ≥ setupCost` 不成立（未通过切片级 ROI）；
  `未测` = 该切片未跑 `transcribe-pack`，README 无 ROI 节，本表不填估算值。
- **diff 阶段**：`case.json` 的 stages 是否含 `diff`（含则 stage 数为 6，计数 `pass=6`）。

## ① 统计汇总

> **2026-11-29 全量重算到 53 条**：口径 = `cases/<id>/` 下同时有 `prepare.mjs`、`case.json`、`golden.json` 的目录；
> `_shared-stubs/`、`js-ts`、`js-ts-yoga`、`legado` 与夹具目录不计入。含 `prepare.mjs` 的目录 **53** 个，全部计入本表。
> `cases/*/case.json` 现 **56** 个，比表多的是非 JVM 案例（`js-ts` / `js-ts-yoga` / `legado`）；
> 工具 `case --list` 默认只列 31 条，加 `--cases-dir <repo>/harmony/cases` 才全量枚举，本表口径不依赖它。

| 指标 | 值 | 来源 |
|---|---|---|
| 登记 case 数 | **55**（2026-11-29 重算 + 本轮新增 2 条） | `cases/<id>/` 三件齐备 |
| 总场景数 | **627** | 各 `golden.json` 场景数求和 |
| 总断言项数 | **4451** | 各 `golden.json` 的 `pages` 求和 |
| 全 PASS | 本轮门禁 **53/53** `case.ts` PASS（`gate-b36.json`：`counts={ran:53,pass:53,fail:0,skippedCached:0}`，逐条 `status=PASS`、`pass=true`）；历史自记 27 条（26 条 2026-11-23 + `epub-book-info` 2026-11-29）与 25 条 README 自记另计，两个口径不合并；**本轮新增 2 条**按各自 case README 自记 `7/7`、`6/6` 全 PASS | `gate-b36.json` / `case.ts --json` |
| 含 diff 阶段 | **16** | `case.json` stages 含 `diff`（本轮逐条重数：12 条 7 stage + 4 条 6 stage）；旧 14 条的 `case.ts` 计数 11 条 `pass=7` / 3 条 `pass=6` 见 `gate-b36.json`，本轮新增 2 条自验 7/7、6/6 |
| fidelity 100% | **55/55**（27 条实测 + 28 条 README 自记） | `verify-fidelity` |
| adapt 残留 0 | **46/55**（9 条 README 未记该数字，表中标 `—`） | `adapt-report.json` / README |
| ROI 有数字条目 | **30/55**（门 A 通过 **0**） | README ROI 节；**分子沿用上轮、未复核**（`grep -l 'ROI 实测'` 只命中 18 条 README，无法复现 30 的口径），本轮新增 2 条无 ROI 实测节 |
| ROI 无数字条目 | **25** | README 无 ROI 节 |
| 层归属 | **数据面 55**（README 明示 / 依 `arkts-three-layer-spec.md` §2 推定 的拆分未随本次重算复核）；前端面 **0** | 各 case README 判层节 |
| 切片目录总数 | **55** 个含 `prepare.mjs`，全部计入本表（`cases/*/case.json` 58 个 = 55 + 非 JVM 三例） | `cases/*/prepare.mjs` |

逐条实测命令（可复算）：

```bash
cd <repo>/harmony
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}
"$APK2HAP_BIN" case --case "<repo>/harmony/cases/<id>" --refs "<repo>/harmony/.tmp-work/refs" --timeout 180000 --json
```

> **refs 是可再生 scratch，不入库**：热路径是 `<repo>/harmony/.tmp-work/refs`（本机即
> `/mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs`，可写）；仓库根 `/.refs` 已清到只剩 `m1/`
> 闭包，**只读、不要当写目标**。本文件与各 case README 的命令一律指向热路径。

实测汇总（2026-11-23 批次）：26 条 case.ts 退出码全为 0，counts 全为 `{fail:0, warn:0, skip:0}`（23 条 `pass=5`、3 条 `pass=6`）。
2026-11-29 只做登记重算：未重跑这 26 条，也未跑新增 25 条（不占编译资源）；新增条目的场景数、项数与 fidelity 均引自各自 case README 的记录。

本轮复核另抽样实测 3 条（不做全量重跑，避免与并行编译抢资源）：`ai-task-manager` `pass=true` `{pass:5}`、
`book-knowledge-repository` `pass=true` `{pass:6}`、`reader-session` `pass=true` `{pass:5}`；fidelity 分别为
32/32、13/13、13/13，与表内数字一致。

## ② 证据边界（统一声明）

以上 fidelity 100% 证明的是「**TS 转写与各 case 手写 stub 的语义逐项一致**」，**不等于**与原 Android 实现等价：

1. golden 全部由 `--manual-extractions` 的内联替身驱动（协程 `launch`/`StateFlow`、Room 实体与 DAO、okhttp3、gson、
   `android.util.Log`/`Base64`、文件系统等），替身语义与真实运行时不同（同步 vs 异步调度、内存 vs 落盘、
   假流 vs 冷流 collect 等）。每条 case 的 README「证据边界 / stub 语义声明」节是它的适用面。
2. L6b 类门禁（lint / reachability / build）全绿只说明「能编译、能装」，不得反推 L6a 行为等价；本表 fidelity 一列才是等价证据。
3. 本表不含真机、真实网络、真实 Room SQL、真实 SAF/文件落盘、真并发/取消的验证结论。

## ③ 已知阻塞（未进 `cases/`，只有 refs scratch `.tmp-work/refs/b2` 里的闭包产物）

| 切片 | 阻塞现状（证据） |
|---|---|
| `save-marking-usecase` | `closure-min.json`：**19 文件 / 2183 行**（include 7 / 808 行，coupled 12 / 1375 行 = 63%），耦合面是 8 个 rule 实体 + `BookMarking`/`BookMarkingGateway` + `FileDocExtensions`(439)/`UriExtensions`(360)/`StringExtensions`(209)；`.tmp-work/refs/b2/save-marking-usecase` 下**无 case 目录、无 golden、无 harness** → 未进入 L2a。入口 `SaveMarkingUseCase.kt` 仅 147 行，stub 面（含 gson/MessageDigest/Mac/Uuid）大于转写面 |
| `ai-image-repository` | `closure-min.json`：**20 文件 / 2720 行**（include 9 / 1182 行，coupled 11 / 1538 行），外部面为 okhttp3 全家（`Response`/`MediaType`/`RequestBody`/`Headers`）、`java.util.Base64`、`suspendCancellableCoroutine`，另有 `AiModels`(480)/`StrResponse`(89)/`GsonExtensions`(234)；**无 golden / harness**，未进 L2a |
| `book-source-repository` | `closure-min.json`：**18 文件 / 6155 行**，coupled **15 / 5748 行（93%）**——`ReadBook`(2196)、`AppDatabase`(489)、`BookSourceDao`(419)、`BookSource`(334)、`BaseSource`(352)、`AudioPlay`(481)、`NetworkUtils`(304)；include 仅 3 文件 / 407 行。触 Room/DAO/数据库/播放器，边界比重过高，**无 golden / harness**，未进 L2a |

三条均未产出 `case.json`，因此不在上表与统计内。解封方向：缩根重抽闭包，或先把 DB / 播放器 / 网络边界改成可注入契约再重估。

`cast-syntax-store` 的**在制重做已完成**（2026-11-29 复核：`case.json`、`golden.json`、`README.md`、`prepare.mjs` 齐备，
9 场景 / 9 项、fidelity 100%、adapt 残留 0），已补登记入表。

`read-record-repository-repair` 已于 2026-11-29 收口：`case.json` / `golden.json` / `README.md` / `prepare.mjs` 齐备
（6 场景 / 6 项、fidelity 100%、adapt 残留 0），已计入登记与统计。

## ④ 共享桩库 `_shared-stubs`（不计入 case 数）

`cases/_shared-stubs/` 不是某个切片的私有桩，而是**可被任意 case 引用的语义替身库**：调度顺序、虚拟时间、取消、
互斥、事务回滚、内存表读写都有真实可观测行为，不只用来骗过编译。

| 目录 | 用途 |
|---|---|
| `coroutines/` | `kotlinx.coroutines` / `.sync` / `.flow` 替身：虚拟时钟 + 就绪队列 + `Job`/`Deferred`、`launch`/`async`/`delay`/`withContext`、`Mutex`/`withLock`、`Flow`/`StateFlow` |
| `room/` | `androidx.room` 注解（编译期）+ `io.legado.app.stub.room` 运行时（`MemoryTable` 真实内存表、`StubRoomDatabase` 快照事务回滚；DAO 由 case 侧手写实现委托） |
| `gson/`、`okhttp/`、`hutool/` | 第三方符号替身（`com.google.gson.*`、`okhttp3.*`、`cn.hutool.core.codec.Base64`），与上游同签名的 Java/Java 桩，供含这些依赖的切片编译与取值 |
| `selftest/` | 10 个场景的自测 harness + 固定 `golden.json`，用来钉死上面这些替身自身的行为 |
| `README.md` | 支持矩阵（API / 语义 / 可观测点 / 未覆盖），以及引用方式与自测复跑命令 |

**引用方式**：case 的 `manual-extractions.json` 里用外部 `stub` 字段指向
`../../../_shared-stubs/<dir>/<file>.kt`（路径相对该 `manual-extractions.json` 所在目录解析），
而不是把桩复制进闭包——闭包保持干净、桩只有一份。

**当前状态（2026-11-23 核对）**：`coroutines/`、`room/`、`gson/`、`okhttp/`、`hutool/`、`selftest/` 已落盘；
**尚无 case 接入**（全仓 `manual-extractions.json` 未见 `_shared-stubs` 引用）；`selfcheck/` 目录本次核对时不存在。
官方 README 另记两点注意：`stub` 路径必须相对 `manual-extractions.json` 目录解析；
不要直接对 `cases/_shared-stubs` 整目录跑 `gen-golden`（会把未完成库一起编译，已在 `gson/JsonCodec.java` 上踩到非法 Unicode 转义），
自测应只镜像 `coroutines/ room/ selftest/` 三个目录。

---

`‡` 闭包值取自闭包报告 `totals` 并扣除 `tools/` 污染条目；`†` 闭包值取自该 case README 的范围节。
