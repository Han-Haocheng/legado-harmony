# misc-m1-constants —— 其余逻辑根批 M-1：A 档常量表 5 件（1:1 常量表 golden）

来源：任务卡 #709（承接侦察 #708 `.tmp-work/misc-inventory.md` §3 批 M-1）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品分支 `feat/issue-709-misc-m1`，基线 `origin/main @ 0e7cbd6`（2027-01-02）。
上游前缀 `app/src/main/java/io/legado/app/constant/`，产品前缀 `entry/src/main/ets/constant/`。

## 被测面（5 文件 / 152 行 / 88 项）

| # | 上游文件 | 行 | 产品 .ets | golden 场景 / 项数 |
|---|---|---:|---|---|
| 1 | `EventBus.kt` | 44 | `EventBus.ets`（37 个事件名常量） | s01_eventbus / 37 |
| 2 | `IntentAction.kt` | 43 | `IntentAction.ets`（28 个 action 字符串常量，值==常量名） | s02_intent_action / 28 |
| 3 | `NotificationId.kt` | 22 | `NotificationId.ets`（11 个通知 ID） | s03_notification_id / 11 |
| 4 | `Status.kt` | 6 | `Status.ets`（STOP=0 / PLAY=1 / PAUSE=3） | s04_status / 3 |
| 5 | `PageAnim.kt` | 37 | `PageAnim.ets`（9 个翻页动画常量 0..8） | s05_page_anim / 9 |

合计 **5 场景 / 88 项**；每项一条 `NAME=VALUE`，按上游声明顺序逐项输出（名与取值逐字，含 `UP_BOOKSHELF=upBookToc`、`TTS_PROGRESS=ttsStart`、`PAUSE=3` 这类非直觉值）。

## 同 PR 收口（§5.1 替换即删除）

- `constant/AppEvent.ets` **删除**（旧 14 个 `APP_EVENT_*` 常量子集 + `AppEventType` 迁到 `constant/EventBus.ets` 单源）；`utils/AppEventBus.ets` 改从 EventBus 导入并保留 14 个 `APP_EVENT_*` 兼容别名重导出（`bridge/**` 禁碰，`bridge/BusSubscriptions.ets` 仍按旧名导入）；事件总线实现本身不变（既有同步投递替身，见 `docs/known-deviations.md` 产品树 C 类）。
- `service/audio/AudioPlayService.ets`：删除内联 `AudioPlayStatus` 类，改引 `constant/Status.ets`；`feature/audio/AudioPlayCoordinator.ets` 同步改 import。
- 其他内联 Status 字面量收口：`model/audio/AudioPlay.ets`（`status` 默认 `Status.STOP`）、`feature/audio/AudioPlayContract.ets`（`status` 默认与 `isPlaying()` 比较）、`service/audio/AudioPlayBackgroundTask.ets`（`1`/`3` → `Status.PLAY`/`Status.PAUSE`）。
- `data/entities/Book.ets#getPageAnim` 的内联 `3` 改 `PageAnim.scrollPageAnim`、全局默认 `0` 改 `PageAnim.coverPageAnim`（仍不能引 `ReadBookConfig`，受限口径不变，见 `docs/known-deviations.md`）；`view/SettingsSheet.ets` 翻页选项字面量 0..8 改引 PageAnim 常量。
- `model/SourceCallBack.ets` 的 28 项 IntentAction 注释对照表删除，改为指向 `constant/IntentAction.ets` 单源。
- `docs/facts/reuse-index.json` 新增 5 族（eventBusConstants / intentAction / notificationId / status / pageAnim）；`docs/known-deviations.md` 追加「其余逻辑根批 M-1 常量表四档登记（issue #709）」节。

## 受影响既有 case（同 PR 刷新并复跑）

- `book-readconfig`：Book.ets 依赖 4→5（STAGE 补 `constant/PageAnim.ets` 拷贝与 import 改写、补 PageAnim pin、刷新 Book.ets pin）；README 同步。
- `b3-repoimpl-wave2`、`readaloud-ai-cast-usecase`、`readaloud-b0-b1`、`readaloud-bgm-store`、`readaloud-cast-misc`、`readaloud-cast-store`、`readaloud-voice-pool-store`：COPY_SET 补 `constant/PageAnim.ets`，`assertProductPins` / `PRODUCT_PIN_SHA` 补 Book.ets 与 PageAnim.ets 的 sha 钉。

## 证据边界

