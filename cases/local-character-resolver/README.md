# local-character-resolver（功能侧 · 本地说话人解析，Kotlin 源）

上游主体：`app/src/main/java/io/legado/app/help/readaloud/resolve/LocalCharacterSpeakerResolver.kt`（108 行，`object`）。
转写产物：本 case 内 `src/localCharacterResolver.ts`（436 行，1:1）→ `out/.../ets/localCharacterResolver.ets`。

朗读链路里「这句台词是谁说的」的**本地（规则）段**：不看 AI 结果，只用角色名/别名 + 前后文里的说话动词与冒号判角色；
候选人不是恰好一个就不改（宁可不认，也不猜）。这条切片与 `readaloud-segmenter` 同一域但不同环节：
那条产「片段 + 角色类型」，这条把角色类型落到具体人物。

## 范围

- 判层：功能侧（第一层，Q2）→ 逐行 1:1。判据见 `harmony/docs/arkts-three-layer-spec.md` §1/§2。
- 侦察实测（`extract-closure --root <repo>/app --entry ...LocalCharacterSpeakerResolver.kt`）：
  `closureMode=minimal`、`files=2`（entry + `ReadAloudSpeechModels.kt`）、`includeLoc=343`、`coupled=0`、`unresolved=0`、`manualExtractions=0`。
- 闸门 3c（外部库族）：未命中。闭包 0 个未解析符号，无 Gson/OkHttp/Hutool 面。
- 闸门 3d（自研耦合）：未命中。`coupledLoc/includeLoc = 0`、`manualExtractions = 0 < 8`、无 Room/DAO/Koin 行为依赖，闭包内无 `@Keep` 注解（无需 replacements）。
- ROI v3：门 A 不过（`autoLines=0`，走人工语义转写 + golden 取证）；门 B 过
  （body=343 ≥ 80、stubFiles=0 ≤ 2×2=4、evidenceCost/body = 264/343 ≈ 0.77 ≤ 2.0）。
- 形状：输入 = `List<CanonicalSpeechParagraph>` + `List<ChapterSpeechSegment>` + `List<SpeakerCharacter>`；
  输出 = 改写后的 `List<ChapterSpeechSegment>`（只动 `characterId` / `characterName` / `confidence` / `source`）。
- 关键判据（照抄上游）：`shouldResolve = !userLocked && characterId == null && roleType ∈ {Character, Thought}`；
  候选人按 `distinctBy(character.id).take(2)` **必须恰好 1 个**；`confidence = maxOf(原值, 0.94f)`；`source = Local`。

## 期望数字

| 项 | 数字 |
|---|---|
| golden 场景 / 项 | 15 场景 / 29 项 |
| gen-golden | exit 0、`stable=true`、`runs=2`；`goldenSha256=cbfc55d5f11233` |
| verify-fidelity | fidelity 100%（29/29 项、15/15 场景），missingScenarios 0，totalItems 29（非 NO_ITEMS） |
| adapt-arkts | 残留 0 处（`--fail-on-residual` exit 0），扫描 1 文件、`transforms=0`、仅 1 条 `extension-rename` |
| case.ts | 5 stage 全 PASS，counts fail 0 / skip 0 |

## 覆盖的解析分支（15 场景）

| 需求 | 场景 | 断言到的东西 |
|---|---|---|
| 片段为空 | `s01_empty_segments` | 早退，原样返回 |
| 角色表为空 | `s02_empty_characters` | 同早退口径 |
| 冒号提示语在前 | `s03_before_colon` | `张三：` 命中 beforeSpeechRegex |
| 说话动词 + 逗号在前 | `s04_before_verb` | `张三说道，` 命中 beforeVerbRegex |
| 心声片段 | `s05_thought` | Thought 只认 `心想/心道/暗道/想道` 专门分支 + 通用动词 |
| 后置提示语 | `s06_after` | 闭引号后 `张三说道` 命中 afterRegex |
| 同名候选人两人 | `s07_ambiguous` | `distinctBy(id).take(2)` 得 2 → `singleOrNull` 为 null → 不改 |
| 用户锁定 | `s08_user_locked` | `!userLocked` 前置条件 |
| 已有角色 | `s09_has_character` | `characterId == null` 前置条件 |
| 旁白片段 | `s10_narrator` | 角色类型不在 {Character, Thought} |
| 段落缺失 | `s11_missing_paragraph` | `paragraphsByIndex` 取不到 → 不改 |
| 别名归一化 | `s12_alias_normalized` | 别名 `“四哥”` 去引号后命中 |
| 别名前有字母 | `s13_negative_prefix` | `老张三：` 不算（`(?<![\p{L}\p{N}_])` 负向断言） |
| 原置信度更高 | `s14_confidence_keep` | `maxOf(0.98, 0.94)` 保留 0.98 |
| 名字命中 | `s15_name_only` | 候选集是 `name + aliases` |

