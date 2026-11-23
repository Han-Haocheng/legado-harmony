# S 档切片级 ROI 扫描（工具 68cf797 起）

树 sha：`harmony/ohos7 @ 76434ee40`｜工具：`apk2hap @ e3cfd23`｜日期：2026-11-23｜状态：**实测**｜覆盖：35 个 splittable 候选

## 规则（已取代 15% 工程级硬停）

工具自 `68cf797` 起，自动转写准入改为**切片级 ROI**：

- `autoLines` = 闭包内 `kind∈{symbol,method}` 且 `automation∈{measured,inferred}` 的 import/调用行数（UI/Compose 不计）；
- `setupCost = harnessLines + 20 × stubCount + 15 × manualPointCount`；
- 准入：`autoLines ≥ setupCost` **且** `closureFiles ≤ 20`；
- 工程级覆盖率（legado 13.1% / `verdict=low`）**只作背景分布，不再是停止条件**。

## 扫描结果

| 指标 | 值 |
|---|---|
| 候选总数 | 35 |
| `closureFiles ≤ 20`（可进 ROI 评估） | **25** |
| `closureFiles > 20`（硬拒） | **10** |
| 通过 ROI（宽松假设 h=100, stub=2） | **0** |
| 通过 ROI（保守假设 h=200, stub=4） | **0** |

**结论：这条项目上没有任何切片能通过"自动转写"准入**。原因可量化：`manualPointCount` 普遍 37–87，`setupCost` 下限就已经 ≥ 15×37 ≈ 555 行，而 `closureFiles ≤ 20` 的候选里最高 `autoLines` 只有 88。

## 明细（35 条，按 setupCost 升序；setupCost 取 h=140、stub=0 的下限估计 `15×manualPoints+140`）

| 切片 | closureFiles | autoLines | manualPoints | setupCost 下限 |
|---|---|---|---|---|
| AiChatRepository.kt | 9 | 19 | 47 | 845 |
| AiImageRepository.kt | 22 | 99 | 87 | 1445 |
| AiSseUtils.kt | 16 | 88 | 77 | 1295 |
| AiTaskManager.kt | 6 | 28 | 39 | 725 |
| AiToolAwareGenerationUseCase.kt | 23 | 116 | 66 | 1130 |
| BgmSceneStore.kt | 25 | 121 | 86 | 1430 |
| BookCastStore.kt | 43 | 576 | 72 | 1220 |
| BookImageFileStore.kt | 3 | 0 | 7 | 245 |
| BookKnowledgeRepository.kt | 6 | 14 | 34 | 650 |
| BookSourceRepository.kt | 21 | 19 | 39 | 725 |
| CacheDownloadRepository.kt | 12 | 14 | 34 | 650 |
| CacheDownloadStateStore.kt | 4 | 31 | 16 | 380 |
| CastRenderOptions.kt | 53 | 681 | 109 | 1775 |
| CheckBookContentQualityUseCase.kt | 12 | 31 | 29 | 575 |
| ConcurrentRateLimiter.kt | 5 | 0 | 6 | 230 |
| Coroutine.kt | 7 | 14 | 34 | 650 |
| DefaultMangaReaderSession.kt | 9 | 37 | 52 | 920 |
| HttpTtsAudioSynthesizer.kt | 25 | 42 | 83 | 1385 |
| LatestChapterTaskScheduler.kt | 4 | 20 | 45 | 815 |
| LegadoDataUrlLoader.kt | 28 | 15 | 39 | 725 |
| MangaExportWriter.kt | 4 | 14 | 40 | 740 |
| OkHttpUtils.kt | 15 | 0 | 36 | 680 |
| ProgressManager.kt | 5 | 17 | 4 | 200 |
| ReadAloudAudioStore.kt | 8 | 6 | 18 | 410 |
| ReadBookmarkDelegate.kt | 15 | 76 | 71 | 1205 |
| ReadRecordAliasDelegate.kt | 10 | 17 | 37 | 695 |
| ReaderSession.kt | 4 | 0 | 6 | 230 |
| RegexCastRuleStore.kt | 11 | 36 | 37 | 695 |
| ResolveBookshelfConflictUseCase.kt | 15 | 15 | 37 | 695 |
| RssRepository.kt | 21 | 19 | 39 | 725 |
| RuleBigDataHelp.kt | 10 | 16 | 42 | 770 |
| SaveMarkingUseCase.kt | 22 | 44 | 64 | 1100 |
| TranslationCacheRepositoryImpl.kt | 11 | 17 | 45 | 815 |
| TranslationManager.kt | 13 | 39 | 41 | 755 |
| WholeBookPageCoordinator.kt | 13 | 76 | 60 | 1040 |

## 怎么用这份表

1. **不要再引用"13.1% → 停"**：工程级只作背景；停不停由切片 ROI 定。
2. **当前判定**：auto 通道 0 条通过；25 条 `closureFiles ≤ 20` 的切片应走**人工/语义转写**（就是已完成 7 条走的路：agentSlots 5–50、autoLines 0–36）。
3. **硬拒 10 条**（`closureFiles > 20`）：CastRenderOptions 53、BookCastStore 43、LegadoDataUrlLoader 26、BgmSceneStore 25、HttpTtsAudioSynthesizer 25、RssRepository 18… 不进自动通道，需要共享 stub 库才谈得上。

## 复现

```bash
node cli/triage-boundary.ts --root <legado> --closure-size --json   # 拿 closureFiles 与候选表
# 逐条：extract-closure --minimal-closure → transcribe-pack --json，读 summary.autoLines / manualPoints
```

原始表：`.refs/roi/table.tsv`（列：closureFiles / autoLines / manualPoints / 路径）。
