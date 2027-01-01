# case: read-bookmark-delegate（S 档切片：阅读器书签域）

> **证据边界**：golden 由 10 个最小替身驱动（kotlinx.coroutines 同步调度、flow 同步有限序列、Mutex、Bookmark/Book 实体、
> BookmarkRepository、ReadBook、ReadBookEffect/Sheet、`io.legado.app.R`、`splitties.init.appCtx`）。
> 它证明「TS 转写与**替身语义**逐项一致」，**不等于**与真实协程/DataStore/Room 等价。
> 真实 `flowByBook` 的冷流重订阅与取消、`finally` 清理时机、Room SQL 都未验证。
>
> **model 批 M-4（#651）续接**：`ReaderBookmarkState.kt` 的转写体已从 case 内 TS 改为产品 canonical `entry/src/main/ets/model/ReaderBookmarkState.ets`；
> `src/readBookmarkDelegate.ts` 与 `src/replay.ts` 现在 import 产品 `.ets` 复制出的 `.ts`（prepare 落在 `.tmp/tree`），不再在本 case 内保留第二份状态实现。
> 产品文件实行 sha 钉（`prepare.mjs`）；证明范围仍止于替身语义——**不等于**真实 BookmarkRepository/Room 行为。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `ui/book/read/ReadBookmarkDelegate.kt`（187）+ `model/ReaderBookmarkState.kt`（60）+ `feature/reader/core/model/ReaderBookmarkBadge.kt`（41）+ `ReaderPageContext` 声明（`ReaderPageNavigator.kt:21-29`） |
| 闭包 | `minimal`，**缩根 `--root <repo>/app`**：`totals.files=11`（include 7 / coupled 4，5,513 行），`toolsPaths=0` |
| **转写面（重要）** | 只转写**书签域** 4 个声明（187+60+41+9 行）；闭包其余 826 行 `ReaderPage.kt`(449)、`ReaderPageNavigator.kt` 其余(283)、`ReaderSemanticLocation.kt`(41)、`ReaderEmphasisUnderlineRun.kt`(53) **未转写**——它们是分页/几何模型，delegate 只用到 `ReaderPageContext`，无调用关系 |
| 边界 stub | **10 个**：kotlinx.coroutines / flow / sync、Bookmark、Book、BookmarkRepository、ReadBook、ReadBookEffect+ReadBookSheet、R、appCtx |
| 注解剥离 | `ReaderBookmarkBadge.kt` 的 `androidx.compose.runtime.Stable` 属 `removableImports`（annotation-only）→ `--manual-extractions.replacements` 2 条剥离（导入行 + `@Stable`） |
| 场景 | **12 个场景 / 15 项** |
| 转写产物 | `src/readBookmarkDelegate.ts`（delegate/badge/页面上下文）+ `src/replay.ts`；`ReaderBookmarkState` 走产品 `entry/src/main/ets/model/ReaderBookmarkState.ets`(70 行) 真身重放 |
| 期望数字 | fidelity **100%（15/15 项、12/12 场景）**；adapt 残留 **0**；diff-gate `needs-review=0` |

## 复现

```bash
# case 全量（prepare 钉产品 sha + 复制产品 .ets→.ts → golden → replay → fidelity → adapt；闭包取仓内 refs/）
apk2hap case --case cases/read-bookmark-delegate --refs refs --timeout 180000 --json
# 期望 pass=true counts={pass:5,warn:0,fail:0,skip:0}

node scripts/gate-harmony-slice.mjs --case read-bookmark-delegate --refs refs --json
```

复现环境与 CLI 说明见 `docs/facts/case-readme-standard.md` §1。

## ROI 实测（切片级准入，decision-rules §3）

