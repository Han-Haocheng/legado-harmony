# manga 接线计划：不可达簇分析与第一批接线

- 日期：2026-12-01
- 树：`feat/m1-integration @ 2c4036e`（工作树 `.dsh-ops/worktrees/m1int`；改动前构建态 BUILD SUCCESSFUL）
- 状态：`1–`5 为**实测数字 + 判定**；`6 为本轮**实际改动**（工作区未提交，提交由 Lead 做）
- 原始数据：`.tmp-work/deadcode-after-batchB.json`（`scripts/deadcode-reachability.mjs --json` 的产物，`.tmp-work/` 不入库）
- 复算命令（Lead 跑）：
  1. `node scripts/deadcode-reachability.mjs --json --out .tmp-work/reach-now.json`
  2. `node scripts/deadcode-clusters.mjs --in .tmp-work/reach-now.json`（本轮新增，见 `6.2）

## 1 口径，以及一个必须先破的误判

**可达/不可达口径**（`scripts/deadcode-reachability.mjs`）：入口 = `pages/Index.ets` + `entryability/EntryAbility.ets`
+ `main_pages.json` 注册页 + `module.json5` 的 `srcEntry` + 代码里的字面量动态引用（worker 路径 / `import('...')`），
从入口做 import 图 BFS；未被触达的 `.ets` 即「不可达」。实测：**总 1027 个 `.ets` / 可达 760 / 不可达 267（47,228 行）**。

**「依赖它但可达的文件数」恒为 0，不能当接线距离用。** 只要有一个可达文件 import 它，BFS 就会把它标成可达——
这是定义的直接推论。实测 267 个文件**全部**是 0（逐条 `reachableImporters` 为空，不是采样）。所以任务书里
「依赖它但可达的文件数（即差多少就接上）」这个量在口径上不可用；改用下面四个可复算的替代量
（`scripts/deadcode-clusters.mjs` 输出）：

| 量 | 定义 | 它能回答什么 |
| --- | --- | --- |
| `reachableImported` | 簇成员 import 的**可达**文件去重数 | 这簇已经挂在产品核心上多少（越大越「只差一个入口边」） |
| `membersImportingReachable` | 簇内至少 import 了一个可达文件的成员数 | 有多少成员已经站在可达边界上 |
| `mentionedByReachableFiles` / `mentionedByDistinctFiles` | 成员导出名被多少**可达**文件按名字提到（注释/字符串也算） | 「差一条 import」的候选集；**有误报，需人工判读** |
| `orphanRoots` | 簇内没有其它不可达文件 import 它的成员数 | 簇内的「入口级」文件（编排者通常在这里） |

## 2 簇分组（267 文件 / 47,228 行）

| 簇 | 文件 | 行 | 引可达 | 含可达成员 | 被提及(条/源) | 孤儿根 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| manga/translation | 78 | 22,572 | 28 | 12 | 8 / 22 | 21 |
| readaloud | 16 | 1,837 | 5 | 9 | 8 / 12 | 8 |
| rss | 5 | 232 | 9 | 5 | 0 / 0 | 5 |
| ai | 4 | 870 | 18 | 4 | 2 / 4 | 2 |
| other | 164 | 21,717 | 91 | 93 | 51 / 132 | 108 |
| **合计** | **267** | **47,228** | — | — | — | — |

### 2.1 other 簇按目录细分（前 12）

| 目录 | 文件 | 行 | 引可达 |
| --- | ---: | ---: | ---: |
| domain/usecase | 42 | 7,508 | 25 |
| data/repository | 37 | 5,776 | 59 |
| domain/gateway | 25 | 762 | 10 |
| feature/reader | 16 | 1,569 | 3 |
| domain/model | 15 | 1,117 | 3 |
| data/entities | 5 | 261 | 1 |
| service/jsengine | 3 | 1,649 | 4 |
| ui/theme | 3 | 396 | 1 |
| help/storage | 2 | 553 | 4 |
| service/backup | 2 | 337 | 1 |
| ui/book | 2 | 295 | 7 |
| 其余 12 个单文件 | 12 | 1,494 | — |

`other` 里最值得注意的不是行数，而是「名字被可达文件大量提到却没人 import」的条目：
`service/backup/model/ConfigValue.ets`（30 个可达文件提到）、`constant/AppPattern.ets`（20）、`help/audio/TTS.ets`（20）。
这三条是**重复定义**（可达侧各有一份等价常量/类型），不是缺接线——接它们等于删重复，不属于本轮。

## 3 manga/translation 簇：入口候选与上游调用点

