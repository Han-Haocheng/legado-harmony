# readaloud-cloud-tts-synth —— CloudTts 合成编排层（readaloud 批 8，#581）

backend-gap-audit A② 批 8（上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）。被测对象：
`help/readaloud/cloud/CloudTtsAudioSynthesizer.ets`（新增编排层）+ 复用的批 7 映射器/提供商族。

## 1. 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/playback/CloudTtsAudioSynthesizer.kt（98） | help/readaloud/cloud/CloudTtsAudioSynthesizer.ets | 1:1+golden；两处重载合并为联合参数（方法名不变）；File→路径字符串+fileIo |
| help/readaloud/playback/CloudTtsEmotionMapper.kt（93） | help/readaloud/cloud/CloudTtsEmotionMapper.ets（批 7 已落，本批复用） | 1:1，不写第二份 |
| help/readaloud/playback/CloudTtsRoleInstructionMapper.kt（20） | help/readaloud/cloud/CloudTtsRoleInstructionMapper.ets（批 7 已落，本批复用） | 1:1，不写第二份 |
| help/readaloud/playback/CharacterPerformanceInstructionBuilder.kt（52） | help/readaloud/cloud/CharacterPerformanceInstructionBuilder.ets（批 7 已落，本批复用） | 1:1，不写第二份 |
| help/readaloud/playback/CloudTtsProvider.kt（73） | help/readaloud/cloud/CloudTtsProvider.ets + CloudTtsProviderRegistry.ets（批 7 已落，本批复用） | 1:1 |
| domain/model/readaloud/CloudTtsVoiceConfig.kt（21） | domain/model/readaloud/CloudTtsVoiceConfig.ets（已有 canonical，复用） | 1:1 |
| domain/model/readaloud/CloudTtsModels.kt（151） | domain/model/readaloud/CloudTtsModels.ets（已有 canonical，复用） | 1:1 |

删除：无（批 7 的三映射器与注册表在 #573 / PR #579 已落盘，本批直接复用，不新增重复实现）。
新增产品文件仅 1 个：`help/readaloud/cloud/CloudTtsAudioSynthesizer.ets`（254 行）。

## 2. 场景表（10 场景 / 56 页）

| # | 场景 | 断言 |
|---|---|---|
| 01 | fetchVoices 校验与双签名 | engineId 重载：OpenAI 13 音色、缺失/停用/未知 provider 三类错误；engine 重载不校验 enabled；Azure 音色目录 GET 透传 |
| 02 | synthesize(engine/request/output) 直通与落盘 | 请求体透传、mkdirs 父目录、覆盖写、无父路径、返回 length>0 |
| 03 | voice 默认配置全链路（OpenAI） | traitsJson/emotionCatalogJson 为 `[]` 时回默认配置，请求体无 instructions、默认 speed=1 |
| 04 | 引擎缺失/停用短路 | 返回 false、HTTP 调用 0 次、不落盘 |
| 05 | Azure 全配置字段透传 | locale/style/role/prosody(speed,pitch,volume)/format 进 SSML；sampleRate 不参与 Azure 输出 |
| 06 | OpenAI 指令拼接 | 配置 instructions → 角色表演 → 心声 → 情绪四段按序以单空格拼接 |
| 07 | 情绪 style 命中/开关/回落 | 目录命中替换 style、automaticEmotion=false 保留 config.style、空目录回落 config.style、Mimo 映射「开心」+ SSE PCM 包 WAV |
| 08 | 默认 VoicePoolNamesPort 与空档案 | 未注入端口时池名不进指令；characterPerformance=null 不产生角色指令 |
| 09 | 非法 JSON 回退与空白过滤 | 非法 traitsJson/emotionCatalogJson 回默认/空集；空白 instructions 被滤除；未知情绪值回中性 |
| 10 | 错误传播面 | 提供商 HTTP 500 与缺失凭据错误原样抛出且不落盘；未知 provider 报错 |

## 3. golden 证据

- 生成：`apk2hap gen-golden --lang js-ts --main cases/readaloud-cloud-tts-synth/src/golden-harness.mjs --out out/case/readaloud-cloud-tts-synth/golden --json`
  → exit 0、`stable=true`、`runs=2`、`goldenSha256=a8bdac53b439feceb5259eb99e477ecb6053775447ddcd22bf79953e3bc310b2`。
- 对拍：`apk2hap case --case cases/readaloud-cloud-tts-synth --json` → pass 3 / warn 0 / fail 0 / skip 0；
  `verify-fidelity` → `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=56`。
- 向量来源：按上游 CloudTtsAudioSynthesizer.kt 与三映射器 Kotlin 语义逐条人工核对后冻结（非 kotlinc 执行产物）。

