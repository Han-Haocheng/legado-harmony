# readaloud-cloud-tts —— CloudTts 提供商族（readaloud 批 7，#573）

backend-gap-audit A② 批 7（上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）。被测对象：
`help/readaloud/cloud/` 下的 CloudTts 基类 + 注册表 + 七家云厂商 + 三个指令/情绪映射器（12 个 .ets，全部 1:1 逐项复刻）。

## 1. 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/playback/CloudTtsProvider.kt（73） | help/readaloud/cloud/CloudTtsProvider.ets + CloudTtsProviderRegistry.ets | 1:1+golden；注册表拆文件避免 ArkTS 循环 import |
| help/readaloud/playback/OpenAiCloudTtsProvider.kt（73） | help/readaloud/cloud/OpenAiCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/GeminiCloudTtsProvider.kt（94） | help/readaloud/cloud/GeminiCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/MimoCloudTtsProvider.kt（89） | help/readaloud/cloud/MimoCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/AzureSpeechCloudTtsProvider.kt（96） | help/readaloud/cloud/AzureSpeechCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/AlibabaCloudTtsProvider.kt（95） | help/readaloud/cloud/AlibabaCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/AwsPollyCloudTtsProvider.kt（149） | help/readaloud/cloud/AwsPollyCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/VolcengineCloudTtsProvider.kt（86） | help/readaloud/cloud/VolcengineCloudTtsProvider.ets | 1:1+golden |
| help/readaloud/playback/CloudTtsEmotionMapper.kt（93） | help/readaloud/cloud/CloudTtsEmotionMapper.ets | 1:1+golden |
| help/readaloud/playback/CloudTtsRoleInstructionMapper.kt（20） | help/readaloud/cloud/CloudTtsRoleInstructionMapper.ets | 1:1+golden |
| help/readaloud/playback/CharacterPerformanceInstructionBuilder.kt（52） | help/readaloud/cloud/CharacterPerformanceInstructionBuilder.ets | 1:1+golden |
| domain/model/readaloud/CloudTtsModels.kt（151） | domain/model/readaloud/CloudTtsModels.ets（已有 canonical，复用不复制） | 1:1（上一批已落） |
| domain/model/readaloud/CloudTtsVoiceConfig.kt（21） | domain/model/readaloud/CloudTtsVoiceConfig.ets（已有 canonical，复用不复制） | 1:1（上一批已落） |

删除：`help/readaloud/cloud/CloudTtsModels.ets` 与 `help/readaloud/cloud/CloudTtsVoiceConfig.ets`（上一实现者未跟踪的重复副本，与 canonical 同名双类；已删除，全部导入改走 `domain/model/readaloud/`）。
新增：`CloudTtsProviderRegistry.ets`（上游同文件 CloudTtsProviderRegistry 类拆出；七家默认顺序一致）。

## 2. 场景表（15 场景 / 79 页）

| # | 场景 | 断言 |
|---|---|---|
| 01 | 注册表与工具函数 | 七家注册类型顺序、空 registry/未知类型错误文案、escapeXml、pcm16MonoToWav 44 字节头、decodeBase64（空白/padding/无 padding）、requireCloudTtsSuccessful 两种错误文案 |
| 02 | 情绪/角色/表演指令映射 | 情绪表（OpenAI/Mimo/Azure/Alibaba/AwsPolly/Volcengine/大小写/未知回空）、角色指令表、CharacterPerformanceInstructionBuilder 三态（含控制字符清洗） |
| 03 | OpenAI 请求/响应与音色表 | 13 音色；POST /audio/speech；body 含 instructions（非 tts-1）；二进制响应 |
| 04 | OpenAI 分支与错误面 | voice_ 对象形态、tts-1 省略 instructions、opus；缺 key/速度越界/不支持格式/HTTP 400/空响应 |
| 05 | Gemini 请求/响应与音色表 | 29 音色；默认 baseUrl 与 :generateContent；DIRECTOR'S NOTES/TRANSCRIPT prompt；audio/wav 透传 |
| 06 | Gemini PCM 包装与错误面 | 自定义 baseUrl（去尾 / 与 /openai）、models/ 前缀剥离；裸 PCM 包 24k WAV；无音频/缺 key/缺 model |
| 07 | Mimo SSE 与音色表 | 9 音色（styles/sampleRate）；SSE 多分片 base64、非 JSON 行跳过、[DONE] 截停；空音频与校验错误 |
| 08 | Azure 音色表解析 | LocalName 优先/DisplayName 回退/ShortName 兜底、StyleList/RolePlayList/SampleRateHertz；GET 请求头；缺 key |
| 09 | Azure SSML 与错误面 | 转义、style+role 包装、locale 从 voiceId 推导、Float 百分比（pitch/volume）、rate 文本、wav/OGG→opus+mp3 输出格式头；缺 voice/区域 |
| 10 | Alibaba SSE PCM 合成 | 4 音色；instruct 模型拼 instructions（；分隔）、locale 空→Auto、SSE base64 PCM→WAV 24k |
| 11 | Alibaba URL 回退与错误面 | 无 data 时按 url 下载 GET；mp3 保持 request.format、sampleRate 24000；无音频/缺 key/HTTP 502 |
| 12 | AWS Polly 音色分页与签名 GET | NextToken 分页（URLEncoder + %2B%2F%3D）、SupportedEngines、Name/LanguageCode/Gender 回退、按 id distinct；SigV4 GET 签名 |
| 13 | AWS Polly 合成与错误面 | wav→pcm+SampleRate 字符串→WAV、mp3 原样；SigV4 POST 签名（含 payloadHash）；坏格式/空文本/缺 secret/HTTP 500 |
| 14 | Volcengine 请求/响应 | 4 音色；optionsJson cluster/uid 覆盖；reqid 形态校验（掩码断言）；code=3000 成功；mp3 |
| 15 | Volcengine 回退与错误面 | 非法 optionsJson 回默认 cluster/uid；ogg_opus；AppID/语速/音调/音量/格式校验；code!=0 与空 data 错误 |

