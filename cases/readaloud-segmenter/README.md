# readaloud-segmenter（功能侧 · 规则切分核心，Kotlin 源）

上游主体：`app/src/main/java/io/legado/app/help/readaloud/segment/RuleBasedSpeechSegmenter.kt`（232 行，`object`）
＋ `.../segment/SpeechEmotionDetector.kt`（30 行）。
转写产物：本 case 内 `src/readAloudSegmenter.ts`（478 行，1:1）→ `out/.../ets/readAloudSegmenter.ets`。

朗读域（`help/readaloud/**` 60 文件 / 10,541 行）此前只补过 `cast-markers` 的标记解析一小支，
这是**朗读切分主干**的第一条切片：把章节语义段落切成带角色（旁白/角色/心声）、置信度、情绪的朗读单元。

## 范围

- 判层：功能侧（第一层，Q2「定义状态/动作/数据」）→ 逐行 1:1，允许不同的只有日志/异常细节。判据见 `harmony/docs/arkts-three-layer-spec.md` §1/§2。
- 侦察实测（`extract-closure --root <repo>/app --entry ...RuleBasedSpeechSegmenter.kt`）：
  `closureMode=minimal`、`files=8`、`includeLoc=1401`、`coupled=0`、`unresolved=0`、`manualExtractions=0`；
  闭包内无 `tools/` 路径，故不需要 3b 去污染。
- 闸门 3c（外部库族）：未命中。unresolved 里没有任何 Gson/OkHttp/Hutool 符号（实测 0 项），
  闭包全是 `app/domain/model/**` 的纯数据类 + 被测两个文件。
- 闸门 3d（自研耦合）：未命中。`coupledLoc/includeLoc = 0`、`manualExtractions = 0 < 8`、无 Room/DAO/Koin 行为依赖。
  唯一命中的 `androidx.annotation.Keep` 是纯注解：按 s-tier 步 4 用 `manual-extractions.replacements` **机械剥离**
  （1 处 import + 19 处 `@Keep`），不写替身、不计入 stub。
- ROI v3：门 A 不过（`autoLines=0`，映射表没有朗读域的等价映射，本切片走「人工语义转写 + golden 取证」）；
  门 B 过（body=1401 ≥ 80、stubFiles=0 ≤ 2×8=16、evidenceCost/body = 151/1401 ≈ 0.11 ≤ 2.0）。
- 形状：输入 = `List<CanonicalSpeechParagraph>`（index / text / chapterPosition）+ `ContentSplitPolicy?`；
  输出 = `List<SpeechSegmentDraft>`（paragraphIndex / start / end / chapterPosition / text / roleType / confidence / emotion / source）。
  **纯函数 + 无 IO**：不读设置、不读数据库、不取系统时间，这是它能在 JVM 与 Node 两侧逐字节复现的原因。

## 期望数字

