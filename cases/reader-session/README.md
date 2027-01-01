# reader-session —— model 批 M-4：阅读会话桥接（1 文件）

来源：任务卡 #651（承接 #632 侦察 §2.6 / §4 M-4）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。
本 case 接续既有同名切片（原 11 场景 / 13 项）：按 §5.1 就地改为「pin 真身 golden + 产品 .ets 重放」，不新增第二份；
旧 `src/readerSessionStore.ts`、`src/replay.ts`、`src/store-only/readerSessionStore.ts` 与根 `prepare.mjs` 已删除。

## 证据边界

- golden 由 pin commit 的 `model/ReaderSession.kt`(138) + `data/entities/BookProgress.kt`(21) 真身编译执行产出。
- 边界替身 4 个文件（`manual-extractions.json` 内联注入）：`kotlinx.coroutines.flow`（SharedFlow/StateFlow 最小面）、
  `io.legado.app.model.ReadBook`（含 `CallBack` 与受控 mutator）、`io.legado.app.model.LegacyReaderSnapshot`、
  `io.legado.app.data.entities.Book`。
- 重放驱动产品 `.ets`（复制为 `.ts`）`LegacyReaderSession`；`ReadBook` 未移植（D 档，M-6 待裁），由重放内的 `ReplayReadBook`
  按 Kotlin 替身语义实现 `ReaderSessionHost` 端口。证明范围止于替身语义，**不等于**真实 `ReadBook`（2,196 行）行为。
- 事件总线 `ReaderSessionEventFlow` 是 SharedFlow 的替代：无订阅者即丢弃；未建模 `extraBufferCapacity=16` 的缓冲、挂起 collect 与背压。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `model/ReaderSession.kt`(138) + `data/entities/BookProgress.kt`(21)（import 依赖，用于 `sureNewProgress` 事件携带） |
| 闭包 | `minimal`：2 文件，从 pin commit 的 git blob 就位到 `${refs}/reader-session/closure` |
| 边界 stub | 4 个（`stubs/*.kt` 保留为文档镜像；真源为 `manual-extractions.json` 内联 content） |
| 场景 | **11 个场景 / 13 项** |
| 转写产物 | `entry/src/main/ets/model/ReaderSession.ets`(251 行) |
| 期望数字 | fidelity **100%（13/13 项、11/11 场景）**；case 三 stage PASS |

## 上游 → 产品对照（1 文件 / 138 行 + 边界类型）

| 上游声明 | 产品落点 | 形态映射 |
|---|---|---|
| `sealed interface ReaderSessionEvent` 四变体 | `ReaderSession.ets` 的 `ReaderSessionEventStateInvalidated` / `ReaderSessionEventChapterListRequested` / `ReaderSessionEventBookChanged` / `ReaderSessionEventNewProgressAvailable` | data object / data class → 平铺顶层类（带 `kind` 区分），与 `CacheDownloadModels` 的 sealed 变体同口径 |
| `interface ReaderSession` | `ReaderSession` 接口 | `state: StateFlow<LegacyReaderSnapshot>` → `state` 当前快照 + `subscribeState`；`events: SharedFlow` → `ReaderSessionEventFlow` |
| `class LegacyReaderSession` | `LegacyReaderSession` | 委托全局 `ReadBook` → 构造/`installReaderSessionHost` 注入 `ReaderSessionHost` 端口；`ReadBook.CallBack` 成员逐名保留 |
| `LegacyReaderSnapshot`（声明在 `ReadBook.kt:112`） | 同文件导出类 | 7 字段 + 默认值逐字对齐；M-6 落 `ReadBook.ets` 时从这里 import，禁止再写一份 |

## 平台替身四档登记（第四档：平台替身）

