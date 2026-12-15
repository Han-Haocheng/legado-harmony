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
| `entry/src/main/ets/service/audio/BaseReadAloudService.ets` | `2ecb8db4bdb817db0b32f65177deab2f1f8767075f758c66225e58407347847c` |
| `entry/src/main/ets/ui/book/readaloud/ReadAloudDeps.ets` | `1064d0546c1a190d593daa91510e34c8b0bbe43aeea69d7328dc07e09416b94b` |
| `entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets` | `2f7ce9e4789cb19ba388341f62efbdf76f8b007a82258764c1529e21c32525ed` |
| `entry/src/main/ets/di/AppModule.ets` | `412b89925badbba67d66154db65e7afc6c12a792209ba71f2fce5c0e2287f713` |
| `entry/src/main/ets/view/ReaderView.ets` | `9cbba513c224977820ca08a3dcfa0bcb0ed9d0e396763440078872d47c19c4fe` |

本 case 无 golden：上表锁的是**被测物与 harness 本体**（产物改动即哈希变化，便于复核）。复验方式：重跑上方「复现」两条命令，并对上表重算 `sha256sum`。

## 未覆盖（登记，不阻塞）

- `HttpTtsEngineRepository.observeAll()` 的真读库读数（`httpTTS` 表行数 → 清单条数）未断言（s2 用假网关驱动，真实读库属数据层既有 case 面）。
- 引擎下拉的 ArkUI 渲染与设备点检未做（视图面判据 = HDS 功能点 + 点检）。
- 进度回写的数据库读数（`books.durChapterPos`）与「阅读页与朗读双写谁生效」未在设备上观测。
