# misc-m3-logic-roots —— 其余逻辑根批 M-3：A+B 5 件（TTS 排队窗口 / AppConst / 异常 / 网络监听 / 时间电量广播）

来源：任务卡 #734（承接侦察 #708 `.tmp-work/misc-inventory.md` §2 批 M-3）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品分支 `feat/issue-734-misc-m3`，基线 `origin/main @ 8b36bae`（2027-01-02，M-2 #731 已合入）。
上游源码前缀为 `app/src/main/java/io/legado/app/`，本 case 产品落点覆盖 `service/`、`constant/`、`exception/`、`receiver/`（前缀 `entry/src/main/ets/`）。

## 被测面（5 文件 / 308 行 / 8 场景 123 项）

| # | 上游文件 | 行 | 档 | 产品 .ets | golden 场景 / 项数 |
|---|---|---:|---|---|---|
| 1 | `service/SystemTtsSpeechWindow.kt` | 85 | A | `service/SystemTtsSpeechWindow.ets`（SPEECH_WINDOW_DEPTH=3 / CueSpeechState / canSpeakInSameEngineState / SystemTtsSpeechWindow） | s01 1 + s02 6 + s03 12 + s04 29 = 48 |
| 2 | `constant/AppConst.kt` | 107 | B | `constant/AppConst.ets`（常量表 + 3 个时间格式 + AppVariant/AppInfo） | s05 / 42 |
| 3 | `exception/NoBooksDirException.kt` | 5 | B | `exception/NoBooksDirException.ets`（extends `NoStackTraceException`） | s06 / 8 |
| 4 | `receiver/NetworkChangedListener.kt` | 81 | B | `receiver/NetworkChangedListener.ets`（回调/广播双分支 + register/unRegister） | s07 / 19 |
| 5 | `receiver/TimeBatteryReceiver.kt` | 30 | B | `receiver/TimeBatteryReceiver.ets`（filter + onReceive → AppEventBus payload） | s08 / 6 |

合计 **8 场景 / 123 项**：
- s01 1 项：`SPEECH_WINDOW_DEPTH=3`。
- s02 6 项：CueSpeechState 四字段（engineId/voiceName/rate/pitch，1.25f/0.5f 精确可表示值）与 copy() 回读（本端 `clone()`）。
- s03 12 项：canSpeakInSameEngineState 真值表——same / engineDiff / voiceDiff / rateDiffSmall(1.0005f) / rateDiffBig(1.002f) / rateDiffExactEpsilon(1.001f=false) / rateDiffBelowEpsilon(1.0009f=true) / rateDiffNegativeSmall(0.9995f) / pitch 同 4 组 / bothDiffSmall。
- s04 29 项：窗口初始态（session=Int.MIN_VALUE=-2147483648、size/isFull/hasPending/contains/complete）；add 去重；满 3 后 add(4) 仍入窗（上游 add 无容量门）且 isFull 保持 true；complete 二次 false；reset(7) 改会话清空；clear 会话复位；capacity=2 构造（满后 add12 仍入窗）。
- s05 42 项：12 个常量（APP_TAG/channelId×4/UA_NAME/MAX_THREAD=9/DEFAULT_WEBDAV_ID=-1/imagePathKey/authority=io.legato.kazusa.fileProvider）；menuViewNames 与 charsets 顺序串；3 个 pattern（HH:mm / yyyy/MM/dd HH:mm / yy-MM-dd-HH-mm-ss）；6 个固定 UTC 时间戳（0 / 946684800000 / 978307199000 / 1000000000000 / 1700000000000 / 1735689600000）× 3 格式输出；AppVariant 成员序（OFFICIAL,BETA_RELEASE,ALL,UNKNOWN）与 ordinal 0..3；AppInfo 默认值（0 / '' / UNKNOWN）与自定义构造（7 / 1.2.3 / BETA_RELEASE）。
- s06 8 项：NoBooksDirException 默认 message=`There is no book save location set!`、simpleName、is NoStackTraceException、is Exception、stackSize=0、cause=null、fillInStackTrace() 返回自身、调用后 stackSize=0。
- s07 19 项：假端口驱动——SDK=30 回调分支（register 计数 / onAvailable 触发 / onLost 不触发 / register 幂等 / unRegister 与二次幂等 / 反注册后回调仍触发）；SDK=23 旧版广播分支（registerReceiver 计数、filter=android.net.conn.CONNECTIVITY_CHANGE、onReceive 触发、幂等、反注册后仍触发）；onNetworkChanged=null 安全；SDK 30→23 与 23→30 翻转时 register/unRegister 每次按当前 SDK 重判分支、`by lazy` 对象只定型一次的怪癖（与上游同）。
- s08 6 项：filter 动作序列（android.intent.action.TIME_TICK,android.intent.action.BATTERY_CHANGED）；TIME_TICK→timeChanged 空串；BATTERY_CHANGED→batteryChanged:42 / 缺 extra 时 -1 / level=0；未知 action 不投递；累计事件序列 `|` 拼接对拍。

## 同 PR 收口与复用核对（§5.1）