| 上游依赖 | 本端形态 | 可证范围 | 失效范围 |
|---|---|---|---|
| 全局单例 `ReadBook`（未移植） | `ReaderSessionHost` 端口 + `installReaderSessionHost(host)` | 委托方法名/参数/副作用顺序（register 先通知旧持有者等由宿主实现，重放替身对齐 stub） | 真实 `ReadBook` 的持久化、目录加载、朗读/渲染回调 |
| `StateFlow<LegacyReaderSnapshot>` | `get state()` + `subscribeState(listener)` | 当前快照投影（不维护竞争副本） | StateFlow 去重、collector 挂起 |
| `MutableSharedFlow(extraBufferCapacity=16)` | `ReaderSessionEventFlow`（`subscribe` / `tryEmit` / `droppedCount`） | 无订阅者丢弃、有订阅者按订阅顺序投递 | 缓冲溢出语义、线程竞争、背压 |

## 场景表（11 场景 / 13 项）

| 场景 | 项 | 断言的行为 |
|---|---|---|
| `s1_initial_state` | 1 | `state` 直接投影宿主快照（attach 前可读） |
| `s2_emit_before_subscribe` | 1 | 无订阅者时 `tryEmit` 丢弃（`subs=0`、`dropped=1`） |
| `s3_two_events` | 1 | `upMenuView`→StateInvalidated；`notifyBookChanged`→BookChanged |
| `s4_chapter_list` | 1 | `loadChapterList(book)` 事件携带 `Book` |
| `s5_new_progress` | 1 | `sureNewProgress(progress)` 携带 `BookProgress` |
| `s6_second_attach` | 1 | 第二次 `register` 先对旧持有者发 `notifyBookChanged` |
| `s7_detached` | 1 | `detach` 后旧会话冻结、新持有者继续收事件 |
| `s8_move_and_viewport` | 2 | `moveToChapter` / `updateViewport` 委托并刷新快照 |
| `s9_next_prev` | 2 | 末章 `nextChapter` 失败不发布；`previousChapter` 成功并触发 `upMenuView` |
| `s10_is_current` | 1 | `isCurrentBook` 委托宿主按 bookUrl 判定 |
| `s11_empty_state` | 1 | 清空书后快照归一（`bookUrl=null`） |

## 复现

```bash
apk2hap case --case cases/reader-session --refs .tmp-work/refs --json
node cases/reader-session/src/prepare.mjs --refs .tmp-work/refs
apk2hap gen-golden --lang jvm --src .tmp-work/refs/reader-session/closure --main .tmp-work/refs/reader-session/closure/Main.kt --manual-extractions cases/reader-session/manual-extractions.json --out out/case/reader-session/golden --json
node --experimental-strip-types cases/reader-session/src/scenarios.ts
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `golden.json` | `b8e0770de2506708592921c4eb924dce0ddf07d102e4420763281762d1fc236b` |
| `harness/Main.kt` | `5cc1376822f895807a90a3d4bbb4fa9576323ca036bff36527b124fd26b643ea` |
| `manual-extractions.json` | `3969d381126d1884fd73b86b9b00a9939a87c7e5d6135578e5e0e7c9c4550487` |
| `src/prepare.mjs` | `51dc5bcbb1d52b25194dec20bf6fd45ee4d59946bfb8aab49db47e634ada3454` |
| `src/scenarios.ts` | `fe40cae5b209e3b838834aa6b7a51469e4651f7d3f2d9aa55dbd63866bc3b6c3` |
| `case.json` | `33c026fce53778abdb086ba0c602ffd51bc9fedecb283c5e317054460cf4a54f` |
| 产品 `ReaderSession.ets` | `d7fcdc5a3dd254494482dfca750485df283e162cdeb905330d8533d90c5b2086` |

## 未验证风险

1. 真实 `ReadBook` 未移植：`ReaderSessionHost` 端口的实现尚不存在，产品内暂无调用方，`LegacyReaderSession` 构造时必须注入 host 或先 `installReaderSessionHost`。
2. `LegacyReaderSnapshot` 暂由 `ReaderSession.ets` 承载（上游声明在 `ReadBook.kt:112`）；M-6 落 `ReadBook.ets` 时必须改为 import，不得另写一份。
3. 事件流未建模缓冲/背压/多订阅者挂起；真实 SharedFlow 为 per-owner `factory` 单订阅者场景。
4. 产品树尚无 import 接线，可达性未在本次构建验证（Lead 统一全量构建复核）。
