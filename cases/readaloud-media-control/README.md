# readaloud-media-control —— 朗读波 2-a（章节标题朗读 + 后台通知/锁屏媒体键）证据（issue #403）

被测物（产品真身，非转写）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets` | 章首标题条（上游 `BaseReadAloudService.kt:483,548-565` 的 `shouldReadChapterTitle` 语义） |
| `entry/src/main/ets/service/audio/BaseReadAloudService.ets` | 标题条接入与游标归零（`:329-353`）、`titleCueCount` 坐标平移 |
| `entry/src/main/ets/service/audio/ReadAloudMediaControl.ets` | 媒体键/播控指令决策（上游 `MediaButtonReceiver.kt:42-118` + `BaseReadAloudService.kt:1464-1508`） |
| `entry/src/main/ets/service/audio/ReadAloudBackgroundTask.ets` | AVSession 媒体卡片（元数据/播放态/点按回跳）+ 六个播控回调注册 |
| `entry/src/main/ets/model/audio/ReadAloud.ets` | 媒体键消费者（`onBg*`）与通知栏推送（`syncBackgroundNotification`） |

## 证据边界（不许夸大）

- **无 golden / 无 fidelity**：本卡是服务层接线与纯函数语义卡，上游 `shouldReadChapterTitle` 依赖 ReadBook / Room / Android Service 上下文，本端没有可逐项对拍的产物。按 AGENTS.md §2/§4.1 的「控制 / 视图不产 golden」处置，本 case 只给可断言读数。
- **g1/g2 是语义表断言**：fixtures 在本 case 内维护，与被测 `.ets` 的纯函数语义同构；**改了产品语义必须同步改 fixtures**，否则本 case 会以旧表判新实现。
- **g3 只证明锚点存在**：现场读上游 `.kt`，正则核对 8 条锚点字符串（`startsAtChapterBeginning == 0`、`listOf(title.trim()) + ...`、`listOf(null) + ...`、三个偏好消费者、`MediaSessionCompat.Callback`），**不证明 Kotlin 语义逐位等价**；上游缺失时 SKIP 放行。
- **g4 只证明源码级接线**：判据是`grep`级调用点/回调注册点（`buildChapterTitleCue(`、`session.on('handleKeyEvent'`、`updateMetadata(title, playback.chapterTitle, playback.text)`、`setMediaControlListener(this.mediaControl)` 等），**不证明 ArkTS 运行时行为**（PIPELINE 硬性规则 8）。
- **设备项未验证**：真机通知栏卡片显示、锁屏 / 蓝牙 / 耳机键的实际键码映射与抢占、通知点按回跳落点。装机与点检归 device 角色，不属本 case 判据。

## 复现

```bash
node cases/readaloud-media-control/verify.mjs --stage all           # g1..g4
node cases/readaloud-media-control/verify.mjs --stage g4 --json     # 只跑接线判据
node scripts/gate-harmony-slice.mjs --case readaloud-media-control --json
```

判据：退出码 0 且 `pass=true`、`items=45`（g1 7 + g2 16 + g3 8 + g4 14）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/readaloud-media-control/verify.mjs` | `fd8d32b79a60c5b6a65102a76562bc1dff06b388cb7c3405561d1ad38d46ccf7` |
| `cases/readaloud-media-control/case.json` | `04a7e50528cf2dc0761d6fbe6f7e96cb6f3b167c3e6fabd8f5c8ebd5e674c571` |
| `entry/src/main/ets/help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets` | `eda18ff36aa0a6bcd0a59ad8010745eee089e5f8426f4383fb665641b057ada2` |
| `entry/src/main/ets/service/audio/ReadAloudMediaControl.ets` | `e34c9029f46fd9f752a52db7e02542dfc44d0cb13b14daa11b8134ce21522dd8` |
| `entry/src/main/ets/service/audio/ReadAloudBackgroundTask.ets` | `a59b88a5115c6c17d37b0b28f74f1bcd1211cf25d19520827deb5290ada11e3c` |
| `entry/src/main/ets/service/audio/BaseReadAloudService.ets` | `2303c8e911129759bbf4bf41b3910b1e4482bcaada88c5af128c213700cd320e` |
| `entry/src/main/ets/model/audio/ReadAloud.ets` | `a0c2a21743959503b4e9776faea3ed7259c28c7ee7eab78b9437ce2ec5378e4c` |

本 case 无 golden：上表锁的是**被测物与 harness 本体**（产物改动即哈希变化，便于复核）。复验方式：重跑上方「复现」两条命令，并对上表重算 `sha256sum`。

## 上下游指针

- 平台替身与失效范围：`docs/known-deviations.md`「朗读波 2-a：章节标题朗读 + 后台通知/锁屏媒体键（#403，2026-12-15）」节。
- 复用登记：`docs/facts/reuse-index.json` 的 `readaloudMediaButton` 族（canonical = `service/audio/ReadAloudMediaControl.ets`）。
