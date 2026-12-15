# 朗读 / TTS 移植清单（W7 交付）

> 位置：`harmony/entry/src/main/ets/help/audio/INVENTORY.md`（本批文件域内的文档，未进 `harmony/docs/`，
> 避免与文档 owner 撞车；如需正式归档，整文件平移即可，内容自足）。
>
> 上游：`app/src/main/java/io/legado/app/`（commit cac41d19d，分支 harmony/ohos7 基线）。
> 本端：`harmony/entry/src/main/ets/`。纪律：逐行对齐上游，上游 bug 照抄，不做「顺手改进」。
>
> 本文件「本端」列的 `...` 是相对 `entry/src/main/ets/` 的省略写法，读它之前先展开成完整路径，不要按字面找目录（2026-12-03 因误读该省略导致一轮错误判定）。

## 0. 结论摘要

- 上游朗读/TTS 实测 **36,591 行**（核心代码 20,001 + 数据/网关/设置 721 + UI 15,869），
  任务书里「约 26,500 行」是核心 + 数据层口径；UI 那 15.9k 行原估算未计入。
- 本批交付 **17 个 ArkTS 文件 / 3,802 行**，覆盖「本地系统 TTS 朗读 + 播放控制 + 章节切换 +
  定时 + 文本切分 + HTTP TTS 实体与情绪映射」这条最小可用竖切；对应上游约 3,100 行。
- **P2（Lead 裁决后的主路径）已完成代码级全链路**：`HttpTTS` 实体/请求构造（含 `{{speakText}}` 等
  JS 变量求值与 `@js:` 规则）-> 二进制下载与 Content-Type 校验 -> 缓存文件 -> AVPlayer 逐句连播
  -> 章末决策/定时复用 Base；并接入 AVSession + `AUDIO_PLAYBACK` 长时任务（后台播放）。
- **续做两项用户可感知能力**：`streamReadAloudAudio` 直读（GET 源直接把 URL 交给 AVPlayer，不落盘、秒起播）
  与「听书音频下载」（按章节区间逐句合成进下载区 + 精确到章的删除 + 章节/句子双进度）。
- 已完成的系统 TTS 侧（capability 保留，本 SDK 不可用）：章节正文切分 -> 逐段朗读 -> 引擎回调推进 ->
  章末决策 -> 下一章 -> 分钟/章节两种定时 -> 暂停/恢复/上下段/换章/语速。
- **未完成且明确记录**：HTTP/云端朗读服务（文件合成 + 播放器）、多角色/音色路由、
  变声器、BGM/音效、媒体会话与后台长时任务、通知/胶囊/悬浮窗、听书音频下载。清单见 §5。
- **平台结论（实测 SDK，比 MCP 文档更硬）**：本仓库构建用的 OpenHarmony SDK 26.0.0
  （`.ohos-sdk/linux/26.0.0/ets`）**不含任何语音合成 API** —— 没有 `@kit.CoreSpeechKit`、
  没有 `@ohos.ai.textToSpeech`，`api/` 与 `kits/` 里搜不到 `TextToSpeech`。
  MCP 知识库里的 Core Speech Kit 属于 **HarmonyOS(HMS) SDK**。
  因此朗读侧按仓库约定做 capability 边界：`TtsEnginePort` + `TtsEngineRegistry`，
  未注册平台实现时 `capability().available = false` 并给出原因，**不伪造发声**。
  在 HMS SDK 上注册一个 `CoreSpeechKitTtsEngine` 即可启用，上层代码一行不改（见 §6.1）。

## 1. 上游规模（实测，`wc -l`）