| 输入 | 值 | 来源 |
|---|---|---|
| `autoLines` | **58** | `transcribe-pack` summary（`auto=10`、`agentSlots=32`、`agentLines=998`、`androidApis=1`、`manualPoints=34`） |
| `manualPoints` | **34** | 同上 |
| `stubCount` | **10** | `manual-extractions.json` |
| `harnessLines` | **261** | `harness/Main.kt` |
| `closureFiles` | **11** | 缩根 `totals.files`（≤ 20 ✓） |

`setupCost = 261 + 20×10 + 15×34 = 261 + 200 + 510 = 971`

**判定：autoLines(58) ≥ setupCost(971) 不成立 → 不过 ROI。** `blockedFiles=0`；无 JNI/反射/原生依赖。
**处置**：系数 20/15 仍未校准（decision-rules §5）；本 case 由 Lead 指派（「工具给 verdict，人定」）作为**行为基线**，
不得当作 ROI 自动化样本。#24 反例清单建议补：58/971。

## 映射清单（`arkts-query --android`，索引 counts: api 10,919 / rules 7 / platform 4 / mappings 131）

| 符号 | 查询结果 | 归类 |
|---|---|---|
| `android.content.Context`（appCtx 边界） | → `common.UIAbilityContext`（architecture/inferred） | mapped |
| `androidx.compose.runtime.Stable` | 0 hit | unmapped（annotation-only，已剥离） |
| `androidx.room.Entity` / `PrimaryKey` | 0 hit | unmapped（Bookmark 是耦合边界，已 stub） |
| `kotlinx.coroutines.CoroutineScope` | 0 hit | unmapped |
| `kotlinx.coroutines.flow.Flow` | 0 hit | unmapped |
| `kotlinx.coroutines.sync.Mutex` | 0 hit | unmapped |

mapped **1** / manual-only **0** / unmapped **6**。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `golden.json` | `45f141c9186c50558eee84bcfddd9fda63025e333de37071e2238eaacca31b4d` |
| `src/readBookmarkDelegate.ts` | `3e9eee43c3dce9a7af5612105eed1b6356bc1502d89cbaeccea55136f56b091c` |
| `src/replay.ts` | `ca3b82b1c8fdf122678d107b7a6b4e4112ddf2a99bb4992919a350e20f706cef` |
| `src/store-only/readBookmarkDelegate.ts` | `3e9eee43c3dce9a7af5612105eed1b6356bc1502d89cbaeccea55136f56b091c` |
| 产品 `entry/src/main/ets/model/ReaderBookmarkState.ets` | `db5467a78f6ec9d76b7434381ee7f32bbf661f6a21b746070c01e533479a3e33` |
| `harness/Main.kt` | `c52ace03f3deee2087f82f13b2917e283cf473281c5c7897b1b23f9a40a393a4` |
| `manual-extractions.json` | `c98a229c4a3580f753d9a84780dc6773b998b3a3b6f0ffed4abf65326f9e748b` |
| `stubs/kotlinx_coroutines.kt` | `767aee8fb80b283d9f13251c132412cc2c8c1e28379c67621cdb4cee324ff479` |
| `stubs/kotlinx_coroutines_flow.kt` | `5a385e3218b7b303c2a6f78a9ae4a4f70f5822a8e24ba22a708108c2cd60c015` |
| `stubs/kotlinx_coroutines_sync.kt` | `8815df602ed8d425046ad60427df9c6c1a62d2d23771294701b21397a46be1b7` |
| `stubs/io_legado_app_data_entities_Bookmark.kt` | `0e38e5edb9abe3e3658126f3ea9f73b06b6de3242b59b559d7d4cad68760b0df` |
| `stubs/io_legado_app_data_entities_Book.kt` | `6a888b5ab56f10b0762a0a2d19adabc7ac33ef35512ea0a462e100b59a4854e9` |
| `stubs/io_legado_app_data_repository_BookmarkRepository.kt` | `c0801dab35e9e1c90b1c772d992e29df5eb2c108e2afefc4cdce6b4df1e98300` |
| `stubs/io_legado_app_model_ReadBook.kt` | `e39004ec640af33b09183dd03494a45a9685eeeb9bd6c9eee876b9d4a9dba5c2` |
| `stubs/io_legado_app_ui_book_read_ReadBookContract.kt` | `147ee9107b5b80d274f577d0b4e4b1e5a2043ed3be3f05f5093cfcba0460ced0` |
| `stubs/io_legado_app_R.kt` | `227063b81a8da9212cbe4f581b86a0b132ddb2c5614377c8a112df7c928a0046` |
| `stubs/splitties_init_appCtx.kt` | `77acf5393e9077f1ce2bf1a10d405368f2fa548701769b73559999214f6562da` |
| `prepare.mjs` | `af3aa3636a15e91a04ab1cf02e0470949f69940b05c66ac5fa0abde11c4e95f6` |

