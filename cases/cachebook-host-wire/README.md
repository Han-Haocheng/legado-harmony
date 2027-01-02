# cachebook-host-wire —— CacheBookService 平台宿主接线（卡 A，issue #773；无 golden）

来源：任务卡 #773（只读分析 #772 卡 A）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
基线 `origin/main @ 5f846f25c7a79c31f6b4b74389faf1cca931c1c5`（2027-01-02）。上游源码前缀 `app/src/main/java/io/legado/app/`，
产品落点前缀 `entry/src/main/ets/`。

## 被测物（产品真身，非转写）

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/service/cachebook/CacheBookServicePlatform.ets` | 平台宿主：`CacheBookServicePlatformHost implements CacheBookServiceHost, CacheBookServiceContext`、`CacheBookNotificationBuilderImpl`、`CacheBookServiceDataPortImpl`（25,130 B / 634 行） |
| `entry/src/main/ets/service/CacheBookService.ets` | 端口接口唯一真源：方法清单由本 case 从该文件派生（Host 12 / Context 1 / DataPort 3 / Builder 10） |
| `entry/src/main/ets/di/AppModule.ets` | 组合根：import 宿主、静态槽位、init 构造宿主 + DataPort（绑定 `chapters`/`book`）、`CacheBook.install` 第 5 参 getter、`cacheBookServiceHost` getter |
| `entry/src/main/ets/entryability/EntryAbility.ets` | 通知动作回链：`onNewWant`（先 `super.onNewWant`）+ 冷启 `launchWant` → `CacheBookServicePlatformHost.dispatchWant` |
| `entry/src/main/ets/pages/FlutterHostPage.ets` / `pages/Index.ets` | `AppModule.init` 后调用 `AppModule.cacheBookServiceHost.drainPending()` 投递初始化前排队的动作 |
| `entry/src/main/module.json5` | `ohos.permission.KEEP_BACKGROUND_RUNNING` 权限（图表锚点） |
| `entry/src/main/resources/base/element/string.json` | 宿主 `getString` 的 base 6 项英文串（s2 从本文件派生期望值比对） |
| `entry/src/main/ets/data/dao/{BookChapterDao,BookDao}.ets`、`data/entities/{BookChapter,Book}.ets` | DataPort 真实现签名与实体字段（`chapterCount`/`insert`/`update`、`bookUrl`） |

## 证据边界（不许夸大）

- **无 golden**：本卡是平台边界接线卡——被测物是宿主（Android Service/NotificationCompat/PendingIntent/Runtime → 鸿蒙 API），没有上游 Kotlin 产物可对拍。按 AGENTS.md §2/§4.1 的「控制不产 golden」处置，本 case 只给可断言读数（`s1` 20 项 + `s2` 25 项 = 45 项）。
- **s1 只证明源码级读数**：判据是锚点存在、接口方法清单从 `CacheBookService.ets` 派生后全覆盖、AppModule `CacheBook.install` 第 5 参非 `null`、`pages` 中 `drainPending()` 晚于 `AppModule.init`。不证明 Kotlin 语义逐位等价。
- **s2 是行为重放，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）：把宿主 `.ets` 逐字复制成 `.ts`（只把 import 指到替身 `__stubs.ts`）在 Node 驱动；替身面 = `notificationManager.publish/cancel` + `ContentType/SlotType`、`backgroundTaskManager.ContinuousTaskRequest`/`startBackgroundRunning`/`stopBackgroundRunning`/`updateDataTransferProgress`、`wantAgent.getWantAgent`、`hidebug.getAppVMMemoryInfo/getAppMemoryLimit`、`Logger`、`CacheBookService` 生命周期与 `CacheBookServiceIntent`/`CacheBookNotificationSpec`/`CacheBookRuntimeMemory`/`CacheBookPendingIntent`。**只证宿主编排与 spec 字段映射，不证真实通知栏、长时任务回执/保活、系统权限、用户通知开关。**
- **仅宿主层，下载未恢复**：`CacheBookModel.install` 仍无调用点；首次下载会在 `CacheBookModel.createRepository` 抛「CacheDownloadRepository 工厂未注入」。本 case 不证下载可用。
- **平台失效范围**（完整登记见 `docs/known-deviations.md`「CacheBookService 平台宿主接线四档登记」）：`smallIcon`/`visibility`/进度条无鸿蒙 `NotificationRequest` 对应字段（`progress` 以 `additionalText` 与 DATA_TRANSFER 长时任务进度呈现）；`getString` 仅 base 英文串不随 locale；`runtimeMemory` 为 VM heap 读数仅入诊断日志；`updateDataTransferProgress` 为 API 26.0.1，旧系统调用失败只记日志；设备点检未做。

## 复现

```bash
node cases/cachebook-host-wire/prepare.mjs                # 产品依赖 pin 校验（漂移即 exit 2）
node cases/cachebook-host-wire/verify.mjs --stage all --json  # s1 + s2
node scripts/gate-harmony-slice.mjs --case cachebook-host-wire --no-cache --json
```

判据：退出码 0 且 `pass=true`、`items=45`（s1 20 项 + s2 25 项）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/cachebook-host-wire/verify.mjs` | `77fe0f4265255710c24a781d848a5f75f6cf197257e24b48fee332a65a0bd123` |
| `cases/cachebook-host-wire/case.json` | `213b824dc1d22dff08dee4e0e6010088756680d872555993397e0a335e5d9ed8` |
| `cases/cachebook-host-wire/prepare.mjs` | `91b4468c9fa69b8ff1029eaac567c7837898a3d8f359491bff8deec75cdf0c41` |
| `entry/src/main/ets/service/cachebook/CacheBookServicePlatform.ets` | `c297b66e92b84d915db8d9e588f5b5f63325d7add6b81b994ee9e9dc74939172` |
| `entry/src/main/ets/service/CacheBookService.ets` | `ad3404b1aebd8d840a39d71c2f2d0e1042611de546f754eae3f5d4361b342393` |
| `entry/src/main/ets/di/AppModule.ets`（组合根装配） | `b23e99bafaab28e7339f8b9c91fd4be0219ae3c213f56759f377cb9bc613c076` |
| `entry/src/main/ets/entryability/EntryAbility.ets`（onNewWant/launchWant 回链） | `2c959780bbb75228a742ad5b963efffae7ef4f798bb659dd4767f81cdb7a1ea6` |
| `entry/src/main/ets/pages/FlutterHostPage.ets` | `18540f988d36374a1dd3cc624b7696f46344d6a64cbc8d89f2ed5a6b5508f093` |
| `entry/src/main/ets/pages/Index.ets` | `77738ab812277a18f308731a73b3a40c7207445d9661e97fade9cfcc1ceab0ef` |
| `entry/src/main/resources/base/element/string.json` | `06839ea4ca975031fdba9f0c5d50c8cacaf7f860d801d73a3e00f177e4c42b12` |
| `entry/src/main/module.json5` | `043778e69b5d31610b7df1fbe09a0ac3ebebdcc4b5d19e892f7f553d197ef772` |
| `entry/src/main/ets/data/dao/BookChapterDao.ets` | `76750ceb725e6428b0ae2102074e73ebd3945cf0e51d14fda9e0926e691321af` |
| `entry/src/main/ets/data/dao/BookDao.ets` | `e576b4b446a8e5881fa2acc46ea7e52b9c5daaabdf2dad57d253ac98f616c65b` |
| `entry/src/main/ets/data/entities/BookChapter.ets`（实体字段） | `97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80` |
| `entry/src/main/ets/data/entities/Book.ets`（实体字段） | `a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581` |

本 case 无 golden：上表锁的是**被测物与 harness 本体**（产物改动即哈希变化，便于复核）。复验方式：重跑上方「复现」命令，并对上表重算 `sha256sum`。

## 未覆盖（登记，不阻塞）

- 真实通知栏/槽位/live view 呈现、用户通知开关（`publish` reject 只记日志）未验证。
- 真实长时任务申请/回执/10 分钟进度约束/与音频 `AUDIO_PLAYBACK` 并存的设备行为未验证；`startBackgroundRunning` 返回的 `continuousTaskId` 在真机上的取值未观测。
- 通知按钮点击真正拉起 `EntryAbility` 并命中 `onNewWant`/冷启 `launchWant` 的设备链路未验证（本 case 只证 `want.parameters.cacheBookAction` 注入与 `dispatchWant` 排队/派发）。
- `getString` 多语言、`smallIcon`/`visibility` 视觉呈现、`runtimeMemory` 数值准确性未验证。
- 下载恢复不在本卡：`CacheBookModel.install` 端口（卡 C）与 `BookHelp` 缓存批（卡 B）未做。
