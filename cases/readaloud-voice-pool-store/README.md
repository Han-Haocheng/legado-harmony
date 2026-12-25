# readaloud-voice-pool-store

readaloud 批 2（backend-gap-audit A② 实现，#562）。被测对象：
- help/readaloud/cast/VoicePoolStore.ets（806 行，上游 525 行）
- help/readaloud/cast/VoicePoolTransfer.ets（386 行，上游 564 行）

## 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/cast/VoicePoolStore.kt(525) | help/readaloud/cast/VoicePoolStore.ets | 1:1+golden |
| help/readaloud/cast/VoicePoolTransfer.kt(564) | help/readaloud/cast/VoicePoolTransfer.ets | 1:1+golden |

## 场景表（14）

| # | 场景 | 断言 |
|---|---|---|
| 01 | 种子化 13 池 | 男童/卡通人物等 13 默认池 + prefs 标记（页 2 = 池数读数 13） |
| 02 | 种子化幂等 | 重复调用不翻倍 |
| 03 | listGroups DFS 拉平 | 路径 = 父/叶子 + depth |
| 04 | 池 CRUD | create/update/rename 拒重名 |
| 05 | listPools 成员计数 | total=2 / enabledCount=1 |
| 06 | 引擎名三路反查 | system 目录行 / cloud / http |
| 07 | enabledVoiceIdsOfPool | enabled 成员 ∩ enabled 音色 |
| 08 | poolNameOrEmpty | 年龄枚举→空 / 正常池名保留 |
| 09 | dissolveGroup | 组删、行不复活 |
| 10 | legacyPoolLabel | 男老年→男性老年，同名直通 |
| 11 | Transfer 自有格式导出 | kind/version/13 池/1 音色 |
| 12 | parseTtsServer | categoryPath 分池 + 音效剔掉 |
| 13 | parseMultiTts | 逐行读，name/value/activate |
| 14 | applyTtsServer | 落库池+音色（speechVoiceId 固定 id） |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256 |
|---|---|
| cases/readaloud-voice-pool-store/case.json | （由 PRODUCT_PIN_SHA 钉机制覆盖） |
| cases/readaloud-voice-pool-store/src/prepare.mjs | 同上 |
| cases/readaloud-voice-pool-store/src/scenarios.ts | 同上 |
| cases/readaloud-voice-pool-store/golden.json | 同上 |

## 证据边界（替身可证/失效范围）

- **@kit.ArkTS 替身**：util.generateRandomUUID 确定性递增；可证 = 种子/建组/建池的 UUID 换发链路；失效 = 真随机性。
- **DAO 替身**：内存数组承载 VoicePoolDao 全方法面 + ReadAloudVoiceDao/CloudTtsEngineDao/HttpTTSDao/CastCharacterDao/ChapterRoleAssignmentDao/BookDao 最小面；可证 = Store/Transfer 的编排语义（种子化幂等/DFS 拉平/CRUD 拒重/引擎名反查/导出/导入判重/解析器）；失效 = SQL 面（Room3 方言由 room3-sql 探针另证）。
- **speechVoiceId 内联**：VoicePoolTransfer 内联了 sha256 版 speechVoiceId（正身在 SpeechIdentity，含更深闭包 ResolveLocalSpeakersUseCase）；与上游 ReadAloudSpeechModels.kt 语义对齐；迁移期偏差，批 3 拆卡时归位。
- **deleteCharacter 占位**：VoicePoolStore.deleteCharacter 对 BookCastStore 的委托未接线（批 4），Logger.warn 留痕；不参与 golden 断言。
- **批 3 延后记录**：AiCastAssignUseCase(751 行) + AiSceneAssignUseCase(279 行) 依赖批 4 cast 存储族（CastMemoryMirror/CastAssignmentStore/BookCastStore/CastSyntaxStore/AiCastPresetStore + ContentProcessor/BookHelp 深链），lead 已裁决延后到批 4 落地后按「纯逻辑子集 + 构造注入接口」口径切卡。

## 复现

```bash
apk2hap case --case cases/readaloud-voice-pool-store --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-voice-pool-store --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```