## 场景清单

| 场景 | 断言的行为 |
|---|---|
| `s1_start_flow` | 书签流 `null → 有书`：每次更新都发 `UpBookmarkBadge`；`ReaderBookmarkState` 在收集期可查（章内区间命中/越界/换书键失配）；`finally` 在流结束后清空快照 |
| `s2_start_null` | 只有 `null`：清空快照 + 发角标事件 |
| `s3_toggle_add` | 本页无书签 → 存一条：字段来自 `ReadBook`+`ReaderPageContext`，正文剥掉 `袮/꧁` 并 trim，toast 取 `R.string.bookmark_added` |
| `s4_toggle_delete` | 本页已有书签 → 只删离 `durChapterPos` 最近的一条（10/30/45，pos=42 → 删 45），toast 取 `bookmark_removed` |
| `s5_no_book` | 未开书 → 不查库、不发事件 |
| `s6_no_page` | 无画布页 → 不查库 |
| `s7_other_chapter` | 画布页不属于当前章 → 视为无当前页 |
| `s8_add_for_page` | 菜单加书签：草稿正文**不**剥占位符，只开 sheet 不写库 |
| `s9_open_editor` | 划词菜单：直接用调用方草稿开 sheet |
| `s10_save_delete` | `save`/`delete` 各落一次库并关 sheet |
| `s11_marks_stripped` | `toggle` 落库的 `bookText` 与原始 `page.text` 的对照 |
| `s12_badge_create` | 角标矩阵：无书签/滚动/尺寸 0 → null；命中时 left/top/width/height（density 2、sizeDp 8 → left 952、16×32）与小数密度截断（1.5×7 → 10） |

## 未验证风险（不属本 case 证据面）

1. **协程与 Flow 是同步替身**：`launch` 立即执行、`Flow` 是同步有限序列（`flatMapLatest` 用串接等价）、`Mutex.withLock` 直接执行；真实取消、重订阅、背压未验证。`start()` 的 `finally` 清理在本 case 里表现为「流结束后立即清空」，真实实现中流不结束。
2. **Room 仓储被进程内替身取代**：`flowByBook`/`getByChapterRange`/`save`/`delete` 只证明**调用序列与参数**，SQL 过滤、按页范围查询、唯一性都未验证。
3. `ReadBook`（2,196 行）只投影 `book`/`durChapterIndex`/`durChapterPos` 三个字段；`appCtx.getString` 与 `R` 用替身查表。
4. **闭包中 826 行未转写**（`ReaderPage`/`ReaderPageNavigator` 其余/`ReaderSemanticLocation`/`ReaderEmphasisUnderlineRun`）：属分页与几何模型，与书签域无调用关系；若要全闭包转写需另开切片。
5. TS 侧浮点按 Kotlin `Float` 语义用 `Math.fround` 折叠，打印用 `fstr` 补 `.0`（对应 Kotlin `Float.toString`）；只覆盖本 case 用到的取值。
6. 适配层：`adapt-arkts --ets` 仅改扩展名（`transforms=0`、`residuals=0`）；`diff-gate` 配对 1 对、0 变更、`needs-review=0`（`files=[]` 表示无 hunk）。
