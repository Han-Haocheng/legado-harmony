# case: audio-play（听书队列数据面）

> **证据边界**：覆盖 `model/AudioPlay.kt`（481 行）中**可脱平台**的 8 段，48 items 逐项断言；
> **upData 签名（2026-12-03）**：`upData(book, chapterSize)` —— 上游 `AudioPlay.kt:87` 在方法内同步读 `bookChapterDao.getChapterCount`，本端 RDB 只有 Promise API，故查询上移到控制层、结果传入；`simulatedChapterSize` 仍按上游 `:88-92` 由 `book.readSimulating() ? book.simulatedTotalChapterNum() : chapterSize` 计算。
>
> **可见性对齐（2026-12-03）**：模型新增公开入口 `loadOrUpPlayUrl()`（上游 `AudioPlay.kt:141`）与私有 `upPlayUrl()`（`:214`）、公开 `play()/playNew()`（`:226/:234`），宿主端口同步加 `play/playNew`；上游 `loadPlayUrl` 是 `private`（`:152`），跨层只走公开入口，**未把私有方法改公开**。
> `service/AudioPlayService.kt`（755 行）为**控制层 + 平台层**，不产 golden（见判层表）。
> 机制：`src/audio-play-queue.ts` 是上游转写，Node 直接执行；只证明 ETS 语义等价，**不是 ArkTS 运行时等价**（AGENTS §7）。

## 判层（Q1–Q3，spec §2；Service 行按 Lead 2026-12-03 裁定改判）

| 层 | 上游内容 | 处理 |
|---|---|---|
| 数据面 1:1（本 case） | `PlayMode`+`next()`(:42-56)、`next()/prev()/skipTo()`(:307-380)、`isPlayToEnd()`(:372)、`addLoading/removeLoading`(:128-141)、`upData/resetData` 字段段(:167-206)、`changePlayMode()`(:85-90)、`saveRead()` 字段算术(:399-425) | 转写 `model/audio/AudioPlay.ets` + 48 items golden |
| 控制层（**逻辑一致，无 golden**；判据=功能点 + 可断言的操作结果） | `AudioPlay.kt` 的 29 个 fun：`play/pause/resume/stop/adjustSpeed/adjustGain/setTimer/addTimer/stopPlay`（startService 指令）、`register/unregister`、`loadPlayUrl`(WebBook)、`upDurChapter/saveDurChapter`(DAO+EventBus) | 不转写、不产 golden；接线卡按功能点核对 |
| 控制层 + 平台层（**逻辑一致，无 golden**） | `AudioPlayService.kt` **36 个 fun**（ExoPlayer 回调、通知、MediaSession、音频焦点、wakelock/wifi/电话监听、前台服务） | 改判依据：AGENTS §2「控制层 = 状态/动作/分支/调用顺序一致，不产 golden、不要求逐字」；硬造 golden 只能是 C 类替身自证，污染案例库。判据=功能点 + 点检（真机听书一次） |

## 平台调用计数（ArkTS 可行性）

| 计数 | 值 |
|---|---|
| `exoPlayer.*` / `AudioFocus*` / `AudioManager` / `MediaSession*` / `Context.` | 28 / 11 / 8 / 15 / 4 |
| 数据面 1:1 部分里的平台 API | **0** |
| 结论 | 数据面不逼 C 类替身；Service 层的音频输出/焦点/会话/通知属 **C 类替身**（鸿蒙 AVPlayer/AVSession/Notification），可证=指令接线与状态广播，失效=音质/焦点仲裁/后台保活/媒体按钮时序，需真机点检 |

## 外部依赖（本端已有 / 缺失）

| 类别 | 符号 |
|---|---|
| 已有（8） | `Book`、`BookChapter`、`BookSource`、`PlaybackTimer`、`ContentProcessor`、`WebBook`、`AnalyzeUrl`、`AppDatabase` |
| 缺失 | `EventBus`、`IntentAction`、`SourceCallBack`、`Status`、4 个 Book 扩展（`getBookSource/readSimulating/simulatedTotalChapterNum/update`）、**Book 访问器 `getPlayMode/setPlayMode/getReadSimulating/setReadSimulating/getAudioGain/setAudioGain`（上游 `Book.kt:225-240`、`:311-317`）**、`Coroutine`、`postEvent/startService/toastOnUi`、`BaseService`、`MediaHelp`、`ExoPlayerHelper`、`PlaybackCapsule*`、`ReadAloudOverlayWindow`、`MainActivity` |

## `.ets` ↔ case 对应表

| `model/audio/AudioPlay.ets` | case 场景 | 上游行 |
|---|---|---|
| `nextPlayMode(mode)` | S1:cycle / S1:ordinals | :48-55 / :42-56 |
| `AudioPlay.next()` | S2/S3（LIST_END_STOP 中间章、末章）、S4（SINGLE_LOOP）、S5（LIST_LOOP）、S6（RANDOM 范围与空区间抛错） | :337-380 |
| `AudioPlay.prev()` | S7:back / S7:first | :322-334 |
| `AudioPlay.skipTo(index)` | S8:ok / S8:over / S8:negative / S8:same-index | :307-320 |
| `isPlayToEnd(...)`、`AudioPlay.playToEnd()` | S9:end / S9:pos-short / S9:not-last / **S9:empty-audio-B** | :372-376 |
| `AudioPlay.addLoading/removeLoading` | S10 全部 | :128-141 |
| `AudioPlay.upData(book)` | S11 全部（含 `readSimulating` 分支与进度重置） | :167-176 |
| `AudioPlay.applyPlayMode(ordinal)` | S12 全部（0/2/3 有效，9/-1 越界保持） | :196-201 |
| `AudioPlay.changePlayMode()` | S13:change | :85-90 |
| `AudioPlay.applySaveReadFields(book, now)` | S13:fields / S13:changed-flag / S13:same-flag | :399-411 |