## 4. 文件锚（改动后必须同步更新）

- 产品钉 19 枚硬编码在 `cases/readaloud-cloud-tts-synth/src/prepare.mjs`（13 个 cloud .ets + CloudTtsModels/CloudTtsVoiceConfig/SpeechEmotion/ReadAloudTypes/CloudTtsEngineGateway/SettingsEnums）。
- `golden.json` sha256：`a8bdac53b439feceb5259eb99e477ecb6053775447ddcd22bf79953e3bc310b2`。
- 产品 sha 变更后必须重跑本 case；行为改变则按「行为已变」重产 golden 并刷新钉值与本文数字。

## 5. 证据边界（替身可证/失效范围）

- **@kit.CoreFileKit fileIo 内存文件表（平台替身档 4）**：上游 `java.io.File`（parentFile.mkdirs / writeBytes / length）→ 路径字符串 + fileIo；case 用内存 Map 替身承载 openSync/writeSync/closeSync/mkdirSync/statSync。可证 = 父目录创建、覆盖写、length>0 判据与落盘字节；失效 = 真实文件系统权限/磁盘满/并发、HarmonyOS fileIo 实际实现。
- **CloudTtsHttpClientPort（档 4）**：沿 #579 的 fakeResponses 内存实现；可证 = 编排层组装出的 CloudTtsSynthesisRequest 经提供商转成请求后的各字段与错误传播；失效 = 真实网络传输/TLS/超时/重试。
- **@kit.ArkTS util（档 4）**：TextEncoder/TextDecoder 走 Node Buffer，generateRandomUUID 确定性递增；可证 = UTF-8 编解码与 UUID 形态；失效 = HarmonyOS 实际 util 与真随机源。
- **@kit.CryptoArchitectureKit（档 4）**：createMd/createSymKeyGenerator/createMac 走 node:crypto（本 case 场景不触发 AWS 签名路径，仅注册表依赖引入）；失效 = HarmonyOS 真 cryptoFramework 行为。
- **VoicePoolNamesPort（档 4）**：上游 CharacterPerformanceInstructionBuilder 直读 VoicePoolStore.poolNameOrEmpty；本端构造注入端口。case 用固定映射（young_adult→男青年）与未注入时的默认空端口。可证 = 池名注入与缺省不伪造池名；失效 = 真实 VoicePoolStore DB 状态与池名校验。
- **GSON → JSON.parse 逐字段读（档 4）**：可证 = 场景内合法/非法 traitsJson 与 emotionCatalogJson 的默认回退、空值过滤；失效 = GSON 对极端类型混合（如 null 覆盖非空 Kotlin 字段）的宽容边界。
- **golden 边界**：向量是按上游 Kotlin 语义人工推导的冻结向量（非 kotlinc 编译执行），fidelity 100% 只证明产品在 10 场景/56 页与这些向量逐字节一致，不证明任意输入与 Android 运行时等价。
- **未覆盖**：真实文件系统与 HTTP、真机 ArkTS 运行时、AppModule/组合根接线、其它提供商 HTTP 细节（见 readaloud-cloud-tts 批 7 覆盖）。

## 6. 转写面（重要）

本批只转写批 8 的 `CloudTtsAudioSynthesizer.kt`；批 7 的 3 映射器与 7 家提供商+注册表沿用 #573 / PR #579 的落盘（已有 readaloud-cloud-tts golden）。本批**未转且无 golden 覆盖**：`HttpTtsAudioSynthesizer.kt`、`HttpTtsSynthesisLimiter.kt`、`HttpTtsEmotionMapper.kt`、`SystemTtsFileSynthesizer.kt`、`HttpTtsCatalogParser.kt` 等后续批文件；集成调用方（AppModule / 朗读服务）也不在本批范围。

## 7. 复现

命令在仓库根执行；CLI 环境口径见 `docs/facts/case-readme-standard.md` §1。

```bash
node cases/readaloud-cloud-tts-synth/src/prepare.mjs
node --experimental-strip-types cases/readaloud-cloud-tts-synth/src/scenarios.ts
apk2hap gen-golden --lang js-ts --main cases/readaloud-cloud-tts-synth/src/golden-harness.mjs --out out/case/readaloud-cloud-tts-synth/golden --json
apk2hap verify-fidelity --golden cases/readaloud-cloud-tts-synth/golden.json --actual out/case/readaloud-cloud-tts-synth/actual.json --json
apk2hap case --case cases/readaloud-cloud-tts-synth --json
node scripts/gate-harmony-slice.mjs --case readaloud-cloud-tts-synth --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```
