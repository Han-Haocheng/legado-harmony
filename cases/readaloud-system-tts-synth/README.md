# readaloud-system-tts-synth —— 系统 TTS 文件合成器（readaloud 批 9，#585）

backend-gap-audit A② 批 9（上游 pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd）。被测对象：
`help/readaloud/playback/SystemTtsFileSynthesizer.ets`（B 档，android.speech.tts 平台替身档 4）。

## 1. 上游 pin 到本端落点（SystemTtsFileSynthesizer）

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/playback/SystemTtsFileSynthesizer.kt（186 行） | help/readaloud/playback/SystemTtsFileSynthesizer.ets（303 行） | B 档；串行/音色目录/语速音高/回调/超时/失败日志逐条对齐上游，android.speech.tts 走档 4 平台端口 |
| android.speech.tts.TextToSpeech / Voice / UtteranceProgressListener（平台 API） | help/readaloud/playback/SystemTtsFilePlatform.ets（81 行，新增平台端口 + 注册表 + 内存无关契约） | 档 4 平台替身；产品默认未注册实现，调用即显式失败不伪造成功 |
| help/audio/TtsEnginePort.ets（既有平台边界说明） | 不改；新开文件合成专用端口（其注释已声明合成落盘形态不被 TtsEnginePort 覆盖） | 只读依据，不重复实现 |
| utils/FileUtils.ets#parentOf（既有 canonical） | 直接 import 复用（父目录推导与 fileIo 操作走本仓既有工具，不写第二份 parentOf） | 复用，不新增重复 |

删除：无（系统 TTS 文件合成器此前仓内无实现；`help/audio/SystemTtsEngine.ets` 是朗读播报外壳，与文件合成落盘不是同一能力，不复用也不替换）。
新增产品文件 2 个：`SystemTtsFileSynthesizer.ets`、`SystemTtsFilePlatform.ets`。

## 2. 场景表（15 场景 / 85 页）

| # | 场景 | 断言 |
|---|---|---|
| 01 | 平台未注册显式失败 | 无 factory 时返回 false；三条日志含「系统 TTS 平台未注册」+「10 秒没有初始化回调」+「引擎起不来（初始化失败）」；不建引擎、不落盘 |
| 02 | 整句合成成功与参数透传 | listener→setSpeechRate→setPitch→synthesizeToFile 参数透传；父目录 mkdirs；旧文件先删后覆盖写；utteranceId=legado-file-<uuid>；返回 true |
| 03 | 初始化失败 | OnInit status=-1 时 shutdown 实例并返回 false；日志为上游两条（10 秒未回调 + 引擎起不来），音色显示 (默认) |
| 04 | 初始化超时 | 注入 1000ms 等不到回调：取消触发 shutdown、返回 false、日志「引擎 1 秒没有初始化回调」 |
| 05 | 音色命中与引擎复用 | 音色按 name 精确匹配并 setVoice；第二次空白音色名走默认音色；同引擎复用实例，音色表只枚举一次（voices#1） |
| 06 | 音色不存在 | 枚举到 2 个、找不到时返回 false 并记「枚举到 2 个」；不调 setVoice/语速音高/合成 |
| 07 | setVoice 拒绝 | setVoice 返回 ERROR(-1) → false，记「引擎拒绝切到这个音色」 |
| 08 | 空音色表不缓存 | 首次空表不缓存（失败 0 个），二次重新枚举命中并成功；三次走缓存不再枚举（voices 仍为 2） |
| 09 | 语速音高被拒 | setSpeechRate 或 setPitch 返回 ERROR → false，记「引擎拒绝设置语速/音高」；短路不调 synth |
| 10 | synthesizeToFile 返回 ERROR | 同步返回 ERROR → false，记「synthesizeToFile 直接返回 ERROR」，不落盘 |
| 11 | onDone 未写出文件 | 回调 onDone 但文件不存在或 0 字节：记「引擎说合成完了，但没写出文件」，返回 false |
| 12 | onError 两种回调 | 无码 onError 记「引擎回调 onError（未带错误码）」；带 errorCode=7 记「引擎报错 errorCode=7」；均 false |
| 13 | 合成超时 | 注入 1000ms 无回调：返回 false，记「引擎 1 秒没有回调」；不写文件 |
| 14 | 换引擎与 close | 换引擎先 stop+shutdown 旧实例再重建；close() 关闭当前实例；无父目录的路径直接落盘成功；日志为空 |
| 15 | 并发串行化 | 连续两次 synthesize 不 await：第二句在首句 onDone 之后才开始合成（同一实例，UUID 递增） |

## 3. golden 证据

- 生成命令：`apk2hap gen-golden --lang js-ts --main cases/readaloud-system-tts-synth/src/golden-harness.mjs --out out/case/readaloud-system-tts-synth/golden --json`
  → exit 0、`stable=true`、`runs=2`、`goldenSha256=c0828839b1891f5ca481c54002ba998225a4bad62b9f410dcd5171e441c384d8`；判据仅提示 UUID 形态 14 处（来自确定性替身 UUID 字面量），非稳定性失败。
