# S 档候选的最小闭包规模矩阵

树 sha：harmony/ohos7 @ 5a12ab5c4｜日期：2026-11-23｜状态：实测｜覆盖：legado 37 个 splittable 候选

## 结论

1. **triage-boundary 的排序不能当排产顺序**：它按 loc 降序给出候选，而 loc 与切片成本不相关。实测最小闭包在 1–51 文件之间，最贵的三条（`CastRenderOptions` 51 文件、`BookCastStore` 41 文件、`LegadoDataUrlLoader` 26 文件）恰好排在候选表前列，最容易误选。
2. **最便宜的切片是 1–3 文件级**：`LatestChapterTaskScheduler`(1/126)、`MangaExportWriter`(1/142)、`CacheDownloadStateStore`(2/239)、`AiTaskManager`(3/205)、`Coroutine`(3/414)。第一条已完成的 `RegexCastRuleStore` 是 9 文件 / 1,892 行，属中位偏下。
3. `BookCastStore` 的闭包拖进 `ReadBook`、`BaseReadAloudService`（Android 前台服务）、7 个 settings gateway 与 Gson/Uri 扩展，stub 成本远高于其 371 行的体量；量产第一批不应从它开始。

## 测量方法（可复算）

```bash
node cli/extract-closure.ts --root <legado> --entry <候选路径> \
  --out /tmp/c2/<hash> --report /tmp/c2/<hash>.json --minimal-closure --json
```

候选名单来自 `node cli/triage-boundary.ts --root <legado> --json`（`candidates[].path`，共 37 条）。指标取报告里的 `files.length` 与 `sum(loc)`。

## 全表（files / loc / 文件）

| files | loc | 文件 |
|---|---|---|
| 1 | 126 | LatestChapterTaskScheduler.kt |
| 1 | 142 | MangaExportWriter.kt |
| 2 | 239 | CacheDownloadStateStore.kt |
| 2 | 971 | BookImageFileStore.kt |
| 3 | 205 | AiTaskManager.kt |
| 3 | 414 | Coroutine.kt |
| 4 | 2,870 | ReaderSession.kt |
| 4 | 582 | BookKnowledgeRepository.kt |
| 4 | 655 | DefaultMangaReaderSession.kt |
| 5 | 1,277 | ProgressManager.kt |
| 5 | 1,590 | ConcurrentRateLimiter.kt |
| 6 | 471 | AiChatRepository.kt |
| 7 | 1,939 | ReadAloudAudioStore.kt |
| 8 | 1,936 | ReadRecordAliasDelegate.kt |
| 8 | 2,481 | RuleBigDataHelp.kt |
| 9 | 1,892 | RegexCastRuleStore.kt（已完成） |
| 9 | 2,574 | TranslationCacheRepositoryImpl.kt |
| 9 | 3,552 | CacheDownloadRepository.kt |
| 10 | 1,649 | WholeBookPageCoordinator.kt |
| 10 | 3,017 | TranslationManager.kt |
| 11 | 2,466 | CheckBookContentQualityUseCase.kt |
| 11 | 5,513 | ReadBookmarkDelegate.kt |
| 12 | 1,130 | RhinoCompiledScript.kt |
| 13 | 4,668 | ResolveBookshelfConflictUseCase.kt |
| 14 | 2,167 | AiSseUtils.kt |
| 15 | 1,939 | OkHttpUtils.kt |
| 18 | 5,840 | RssRepository.kt |
| 18 | 6,155 | BookSourceRepository.kt |
| 19 | 2,183 | SaveMarkingUseCase.kt |
| 20 | 2,720 | AiImageRepository.kt |
| 22 | 2,980 | AiToolAwareGenerationUseCase.kt |
| 22 | 3,740 | HttpTtsAudioSynthesizer.kt |
| 23 | 2,103 | RhinoScriptEngine.kt |
| 23 | 7,433 | BgmSceneStore.kt |
| 26 | 8,065 | LegadoDataUrlLoader.kt |
| 41 | 10,941 | BookCastStore.kt |
| 51 | 10,238 | CastRenderOptions.kt |

## 后续排产建议

按 files 升序取前 5 条做第一批（1–3 文件级），把已完成的中位样本（9 文件）当对照；`BookCastStore`/`CastRenderOptions` 这类 ≥26 文件的留到有专门 stub 库之后再动。