- golden 由 pin commit 的 5 个上游 `.kt` **真身**经 kotlinc 编译执行产出（`gen-golden` 内部跑两次 stdout 逐字节一致才落盘：`stable=true`、`runs=2`）。边界 stub 只有 `androidx.annotation.IntDef` 注解（`manual-extractions.json` 内联；仅 `PageAnim.kt` 的 `@IntDef` lint 标记用），闭包自身不预置 stub。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`，`prepare.mjs` 只改相对 import 后缀），覆盖 5 个常量表全部真身、无 case 侧替身；证明的是**本矩阵逐项同值**，**不是** ArkTS 运行时等价，也不代表 Android 运行时等价（常量表无平台行为）。
- 未入 golden 的面：`PageAnim.kt` 的 `@IntDef Anim` 注解类（ArkTS 无注解约束，不落）；`EventBus` 事件总线的投递语义（由 `utils/AppEventBus.ets` 既有替身承载，不在本 case）；`Status`/`PageAnim` 的产品调用点（本 case 只验常量值，调用点行为由各自 case / 整树门禁覆盖）；`EventBus` 37 个常量中仅旧 14 类有事件总线消费（其余 23 类常量表已落、发射点待后续接线）。
- 转写面（重要）：5/5 目标文件全部落盘同名 `.ets`；额外新增的 `AppEventType` 联合类型是本端事件总线 payload 的类型约束（14 个字面量值取自 EventBus.kt，不改变常量值）；`@Suppress("ConstPropertyName")` / `@IntDef` 注解不落。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/misc-m1-constants --refs .tmp-work/refs --json --timeout 180000

# 单步（在仓根执行）
node cases/misc-m1-constants/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/misc-m1-constants/src/scenarios.ts
apk2hap verify-fidelity --golden cases/misc-m1-constants/golden.json --actual out/case/misc-m1-constants/actual.json --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=88`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/misc-m1-constants/closure --main .tmp-work/refs/misc-m1-constants/closure/Main.kt --manual-extractions cases/misc-m1-constants/manual-extractions.json --out out/case/misc-m1-constants/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/misc-m1-constants/golden.json` | `4d3bcdfe601e98712df24e07f911464fb36534f3870b293875dfa8a4629fec4d` |
| `cases/misc-m1-constants/actual.json` | `ea0be5626cf5d0d702f33df7fe3f37f8ce51d8ebbcab0d545b94ae7f43e0a447` |
| `cases/misc-m1-constants/harness/Main.kt` | `da2cb048bf4f2f91a0d7837d74854bec75d5b91355cdf805aee550abe93aa7c5` |
| `cases/misc-m1-constants/manual-extractions.json` | `35594201411128b41ee0d5e432483964f48bb2732908c8f4af5a873e60f52d06` |
| `cases/misc-m1-constants/src/prepare.mjs` | `2111d2b53a4e9ca36ed9fd0ed088c8b84cf9d20023a3d10dab1af7cd25c2dec1` |
| `cases/misc-m1-constants/src/scenarios.ts` | `0114c5b2bfebff8069e3f65d1265e829907905961124d98d974d863a38aaed1e` |
| `cases/misc-m1-constants/case.json` | `d97e79e858fe8ed3ded81e2590bb6e8ead87d7bba7e076c1cc620fb2fd5c2d0f` |
| `entry/src/main/ets/constant/EventBus.ets` | `1f9020f12b97062e8bdda36c5d6db49a1598ace4b09926812f35173c13cf1127` |
| `entry/src/main/ets/constant/IntentAction.ets` | `0deb55cd0980cd0ff72c3c8b3404d667171bca58d46555d3c295c34dd7cd5d87` |
| `entry/src/main/ets/constant/NotificationId.ets` | `d1867622cd139822db5d0501e58e083e15b1432471b52df0a8f03cb21ace7ea8` |
| `entry/src/main/ets/constant/Status.ets` | `c8dd7b9c2fc879375a7c9125bdb14c34ba45f5301b4cf9aa1c5c5304b994d161` |
| `entry/src/main/ets/constant/PageAnim.ets` | `0b557b05864d8915f71362067bd2f5df6a6a2c315ee1fe3272dff243cb7e3f40` |
| `entry/src/main/ets/utils/AppEventBus.ets` | `0750534e4635d2a4be7273c405a9ad238a552ded610d94a644e3fe107b9c94f4` |
| `entry/src/main/ets/service/audio/AudioPlayService.ets` | `b46cb160dbc7cf9f64a33890c949b61da2e2d88d763c93028342b8846b63bfd3` |
| `entry/src/main/ets/feature/audio/AudioPlayCoordinator.ets` | `eed747f187c99c4b2ac7d4a9dd23624762bf59d8d10a5435e8a2f2feff752ba7` |
| `entry/src/main/ets/data/entities/Book.ets` | `a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581` |
| `entry/src/main/ets/view/SettingsSheet.ets` | `f8d70ae6a3ce3dd4f3bfac7d74c53be41528315219407aadd310b0e811d7c683` |
| `entry/src/main/ets/model/SourceCallBack.ets` | `e9fdf0c92bef72cc5c512bbd29be6c0f68243988f8dbea8fe9c83c033e09251f` |
| `entry/src/main/ets/model/audio/AudioPlay.ets` | `f3104cd93fdae646f54b8c2912de1c0fa769d1c9642513bee6864b51e206c936` |
| `entry/src/main/ets/feature/audio/AudioPlayContract.ets` | `e4c1c2663e0d7060689895c3a068af460ac51cbefe73bc3ec389c65939d05a7f` |
| `entry/src/main/ets/service/audio/AudioPlayBackgroundTask.ets` | `609005d62d7e48e96ab90c732c4c974ba8c3d994c03e34168544f46afdd697ee` |

## 未验证风险

1. 本卡不做整树构建 / 可达性（由 Lead 在唯一构建树统一跑）；`EventBus` 14 个 `AppEventType` 交叉字段与 `utils/AppEventBus.ets` 兼容别名重导出尚未经 ArkTS 编译器验证。
2. `EventBus` 23 个非既有事件名常量只落常量表；发射点/消费点由后续 service/receiver 批接入（本批不新接事件通道，也不伪造投递）。
3. `NotificationId` 11 个常量本端暂无消费点（Android 通知面在鸿蒙无对应物，见 `docs/known-deviations.md` C 类）；`IntentAction` 常量表暂无生产调用点（控制层直调方法）。