## 3. golden 证据

- 生成：`apk2hap gen-golden --lang js-ts --main cases/readaloud-cloud-tts/src/golden-harness.mjs --out out/case/readaloud-cloud-tts/golden --json`
  → exit 0、`stable=true`、`runs=2`、`goldenSha256=bacf4187552624bca2eddfde80a8c3c965daaa886c58da2908881f05b1e91086`。
- 对拍：`apk2hap case --case cases/readaloud-cloud-tts --json` → pass 3 / fail 0 / skip 0；
  `verify-fidelity` → `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=79`。
- 向量来源：按上游 12 文件 Kotlin 语义逐条人工核对后冻结（非 kotlinc 执行产物）；AWS SigV4 签名另用独立 `node:crypto` 复算与产品输出逐字节一致。

## 4. 文件锚（改动后必须同步更新）

- 产品钉 16 枚硬编码在 `cases/readaloud-cloud-tts/src/prepare.mjs`（12 个 cloud 文件 + CloudTtsModels/SpeechEmotion/ReadAloudTypes/SettingsEnums）；保真 12 枚为产品，另 4 枚为依赖模型。
- `golden.json` sha256：`bacf4187552624bca2eddfde80a8c3c965daaa886c58da2908881f05b1e91086`。
- 产品 sha 变更后必须重跑本 case；若行为变了按「行为已变」重产 golden 并刷新 prepare 钉值与 README 数字。

## 5. 证据边界（替身可证/失效范围）

- **CloudTtsHttpClientPort（平台替身档 4）**：上游 okHttpClient（`help/http` 120s 读超时）→ 端口注入；case 用 `fakeResponses` 内存实现（沿 #555 rss-source-importer 惯例），记录 url/method/headers/body。可证 = 各厂商请求构造与响应解析/错误文案；失效 = 真实网络传输/TLS/超时/重试（产品接线侧由 `CloudTtsAudioSynthesizer` 批次与组合根注入）。
- **@kit.ArkTS util 替身（档 4）**：`TextEncoder/TextDecoder` 走 Node Buffer，`generateRandomUUID(true)` 确定性递增；可证 = UTF-8 编解码与 UUID 形态；失效 = HarmonyOS 实际 util 实现与真随机性。
- **@kit.CryptoArchitectureKit 替身（档 4）**：`createMd('SHA256')` / `createSymKeyGenerator('HMAC')` / `createMac('SHA256')` 走 Node `node:crypto`；可证 = AWS SigV4 签名算法（独立复算一致）；失效 = HarmonyOS 真 cryptoFramework 行为/性能。
- **Date 固定替身（档 4）**：AWS 两场景把 `new Date()` 固定为 2026-01-02T03:04:05Z 以冻结签名；失效 = 真实时钟与跨时区行为（UTC 取法已按上游 SimpleDateFormat UTC 实现）。
- **URI/URLEncoder 本地等价（档 4）**：`parseUri` / `urlEncode` 按 `java.net.URI` 字段与 `URLEncoder.encode(UTF-8)` 语义实现；可证 = 常规 host/path/query 与 NextToken 转义；失效 = userinfo、IPv6 字面量、百分号编码路径等未覆盖形态。
- **Azure Float 算术（档 4）**：用 `Math.fround` 模拟 Kotlin Float 的 `(f - 1f) * 100` 与 `toInt` 截断；可证 = 场景内 pitch/volume/rate 输出；失效 = 极端浮点值未穷举。
- **Volcengine reqid**：产品用 `util.generateRandomUUID(true)`，场景把 `request.reqid` 掩码为 `<uuid>` 并单独断言 UUID 形态；失效 = 真随机源。
- **golden 边界**：向量是按上游 Kotlin 语义人工推导的冻结向量（非 kotlinc 编译执行）；fidelity 100% 只证明产品在 15 场景/79 页上与这些向量逐字节一致，不证明任意输入与 Android 运行时等价。
- **未覆盖**：真实 HTTP 传输/压缩/重定向、真机 ArkTS 运行时、`CloudTtsAudioSynthesizer` 编排层。

## 6. 转写面（重要）

本批只转写侦察表批 7 的 CloudTts 提供商族（基类 + 7 提供商 + 3 映射器 + 注册表）。**未转且无 golden 覆盖**：
`CloudTtsAudioSynthesizer.kt`、`HttpTtsAudioSynthesizer.kt`、`HttpTtsSynthesisLimiter.kt`、`HttpTtsEmotionMapper.kt`（属后续批/编排面）；
`CloudTtsModels.kt` 与 `CloudTtsVoiceConfig.kt` 沿用上一批 canonical，不在本批重复转写。

## 7. 复现

复现环境与 CLI 说明见 docs/facts/case-readme-standard.md §1。

```bash
node cases/readaloud-cloud-tts/src/prepare.mjs
node --experimental-strip-types cases/readaloud-cloud-tts/src/scenarios.ts
apk2hap gen-golden --lang js-ts --main cases/readaloud-cloud-tts/src/golden-harness.mjs --out out/case/readaloud-cloud-tts/golden --json
apk2hap verify-fidelity --golden cases/readaloud-cloud-tts/golden.json --actual out/case/readaloud-cloud-tts/actual.json --json
apk2hap case --case cases/readaloud-cloud-tts --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-cloud-tts --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```