| 分组 | 行数 | 说明 |
| --- | ---: | --- |
| `service/` 朗读与音频服务 | 4,743 | BaseReadAloudService 2149 · HttpReadAloudService 2149 · TTSReadAloudService 1042 · AudioPlayService 755 · SystemTtsSpeechWindow 85 · readaloud/* 574 · AudioPlayService 之外的小件 |
| `model/` 朗读与音频 | 1,020 | ReadAloud 440 · AudioPlay 481 · ReadAloudSessionStore 45 · ReadAloudLayoutPolicy 12 · ReadAloudBgm/Effect 等不在本目录 |
| `help/readaloud/` | 10,541 | cast 7,046 / playback 2,957 / segment 327 / effect 380 / speech 200 / resolve 108 |
| `help/` 其余（TTS/MediaHelp/exoplayer） | 497 | TTS.kt 144 · MediaHelp.kt 69 · exoplayer/* 233 · 其他 |
| `domain/model/readaloud/` | 1,080 | 语音模型、播放队列、内容划分、音色路由、云端目录 |
| 数据/网关/设置（HttpTTS 实体、DAO、仓储、gateway、usecase、ReadAloudSettings、PlaybackTimer） | 721 | HttpTTS 107 · 云端引擎仓储 201 · 目录同步 66 · ReadAloudSettings 108 · PlaybackTimer 31 … |
| `ui/book/readaloud/` 界面 | 15,869 | cast 6,180 / casting 1,586 / cache 510 / cloudtts … 全部属于 UI 层，不在本批文件域 |
| **合计** | **36,591** | |

## 2. 模块清单与依赖（按层，含依赖关系）

### 2.1 服务层（`service/`：Android Service + MediaSession + ExoPlayer）
| 上游文件 | 行数 | 职责 | 依赖 |
| --- | ---: | --- | --- |
| `BaseReadAloudService.kt` | 2149 | 服务基类：生命周期、章节准备、队列、章节决策、定时、通知、媒体会话、音频焦点、锁屏、电话监听 | ReadBook/ReadAloudBookSession、ExoPlayer、MediaSessionCompat、AudioFocus、Room |
| `TTSReadAloudService.kt` | 1042 | 系统 TTS 直读：引擎初始化、预取窗口、音色路由、语速/音高、回调推进 | android.speech.tts、BaseReadAloudService、ReadAloudSettingsGateway |
| `HttpReadAloudService.kt` | 2149 | HTTP/云端 TTS：逐句合成文件 + ExoPlayer 连播、按媒体时钟定位音效、听书下载 | ExoPlayer、HttpTtsAudioSynthesizer、读缓存、通知 |
| `SystemTtsSpeechWindow.kt` | 85 | 系统 TTS 的预取窗口（送进引擎未回调的句子） | TextToSpeech |
| `AudioPlayService.kt` | 755 | 本地音频「听书」播放（MediaPlayer + 章节音频） | AudioPlay、MediaSession |
| `service/readaloud/ReadAloudBookSession.kt` | 280 | 朗读会话与阅读器之间的快照/进度桥 | ReadBook |
| `service/readaloud/ReadAloudOverlayWindow.kt` + `OverlayViewOwner.kt` + `playback/PlaybackCapsuleGatewayAdapter.kt` | 496 | 朗读胶囊悬浮窗（系统级 WindowManager） | Android Window/前台服务 |

### 2.2 模型层（`model/`）
| 上游文件 | 行数 | 职责 | 依赖 |
| --- | ---: | --- | --- |
| `model/ReadAloud.kt` | 440 | 朗读总入口：引擎选择、Intent 派发、定时/进度/换章 API | BaseReadAloudService、HttpTTS 表、VoiceEffect/角色库、ReadAloudBookSession |
| `model/AudioPlay.kt` | 481 | 听书播放状态（本地音频文件、章节映射、进度） | AudioPlayService、MediaPlayer |
| `model/ReadAloudSessionStore.kt` | 45 | 会话状态（StateFlow） | domain 模型 |
| `model/ReadAloudLayoutPolicy.kt` | 12 | 两个纯函数：是否重启朗读 / 当前进度 | — |

### 2.3 工具层（`help/`）
| 上游文件 | 行数 | 职责 | 依赖 |
| --- | ---: | --- | --- |
| `help/TTS.kt` | 144 | 通用系统 TTS 入口（试听）：行切分、QUEUE_FLUSH/ADD、60 秒释放 | android TextToSpeech |
| `help/MediaHelp.kt` | 69 | 媒体动作位 + 音频焦点 + 静音垫音 | Android AudioManager |
| `help/readaloud/playback/*` | 2,957 | 合成器（系统/HTTP/云端）、播放器（BGM/音效）、音色目录、并发限流、情绪映射、音频缓存 | ExoPlayer、VoiceEffect、HTTP、Room |
| `help/readaloud/segment/*` | 327 | 规则切分（引号/冒号/情绪） + AI 原子化 | — |
| `help/readaloud/cast/*` | 7,046 | 多角色：角色库、正则角色、分配、音色池、BGM 场景、胶囊样式、AI 分配 | Room + AI |
| `help/readaloud/effect/*` | 380 | 变声器（混响/金属感，AudioEffect 会话级） | Android AudioEffect |
| `help/readaloud/speech/*` | 200 | httpTTS 目录解析/导出（speakers/emotions JSON） | GSON |
| `help/readaloud/resolve/*` | 108 | 本地角色说话人解析 | 规则 |

### 2.4 领域层（`domain/model/readaloud/`，1,080 行）
语音模型（ReadAloudVoice/EngineSelection/ChapterSpeechSegment/SpeechPlanItem 235）· 情绪枚举 18 ·
会话状态 16 · 播放队列 145 · 内容划分 244 · 起始位置 26 · 音色路由 52 · 云端模型 151 ·
目录草稿 34+34 · 语音身份 48 · 音色池 45 · 系统音色配置 11 · 云端音色配置 21。

## 3. 本批已移植（文件映射）

| 上游（行） | 本端（行） | 说明 |
| --- | --- | --- |
| `help/TTS.kt` (144) | `help/audio/TTS.ets` (208) | 逐方法搬运；TextToSpeech → `SystemTtsEngine`；toast → `setErrorReporter` |
| —（能力边界） | `help/audio/TtsEnginePort.ets` (113) | TTS 能力端口 + 注册表 + capability（本仓库 SDK 无 TTS API，见 §6/§6.1） |
| —（平台外壳） | `help/audio/SystemTtsEngine.ets` (283) | queueMode 映射、10000 字符切块与回调聚合、事件分发；平台实现由 TtsEnginePort 注入 |
| `domain/model/settings/ReadAloudSettings.kt` (108) + `domain/gateway/ReadAloudSettingsGateway.kt` (10) | `help/audio/ReadAloudSettings.ets` (357) | 36 字段全对齐 + JSON 兜底持久化 + update(transform)/subscribe + `setProvider()` 接管缝见 §7.3 |
| `model/ReadAloudSessionStore.kt` (45) | `model/audio/ReadAloudSessionStore.ets` (101) | StateFlow → 当前值 + 订阅 |
| `model/ReadAloudLayoutPolicy.kt` (12) | `model/audio/ReadAloudLayoutPolicy.ets` (33) | 两个纯函数 |
| `domain/model/readaloud/*`（模型部分 ~370） | `model/audio/ReadAloudTypes.ets` (505) | 语音/会话/播放/切分/目录模型 + PlaybackTimer |
| `help/readaloud/segment/RuleBasedSpeechSegmenter.kt` (232) | `help/audio/readaloud/segment/RuleBasedSpeechSegmenter.ets` (246) | 引号/冒号/角色/合并，逐行 |
| `help/readaloud/segment/SpeechEmotionDetector.kt` (30) | `help/audio/readaloud/segment/SpeechEmotionDetector.ets` (47) | 8 组正则与优先级 |
| `domain/model/readaloud/ReadAloudContentSplit.kt` (244) | `help/audio/readaloud/speech/ContentSplitter.ets` (221) | SplitSymbol/策略/按符号切分/编码解码 |
| `help/readaloud/playback/HttpTtsSynthesisLimiter.kt` (40) | `.../playback/HttpTtsSynthesisLimiter.ets` (71) | 每源并发配额 1..8 |
| `help/readaloud/playback/HttpTtsEmotionMapper.kt` (41) | `.../playback/HttpTtsEmotionMapper.ets` (82) | 目录匹配/同义词/中性回退 |
| `help/readaloud/playback/SystemTtsVoiceCatalog.kt` (98) | `.../playback/SystemTtsVoiceCatalog.ets` (101) | 引擎/音色目录（鸿蒙只有 1 引擎 + 3 音色） |
| `data/entities/HttpTTS.kt` companion (107) | `model/tts/HttpTtsJson.ets` (182) | fromJson/fromJsonArray/toJson/getTag/getKey（实体字段已在 `data/entities/HttpTTS.ets`，未越域改） |
| `service/BaseReadAloudService.kt` 主干 (~500) | `service/audio/BaseReadAloudService.ets` (516) | 生命周期状态、章节准备、内容切分、章末决策、两种定时、段落回退 |
| `service/TTSReadAloudService.kt` 老路径 (~300) | `service/audio/TTSReadAloudService.ets` (294) | 引擎初始化、整章入队、回调推进、暂停/恢复、语速、段落间隔 |
| `model/ReadAloud.kt` 控制面 (~350) | `model/audio/ReadAloud.ets` (500+) | 引擎选择（system / http 双路径）、起播/暂停/恢复/停止、上下段、换章、定时、语速、后台接线 |
| `data/entities/HttpTTS.kt` companion (107) | `model/tts/HttpTtsJson.ets` (182) | 实体 JSON 编解码 + getTag/getKey |
| `AnalyzeUrl` 的朗读子集（上游 ~200 行相关段） | `model/tts/HttpTtsRequest.ets` (227) | `',{...}'` 选项段、`{{expr}}`/`<js>`/`@js:` 求值（带 speakText/speakSpeed/current* 变量） |
| `help/readaloud/playback/HttpTtsAudioSynthesizer.kt` (159) | `.../playback/HttpTtsAudioSynthesizer.ets` (250) | 请求 -> 字节 -> Content-Type 校验 -> 缓存文件，含源级配额与缓存键 |
| ExoPlayer（上游 HttpReadAloudService 内） | `.../playback/ReadAloudAudioPlayer.ets` (221) | AVPlayer 包装：fd 播放、状态机、播完/错误回调、STREAM_USAGE_AUDIOBOOK；**2026-12-03 复核（实测，非计划）**：该行指 `help/audio/readaloud/playback/ReadAloudAudioPlayer.ets`（`...` 简写沿用 §3 本端列约定，相对 `entry/src/main/ets/`），`wc -l` = 221（原写 192 已过期），`media.createAVPlayer()` 在 `:67`/`:92`，由 `service/audio/HttpReadAloudService.ets:45` 持有、`:58`/`:176`/`:193` 调用——**实现已落地，不是计划映射**（曾因按 `service/audio/playback/` 找而误判为未落地） |
| `HttpReadAloudService.kt` 主干 (~400) | `service/audio/HttpReadAloudService.ets` (296) | 逐句合成+播放+预取 1 句+章末决策 |
| `BaseReadAloudService` 的 MediaSession/前台服务 | `service/audio/ReadAloudBackgroundTask.ets` (186) | AVSession 元数据/播放态 + AUDIO_PLAYBACK 长时任务 |
| `help/readaloud/playback/ReadAloudAudioStore.kt` (157) | `.../playback/ReadAloudAudioStore.ets` (284) | 下载区目录/文件名、无声占位判定、进度、按章增删、DAO 端口 |
| `BaseReadAloudService` 的 `shouldReadChapterTitle` (:483,548-565) | `help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets` (108) + `service/audio/BaseReadAloudService.ets` (:329-353) | 章首标题条（判定 + titleCueCount + 游标归零） |
| `BaseReadAloudService` 的媒体会话 Callback + `MediaButtonReceiver.kt` (42-118) | `service/audio/ReadAloudMediaControl.ets` (158) + `service/audio/ReadAloudBackgroundTask.ets` (328) + `model/audio/ReadAloud.ets` (onBg*) | 播控中心/锁屏键 play/pause/stop/上下（段或章按 `mediaButtonPerNext`）+ 通知栏元数据与点按回跳 |
| `HttpReadAloudService` 的 startAudioDownload + synthesizeChapterToFiles (~160) | `.../playback/ReadAloudAudioDownloader.ets` (180) | 章节区间批量合成、跳过已下载、失败计数、可取消 |
| `HttpReadAloudService.useStreamPlayback()` (~30) | `ReadAloudAudioPlayer.playUrl` + 服务侧分支 | 直读：GET 源 URL 直接交给 AVPlayer；POST 源退回文件合成 |

## 4. 优先级（剩余工作的推进顺序）

| 优先级 | 内容 | 理由 | 依赖 |
| --- | --- | --- | --- |
| **P0（已完成）** | 本地系统 TTS 朗读 + 播放控制 + 章节切换 + 定时 + 切分 | 唯一不依赖其它未移植模块就能出声的路径 | CoreSpeechKit |
| **P1（已完成 2026-12-15，issue #396 波1）** | 接线：组合根一次 `ReadAloudDeps.configure(...)`（正文来源 + 音色/角色 DAO + HTTP 源 + 平台 context），阅读器 `startAloud()` 注入 | 此前调用点 0：朗读只知道「章节号」，不知道正文 | 已落在 `di/AppModule.init` + `view/ReaderView.ets` |
| **P1** | 后台续播：AVSession + `backgroundTaskManager` 长时任务 AUDIO_PLAYBACK + `soundChannel=12` | 息屏/切后台当前会被截断（MCP 已核实） | 系统音频接口 |
| **P2** | HttpReadAloudService：HttpTts 合成器（AnalyzeUrl + JS 规则）、文件缓存、AVPlayer 连播、听书下载 | 上游最大的未做块，且要接我们的 JS 引擎 | AnalyzeUrl/JsRuleEval、AVPlayer |
| **P2** | 设置页 UI（引擎/音色/语速/定时/划分方式） | 有 `ReadAloudSettings` 就能做，纯 UI | 设置页 owner |
| **P3** | 多角色/音色路由/变声器/BGM/音效/胶囊悬浮窗 | cast 7,046 + effect 380 + 胶囊 496，且依赖 Room 多表与 Android 特有能力 | 数据层 + 平台能力 |
| **P3** | AudioPlay（本地听书音频） | 与朗读主线正交，ExoPlayer → AVPlayer 重写 | AVPlayer |

## 5. 未移植清单（按文件，逐条给原因）

**服务层**
- `HttpReadAloudService.kt`(2149) 已搬主干（合成/播放/预取/直读/下载）；仍未搬：ExoPlayer 媒体时钟与
  `scheduleCueSounds` 音效轨、BGM 同步、流式读取的「边下边播+断点」细节、多角色音色路由。
- `BaseReadAloudService.kt` **波 2-a（2026-12-15，#403）已搬**：章首「念章节标题」（`shouldReadChapterTitle` + title cue，
  `help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets` 108 行）、媒体会话/通知栏条目/媒体键与锁屏键（`service/audio/ReadAloudBackgroundTask.ets` 328 行
  的 AVSession 回调 + `service/audio/ReadAloudMediaControl.ets` 158 行的决策，消费者 `model/audio/ReadAloud.ets` 654 行）。
  （`bookSession` 进度落库 2026-12-15 已搬，见 issue #396：`BaseReadAloudService.updateProgress` →
  `BookDao.upReadAloudProgress`，装配点在 `di/AppModule.init` 的 `setProgressSink`。）
  仍未搬：前台服务类型/音频焦点/唤醒锁/WiFi 锁/电话状态监听/胶囊悬浮窗。原因：都是 Android 平台能力，
  鸿蒙对应实现（音频焦点、窗口、权限）属 P3，且都要真机验证；平台替身与失效范围见 docs/known-deviations.md「朗读波 2-a」节。
- `TTSReadAloudService.kt` 未搬部分：预取窗口（`SystemTtsSpeechWindow`）、`completedAhead`/`respeak` 补念、
  `onRangeStart` 偏移还原、逐句音色/音高切换、`awaitEngineIdle`、多角色音色路由。原因：上游这些逻辑建立在
  「引擎报逐字进度 + 可 setVoice」之上，鸿蒙系统引擎只有段落粒度回调且音色是 person 数字，机械照抄会得到
  「看起来一样、听感不同」的实现。
- `AudioPlayService.kt`(755) + `model/AudioPlay.kt`(481)：本地音频听书，与朗读主线正交，未开工。

**工具层**
- `help/readaloud/playback/` 已搬：`HttpTtsAudioSynthesizer`、`ReadAloudAudioStore`、`HttpTtsSynthesisLimiter`、
  `HttpTtsEmotionMapper`、`SystemTtsVoiceCatalog`；仍未搬：`SystemTtsFileSynthesizer`(186)、
  `CloudTtsAudioSynthesizer`(98) + 6 家云厂商 provider(602)、`ReadAloudBgmPlayer`(308)、
  `ReadAloudEffectPlayer`(104)、`ReadAloudBgmPlayer`(308)、`CharacterPerformanceInstructionBuilder`(52)、
  `CloudTtsEmotionMapper`(93)、`CloudTtsRoleInstructionMapper`(20)。原因：依赖文件合成、ExoPlayer、
  AudioEffect、云端凭据，属 P2/P3。
- `help/readaloud/cast/**`(7,046)、`effect/**`(380)、`resolve/**`(108)、`speech/HttpTtsCatalogParser`(163)：
  多角色与变声器，依赖 Room 多表与 Android AudioEffect，属 P3。
- `help/MediaHelp.kt`(69)：音频焦点在鸿蒙要用 `audio.AudioSessionManager`/`AudioInterceptor`，
  需要真机验证，未开工；当前朗读不申请焦点（多路音频会混播，属已知限制）。

**数据/领域层**
- `data/entities/HttpTTS.kt` 字段部分已在 `data/entities/HttpTTS.ets`（他人交付），本批只补 companion 行为；
- `HttpTTSDao/CloudTtsEngine*Repository/CloudTtsCredentialCipher/SyncHttpTtsCatalogUseCase`、
- `domain/model/readaloud/` 的 `SpeechVoiceRouter/VoicePool/CloudTtsModels/TtsCatalogModels` 等模型：
  随 P2/P3 一起搬。

**UI**
- `ui/book/readaloud/**`(15,869) 全部未做（本批文件域不含 UI）。

## 6. 平台边界（MCP 知识库核实）

| 主题 | 结论 | 来源 |
| --- | --- | --- |
| TTS 模块 | `@kit.CoreSpeechKit`（`@ohos.ai.textToSpeech`），`textToSpeech.createEngine/speak/stop/isBusy/listVoices` | [文本转语音指南](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/texttospeech-guide) |
| 引擎模式 | `online`: 0 = 在线（当前**不支持**），1 = 离线；只能用离线引擎 | [API 参考](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/hms-ai-texttospeech) |
| 音色 | `person`：13/0 = 聆小珊女声，21 = 凌飞哲男声（需下载），8 = 英语劳拉女声（需下载） | 同上 |
| 文本上限 | 单次 ≤ 10000 字符；超出按标点切块（本端已实现并聚合回调） | 同上 |
| 排队 | `extraParams.queueMode`：0 = 排队，1 = 抢占，对应 Android QUEUE_ADD/QUEUE_FLUSH | 同上 |
| 回调 | 只有 onStart/onComplete/onStop/onError（+playType=0 时的 onData），**没有** onRangeStart | 同上 |
| 语速/音高 | `speed` ∈ [0.5, 2]、`pitch` ∈ [0.5, 2]、`volume` ∈ [0, 2]；越界会播报异常 | 同上 |
| 声道 | `soundChannel`：3 = 语音播报（示例口径，息屏不截断）；12 = 有声读物（语义更准，但息屏会进低功耗被截断） | 同上 |
| **本仓库 SDK 无 TTS** | 实测 `.ohos-sdk/linux/26.0.0/ets`：`kits/` 无 CoreSpeechKit；`api/` 无 `@ohos.ai.textToSpeech`；全文搜不到 TextToSpeech。朗读侧只能走 capability 边界 + 注册实现 | 本仓库 `build-profile.json5`（runtimeOS=OpenHarmony, 26.0.0）+ SDK 目录实测 |
| 后台播放 | 后台媒体播放**必须**接 AVSession + 申请 AUDIO_PLAYBACK 长时任务，否则退后台会被打断 | [后台场景](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/avsession-background-scene)、[backgroundTaskManager](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/js-apis-backgroundtaskmanager) |
| StreamUsage 取值 | STREAM_USAGE_AUDIOBOOK = 12，STREAM_USAGE_VOICE_ASSISTANT = 3 | [Audio 枚举](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/arkts-apis-audio-e) |

### 6.1 在 HMS SDK 上启用系统 TTS（平台实现侧）

系统外壳（`SystemTtsEngine`）与平台实现是两个槽位：外壳由启动装配注册（`EntryAbility.onCreate` →
`TtsEngineRegistry.registerShell(() => new SystemTtsEngine())`，见 #407），平台实现按下面步骤注册。

1. 新增 `help/audio/platform/CoreSpeechKitTtsEngine.ets`，`implements TtsEnginePort`；
2. `import { textToSpeech } from '@kit.CoreSpeechKit'`；
3. 字段映射：`createEngineParams { language:'zh-CN', person, online:1(离线), extraParams:{style:'interaction-broadcast', locate:'CN', name} }`；
   `speak(text, { requestId, extraParams:{ queueMode(0=排队/1=抢占), speed[0.5,2], volume[0,2], pitch[0.5,2], languageContext:'zh-CN', audioType:'pcm', playType:1, soundChannel:3 或 12 } })`；
   `setListener({ onStart, onComplete, onStop, onError })`；`stop()/shutdown()/listVoices()`；
4. 启动装配调用 `TtsEngineRegistry.registerPlatform(() => new CoreSpeechKitTtsEngine(), 'Core Speech Kit')`
   （平台槽位与外壳槽位分开；外壳侧已注册好，不再重复）；
5. `SystemTtsEngine` 的 10000 字符切块与回调聚合已经写好，无需改动。

## 7. 与其他 agent / Lead 的接入点

1. **取正文**：`ReadAloud.shared().setChapterLoader((bookUrl, chapterIndex) => Promise<ReadAloudChapterContent|null>)`。
   谁负责「书 -> 章节语义正文」那条链路（`OnlineBookParser`/`BookContentAdapter` 方向），谁就注入它；
   不注入时朗读会打印「未注入章节正文来源」并拒绝起播（不静默假跑）。
2. **阅读器跟随**：进度通过 `ReadAloud.getSessionStore().subscribe(...)` 的 `playback.chapterPosition` 提供；
   阅读器翻页/跳章后调用 `ReadAloudSessionStore.detachReadAloudFollow()`，回到朗读位置时 `restoreReadAloudFollow()`。
3. **设置存取（有一个明确的未闭合点，需要 Lead 拍板）**：
   - 规范模型已在 W6 侧：`help/config/settings/ReadAloudSettings.ets`（按 PreferKey 逐键读写、生成器产出），
     **但当前不可构建**：它 import 的 `./SettingsEnums` 不存在，`./PlaybackTimer.ets` 是 0 字节文件，
     且文件内 `PlaybackTimer` 被 import 了两次（详见 §9）。
   - 所以本批在 `help/audio/ReadAloudSettings.ets` 落了一份**同字段同默认值的自足副本**，朗读侧不押在在途文件上。
   - 缝已经留好：`ReadAloudSettingsGateway.shared().setProvider(() => 规范模型当前值)`。UI 侧注入后，
     `currentSettings` 一律走 provider，本文件退化为兜底（不再有第二个真相）；W6 那份可构建后删掉本文件即可，
     字段名一致，消费方不用改。
   - 在那之前，朗读设置只从本文件自己的 preference JSON 读（`read_aloud_settings_json`），UI 设置页写的
     PreferKey 键**不会**自动出现在朗读里 —— 这是本批已知缺口，需 §7.3 的接线来闭合。
4. **HTTP TTS 接线（2026-12-15 #396 已接线：`di/AppModule.init` 的 `ReadAloudDeps.configure` 注入 `HttpTtsSourceStoreImpl` 与 `cacheDir`；`ReadAloudDeps.applyTo` 生效）**：
   - `ReadAloud.shared().configureHttpTts(store, cacheDir)`：`store` 是 `HttpTtsSourceStore`（只差
     `findById(id): Promise<HttpTTS | null>`，等数据层 `HttpTTSDao` 落地后一行实现；本批不越界建表）；
     `cacheDir` 传 `context.cacheDir`；
   - `ReadAloud.shared().setHttpTtsVoice(voice)`：当前音色（`engineType=http`、`engineId=源 id`、
     `speakerId` = 源声明的音色 id，空 = 源默认）；
   - `ReadAloud.shared().setBackgroundContext(context)`：EntryAbility 里注入，用于 AVSession + 长时任务。
   **权限**：`entry/src/main/module.json5` 的 requestPermissions 需补
   `ohos.permission.KEEP_BACKGROUND_RUNNING`（属入口配置，不在本批文件域，请 Lead 加）。
   `ohos.permission.INTERNET` 已有。
5. **类型归属**：`model/audio/ReadAloudTypes.ets` 是 `domain/model/readaloud/*` 的临时落脚点（因本批文件域不含
   `domain/`）。等 domain 有 owner，整文件平移、导入路径改一下即可，类名/字段不用动。

## 8. 校验状态与已知限制

- 本批**未跑构建**（纪律：Lead 统一构建，子代理不跑 assembleHap）。静态检查做过：
  - 17 个文件括号/引号平衡检查通过；所有相对 import 路径与导入符号实际存在（脚本逐个解析校验）；
  - Lead 报的 8 条 ArkTS 严格模式错误已修：4+1 条 `arkts-no-any-unknown` 根因是 `@kit.CoreSpeechKit`
    在本 SDK 不存在（模块解析失败 → 类型退化为 any）与 `HttpTtsJson` 的 `../data/entities/HttpTTS`
    路径错（少一层），2 条 `arkts-no-untyped-obj-literals` 是监听器对象字面量改为显式类型局部变量；
  - 逐文件核对导入路径存在、符号已定义（`progressAtNowSpeak`/`getChapterIndex`/`nextParagraph` 等交叉引用全部对上）；
  - 与仓库既有写法对齐：不用 `namespace`（全仓 0 处）、不用 `override` 关键字（全仓 0 处）、
    `preferences.getPreferences(context, string)` 重载、`Array.from(Set)`、`Number.parseInt`、`typeof x === 'string' ? x as string`
    均取自仓库已有用法。
- 已知限制：
  1. 无音频焦点管理：其它应用发声时不会自动暂停，也不会被系统打断（需 P1）。
  2. 息屏/后台：未接 AVSession 与长时任务，`soundChannel` 用 3，息屏长句可能被低功耗截断（需 P1 真机验证）。
  3. 引擎回调只有段落粒度：段落内进度只能按「整段已念完」推进，进度条会比实际声音略超前（上游 Android 有逐字回调）。
  4. `enqueueChapter` 一次入队整章：上游 `speechWindow` 预取与 `respeak` 补念未搬，长段落若引擎提前 onComplete，
     本端按「念完」推进（与上游老路径一致），不会补念。
  5. 段落间隔（`ttsParagraphInterval`）只在「回调后重起」的路径生效；一次入队模式不插入等待（与上游老路径一致）。
  6. HTTP/云端引擎会退回系统 TTS，并在日志里明说，不假装成功。

## 9. 观察到但不属本批文件域的问题（给 Lead）

1. **听书下载表的主键不区分音色 —— 上游事实，照抄，不改**（W4 问的数据一致性问题，已核实）：
   - 上游 `data/entities/ReadAloudAudioDownload.kt`：`@Entity(primaryKeys = ["bookUrl", "chapterIndex"])`，
     没有 voice/engine 维度；
   - 但**文件名**区分音色：`HttpReadAloudService.md5SpeakFileName` =
     `md5(章节标题) + "_" + md5(sourceKey + "-|-" + speechRate + "-|-" + 句子文本)`，
     其中 HTTP 的 `sourceKey` = `httpTtsAudioCacheSourceKey(source, voice, emotion)`，含 `voice.id` /
     `voice.revision` / `speakerId` / emotion / 源 id / 源语速；
   - 因此「同一章换音色重新下载」的真实行为：**行被 @Upsert 覆盖**（files 只留新音色的清单），
     旧音色的文件**留在磁盘上成为孤儿**，按章删除删不到它们；
   - **不会播到旧音频**：播放/下载命中判断是 `ReadAloudAudioStore.downloadedFile(bookUrl, fileName)`，
     用的是「当前音色 + 当前语速 + 当前标题 + 当前文本」算出来的名字去查文件系统，旧名字永远查不到，
     查不到就重新合成。
   - 结论：这是上游既有的「孤儿文件 + 删不彻底」缺陷，不是错播；按复刻纪律保留主键，不擅自加维度。
     若产品要求「按音色分开下载」，那是上游没有的能力，需要单独决策。
2. 本端命名已逐项对齐上游（原先少了标题与语速，已修）：`md5(标题) + '_' + md5(sourceKey + '-|-' + rate + '-|-' + 文本)`，
   朗读缓存与下载区共用同一个名字，故「下载过的章节点朗读直接播」成立。
1. **`data/dao/ReadAloudAudioDownloadDao.ets` 缺 `upsert`**（上游有 `@Insert(onConflict = REPLACE)`）。
   下载功能写记录要用它；本端在 `ReadAloudAudioStore` 里用 `ReadAloudAudioDownloadStore extends` 显式声明，
   等数据层补该方法即可（一行接口 + 实现）。

1. `help/config/settings/SettingsEnums.ets` **不存在**，但 `ReadAloudSettings.ets` / 其它 `*Settings.ets` 都在 import 它 → 当前 data/settings 层应无法编译。
2. `help/config/settings/PlaybackTimer.ets` 是 **0 字节文件**，同样被 `ReadAloudSettings.ets` import。
3. `help/config/settings/ReadAloudSettings.ets` 第 17–18 行 `import { PlaybackTimer } from './PlaybackTimer';` 出现两次。
4. `data/dao/` 下已有 `ReadAloudVoiceDao / CastCharacterDao / BgmSceneDao / VoiceEffectDao / RegexCastRuleDao /
   ReadAloudAudioDownloadDao / CloudTtsEngineDao`，说明多角色数据层已有人在做；朗读侧按 §4 的 P3 顺序等它们齐，
   不要重复建表/建 DAO。
5. 我没有改以上任何文件（都在我的文件域之外），只做记录。

## 10. 朗读 UI（本波次：`ui/book/readaloud/**`，新建域）

### 10.1 上游结构（15,869 行，实测）

| 目录 | 行数 | 内容 | 本波次 |
| --- | ---: | --- | --- |
| `ui/book/readaloud/`（根） | 1,301 | `ReadAloudPlayerScreen` 773 · `ReadAloudPlayerCoordinator` 596 · `ReadAloudBarCapsule` 473 · `ReadAloudPlayerViewModel` 335 · `ReadAloudPlayerMorphHost` 307 · `ReadAloudVoiceSheet` 254 · `ReadAloudTimerSheet` 172 · `ReadAloudConfigIntentMapper` 145 · `ReadAloudPlayerContract` 108 · `ReadAloudShellHost` 72 · `PlayerThemeOverride` 65 · `ReadAloudSettingsUiState` 61 · `ReadAloudPlayerOverlayBus` 23 | 主干已搬（见 10.2）；胶囊/Morph/Coordinator 未搬 |
| `player/` | 2,083 | 播放器页与协调器（Compose） | 同上，页面主干已搬 |
| `cast/` | 6,924 | 多角色分配树、音色池、BGM 场景、正则角色、胶囊样式 | **未搬**（P3） |
| `cloudtts/` | 2,886 | 云端 TTS 凭据与音色管理 | **未搬**（P3） |
| `casting/` | 1,586 | 角色绑定/试听 | 仅搬「角色 -> 当前音色」一行绑定 |
| `morph/` | 579 | 播放器形变动效 | **未搬**（纯动效） |
| `cache/` | 510 | 听书缓存管理页 | **未搬**（下载区已有 store，页面后做） |

### 10.2 本波次产物（`ui/book/readaloud/`）

| 文件 | 行数 | 职责 | 上游对照 |
| --- | ---: | --- | --- |
| `ReadAloudContract.ets` | 173 | UiState / Intent / Effect | `ReadAloudPlayerContract.kt`(108) + `ReadAloudSettingsUiState.kt`(61) |
| `ReadAloudDeps.ets` | 87 | UI 侧依赖注入点（voiceDao / castDao / httpSourceStore / httpEngines / chapterLoader / context）+ `isWired()` + `applyTo(ReadAloud)` | Koin 注入点的鸿蒙对应物（装配点 = `di/AppModule.init`） |
| `help/audio/ReadAloudEngineCatalog.ets` | 120 | 朗读引擎清单（系统源 + HTTP 源）与「选择 → ttsEngine」序列化 | `ReadAloudDelegate.kt:142-178` + `ReadAloudPlayerCoordinator.kt:382-398` |
| `service/audio/ReadAloudWiring.ets` | 102 | 端口实现：HTTP 源查询 / 章节正文来源 / 进度落盘 | `ReadAloudBookSession.kt` + `BookContentAdapter.ets`（复用同一管线） |
| `ReadAloudViewModel.ets` | 534 | 装载音色/角色/设置、意图分发、订阅会话与下载进度、能力探测 | `ReadAloudPlayerViewModel.kt`(335) |
| `ReadAloudRouteScreen.ets` | 873 | 页面：能力横幅 / 播放控制 / 语速 / 定时 / 音色 / 角色 / **子页入口（3 组 5 项）** / 下载 | `ReadAloudPlayerScreen.kt`(773) + `ReadAloudVoiceSheet.kt`(254) + `ReadAloudTimerSheet.kt`(172) |

能力边界在这个页面里的呈现（硬要求）：
- 引擎是系统 TTS 且 `ReadAloud.capability().available === false` 时，顶部橙色横幅直接写出原因
  （本 SDK 无系统语音合成 API）与可用路径（选 HTTP TTS 源 + 音色）；
- 「播放」按钮 `enabled(s.foregroundAvailable)`，不可用时置灰并在下方写原因，**不放假开关**；
- 音色列表里系统音色行显示「系统音色（本 SDK 不可用）」，选中它会被 VM 拒绝并 toast；
- 数据层未接线时显示「数据层未接线」横幅并给出 `ReadAloudDeps.configure(...)` 的调用签名。

### 10.3 接线（已完成 2026-12-15，issue #396 波1）

路由面（`MainNavKey` / `MainNavGraph` 的 `ROUTE_READ_ALOUD`）此前已落地。剩余的依赖装配一次做完：

- 装配点：`di/AppModule.init` 末尾（组合根唯一一处）调用
  `ReadAloudDeps.shared().configure(AppModule.readAloudVoices, AppModule.castCharacters, new HttpTtsSourceStoreImpl(...), AppModule.httpTtsEngines, createReadAloudChapterLoader(...), context)`；
- 进度端口：`BaseReadAloudService.setProgressSink(new WriteFunctionProgressSink(... AppModule.bookDao!.upReadAloudProgress ...))`；
- 注入朗读单例：`ReadAloudDeps.applyTo` 由朗读设置页（`ReadAloudViewModel.load`）与阅读器起播（`ReaderView.startAloud`）各调一次（幂等）。

### 10.4 未搬（UI 侧）

多角色分配树与音色池（cast/ 6,924）、云端 TTS 凭据页（cloudtts/ 2,886）、胶囊悬浮窗与 Morph 动效
（ReadAloudBarCapsule 473 + morph 579 + PlayerMorphHost 307）、下载缓存管理页（cache/ 510）、
播放器 Coordinator 的媒体会话/通知联动（596）。原因与优先级见 §4（P3）。

## 11. 朗读 UI 剩余部分：cast / cloudtts（本波次，`ui/book/readaloud/cast/**` + `cloudtts/**`）

### 11.1 上游盘点（cast 6,924 + cloudtts 2,886，实测）

| 上游文件 | 行数 | 内容 | 本波次 |
| --- | ---: | --- | --- |
| `cast/CastPoolWidgets.kt` | 1,034 | 池树/成员行/角色行组件 | 角色行与音色行已搬（简版） |
| `cast/BgmPoolScreen.kt` + Contract 181 + ViewModel 606 | 1,477 | BGM 曲库池与场景标记 | 仅场景标记只读列表 |
| `cast/CastCapsuleStyleScreen.kt` | 775 | 胶囊样式 | 未搬（无胶囊悬浮窗） |
| `cast/MultiRoleRuleScreen.kt` + Contract 240 + ViewModel 649 | 1,003 | 多角色识别规则 | 未搬（依赖未移植的识别管线） |
| `cast/RegexCastRuleScreen.kt` + Contract 132 + ViewModel 403 | 1,069 | 正则角色规则编辑 | 列表/开关/删除已搬；编辑未搬 |
| `cast/VoiceEffectScreen.kt` + Contract 55 + ViewModel 153 | 676 | 变声器预设 | 列表/开关已搬 |
| `cast/VoicePoolScreen.kt` | 460 | 音色池 | 音色三态管理已搬 |
| `cast/CastPoolTree.kt` | 177 | 池树 | 未搬（池分组 DAO 缺） |
| `cast/MultiRoleRecognitionScreen.kt` + ViewModel 96 | 253 | 多角色识别进度 | 未搬 |
| `cloudtts/CloudTtsScreen.kt` 1,338 + Contract 224 + ViewModel 1,324 | 2,886 | 云端引擎/凭据/音色 | 列表/开关/删除已搬；凭据与音色未搬（缺 cipher/provider） |

### 11.2 本波次产物（5 文件 / 1,554 行）

| 文件 | 行数 | 数据源 | 能力边界（页面已写明） |
| --- | ---: | --- | --- |
| `cast/CastRoleListScreen.ets` | 482 | `CastCharacterDao` + `ReadAloudVoiceDao` | 绑定只落库：多角色音色路由未移植，不改变发音 |
| `cast/CastVoicePoolScreen.ets` | 281 | `ReadAloudVoiceDao` | 系统音色恒不可用；试听/移池依赖未移植的 cast store |
| `cast/RegexCastRuleScreen.ets` | 239 | `RegexCastRuleDao` | 切分器未移植：规则启用只落库；不做新建/编辑（字段与 scope 语义未对齐） |
| `cast/CastEffectBgmScreen.ets` | 269 | `VoiceEffectDao` + `BgmSceneDao` | AudioEffect 与 BGM 播放器未移植：能管理不生效 |
| `cloudtts/CloudTtsEngineScreen.ets` | 234 | `CloudTtsEngineDao` | 云端合成器未移植 → 引擎不参与朗读；凭据 cipher 未移植 → 只显示「已配置/未配置」，不提供填写 |

### 11.3 接线（已改为 AppModule getter，UI 不 new 实现）

Lead 已在 `di/AppModule.ets` 加 6 个 getter 并在 `init()` 里构造实现，页面统一直接取：

```
AppModule.castCharacters      // 角色页
AppModule.readAloudVoices     // 角色页（音色名）/ 音色池
AppModule.regexCastRules      // 正则角色规则
AppModule.voiceEffects        // 变声器预设
AppModule.bgmScenes           // BGM 场景标记
AppModule.cloudTtsEngines     // 云端引擎
```

未初始化时 getter 抛错：页面用 `private xxxDao(): Dao | null { try { return AppModule.xxx } catch { return null } }`
包一层，拿不到就显示「数据层未接线：AppModule 未初始化」，不用空列表冒充「没有数据」。
因此本波次**不再需要** `CastDeps` / `CloudTtsDeps` 注入点（已删除），注入点只留给跨层对象
（context / chapterLoader，见 `ReadAloudDeps`）。

### 11.4 仍未搬（cast/cloudtts）

多角色识别规则与识别进度（1,256）、BGM 曲库池（1,477 中除场景标记外）、胶囊样式（775）、
池树分组（177，缺 pool DAO）、云端凭据加密与 6 家 provider、云端音色目录（2,886 中除引擎列表外）。
### 10.5 子页入口（cast / cloudtts 的导航接线）

`ReadAloudRouteScreen` 新增「更多设置」卡片，按上游分组给出 5 个入口；**只加按钮与回调**，
原有能力横幅/播放控制/语速/定时/音色/角色/下载逻辑未改。

| 分组 | 入口 | 置灰条件 | 置灰文案 |
| --- | --- | --- | --- |
| 角色与音色 | 角色列表 | `CastCharacterDao` 或 `ReadAloudVoiceDao` 未接线，或未带 `bookUrl` | 「数据层未接线（AppModule 未初始化）」/「需要从阅读页带着书籍进入」 |
| 角色与音色 | 音色池 | `ReadAloudVoiceDao` 未接线 | 同上 |
| 角色与音色 | 正则角色规则 | `RegexCastRuleDao` 未接线 | 同上 |
| 效果 | 变声器与背景音乐 | `VoiceEffectDao` 与 `BgmSceneDao` 都未接线 | 同上 |
| 云端 TTS | 云端引擎 | `CloudTtsEngineDao` 未接线 | 同上 |

回调（`ReadAloudRouteScreen` 往外抛，`MainNavGraph` 接）：
`onOpenCastRoles` / `onOpenCastVoices` / `onOpenCastRegex` / `onOpenCastEffects` / `onOpenCloudTts`。

可用性探针与 cast/cloudtts 页面同一套写法：`try { return AppModule.xxx } catch { return null }`，
因此「未接线」与「没有数据」在入口和页面两处都能区分。
