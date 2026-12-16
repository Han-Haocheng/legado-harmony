# readaloud-wave1 —— 朗读波1（起播接线 + 进度回写 + 引擎清单）证据（issue #396）

被测物（产品真身，非转写）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/help/audio/ReadAloudEngineCatalog.ets` | 引擎清单（系统源 + HTTP 源）与「选择 → ttsEngine」序列化（上游 `ui/book/read/ReadAloudDelegate.kt:142-178` / `ui/book/readaloud/player/ReadAloudPlayerCoordinator.kt:382-398`） |
| `entry/src/main/ets/service/audio/ReadAloudWiring.ets` | 端口实现：HTTP 源查询 / 章节正文来源 / 进度落盘（上游 `service/readaloud/ReadAloudBookSession.kt:213-223`） |
| `entry/src/main/ets/service/audio/BaseReadAloudService.ets` | 进度回写 `updateProgress`（上游 `service/readaloud/ReadAloudBookSession.kt:192-224`） |
| `entry/src/main/ets/di/AppModule.ets` | 组合根装配行（`ReadAloudDeps.configure` + `BaseReadAloudService.setProgressSink`） |
| `entry/src/main/ets/ui/book/readaloud/{ReadAloudDeps,ReadAloudViewModel}.ets`、`config/ReadAloudConfigContent.ets` | 依赖注入点 `isWired` / `applyTo`、引擎下拉 |
| `entry/src/main/ets/view/ReaderView.ets` | 起播注入点（`startAloud` → `applyTo`） |

## 证据边界（不许夸大）

- **无 golden**：本卡是接线卡——正文来源、进度落库、引擎清单三面都没有可与上游逐项对拍的产物（上游 `ReadAloudBookSession` 依赖 Room + ReadBook + Android Service 上下文，本端没有对应物）。按 AGENTS.md §2/§4.1 的「控制 / 视图不产 golden」处置，本 case 只给可断言读数。
- **s1 只证明源码级读数**：判据是 `grep` 级计数与锚点存在（装配点唯一、注入点计数、进度挂点、上游锚点字符串），**不证明 Kotlin 语义逐位等价**。
- **s2 是行为重放，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）：把 `ReadAloudEngineCatalog.ets` 逐字复制成 `.ts`（只把三处 import 改指替身 `stubs.ts`），用假网关驱动。替身面 = `TtsEngineKind` / `TtsEngineDescriptor` / `TtsEngineRegistry.capability()`，因此只覆盖「清单装配 + 映射」，**不覆盖** `HttpTtsEngineRepository` 的真实读库，也不覆盖 ArkUI 下拉的渲染。
- **设备项未验证**：起播能读出正文、章末 `books.durChapterPos` 变化（装机与点检归 device 角色，不属本 case 判据）。

## 复现

```bash
node cases/readaloud-wave1/verify.mjs --stage all       # s1 源级判据 + s2 重放
node cases/readaloud-wave1/verify.mjs --stage s2 --json # 只跑映射重放
```

判据：退出码 0 且 `pass=true`、`items=19`（s1 10 条 + s2 9 条）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/readaloud-wave1/verify.mjs` | `8038544764aabf10d26e9bd964f1f4c513638c2c1c1dc1d9e108b61746bb2e4b` |
| `cases/readaloud-wave1/case.json` | `25176d62140e60ff4e1f4c3eb42d64150047a4a15843c00bde3882a6582c9c40` |
| `entry/src/main/ets/help/audio/ReadAloudEngineCatalog.ets` | `40821ce9beddae5f11148e6635e36fedffc63e5c3fd58c5005860fa897dae4d7` |
| `entry/src/main/ets/service/audio/ReadAloudWiring.ets` | `1ccbbc0b58e5693310fe8e204f980a8d6336dc8de21326c7acaf6a6d547bf5fa` |
| `entry/src/main/ets/service/audio/BaseReadAloudService.ets` | `2303c8e911129759bbf4bf41b3910b1e4482bcaada88c5af128c213700cd320e` |
| `entry/src/main/ets/service/audio/ReadAloudDeps.ets` | `3e43554781d3766adc872e92ea0332b8b4f0646136d5f085f04d638965026c52` |
| `entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets` | `46030ab2eb447ebc5ea4f8faf97c6e7a8c8169366bdf72dd73c0ca02bf544f84` |
| `entry/src/main/ets/di/AppModule.ets` | `039a27f66d632500685edc13b7ca9c466644599eb3901cc59c7da268fb321df1` |
| `entry/src/main/ets/view/ReaderView.ets` | `7d503cb669570b97f5c2110257b5d36632e926e2f6959732408761ad92b8a1f6` |

本 case 无 golden：上表锁的是**被测物与 harness 本体**（产物改动即哈希变化，便于复核）。复验方式：重跑上方「复现」两条命令，并对上表重算 `sha256sum`。

## 未覆盖（登记，不阻塞）

- `HttpTtsEngineRepository.observeAll()` 的真读库读数（`httpTTS` 表行数 → 清单条数）未断言（s2 用假网关驱动，真实读库属数据层既有 case 面）。
- 引擎下拉的 ArkUI 渲染与设备点检未做（视图面判据 = HDS 功能点 + 点检）。
- 进度回写的数据库读数（`books.durChapterPos`）与「阅读页与朗读双写谁生效」未在设备上观测。