- 对拍：`apk2hap case --case cases/readaloud-system-tts-synth --json` → pass 3 / warn 0 / fail 0 / skip 0；
  `verify-fidelity` → `verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=85`（85 页 / 15 场景）。
- 向量来源：按上游 SystemTtsFileSynthesizer.kt 的 Kotlin 语义逐分支人工核对后冻结（非 kotlinc 执行产物）。

## 4. 文件锚（改动后必须同步更新）

- 产品钉 4 枚硬编码在 `cases/readaloud-system-tts-synth/src/prepare.mjs`（SystemTtsFileSynthesizer / SystemTtsFilePlatform / AppLog / FileUtils）。
- `golden.json` sha256：`c0828839b1891f5ca481c54002ba998225a4bad62b9f410dcd5171e441c384d8`。
- 产品 sha 变更后必须重跑本 case；行为改变则按「行为已变」重产 golden 并刷新钉值与本文数字。

## 5. 证据边界（替身可证/失效范围，档 4）

- **android.speech.tts → SystemTtsFilePlatform（平台替身档 4）**：可证 = 创建引擎（含 engine 参数）、音色枚举与精确匹配、setVoice/setSpeechRate/setPitch 返回值判定、synthesizeToFile 调用与文件判据、UtteranceProgressListener 四个回调（onStart/onDone/onError 无码/onError 带码）映射、串行锁与并发顺序、初始化/合成超时分支、换引擎与 close 的 stop+shutdown、失败日志；失效 = 真实 Android TTS 引擎与 HarmonyOS 引擎的 binder 行为、实际音频合成产出（音质/时长/格式）、引擎被杀或系统回调永不来的真实时序。
- **@kit.CoreFileKit fileIo → 内存文件表/目录表（档 4）**：可证 = accessSync 判存在、mkdirSync 建父目录（递归）、unlinkSync 覆盖前删除、statSync().size 判 0 字节与长度；失效 = 真实文件系统权限、磁盘满、路径编码、并发写与 fsync。
- **@kit.ArkTS util → 确定性递增 UUID（档 4）**：可证 = utteranceId 前缀与 uuid 拼接、逐句 ID 不同；失效 = HarmonyOS 真随机源与 UUID v4 格式细节。
- **@kit.PerformanceAnalysisKit hilog → 空壳（档 4）**：可证 = 失败日志文案与 AppLog 环形缓冲（utils/AppLog.ets 真身）；失效 = hilog 实际落盘、日志级别过滤与设备日志采集。
- **超时常量（可测性注入）**：产品默认为上游 45000ms / 10000ms；场景 04/13 通过构造参数注入 1000ms 以在可接受时间内触发超时分支，只证逻辑分支不证真实 45 秒等待；产品接线必须使用默认值。
- **平台缺失文案**：`系统 TTS 平台未注册（当前构建无 android.speech.tts 等价实现）` 是本端 capability 不可用的显式失败日志（档 4 补充），上游无此句；其后两条上游失败文案照抄。
- **golden 边界**：向量是按上游 Kotlin 语义人工推导的冻结向量（非 kotlinc 编译执行），fidelity 100%（85/85 项、15/15 场景）只证明产品在 15 场景/85 页与这些向量逐字节一致，不证明任意输入与 Android 运行时等价。
- **未覆盖**：真实引擎实例、AppModule/朗读服务装配与接线、`TtsEngineRegistry` 注册面、协程取消语义（上游 invokeOnCancellation 仅在超时场景以 shutdown 近似，普通取消未建模）、真机 ArkTS 运行时。

## 6. 转写面（重要）

本批只转写 `SystemTtsFileSynthesizer.kt` 一个文件（186 行）；`SystemTtsFilePlatform.ets` 是平台替身端口（非上游文件）。本批**未转且无 golden 覆盖**：`HttpTtsCatalogParser.kt`（同批另一 case readaloud-http-tts-catalog）、`HttpTtsAudioSynthesizer.kt`、`HttpTtsSynthesisLimiter.kt`、`HttpTtsEmotionMapper.kt`（既有 case 覆盖/未在本批）、`CloudTtsAudioSynthesizer.kt`（批 8 已落）；朗读服务/AppModule 调用方不在本批范围。

## 7. 复现

命令在仓库根执行（apk2hap 为全局 CLI；本机位于 `$HOME/.local/bin/apk2hap`，未入 PATH 时先导出）。

```bash
node cases/readaloud-system-tts-synth/src/prepare.mjs
node --experimental-strip-types cases/readaloud-system-tts-synth/src/scenarios.ts
apk2hap gen-golden --lang js-ts --main cases/readaloud-system-tts-synth/src/golden-harness.mjs --out out/case/readaloud-system-tts-synth/golden --json
apk2hap verify-fidelity --golden cases/readaloud-system-tts-synth/golden.json --actual out/case/readaloud-system-tts-synth/actual.json --json
apk2hap case --case cases/readaloud-system-tts-synth --json
node scripts/gate-harmony-slice.mjs --case readaloud-system-tts-synth --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```