每行输出：首行 `case=… in=… chars=… n=…`；随后每个片段一条 `i/id/p/s/e/role/chId/chName/conf/src/locked/text`
（`chId=<null>` 表示仍未认到人，`conf` 为整数百分比，`locked` 为 0/1）。

## 复现

工作目录：`cd <repo>/harmony`（`cases` 与 `harmony/cases` 是同一真身的符号链接）。${refs} 换成任意可写 refs 根。

```bash
APK2HAP_BIN=${APK2HAP_BIN:-$HOME/.local/bin/apk2hap}   # 工具为全局 CLI，仓内无副本
cd <repo>/harmony

# 1 自举：闭包缺失时就地跑 extract-closure，体检（minimal / 2 文件 / unresolved=0 / boundaries=0 / entry 在列，任一不符 exit 2），
#   再把 Main.kt 拷进闭包、同步 src/store-only
node cases/local-character-resolver/prepare.mjs --refs ${refs}

# 2 golden（必须串行：与其它切片共用一把 kotlinc 锁）
flock ${refs}/../.kotlinc.lock -c \
  'apk2hap gen-golden --lang jvm --src ${refs}/b3/local-character-resolver/closure-min \
     --main ${refs}/b3/local-character-resolver/closure-min/Main.kt \
     --out out/case/local-character-resolver/golden --json'

# 3 重放 + 保真
node --experimental-strip-types cases/local-character-resolver/src/replay.ts > out/case/local-character-resolver/actual.json
"$APK2HAP_BIN" verify-fidelity --golden cases/local-character-resolver/golden.json \
  --actual out/case/local-character-resolver/actual.json --json

# 4 适配（只吃 src/store-only，禁把 replay/harness 喂进去）
"$APK2HAP_BIN" adapt-arkts --src cases/local-character-resolver/src/store-only \
  --out out/case/local-character-resolver/ets --ets \
  --report out/case/local-character-resolver/adapt-report.json --fail-on-residual

# 5 切片门禁
node ../../harmony/scripts/gate-harmony-slice.mjs --case local-character-resolver --refs ${refs} --json
```

工具为全局 CLI，仓内无副本；外部语料需 `APK2HAP_CODE_ROOT` 指向自造数据根（详见 `docs/facts/apk2hap-tool-feedback.md` P0-1）。

## 转写面（重要）

按 s-tier-slice-loop 步 11b：只转被测主体真正消费的声明。

| 闭包文件 | 行数 | 处理 |
|---|---|---|
| `resolve/LocalCharacterSpeakerResolver.kt` | 108 | 全转（`resolve` / `buildAliasCandidates` / `normalizeAlias` / 内嵌 `AliasCandidate` 的四条正则与 `matchesBefore`/`matchesAfter` / `shouldResolve` 扩展属性） |
| `domain/model/readaloud/ReadAloudSpeechModels.kt` | 235 | **只转子集**：`CanonicalSpeechParagraph`、`ChapterSpeechSegment`（只保留解析路径读写的 19 个字段）、`SpeakerCharacter`、`SpeechRoleType`/`SpeechResolutionSource` 的 storageValue；其余声明（`ReadAloudVoice`/`ChapterSpeechAnalysis`/`SpeechPlanItem`/…）未转 |

未转部分**没有 golden 覆盖**，也不声称等价；它们只为让 JVM golden 能按真实上游源码编译。
语言构造映射（`Regex.escape` → `regexEscape`、Java `\s` → 显式字符类 `WS`、`linkedMapOf` → 保序数组）
写在 `src/localCharacterResolver.ts` 文件头，均属构造差异而非语义差异。

## 证据边界

- golden 由**真实上游 Kotlin 源码**经 kotlinc 编译、两次运行逐字节一致后产出（`stable=true`、`runs=2`），不是桩替身；
  本 case 不带 `stubs/` 目录，也没有 `manual-extractions.json`（闭包内无未解析符号，无需剥离）。
- golden 只覆盖 `LocalCharacterSpeakerResolver.resolve` 在 15 个场景上的行为；fidelity 100% 说明**两侧在这些场景上行为一致**，
  不代表任意文本、也不代表与 Android 运行环境（无 Android 运行时参与本 golden）等价。
- golden sha256：`cbfc55d5f112333bd2808d24dbad80eb9852898e0d8bc1df161c3d0ed1607429`（`golden.json`）。
- 未验证：真机 ArkTS 运行时（本 case 只到 adapt 产物，产品接入由 Lead 统一做）、长篇章节里候选人 >2 时的取舍、AI 段与本地段的合并顺序。
