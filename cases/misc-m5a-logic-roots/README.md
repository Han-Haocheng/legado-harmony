# misc-m5a-logic-roots —— 其余逻辑根批 M-5a：B 档 3 件（书源校验服务 / 胶囊适配 / 规则导入基类）

来源：任务卡 #749（其余逻辑根批 M-5a；承接侦察 #708 `.tmp-work/misc-inventory.md` §2 批 M-5，按 2 卡拆分后的前半）；
上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品分支 `feat/issue-749-misc-m5a`，基线 `origin/main @ fbb60a8`（2027-01-02，M-4 #747 已合入）。
上游源码前缀为 `app/src/main/java/io/legado/app/`，本 case 产品落点覆盖 `service/`、`service/playback/`、`base/` 与导入状态（前缀 `entry/src/main/ets/`）。

## 被测面（3 上游文件 / 684 行 + 2 个支撑类型文件；16 场景 / 158 项）

| # | 上游文件 | 行 | 档 | 产品 .ets | golden 场景 / 项数 |
|---|---|---:|---|---|---|
| 1 | `service/BookSourceCheckService.kt` | 205 | B | `service/BookSourceCheckService.ets`（start/stop 入口、前台通知、唤醒锁、UseCase 驱动、完成/取消通知、销毁） | s01 1 + s02 2 + s03 9 + s04 9 + s05 6 + s06 4 + s07 6 + s08 10 = 47 |
| 2 | `service/playback/PlaybackCapsuleGatewayAdapter.kt` | 164 | B | `service/playback/PlaybackCapsuleGatewayAdapter.ets`（AudioPlay/ReadAloud 胶囊投影、prepare/clear、availability、togglePause/stop、ownership） | s09 5 + s10 9 + s11 8 + s12 6 + s13 16 = 44 |
| 3 | `base/BaseRuleViewModel.kt` | 315 | B | `base/BaseRuleViewModel.ets`（过滤/搜索/分组/多选、导入状态机、导出到 Uri、上传、事件队列） | s14 17 + s15 24 + s16 26 = 67 |
| 补 | `ui/widget/components/importComponents/ImportState.kt`（31 行，纯 Kotlin） | 31 | — | `ui/widget/components/importComponents/ImportState.ets`（ImportItemWrapper / ImportStatus / BaseImportUiState） | 由 s15 的 itemLines 覆盖 |
| 补 | `data/repository/UploadRepository.kt`（接口部分） | — | B | 复用既有 `data/repository/UploadRepository.ets`（接口；DirectLinkUpload 未移植） | 由 s16 的上传桩覆盖 |

合计 **16 场景 / 158 项**（`BookSourceCheckService` 47 + `PlaybackCapsuleGatewayAdapter` 44 + `BaseRuleViewModel` 67）：

- s01–s02：onCreate 前台通知字段快照；running 状态的 `progress_show` 文案与 `setProgress(total, completed, false)`。
- s03–s04：start 请求全链（IntentData 暂存键 → UseCase ids/keyword → 唤醒锁 acquire → 完成通知 → release → stopForeground(2) → stopSelf → 返回 2）；completed / cancelled 两种完成文案。
- s05–s08：缺请求键、空 Intent、stop 动作、未知动作、已 running 时忽略 start、onDestroy 的 cancel(107) 分支（未完成交校验收尾）。
- s09–s11：朗读/听书快照投影字段、进度夹取（300/200→1、5/0→1、-5/100→0）、章节标题命中条件、prepared 预备会话与 availability 清除、availability 等值更新不重算的上游怪癖、`clearPreparedAudioBook` 未命中不重算。
- s12–s13：`selectPlaybackCapsule` 播放优先/双暂停保留当前/停止回退、源归空时 `previous.copy(source=null,isPaused=true)` 保留最后字段、`togglePause` 三状态分支与 `ownsSelectedSession` 拦截、ReadAloud/AudioBook 的 stop。
- s14：`itemsFlow` 的 localItems 命中/回落、搜索/分组/搜索模式清键、多选/整选、本地重排越界不动、数据更新重算。
- s15：importSource 的 Loading→Success（New/Update/Existing、isSelected、oldData）→Error、`source` 原文保留、toggle/update/cancel、URL（`#requestWithoutUA` 去后缀 + UA='null'）、URI（content:// + file://）、纯文本直通。
- s16：exportToUri 空选/未知 id/双层 close/流为 null/生成抛错；uploadSelectedRules 空选/无匹配规则仍以 `[]` 上传/成功失败事件/isUploading 期值/无仓库直返。

## 同 PR 收口与复用核对（§5.1）

