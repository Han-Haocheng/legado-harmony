# readaloud-local-resolver

readaloud 批 11（#592）的 resolve 切片：上游 `help/readaloud/resolve/LocalCharacterSpeakerResolver.kt`
（108 行，`object`，pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`）落到产品真身
`entry/src/main/ets/help/readaloud/resolve/LocalCharacterSpeakerResolver.ets`，并用产品真身重放 15 个确定性场景。

同批的 effect 存储（`VoiceEffectStore.kt`）已在批 4（#562）落产品文件并由 `cases/readaloud-cast-store` 覆盖，本 case 不重复测试；现场核对只做复用。

## 1. 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/resolve/LocalCharacterSpeakerResolver.kt（108） | entry/src/main/ets/help/readaloud/resolve/LocalCharacterSpeakerResolver.ets（325 行） | 1:1 + 产品真身 golden |
| help/readaloud/effect/VoiceEffectStore.kt（233） | entry/src/main/ets/help/readaloud/effect/VoiceEffectStore.ets（296 行，批 4） | 复用不重写（§5.1） |

依赖类型：`CanonicalSpeechParagraph` / `ChapterSpeechSegment` / `SpeechRoleType` / `SpeechResolutionSource`
取自 `model/audio/ReadAloudTypes.ets`；`SpeakerCharacter` 取自 `domain/usecase/ResolveLocalSpeakersUseCase.ets`
（借用位置，与 `domain/model/readaloud/SpeechIdentity.ets` 既有口径相同）。本 case 不建第二份模型。

## 2. 场景表（15 场景 / 29 项）

| # | 场景 id | 断言 |
|---|---|---|
| 01 | s01_empty_segments | 片段表为空直接返回 |
| 02 | s02_empty_characters | 角色表为空直接返回 |
| 03 | s03_before_colon | alias 后接冒号（前文）命中 |
| 04 | s04_before_verb | alias 后接说话动词与逗号命中 |
| 05 | s05_thought | 心声片段走 thought 分支（此例前文不含提示语，不改） |
| 06 | s06_after | 引号后置提示语命中（此例后文无逗号锚定，不改） |
| 07 | s07_ambiguous | 同名两角色 → 候选 2 个 → 不改 |
| 08 | s08_user_locked | userLocked 前置条件拦下 |
| 09 | s09_has_character | characterId 非 null 拦下（保留原 conf=80） |
| 10 | s10_narrator | 旁白片段不在解析角色集合 |
| 11 | s11_missing_paragraph | 段落 index 缺失不改 |
| 12 | s12_alias_normalized | 别名带引号，归一化后命中 |
| 13 | s13_negative_prefix | 别名前紧跟汉字（"老张三"）不命中 |
| 14 | s14_confidence_keep | 原置信度 0.98 高于 0.94 时保留 |
| 15 | s15_name_only | 仅名字（无 aliases）也进候选 |

每条输出格式：首行 `case=<label> in=<片段数> chars=<角色数> n=<返回数>`；随后每个片段一行
`i/id/p/s/e/role/chId/chName/conf/src/locked/text`（`conf` 为乘 100 加 0.5 取整，避开浮点格式化差异）。

## 3. golden 证据

- golden 文件：`cases/readaloud-local-resolver/golden.json`，sha256 `cbfc55d5f112333bd2808d24dbad80eb9852898e0d8bc1df161c3d0ed1607429`（与 `cases/local-character-resolver/golden.json` 逐字节相同）。
- 向量来源：沿用 `cases/local-character-resolver` 的上游 Kotlin 执行产物（kotlinc 编译 `harness/Main.kt`，`stable=true`、`runs=2`），本 case 未改动任何一个 golden 项。
- 对拍读数（`apk2hap verify-fidelity`）：`verdict=PASS`、`fidelityPct=100`（29/29 项、15/15 场景）、`missingScenarios=0`、`totalItems=29`。
- `apk2hap case --case cases/readaloud-local-resolver --json`：prepare / replay / fidelity 三 stage 全 PASS，`pass=true`，fail=0、skip=0。
- 形态：重现产物 `out/case/readaloud-local-resolver/actual.json` 为 2 空格缩进 JSON，golden 为单行 JSON；verify-fidelity 按 scenario/page 文本逐项比对（非字节比对）。

## 4. 文件锚（改动后必须同步刷新 pin）

`src/prepare.mjs` 的 `PRODUCT_PIN_SHA` 钉六枚产品文件（sha256）：

| 产品文件 | sha256 |
|---|---|
| entry/src/main/ets/help/readaloud/resolve/LocalCharacterSpeakerResolver.ets | 954bf81d979366256da658d59bbb1490ed9e127dc89e02ed91da361ccd895022 |
| entry/src/main/ets/model/audio/ReadAloudTypes.ets | 0632ef6d3db11e6749a8a490d9233a9e1fe6cda8784c938c38c02b60edf19aa1 |
| entry/src/main/ets/help/config/settings/SettingsEnums.ets | 286abcf4a230d31e95459a6f925dfc8a7beaaacd07f89b812f7188169d5b478d |
| entry/src/main/ets/domain/usecase/ResolveLocalSpeakersUseCase.ets | c831bee5adf9c28c5657ea6e4ac67ea4ae17a0ece910ad16bb3ebb9c7ccf0829 |
| entry/src/main/ets/data/entities/BookCharacterProfile.ets | d4029917cd01c42a8d7c649b932eb122791cd5fdcace27e0ab2711fbf4cd663b |
| entry/src/main/ets/data/repository/ChapterSpeechRepository.ets | 8d868f6edc1427cd08862cf9bfc8b61476cefd20f2ff87b13373ef7deabee5d2 |

产品文件 sha 变更后必须重跑本 case；行为变了按「行为已变」同步 golden 并在 README 记录。

## 5. 证据边界

- golden 由**真实上游 Kotlin 源码**编译执行产出（无 stub）；但 node 侧重放的 `actual` 是产品 `.ets` 复制为 `.ts` 后执行的结果，
  **不是 ArkTS 运行时**——不证明 ArkTS 编译器/真机行为，只证明重放语义在这 15 场景上与 golden 项一致。
- ArkTS 运行面改写：上游三条正则的负向后行断言 `(?<![\p{L}\p{N}_])` 改为前导消费 `(?:^|[^\p{L}\p{N}_])`，
  `afterRegex` 内该断言恒真故省略；正则只做 `containsMatchIn` 布尔判定且锚定串尾，行为在本 15 场景内对拍通过。
  Java `\s` 用显式字符类（6 个码点），不采用 JS `\s`；`SpeechRoleType`/`SpeechResolutionSource` 改用产品枚举（值同上游 storageValue）。
- 未覆盖：别名两端「空白+引号」混合顺序（本实现按上游先 trim 空白再 trim 引号，golden 无此用例）、
  前后文超 64 code unit 的截断边界、候选超过 2 个时的取舍细节、emoji/代理对名字。
- 未验证：ArkTS 可达编译与真机运行（本批门禁只跑 node 重放与静态脚本；构建由 Lead 在唯一构建树执行）。

## 复现

```bash
apk2hap case --case cases/readaloud-local-resolver --json
node --experimental-strip-types cases/readaloud-local-resolver/src/scenarios.ts
apk2hap verify-fidelity --golden cases/readaloud-local-resolver/golden.json \
  --actual out/case/readaloud-local-resolver/actual.json --json
node scripts/gate-harmony-slice.mjs --case readaloud-local-resolver --no-cache --json
```