判「入口候选」用两个证据：簇内入度为 0（孤儿根，说明它不被同簇文件 import）+ 上游有对应装配/调用点。

| 本端文件 | 行 | 角色 | 上游调用点 | 现状 |
| --- | ---: | --- | --- | --- |
| `ui/book/manga/MangaReaderView.ets` | 883 | 阅读页（屏本体） | `ui/book/manga/MangaReaderScreen.kt`（2,493 行） | **已可达**，`MainNavGraph.ets:340` 路由 |
| `ui/book/manga/MangaPageSpread.ets` | 182 | 双页拼版纯函数（`buildMangaSpreads`） | `MangaReaderScreen.kt:1160-1165` | 不可达；`MangaReaderView` 只在注释里提到它（D1） |
| `data/repository/manga/DefaultMangaReaderSession.ets` | 520 | 阅读会话实现 | `MangaReaderViewModel.kt:51`（注入 `sessionFactory`） | 不可达；无构造点 |
| `domain/gateway/MangaReaderSessionFactory.ets` | 13 | 会话工厂端口 | `di/appModule.kt:468`（`factory<MangaReaderSessionFactory>`） | 不可达；`AppModule` 无 getter |
| `data/repository/manga/translation/MangaTranslationRepository.ets` | 2,280 | 翻译编排（簇内最大） | `di/appModule.kt:431`（`single<MangaTranslationGateway>`） | 不可达；文件头自述 **25 项 TODO**（像素 15 / 端侧模型 2 / AI 7 / DAO 1） |
| `data/repository/manga/translation/MangaPageComposer.ets` | 1,190 | 版面合成 | 同目录 6 处（`MangaContainerGeometry.kt:123`、`MangaLetteringGeometry.kt:26` 等） | 不可达；依赖像素层 |
| `domain/usecase/TranslateChapterUseCase.ets` | 651 | 整章翻译用例 | `ui/book/read/ReadBookViewModel.kt:121`（书籍阅读页，不是漫画页） | 不可达；屏未接 |
| `data/model/MangaFooterConfig.ets` | 48→97 | 页脚配置模型 | `MangaReaderViewModel.kt:1043/1057/1429` | **本轮已接**（见 `6） |

结论：manga 簇的**用户可达入口只有一个**——阅读页 `MangaReaderView`（已可达）。
其余入口候选分两支：**渲染支**（`MangaPageSpread`，纯函数已移植、零外部依赖）与**翻译支**
（`MangaTranslationRepository` → `MangaPageComposer` → 端侧模型，被能力阻塞）。

## 4 接线缺口表

| 簇 | 上游屏已移植？ | 缺 UI 入口 | 缺 DI 装配 | 缺数据通路 | 本轮判定 |
| --- | --- | --- | --- | --- | --- |
| manga/translation | **是**：`MainNavGraph.ets:340` → `MangaReaderRouteScreen`；`MangaConfigScreen` 可达 | **是**：双页 spread 渲染路径未接（D1）；翻译叠加层无入口 | **是**：`AppModule` 缺 `MangaTranslationGateway` / `MangaReaderSessionFactory` getter（已有 4 个仓储 getter：`AppModule.ets:744/1411/1450/1505`） | **是**：翻译 25 TODO + `UnavailableMangaModelGateways`（OCR/视觉/修复三个 gateway 恒不可用） | **页脚持久化可闭合（已接）**；双页渲染下一批；翻译被外部能力阻塞 |
| readaloud | 是：`ReadAloudRouteScreen`（28,973 B）+ `ReadAloudViewModel` 可达 | 否（入口已在） | 否（UI 直连 DAO） | **是**：16 件是 `domain/model/readaloud` 的 1:1 层，可达侧用的是旧副本 `model/audio/ReadAloudTypes`（`PrepareChapterSpeechPlanUseCase.ets:30` 自述「ContentSplitPolicy 现有两份」） | 只能「换实现」，**不产生新的用户可见行为** |
| rss | 是：`RssHomeView` / `RssFavoritesView` / `RssSourceView` 可达 | 否 | 否 | **是**：5 个仓储是 DAO 的薄包装（43–59 行），屏直接调 DAO（`RssReadModel.ets:21-25`、`RssSourceView.ets:14`） | 接线只改分层，**用户行为不变** |
| ai | 是：`AiChatRouteScreen` 可达（未注入端口时显示「AI 数据层未就绪」占位） | 否 | **是**：生成端口由宿主装配，`AiChatGenerationUseCase` 只被注释提到、无人 import | 部分（`AiChatRepositoryPort` 已是真实实现） | 需要宿主装配生成端口，不是纯接线 |
| other | **否**（164 件无对应屏） | 是 | 是 | 部分 | 不在第一批 |

## 5 接线优先级

判据（任务书给定）：**上游有对应屏且该屏已移植** → 接线后立刻能被用户用到。按此排序：

1. **manga/translation（本轮）** —— 唯一同时满足「屏已移植 + 缺口可闭合 + 依赖已就绪」的簇。屏是阅读页本身，
   缺口有两个可闭合项：页脚持久化（本轮接）、双页 spread 渲染（下一批）。翻译支被端侧模型阻塞，不能算「可闭合」。
2. **readaloud** —— 屏已移植，但 16 个死件是**同一功能的第二份实现**，接线是替换而非新增，用户看不到差别。
3. **rss** —— 屏已移植，5 个死件是分层包装，接线后用户行为完全不变。
4. **ai** —— 屏已移植但缺宿主装配的生成端口，属「装配」不是「接线」。
5. **other** —— 无对应屏，接线等于新做页面。

**为什么不选「行数最多/看起来最像大工程」的翻译支**：`MangaTranslationRepository` 2,280 行里 25 项 TODO
全是像素层与端侧模型（ONNX/MLKit/Paddle），`MangaConfigScreen.ets:36` 也明确写着翻译组整组暂不渲染。
接上去只能得到「能编译、点了没反应」的假入口，违反任务书第 6 条。

## 6 第一批实际接线：页脚配置持久化（manga 簇）

### 6.1 上游链路

| 环节 | 上游位置 | 行为 |
| --- | --- | --- |
| 读 | `ui/book/manga/MangaReaderViewModel.kt:1429`（`readSettings`） | `GSON.fromJsonObject<MangaFooterConfig>(settings.footerConfig)`，失败取默认 |
| 写 | `MangaReaderViewModel.kt:1040-1060`（`updateFooterSetting`） | 反序列化 → 改一项 → `settings.copy(footerConfig = GSON.toJson(config))` |
| 落盘 | `data/repository/MangaSettingsRepository.kt:43/93` | `PreferKey.mangaFooterConfig` |
| 模型 | `data/model/MangaFooterConfig.kt`（16 行，9 个可变字段） | `@Keep data class` |

### 6.2 本端改动（工作区未提交）

| 文件 | 行 | 改动 |
| --- | --- | --- |
| `entry/src/main/ets/data/model/MangaFooterConfig.ets` | 33–81（文件 48 → 97 行） | 新增 `fromJson`（空串/坏 JSON/缺字段回退默认，未知字段忽略）、`toJson`（9 字段、声明序，与 GSON 同形）、`boolOf`/`intOf` |
| `entry/src/main/ets/ui/book/manga/MangaReaderContract.ets` | 14（import）、106（注释）、137–142（`MangaReaderSettings.from` 应用） | 打开书时把 `footerConfig` 反序列化进 `MangaReaderSettings` 的 4 个页脚开关 |
| `entry/src/main/ets/ui/book/manga/MangaReaderModel.ets` | 21（import）、340 / 364（两处调用）、462–487（`persistFooterBool`） | 页脚开关改动 → 读 `MangaSettings.footerConfig` → 改一项 → 写回（`SettingsGateways.manga.update`，落 `PreferKey.mangaFooterConfig`） |
| `entry/src/main/ets/ui/book/manga/MangaSettingsView.ets` | 8（注释）、300（文案） | 去掉「只对当前会话生效」，改成「改动立即写回全局设置，重开/重启后保持」 |
| `entry/src/main/ets/ui/book/manga/PORTING.md` | 91、92、`4.3（新增）、`4.2 表删掉「页脚配置持久化未接」行 | 文档口径与代码一致 |
| `scripts/deadcode-clusters.mjs` | 新增（约 200 行） | `1 口径的可复算工具（簇聚合 + 接线距离指标） |