- `node scripts/find-reuse.mjs` 核对：BookSourceCheckService / PlaybackCapsuleGatewayAdapter / BaseRuleViewModel / ImportState / UploadRepository 动手前均未登记；`docs/facts/reuse-index.json` 登记 5 族（bookSourceCheckService / playbackCapsuleGateway / baseRuleViewModel / baseImportUiState / uploadRepository）。
- 替换即删除：旧 `service/audio/PlaybackCapsuleGateway.ets`（27 行仅记日志的替身）同 PR 删除；`feature/audio/AudioPlayCoordinator.ets` 改引 `service/playback/PlaybackCapsuleGatewayAdapter.ets`（构造注入 `readAloudSessionStore`），`prepareAudioBook`/`clearPreparedAudioBook` 调用点按网关接口约定接 Promise。
- 复用：`StartBookSourceCheckUseCase`（`domain/usecase/BookSourceCheckUseCases.ets`）、`BookSourceCheckGateway`（`domain/gateway/BookSourceCheckGateway.ets`）、`IntentData`（`help/IntentData.ets`）、`AppConst.channelIdBookSourceCheck`、`PlaybackCapsuleState` + `selectPlaybackCapsule`（`domain/model/PlaybackCapsuleState.ets`）、`ListUiState`/`SelectableItem`（`ui/widget/components/ListScaffold.ets`）、`StringExtensions#isAbsUrl/isUri` 直接引用既有 canonical，不另写第二份。
- 未碰：`entry/src/main/ets/di/AppModule.ets`（服务/基类暂无产品装配点，登记待接线卡）；`bridge/**`、`flutter_module/**`、`.github/**`。
- 依赖 M-1：`constant/EventBus|IntentAction|NotificationId|Status` 尚未合入 main（PR #726 仍冲突中），本 PR 以同值常量内联并保留 `utils/AppEventBus`（M-1 合入后仍可用其后向兼容别名）；M-1 落地后应改引 `constant/IntentAction`、`constant/NotificationId`、`constant/Status` 并删本文件内联常量。
- 产品调用点现状：`PlaybackCapsuleGatewayAdapter` 由 `AudioPlayCoordinator` 持有（可达）；`BookSourceCheckService` 与 `BaseRuleViewModel` 暂无产品调用点（死码，按待接线卡登记；接线后须重跑全量构建）。

## 四档登记（平台替身，完整表见 `docs/known-deviations.md`「其余逻辑根批 M-5a 四档登记」）

| 文件 | 替身 | 可证范围（golden） | 失效范围（未证/不承诺） |
|---|---|---|---|
| `service/BookSourceCheckService.ets` | Service/NotificationCompat/PowerManager/PendingIntent → `BookSourceCheckServiceHost`/`BookSourceCheckServiceContext`；BaseService 生命周期三行内联；R.string/drawable → 资源名；IntentAction/NotificationId 值内联 | s01–s08（47 项）：通知字段快照、进度/完成/取消文案、唤醒锁 acquire/release、stopForeground/stopSelf、UseCase 参数、return 值 | 鸿蒙真实通知/前台服务/唤醒锁；in-flight cancel 只置 active=false 不中断 Promise；只验 base 英文串；无产品调用点 |
| `service/playback/PlaybackCapsuleGatewayAdapter.ets` | 上游协程流 → 同步 refresh + subscribe；LiveEventBus 6 键 → AppEventBus；`ReadAloud.bookSession.book` → 注入 provider；Status 值内联；对象单例 → 产品单例实例 | s09–s13（44 项）：投影字段/夹取/章节命中、prepared/availability 流、select/fold 淡出保留、toggle/stop/ownership | 真实协程并发与 WhileSubscribed(5000)；LiveEventBus 异步/粘性；真实播放服务；无胶囊渲染方、控制层未投递事件；未注入 book 时书名为空 |
| `base/BaseRuleViewModel.ets` + `ImportState.ets` | StateFlow/Channel → 字段 getter + onChanged + drainEvents；launch/withContext → Promise；okHttp/Uri → `RuleViewModelPlatform`；BaseViewModel/Application 去掉；重载拆名 `filterDataByGroup`；sealed → kind | s14–s16（67 项）：过滤/搜索/分组/local、多选/重排、导入 Loading/Success/Error、URL/URI/纯文本、导出/上传各分支 | 真实 OkHttp/Uri/ContentResolver/上传端点；StateFlow/Channel 并发与背压；错误消息取 Error.message；无产品子类接线 |

## 证据边界