`AudioPlayHost` 是替身上游的平台出口（`stopPlay/loadPlayUrl/saveChapterRead/random/chapterCount/simulatedTotalChapterNum`），
case 里以同名回调注入；生产端由接线卡实现（**本轮不写**）。

## 转写面（重要）：未转写清单与理由

- `AudioPlay.kt` **29 个 fun 未转写**：`loadOrUpPlayUrl`、`loadPlayUrl`、`contentLoadFinish`、`upPlayUrl`、`play`、`playNew`、`upDurChapter`、`upLoading`、`pause/resume/stop`、`adjustSpeed/adjustGain/adjustProgress`、`setTimer/addTimer`、`stopPlay`、`saveRead`（落库段）、`saveDurChapter`、`playPositionChanged`、`register/unregister/registerService/unregisterService`、`resetData`（DAO/EventBus 段）。理由：控制层（startService/WebBook/DAO/EventBus/Context），只要求逻辑一致。
- `AudioPlayService.kt` **36 个 fun 全部未转写**：改判控制层（Lead 2026-12-03 裁定），判据=功能点 + 真机点检，不产 golden；硬造 golden 属 C 类替身自证。
- 上述未转写项**没有 golden 覆盖**，不得引用本 case 的 48 items 冒充其等价性证据。

## 复现

```
node cases/audio-play/run.mjs --json     # PASS 48 items
node cases/audio-play/run.mjs --update   # 冻结 golden.json（期望值快照）
```

变异对照：把 S5:wrap 期望 0 改成 1 → `pass=false, fail=1, drift=1`（实测）。

## 已知边界

- **B 类（照抄上游 bug）**：`isPlayToEnd(size=1,index=0,pos=0,audioSize=0) == true` —— 单章空音频被判「播完」并走 `playNew`。上游代码事实（:372-376），按 B 类保留，断言 `S9:empty-audio-B`。登记 `docs/known-deviations.md` B 类节由 Lead 另派。
- `RANDOM` 在 `size<=0` 时上游 `(0 until 0).random()` 抛异常，本端同样抛；`LIST_LOOP` 在 `size=0` 时 `% 0` 行为未定义，未断言。
- `.ets` 里 `status` 暂用 `number`(=0) 替代上游 `Status.STOP`（本端 `constant/Status` 缺失，见缺口清单）；`changePlayMode/applyPlayMode` 返回模式值便于断言，上游返回 Unit——属可断言性增补，不改语义。
## 上游访问器缺口与本轮修正（2026-12-03，构建红 3 条后）

**根因**：上一版 `AudioPlay.ets` 写了 `book.playMode` / `book.readSimulating`，两者**都不是上游 Book 实体字段**：

| 属性 | 上游真实位置 |
|---|---|
| `playMode` | 嵌套 `ReadConfig.playMode`（`Book.kt:502`），经 `Book.getPlayMode()/setPlayMode()`（`Book.kt:225-231`）转发 |
| `readSimulating` | 嵌套 `ReadConfig.readSimulating`（`Book.kt:486`），经 `Book.getReadSimulating()/setReadSimulating()`（`Book.kt:311-317`）与扩展 `Book.readSimulating()`（`BookExtensions.kt:734`）转发 |

本端：`ReadConfig` 字段齐（`data/entities/Book.ets:23`、`:43`、`:45`），但 `Book` 上**没有**对应访问器，只有 `readConfig: ReadConfig | null`（`Book.ets:263`）。（上一版把 `:23` 当成了 Book 字段，是错的：那是 `ReadConfig` 类。）

**处置（2026-12-03 arbiter 裁决后）**：改为**在 Book 上补齐成员访问器**（上游 38 个，见 `cases/book-readconfig/`），`AudioPlay` 直接 `book.setPlayMode()` / `book.readSimulating()`；下列两个 host 端口已移除，仅保留
`simulatedTotalChapterNum(book)` 供需要注入假日期的测试双使用。裁决前的过渡方案（端口注入）保留为历史记录：

| 端口 | 上游 | 实现端契约 |
|---|---|---|
| `readSimulating(book): boolean` | `BookExtensions.kt:734` | 读 `book.readConfig`；**null 视为 false** |
| `setPlayMode(book, playMode: number): void` | `Book.kt:225-227` | 写 `book.readConfig.playMode`（null 时跳过） |

**替身范围（C 类，需登记）**：可证 = 非 null `readConfig` 路径下与上游 getter/setter 同语义；失效 = `readConfig == null`（上游 `config` 非空，本端字段可空），此时 `readSimulating=false`、模式不落库 —— 本端受限，不是上游语义。

**上游 Book 存储字段 vs 本端（只列，未改 `Book.ets`）**：本端缺 `downloadUrls`、`folderName`、`lastChapterIndex`、`variableMap` —— 四者在 `Book.kt` 内均为计算属性（非存储列）；存储字段 41 个对齐，本端另有 `id`/`originName` 等鸿蒙侧增补。