字段映射（与上游 `updateFooterSetting` 的 when 分支一一对应，本端设置面板只暴露 4 项）：

| 本端设置键 | `MangaFooterConfig` 字段 | 上游键 |
| --- | --- | --- |
| `HIDE_FOOTER` | `hideFooter` | `HIDE_FOOTER` |
| `HIDE_CHAPTER_NAME` | `hideChapterName` | `HIDE_CHAPTER_NAME` |
| `HIDE_PAGE_NUMBER` | `hidePageNumber` | `HIDE_PAGE_NUMBER` |
| `HIDE_PROGRESS` | `hideProgressRatio` | `HIDE_PROGRESS` |

其余 5 个字段（`hideChapterLabel`/`hideChapter`/`hidePageNumberLabel`/`hideProgressRatioLabel`/`footerOrientation`）
类里保留并参与往返，但本端设置面板没有对应行，因此不会写入非默认值——以后加行不需要改 JSON 格式。

### 6.3 证据

1. **类型检查**（SDK `ohos-typescript` 4.9.5，`/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/build-tools/ets-loader/node_modules/typescript`，
   自建 Program + 自定义 `.ets` 模块解析；脚本 `.tmp-work/ets-typecheck.cjs`，未入库）：
   - 同一根集（3 个改动文件）**改动前 3081 条 / 改动后 3081 条**，去掉行号后的诊断消息 **diff 为空**；
   - 3 个改动文件**自身诊断 0 条**（3081 条全部落在被 import 的既有文件上，绝大多数是 ArkTS `TS28040` 的「Function may throw」提示）。
   - 基线树用 `git archive HEAD entry/src/main/ets` 导出到 `.tmp-work/base-tree` 复算，未改动工作区。
