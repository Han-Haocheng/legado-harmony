# readaloud-b0-b1

readaloud 批 0+1（backend-gap-audit A② 实现，#560）。被测对象：
- 批 0 前置模型七件：domain/model/readaloud/{SpeechVoiceRouter, VoicePool, ReadAloudSessionState, ReadAloudStartPosition, SpeechEmotion, CloudTtsVoiceConfig, SystemTtsVoiceConfig}.ets
- 批 1 cast 规则引擎三件：help/readaloud/cast/{RegexCastRuleStore, RegexCastSplitter, RegexCastTransfer}.ets

## 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| domain/model/readaloud/{SpeechVoiceRouter(52)/VoicePool(45)/ReadAloudSessionState(16)/ReadAloudStartPosition(26)/SpeechEmotion(18)/CloudTtsVoiceConfig(21)/SystemTtsVoiceConfig(11)}.kt | domain/model/readaloud/ 同名 .ets | 1:1+golden |
| help/readaloud/cast/RegexCastRuleStore.kt(317) | help/readaloud/cast/RegexCastRuleStore.ets | 1:1+golden |
| help/readaloud/cast/RegexCastSplitter.kt(152) | help/readaloud/cast/RegexCastSplitter.ets | 1:1+golden |
| help/readaloud/cast/RegexCastTransfer.kt(315) | help/readaloud/cast/RegexCastTransfer.ets | 1:1+golden |
| help/readaloud/cast/CastPoolModels.kt(67) | help/readaloud/cast/CastPoolModels.ets | 1:1+golden |

## 场景表（16）

| # | 场景 | 断言 |
|---|---|---|
| 01 | VoicePool 回推矩阵 | 精确/性别回退/中性/性别+未知/labelOf |
| 02-05 | SpeechVoiceRouter | 主音色/回退列表/全不可执行回默认/引擎类型+可用性过滤 |
| 06 | SpeechEmotion.fromStorage | 命中/大小写不敏感/未命中回 Neutral |
| 07 | resolveReadAloudStartPosition | 无章位直通/负偏移钳零/有章位换算 |
| 08 | Session/Config 默认值 | 状态/计时/跟随/CloudTts 音量格式/SysTts speechRate |
| 09 | CastPoolRow.usable | enabled && groupEnabled |
| 10 | compile 四态 | 开正则/关正则字面量/坏正则退字面量/空串 null |
| 11 | split 换音色成块 | 三段顺序 + voiceId 挂块 + start 绝对偏移 |
| 12 | split 音效抠字 | 命中字符从文字消失 + 延迟千分位挂后续块 |
| 13 | split 重叠 rank 优先 | 高 rank 先注册时覆盖低 rank + 空命中不收 |
| 14 | split 尾部音效 trailing + 整段吃掉 | 不成块走 trailingSound / parts 空走 trailingSound |
| 15 | mergeSound 去重保序 | 三条跨段去重 |
| 16 | Transfer 导入 | 分组两族并存（rssSourceJson+cnCompare）/ 父在子后多轮 / 孤儿挂未分组 / 判重 / 未解析目标计数 |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256（前 16 位） |
|---|---|
| cases/readaloud-b0-b1/case.json | （由 PRODUCT_PIN_SHA 钉机制覆盖） |
| cases/readaloud-b0-b1/src/prepare.mjs | 同上 |
| cases/readaloud-b0-b1/src/scenarios.ts | 同上 |
| cases/readaloud-b0-b1/golden.json | 同上 |

## 证据边界（替身可证/失效范围）

- **@kit.ArkTS 替身**：util.generateRandomUUID 确定性递增；可证 = 分组 UUID 换发链路；失效 = 真随机性。
- **@kit.CoreFileKit 替身**：fileIo.accessSync 假文件表；可证 = resolveTrack 的文件存在性判定分支；失效 = 真实文件系统。
- **DAO 替身（场景 16）**：内存数组承载 insert/getGroups/getGroupByName/getMembers/getVoices/getAll/getPools/getTrack；可证 = Transfer 的分组树构建/判重/名字回解/计数矩阵；失效 = SQL 面（RssSourceDaoImpl 等 case 承载）。
- **闭包自动补齐**：prepare 对 .tmp 树内残留的相对 import 迭代补齐真身（entity/constant/util 面），不碰 kit 替身。
- **TYPE_ONLY 面**：SpeechVoiceSelection 是 interface（上游最小投影），值导入残留由收尾过滤统一清理。

## 复现

```bash
apk2hap case --case cases/readaloud-b0-b1 --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-b0-b1 --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```