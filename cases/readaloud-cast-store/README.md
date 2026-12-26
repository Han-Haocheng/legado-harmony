# readaloud-cast-store

readaloud 批 4（backend-gap-audit A② 实现，#562，A 案两条件）。被测对象：
- help/readaloud/cast/CastMemoryMirror.ets（531 行 / 上游 529）
- help/readaloud/cast/AiCastPresetStore.ets（159 行，**仅非 AI 面**，上游 702 行中的四成员组）
- help/readaloud/cast/CastVoicePicker.ets（166 行 / 上游 124）
- help/readaloud/cast/CastProfileMirror.ets（96 行 / 上游 67）
- help/readaloud/effect/VoiceEffectStore.ets（296 行 / 上游 233）
- help/readaloud/cast/BookCastStore.ets（488 行 / 上游 371）
- help/readaloud/cast/CastAssignmentStore.ets（503 行 / 上游 418）

## 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/cast/CastMemoryMirror.kt(529) | help/readaloud/cast/CastMemoryMirror.ets | 1:1+golden |
| help/readaloud/cast/AiCastPresetStore.kt 非 AI 面 4 成员组 | help/readaloud/cast/AiCastPresetStore.ets | 1:1+golden（子集） |
| help/readaloud/cast/CastVoicePicker.kt(124) | help/readaloud/cast/CastVoicePicker.ets | 1:1+golden |
| help/readaloud/cast/CastProfileMirror.kt(67) | help/readaloud/cast/CastProfileMirror.ets | 1:1+golden |
| help/readaloud/effect/VoiceEffectStore.kt(233) | help/readaloud/effect/VoiceEffectStore.ets | 1:1+golden |
| help/readaloud/cast/BookCastStore.kt(371) | help/readaloud/cast/BookCastStore.ets | 1:1+golden |
| help/readaloud/cast/CastAssignmentStore.kt(418) | help/readaloud/cast/CastAssignmentStore.ets | 1:1+golden |

## 场景表（18）

| # | 场景 | 断言 |
|---|---|---|
| 01 | Mirror.parse | 全角/半角分隔 + 空行跳过 + 空名滤除 |
| 02 | renameLinePool | 主名换新 + 别名摘新名 + 池换新 |
| 03 | replaceLinePool | 换池/同池 null/无池栏补写 |
| 04 | diffUserEdits | 指纹配对（换名/换池识别） |
| 05 | dropThrowawayExtras | 编号路人剔除 + 别名引用保留 |
| 06 | mergeIdentity | AI 别名封顶 4 + 用户别名保留 + 简介归属 |
| 07 | runState roundtrip | save/load 四字段 |
| 08 | 凭据账本 | recordAiCreated + markProfileEdited 摘别名 |
| 09 | Picker 补音 | leastUsed + ensureVoice 落库 |
| 10 | ProfileMirror.ensure | 建档/幂等/停用复活 |
| 11 | VoiceEffectStore | 内置四预设 + usableName 两态 |
| 12 | 快照 | ofCharacter/ofSpeech 段级优先/forget |
| 13 | createCharacter | 建档 + 撞名同池拒 + 镜像 |
| 14 | confirm 全链 | 分配行 + 绑定 + 记忆行换池 |
| 15 | create | 建角色 + 分配行 |
| 16 | 心声默认 | 建行写 THOUGHT_EFFECT（port 空 → 段级显式传） |
| 17 | syncCharacterRow | 记忆行改名换池联动 |
| 18 | pruneStaleProfiles | 三条全中才停用 + 行删除 |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256 |
|---|---|
| cases/readaloud-cast-store/case.json | （由 PRODUCT_PIN_SHA 钉机制覆盖） |
| cases/readaloud-cast-store/src/prepare.mjs | 同上 |
| cases/readaloud-cast-store/src/scenarios.ts | 同上 |
| cases/readaloud-cast-store/golden.json | 同上 |

## AiCastPresetStore 覆盖边界（防误判）

**AiCastPresetStore 本卡仅落非 AI 面 4 成员组**：memoryMutex + memory/setMemory 面 +
凭据账本（identityOwnership/saveIdentityOwnership/markProfileEdited/recordAiCreatedProfile）+
AiCastRunState/load/save。AI 请求面（模型调用/prompt 组装/推理强度档位）**留批 3**——
批 3 只 import 本文件续写，禁止复制非 AI 面（§5.1）。

## 证据边界（替身可证/失效范围）

- **@kit.ArkTS 替身**：generateRandomUUID 确定性递增；失效 = 真随机性。
- **@kit.ArkData 替身**：preferences 内存表（getPreferencesSync/getSync/putSync）；可证 = 语法表/凭据账本读写链路；失效 = 落盘持久化。
- **DAO 替身**：内存数组承载七 DAO 全方法面；可证 = Store 编排语义；失效 = SQL 面（room3 探针另证）。
- **CastReloadPort（平台替身档 4）**：上游 reloadReaderChapter 直调 ReadBook/BaseReadAloudService；本端构造注入，产品未接线用 NoopReloadPort；可证 = Store 决策分支；失效 = 真实重排。
- **ChapterContentPort（平台替身档 4）**：上游 quoteText/thoughtOrdinals 直调 BookHelp.getContent + ContentProcessor.get + AppConfig；本端构造注入，NoopChapterContentPort 返回 null；可证 = quoteText/thoughtOrdinals 的空路径与显式 thoughtQuote 传参路径；失效 = 真实正文锚点计数（批 3 AI 面按同口径替身）。
- **Math.random 非确定性**：Picker.ensureVoice 在 leastUsed 批内随机取；golden 只断言「取自最少使用批」，不断言具体 id（场景 09 用单元素批规避）。
- **心声默认（场景 16）**：NoopChapterContentPort 下 thoughtOrdinals 为空集，第二次 assign 覆写为 ''；上游语义为「显式 voiceEffect 非空才免查」，与上游一致——心跳默认只在建行 + port 有正文时可证，全链锚点计数归批 3。
- **migrateLegacyProfiles 重排差异**：上游改名后调 BookCastStore.reloadReaderChapter；本端重排入口移到接线侧（Store 间环依赖），登记 known-deviations。
- **deleteCharacter 委托接线**：批 2 的 VoicePoolStore.deleteCharacter 占位在本卡 BookCastStore 落地后可改为委托（后续接线卡处理）。

## 复现

```bash
apk2hap case --case cases/readaloud-cast-store --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-cast-store --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```