2. **阳性对照**（证明检查器不是 fail-open）：往副本注入 `const wrong: string = this.hideFooter;` 与 `this.notAField`，
   得到 `TS2322 Type 'boolean' is not assignable to type 'string'` 与 `TS2339 Property 'notAField' does not exist`，两条都落在注入行；
   干净文件 0 条。
3. **行为**（`.ets` 复制成 `.ts` 在 Node 跑，只证明 ETS 语义、不是 ArkTS 运行时）：JSON 往返 **6/6 PASS**——
   9 字段/声明序、空串与 `null` 回退、坏 JSON 不抛、缺字段取默认 + 未知字段忽略、往返保真、
   字符串化布尔/数字宽松还原。脚本 `.tmp-work/rt/test.mjs`。

### 6.4 为什么这一条算「真实用户路径」而不是假调用

用户动作：阅读漫画 → 顶栏「设置」→「页脚」→ 拨 4 个开关中的任一个 → 关书/重启 → 重进同一本书。
落点：`MangaReaderModel.updateBoolSetting` 是设置面板 `switchRow` 的真实回调（`MangaSettingsView.ets:305-312`），
写回的是全局 `MangaSettings`（`PreferKey.mangaFooterConfig`），下次 `MangaReaderSettings.from` 读回。
没有新增空转调用，也没有为了「让它可达」而造的入口。

## 7 还差什么（按可闭合度排序）

1. **双页 spread 渲染（D1，下一批首选）**：`MangaPageSpread.ets` 182 行纯函数已就位（`buildMangaSpreads`/`isDoublePageActive`/
   `mangaSpreadReconcileTarget`），缺的是 `MangaReaderView` 的 Swiper 按 spread 索引渲染 + 宽页左右半页。
   额外缺口：`MangaPageItem` 没有宽高字段，`aspectRatios` 只能从 `Image.onComplete` 量测得到
   （上游由 Coil 给），所以「宽页拆分」要么先只做相邻页配对，要么补一层量测缓存。
2. **阅读会话层（不建议现在接）**：`DefaultMangaReaderSession`（520 行）+ `MangaReaderSessionFactory`（13 行）无人构造，
   上游在 `MangaReaderViewModel.kt:51` 注入。但本端 `MangaReaderView` 走的是 `MangaChapterPageLoader` 直连，
   接会话 = **替换**现有数据路径（翻页/预取/进度全改），属重构不属接线。
3. **翻译支**：25 项 TODO + `UnavailableMangaModelGateways` 恒不可用 + `MangaConfigScreen.ets:36` 整组未渲染。
   要接先要端侧模型运行时（ONNX/MLKit/Paddle），不是接线问题。
4. **AppModule 缺的两个 getter**：`MangaTranslationGateway`（上游 `di/appModule.kt:431`）与
   `MangaReaderSessionFactory`（上游 `di/appModule.kt:468`）。**本轮没加**——加了也没有真实调用方，
   等于再造一批死代码，违反任务书第 6 条。

## 8 未验证项

- **hvigor 构建未跑**（任务书要求由 Lead 跑）；本轮只做了 ohos-typescript 类型检查 + Node 行为测试。
- **真机/模拟器点检未做**：页脚开关「改 → 关书 → 重开」的实际持久化、以及跨进程重启后的读回，需要在设备上确认。
- **UI 文案改动未做视觉核对**：`MangaSettingsView.ets:300` 的说明文字换成新口径，未截图核对排版。
- **`scripts/deadcode-clusters.mjs` 未接门禁**：只是分析工具，没进任何流水线。
