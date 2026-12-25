# readaloud-ai-cast-usecase

readaloud 批 3（backend-gap-audit A② 实现，#565，依 #562 批 3 延后裁决执行）。被测对象：
- help/readaloud/cast/AiCastAssignUseCase.ets（638 行 / 上游 751，纯逻辑子集）
- help/readaloud/cast/AiSceneAssignUseCase.ets（314 行 / 上游 279，纯逻辑子集）
- help/readaloud/cast/AiCastPresetStore.ets（非 AI 面 + setMemory 补齐）

## 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/cast/AiCastAssignUseCase.kt(751) | help/readaloud/cast/AiCastAssignUseCase.ets | 纯逻辑子集+golden |
| help/readaloud/cast/AiSceneAssignUseCase.kt(279) | help/readaloud/cast/AiSceneAssignUseCase.ets | 纯逻辑子集+golden |
| help/readaloud/cast/AiCastPresetStore.kt 非 AI 面 | help/readaloud/cast/AiCastPresetStore.ets | 1:1（批 4 落 + 本卡补 setMemory） |

## 场景表（16）

| # | 场景 | 断言 |
|---|---|---|
| 01 | castChapterPlan | 当前章+N/越界夹回/显式终点/onlyChapters 去重排序 |
| 02 | isPlaceholderName | 代词黑名单+纯数字+正常名 |
| 03 | canonicalCastName | 档案锚点优先（别名命中）+归不到 null |
| 04 | normalizePoolName | 全角折半角+符号剔除 |
| 05 | buildWindows | 单窗装下+锚点插 ⟦i⟧ 保序 |
| 06 | buildWindows 超长切窗 | EXCERPT_CHARS 上限切窗+pending 分窗 |
| 07 | parseResponse | JSON 提取+memory+无 JSON 报错 |
| 08 | resolvePool | 精确/规范化/最少使用兜底 |
| 09 | 场景分派正常落库 | scenes 数组→put（gap ≥10） |
| 10 | MIN_SCENE_GAP 钳制 | 间隔 <10 的切换丢弃 |
| 11 | 同池连续跳过 | 重复池不落库 |
| 12 | 未知池丢弃 | resolve null → skip（cursor null → 池甲 kept） |
| 13 | 规范化池解析 | 全角/符号折叠命中 |
| 14 | reassign | 清空本章旧标记再落 |
| 15 | 越界段号丢弃 | i 超出段落范围一律丢 |
| 16 | setMemory fail-closed | Mirror 未挂接显式报错 + runState roundtrip |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256 |
|---|---|
| cases/readaloud-ai-cast-usecase/case.json | （由 PRODUCT_PIN_SHA 钉机制覆盖） |
| cases/readaloud-ai-cast-usecase/src/prepare.mjs | 同上 |
| cases/readaloud-ai-cast-usecase/src/scenarios.ts | 同上 |
| cases/readaloud-ai-cast-usecase/golden.json | 同上 |

## AiCastPresetStore 覆盖边界（防误判，沿批 4 口径）

**AiCastPresetStore 仅落非 AI 面**：memoryMutex + memory/setMemory（本卡补齐）+ 凭据账本 +
AiCastRunState。AI 请求面（resolvePreset/buildSystemPrompt/scenePrompt/prompt 组装）
**未落**——UseCase 经 CastSystemPromptPort/SceneSystemPromptPort 注入，产品接线卡处理。

## 证据边界（替身可证/失效范围）

- **AI 网关替身（不伪造 AI 响应口径的落实）**：generateStream 按脚本顺序吐 Content 事件——
  「脚本」即测试显式给定的响应文本，网关本身零逻辑；可证 = parseResponse→决策矩阵→落库全链；
  失效 = 真模型行为（提示词质量、流式增量分片、ToolCallDelta 路径）。
- **ChapterContentPort（批 4 定义复用）**：段落 = 处理后段落数组下标；上游 BgmSceneStore.
  paragraphTexts 的 ReaderChapterSourceParser.parse 深链不复制（偏差登记）；
  失效 = 含图/含 HTML 章的锚点编号对齐。
- **CastSystemPromptPort/SceneSystemPromptPort（平台替身档 4）**：resolvePreset/buildSystemPrompt/
  scenePrompt 属 AI 面 prompt 组装；产品接线前由 case 注入固定文本；失效 = 真预设管理页。
- **BookChapter/ReplaceRule/ChineseUtils/JavaRegexCompat 最小投影 stub**：BookChapter 深链
  （词典族/规则引擎）被测面外——UseCase 只用 toc[i].title/bookUrl；失效 = 简繁转换/规则替换。
- **setMemory fail-closed（场景 16）**：Mirror 未挂接（attachMemoryMirror 未调）时显式报错；
  产品组合根接线在后续接线卡，挂接后可证 reconcile+凭据全链（批 4 Mirror golden 已覆盖）。

## 复现

```bash
apk2hap case --case cases/readaloud-ai-cast-usecase --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-ai-cast-usecase --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```