- `node scripts/find-reuse.mjs` 核对：AppConst / SystemTtsSpeechWindow / NoBooksDirException / NetworkChangedListener / TimeBatteryReceiver 均未登记；产品树 grep `class NoBooksDirException|class NetworkChangedListener|class TimeBatteryReceiver|class SystemTtsSpeechWindow` 仅命中新落盘的 4 个文件（**无内联副本可删**）。
- `docs/facts/reuse-index.json`：登记 5 族（appConst / systemTtsSpeechWindow / noBooksDirException / networkChangedListener / timeBatteryReceiver）。
- `constant/AppConst.ets` 的 `UA_NAME` **不落第二份字面量**：从既有单源 `help/http/HttpClientInterceptors.ets#UA_NAME` 转出（help/** 不在本卡写域）；prepare 把该文件钉进产品依赖并现读其字面量（断言 = `User-Agent`）写进重放树 `__ua_name`。上游唯一来源是 `constant/AppConst.kt:25`，待 help 车道放开后把字面量归位到 AppConst 并改 import。
- `constant/AppConst.ets#MAX_THREAD` 与 `ui/main/bookshelf/BookshelfViewModel.ets:37` 的 `REFRESH_TOC_MAX_THREAD=9`：后者是上游 AppConst.MAX_THREAD 的既有内联副本，ui/** 不在本卡写域，登记待 ui 车道改引。
- `AppVariant` 枚举上游声明在 `help/update/AppReleaseInfo.kt:19-25`（help 批 H6 未移植）；为 `AppInfo` 字段类型在本文件落同名最小枚举（成员顺序逐字），H6 落地后迁回并按上游保持 `constant → help/update` 引用。
- 新增 1:1 文件均暂无产品调用点（SystemTtsSpeechWindow 的 TTSReadAloudService 预取窗口未移植；NetworkChangedListener/TimeBatteryReceiver 的上游调用方 WebService/ReadBookController/MangaReaderRouteScreen 未接线），按死码登记；接线卡须重跑全量构建。

## 四档登记（平台替身，已写入 `docs/known-deviations.md`「其余逻辑根批 M-3」）

| 文件 | 替身 | 可证范围（golden） | 失效范围（未证/不承诺） |
|---|---|---|---|
| `constant/AppConst.ets` | commons-lang3 FastDateFormat → 本文件最小 FastDateFormat（数值记号 yyyy/yy/MM/dd/HH/mm/ss）；ANDROID_ID/appInfo/签名 → provider | 常量表、3 pattern、6 时间戳 × 3 格式（UTC）、AppVariant 序、AppInfo 默认/自定义 | 真实 ANDROID_ID / bundleManager 版本 / APK 签名判定 isOfficial·isBeta 未进 golden；其他日期记号/非 UTC 时区/locale；provider 返回值由宿主决定 |
| `exception/NoBooksDirException.ets` | appCtx.getString(R.string.no_books_dir) → 默认英文资源串 + 可注入 provider | 默认消息、继承链、栈空、fillInStackTrace 返回自身 | 未注入 provider 时不随系统 locale；中文资源不自动出现 |
| `receiver/NetworkChangedListener.ets` | Context/ConnectivityManager/Build.SDK_INT → 构造注入 NetworkChangedHostPort | 假端口下的回调/广播双分支、幂等门、null 回调、SDK 翻转怪癖 | 未绑定鸿蒙真实 connection 回调/公共事件；无设备读数；产品暂无调用点 |
| `receiver/TimeBatteryReceiver.ets` | BroadcastReceiver/IntentFilter/Intent/BatteryManager → 本文件最小承载；postEvent → AppEventBus.post | filter 动作序、payload 串（含缺省 -1）、未知 action 不投递 | 未订阅鸿蒙 usual.event.TIME_TICK/BATTERY_CHANGED（电量键 soc≠level）；同步总线语义；产品暂无调用点 |
| `service/SystemTtsSpeechWindow.ets` | @Synchronized → 单 isolate 无锁；Float → Math.fround；data class → 类+clone；LinkedHashSet → Set | 48 项（见上） | 无跨线程/多 isolate 互斥；equals/hashCode/toString/componentN 不提供；产品暂无调用点 |

## 证据边界

- golden 由 pin commit 的 5 个上游 `.kt` **真身** + 依赖 `constant/EventBus.kt`、`exception/NoStackTraceException.kt` 经 kotlinc 编译执行产出（`gen-golden` 跑两次 stdout 逐字节一致才落盘：`stable=true`、`runs=2`）。
- 边界 stub 只在 `manual-extractions.json` + `cases/misc-m3-logic-roots/stubs/`（23 文件）：android.*（Context/BroadcastReceiver/Intent/IntentFilter/ConnectivityManager/Network/Build/BatteryManager/PackageManager/PackageInfo/Signature/Settings/ContentResolver/注解）、`io.legado.app.BuildConfig`、`io.legado.app.R`、`io.legado.app.help.crypto.digest/toHexString`、`io.legado.app.help.update.AppVariant`（上游枚举逐字复制）、`io.legado.app.utils.postEvent`（记录 tag:payload）、`org.apache.commons.lang3.time.FastDateFormat`（内部委托 JDK SimpleDateFormat）、`splitties.init.appCtx`、`splitties.systemservices.connectivityManager`。闭包自身不预置 stub。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；prepare 只改相对 import 后缀、机械展开纯值 enum `AppVariant`、把 `@kit.PerformanceAnalysisKit` 与 `help/http/HttpClientInterceptors` 换成 `__stubs` 同形边界模块），**覆盖 5 个目标文件全部真身、无 case 侧替身**；证明的是**本矩阵逐项同值**，**不是** ArkTS 运行时等价，也不代表 Android 运行时等价。
- 时间格式对拍固定 UTC：harness `TimeZone.setDefault(UTC)`，重放 `process.env.TZ='UTC'`（不依赖宿主时区）；产品 FastDateFormat 使用 Date 本地时区。
- 转写面（重要）：5/5 目标文件全部落盘同名 `.ets`（本批无未转目标文件）。依赖文件 `exception/NoStackTraceException.ets`（M-2 已落地）、`utils/AppEventBus.ets`/`AppLog.ets`/`constant/EventBus.ets`（重放依赖，M-1 后 AppEventBus 改从 EventBus 取常量源）也在 prepare 树中。平台边界类型（`NetworkChangedHostPort`/`NetworkChangedIntentFilter`/`TimeBatteryIntent` 等）为本次新增的同形承载，不是上游类名；四档登记见上表与 `docs/known-deviations.md`。
- 未入 golden 的面：`AppConst.androidId` / `AppConst.appInfo`（provider 注入路径）；`AppConst` 私有签名常量；`NetworkChangedListener` 接入鸿蒙真实系统回调；`TimeBatteryReceiver` 接入鸿蒙公共事件；5 个文件当前均无产品调用点。

## 受影响既有 case（同 PR 刷新并复跑）

无——本 PR 只新增 5 个产品文件（未改既有产品文件），`check-case-pin-drift --changed` 只选中 `misc-m3-logic-roots`，全部 pin-current。合并 M-1（#709）后：`utils/AppEventBus.ets` 改从 `constant/EventBus.ets` 取常量源（原 `constant/AppEvent.ets` 同 PR 删除），本案产品钉与重放依赖已刷新（prepare.mjs 见上表 sha），复跑见 PR #726。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m3-logic-roots --refs .tmp-work/refs --json --timeout 180000
node scripts/gate-harmony-slice.mjs --case misc-m3-logic-roots --no-cache --json

# 单步（在仓根执行）
node cases/misc-m3-logic-roots/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/misc-m3-logic-roots/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m3-logic-roots/golden.json --actual out/case/misc-m3-logic-roots/actual.json --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=123`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/misc-m3-logic-roots/closure --main .tmp-work/refs/misc-m3-logic-roots/closure/Main.kt --manual-extractions cases/misc-m3-logic-roots/manual-extractions.json --out out/case/misc-m3-logic-roots/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/misc-m3-logic-roots/golden.json` | `290ab029eef4dda0b64aa98a4b5cc02e0164ef59dc288a972b9e44823f106d8d` |
| `cases/misc-m3-logic-roots/harness/Main.kt` | `d3be3d0f8fa37f6a92e7c2d69039168c7977a3da5220559ff8db578b21792504` |
| `cases/misc-m3-logic-roots/manual-extractions.json` | `9e479cd9f8bd819df77bb474afafb260092f9e486b77f8d5d68711baa1a450e1` |
| `cases/misc-m3-logic-roots/src/prepare.mjs` | `3eddb810c3d04bfbbf730a63adc0199dd85068aada24b70d5d8ba420420bcc6b` |
| `cases/misc-m3-logic-roots/src/scenarios.ts` | `ea07da0d7d125b278f1d42dc254f81c946b986b53997f9a34cfedc0e0b2628e0` |
| `cases/misc-m3-logic-roots/case.json` | `7e0abbd2e6747bc35c7f4e655a408974fd6cdc0215ff1eae1b8d87146a859ba5` |
| `entry/src/main/ets/service/SystemTtsSpeechWindow.ets` | `f550ff36b187c4e802018b1df9ecc066c426465bc93c1528fdd0fb011685bd5a` |
| `entry/src/main/ets/constant/AppConst.ets` | `cfb489f3496c91b032266c06c4a95f2d3d61209f36682e821dd702d31c735447` |
| `entry/src/main/ets/exception/NoBooksDirException.ets` | `a4971bcb04a6675abbf58a9c545133cd9f9bd0d318110fa0466bcfff4568a04a` |
| `entry/src/main/ets/receiver/NetworkChangedListener.ets` | `c2cbf431c6d2df5b0e8b2886c1dd14f4d449e5e4bb3b8b297e386065b2322402` |
| `entry/src/main/ets/receiver/TimeBatteryReceiver.ets` | `283d39e87abd262dc0abd657447b624a3e18023d2e8708849e323ecd62057190` |