- golden 由 pin `2e2c63c3` 的 3 个目标 `.kt` + 12 个纯 Kotlin 依赖**真身**经 kotlinc 编译执行产出（`gen-golden` 两次 stdout 逐字节一致：`stable=true`、`runs=2`）；边界 stub 只在 `manual-extractions.json` + `cases/misc-m5a-logic-roots/stubs/`（49 文件：android.*、androidx.lifecycle、androidx.compose.runtime.Stable、androidx.core.app.NotificationCompat、androidx.core.net.toUri、com.jeremyliao.liveeventbus、kotlinx.coroutines(+flow/channels)、org.koin、splitties、FastDateFormat、io.legado.app 下的 R/BuildConfig/BaseService/BaseViewModel/Book/BookChapter/UploadRepository/ReadAloudSessionStatus/IntentExtensions/TextUtils/HttpStub/AudioPlay/ReadAloud/ReadAloudSessionStore/AudioPlayService/BaseReadAloudService/MainActivity/crypto/AppVariant + probe.Probe）。闭包自身不预置 stub。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 只改相对 import 后缀、纯值 enum 展开、接口名导入加 `type`、边界 import 映射到 `__stubs/*`：Book/AudioPlay/ReadAloud/AudioPlayService/BaseReadAloudService/AppEventBus/ListUiState/UploadRepository/@kit.ArkTS + 生成的 `__ua_name`/`__strings`；`replay-stubs/` 下 10 个同形替身）。被测 3 个产品文件与 ImportState/PlaybackCapsuleState/BookSourceCheckGateway/UseCases/IntentData/AppConst/StringExtensions/ReadAloudSessionStore 均为真身；协作方（AudioPlay/AudioPlayService/ReadAloud/BaseReadAloudService/AppEventBus/Book/UploadRepository/HTTP/Uri 流）是边界 stub。**证明的是本矩阵逐项同值，不是 ArkTS 运行时等价，也不是 Android 运行时等价。**
- 重放恒定性：Kotlin harness 的 `launch` 桩同步执行协程块；TS 侧重放在 `onStartCommand` 后 `await service.whenCheckSettled()` 收齐微任务，事件序列与 Kotlin 一致（acquire 同步 → check → notify → release → stopForeground → stopSelf）。
- 转写面（重要）：3/3 目标文件全部落盘同名 `.ets`（无未转目标文件）。平台边界新增 `BookSourceCheckServiceHost`/`BookSourceCheckServiceContext`/`BookSourceCheckIntent`/`BookSourceCheckNotification*`（同文件导出）、`RuleViewModelPlatform`/`RuleOutputStream`/`RuleBufferedWriter`（BaseRuleViewModel.ets 导出）与 `ImportState.ets` 的 ArkTS 映射（kind 标签）。
- 未入 golden 的面：`stop` 分支对 in-flight checkJob 的取消（需挂起协程）；`getString` 按系统 locale 的本地化；`UploadRepository.DirectLinkUploadRepository`（DirectLinkUpload 未移植）；`RuleViewModelPlatform`/`BaseRuleViewModel` 与产品真实消费方的接线；`BookSourceCheckService`/`BaseRuleViewModel` 无产品调用点（死码）。

## 受影响既有 case（同 PR 刷新并复跑）

无——`check-case-pin-drift --changed` 结论见 PR 正文（受改产品文件仅本 case 引用；旧 `service/audio/PlaybackCapsuleGateway.ets` 无既有 case 钉它）。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m5a-logic-roots --refs .tmp-work/refs --json --timeout 180000
node scripts/gate-harmony-slice.mjs --case misc-m5a-logic-roots --no-cache --json

# 单步（在仓根执行）
node cases/misc-m5a-logic-roots/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/misc-m5a-logic-roots/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m5a-logic-roots/golden.json --actual out/case/misc-m5a-logic-roots/actual.json --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=158`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/misc-m5a-logic-roots/closure --main .tmp-work/refs/misc-m5a-logic-roots/closure/Main.kt --manual-extractions cases/misc-m5a-logic-roots/manual-extractions.json --out out/case/misc-m5a-logic-roots/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/misc-m5a-logic-roots/golden.json` | `73a212cf4cca342c531f5baf5487a5fb50018fe4e5d4e4b4d17e6c991ef0165b` |
| `cases/misc-m5a-logic-roots/harness/Main.kt` | `e91d3ef53299ab02ec62b61b70bf7362dba0aca52b4036d3c7359848d865fee7` |
| `cases/misc-m5a-logic-roots/manual-extractions.json` | `46d79b4f828caec7c0735ab3a1a9bebf8dd82d9ba85eb527f5a930ed1a78e434` |
| `cases/misc-m5a-logic-roots/src/prepare.mjs` | `877888536f9bf1b3362850cca442dcb46c5671dfe26757be3531c8309e95e27c` |
| `cases/misc-m5a-logic-roots/src/scenarios.ts` | `ee65ebb355a65710e7baf8565747c37fead44f30f823c7a50179e8ff4781688f` |
| `cases/misc-m5a-logic-roots/case.json` | `e6300330c6690b4c96d61ed977a229b77b27237b10eb71004ab11fb0855841f0` |
| `entry/src/main/ets/service/BookSourceCheckService.ets` | `8b331fb3a1bd9238be938ecf83e68ee2a0cde4242e1afa83babe3ebe9252b23f` |
| `entry/src/main/ets/service/playback/PlaybackCapsuleGatewayAdapter.ets` | `505eabee8d4bf5a504bff8a3f0573885fb7e4d67937cc7dc422edab00c7d0e4e` |
| `entry/src/main/ets/base/BaseRuleViewModel.ets` | `6c0c39e9ff54769212f45ea399ef372c597d0375ba1f26677a69bd56b8722862` |
| `entry/src/main/ets/ui/widget/components/importComponents/ImportState.ets` | `1c17e069b6aec106fd0ebdf90bb34a3f6bd7d52908f9a4413e849fcab307c732` |