| 项 | 数字 |
|---|---|
| golden 场景 / 项 | 16 场景 / 40 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=83c18814815bbb` |
| verify-fidelity | fidelity 100%（40/40 项、16/16 场景），missingScenarios 0，totalItems 40（非 NO_ITEMS） |
| adapt-arkts | 残留 0 处（`--fail-on-residual` exit 0），扫描 1 文件、`transforms=0`、仅 1 条 `extension-rename` |
| case.ts | 5 stage 全 PASS，counts fail 0 / skip 0 |

## 覆盖的切分分支（16 场景）

| 需求 | 场景 | 断言到的东西 |
|---|---|---|
| 空输入 | `s01_empty` | 段落为空时直接返回空表 |
| 纯旁白 | `s02_plain_narrator` | 无引号无冒号 → 单条 0.95 旁白 |
| 引号台词 + 冒号提示语 | `s03_quoted_speech` | 提示语切旁白（0.9）、引号内切角色（0.72） |
| 未闭合引号跨段续接 | `s04_open_quote_carry` | 前段 0.68 角色 + 后段从闭引号起同角色 |
| 心声提示语 | `s05_thought` | `心想/心道/暗道/想道` → Thought 角色 |
| 英文撇号 | `s06_apostrophe` | `don't` 里的 `'` 不算引号对（`isWordApostrophe`） |
| 提示语过长 | `s07_long_cue` | cue 长度 > 24 → 不切，整段旁白 |
| 半角冒号 | `s08_halfwidth_colon` | `：` 与 `:` 同判据 |
| 相邻同角色合并 | `s09_merge_adjacent` | `mergeAdjacent` 合并后 confidence 取小 |
| 短引号 | `s10_short_quote` | 内文 <6 字且无句末标点 → 判旁白并与前段合并 |
| 整段划分 | `s11_policy_paragraph` | `allowRoleSplits=false` → 段内不拆、空段丢弃、0.95 |
| 整页划分 | `s12_policy_page` | 同判据，仅 mode 不同 |
| 章节坐标 | `s13_chapter_offset` | `chapterPosition` 非零时 cp = chapterPosition + start |
| 多种引号对 | `s14_quote_kinds` | `“”` / `「」` / `『』` 三对对位 |
| 段首冒号 | `s15_empty_cue` | 空 cue 不拆 |
| 显式句级策略 | `s16_sentence_policy` | `allowRoleSplits=true` 与 null 同口径 |

每行输出的字段：首行 `case=… in=… policy=… n=…`（`policy` 是 `ContentSplitPolicy.identifier`，`<null>` 表示走重载）；
随后每个片段一条 `i/p/s/e/cp/role/src/conf/emo/t`（`conf` 是「乘 100 加 0.5 再截断」的整数百分比，避开平台浮点格式化差异）。

## 复现

工作目录：`cd <repo>/harmony`（`cases` 与 `harmony/cases` 是同一真身的符号链接）。${refs} 换成任意可写 refs 根。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

# 1 自举：闭包缺失时就地跑 extract-closure，体检（minimal / 8 文件 / unresolved=0 / boundaries=0 / entry 在列，任一不符 exit 2），
#   再把 Main.kt 拷进闭包、同步 src/store-only
node cases/readaloud-segmenter/prepare.mjs --refs ${refs}

# 2 golden（必须串行：与其它切片共用一把 kotlinc 锁）
flock ${refs}/../.kotlinc.lock -c \
  'apk2hap gen-golden --lang jvm --src ${refs}/b3/readaloud-segmenter/closure-min \
     --main ${refs}/b3/readaloud-segmenter/closure-min/Main.kt \
     --manual-extractions cases/readaloud-segmenter/manual-extractions.json \
     --out out/case/readaloud-segmenter/golden --json'

# 3 重放 + 保真
node --experimental-strip-types cases/readaloud-segmenter/src/replay.ts > out/case/readaloud-segmenter/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/readaloud-segmenter/golden.json \
  --actual out/case/readaloud-segmenter/actual.json --json

# 4 适配（只吃 src/store-only，禁把 replay/harness 喂进去）
"$APK2HAP_BIN" adapt-arkts --src cases/readaloud-segmenter/src/store-only \
  --out out/case/readaloud-segmenter/ets --ets \
  --report out/case/readaloud-segmenter/adapt-report.json --fail-on-residual

# 5 切片门禁
node ../../harmony/scripts/gate-harmony-slice.mjs --case readaloud-segmenter --refs ${refs} --json
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

## 转写面（重要）

按 s-tier-slice-loop 步 11b：只转被测主体真正消费的声明，闭包其余部分不转，**也不计完成度**。
闭包 8 文件 / 1401 行的转写面如下：

| 闭包文件 | 行数 | 处理 |
|---|---|---|
| `segment/RuleBasedSpeechSegmenter.kt` | 232 | 全转（`segment` / `addPlainSegments` / `quoteRole` / `indexOfNextQuote` / `isWordApostrophe` / `mergeAdjacent` / 内嵌 `OpenQuote`） |
| `segment/SpeechEmotionDetector.kt` | 30 | 全转（8 条情绪正则 + 优先级顺序） |
| `domain/model/readaloud/SpeechEmotion.kt` | 18 | 枚举值 9 个转成字符串常量 + `storageValue` |
| `domain/model/readaloud/ReadAloudSpeechModels.kt` | 235 | **只转子集**：`CanonicalSpeechParagraph`、`SpeechSegmentDraft`（含 `copy` 的合并分支）、`SpeechRoleType`、`SpeechResolutionSource` 的 storageValue；其余 13 个声明（`ReadAloudVoice`/`ChapterSpeechSegment`/`SpeakerCharacter`/…）未转，切分路径不消费 |
| `domain/model/readaloud/ReadAloudContentSplit.kt` | 244 | **只转子集**：`ContentSplitPolicy` 的 4 个字段与 `identifier` 拼法；`ReadAloudContentSplitter`/`ReadAloudContentSplitSetting`/`ReadAloudSplitSymbol`/`ContentSplitPolicies` 未转 |
| `domain/model/settings/ReadAloudSettings.kt` | 108 | **只转子集**：`ReadAloudContentSplitMode` 的 4 个 storageValue（TS 侧为字符串常量）；`ReadAloudSettings` 数据类与其他枚举未转 |
| `domain/model/AiModels.kt` | 480 | **未转**：只被 `ReadAloudSettings` 当类型引用，切分计算不消费；仅作 golden 编译依赖 |
| `domain/model/TranslationConstants.kt` | 54 | **未转**：同上，纯类型依赖 |

未转部分**没有 golden 覆盖**，也不声称等价；它们只为让 JVM golden 能按真实上游源码编译。

## 证据边界

- golden 由**真实上游 Kotlin 源码**经 kotlinc 编译、两次运行逐字节一致后产出（`stable=true`、`runs=2`），不是桩替身；
  本 case 不带 `stubs/` 目录，`manualExtractions` 只有 `replacements`（机械剥离 `@Keep` 注解，不参与切分计算）。
- golden 只覆盖 `RuleBasedSpeechSegmenter` + `SpeechEmotionDetector` 的行为；TS 侧与 harness 同构，fidelity 100% 说明
  **两侧在 16 个场景上行为一致**，不代表在任意输入、也不代表与 Android 运行环境（无 Android 运行时参与本 golden）等价。
- golden sha256：`83c18814815bbbf6db91cdb275716f85c5ea01a2d3d6206ea3f180a1ccdafc0f`（`golden.json`）。
- 未验证：真机 ArkTS 运行时（本 case 只到 adapt 产物，产品接入由 Lead 统一做）、超长章节的性能、多字节代理对文本的端到端朗读。
