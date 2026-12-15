# help/tts（MultiTTS 语音包导入，issue #379 A1）

## 归属层

| 文件 | 层 | 判据 |
|---|---|---|
| `entry/src/main/ets/model/tts/MultiTtsModels.ets` | 控制层·模型 | 路径 `model/**`（AGENTS §2 路由表）；字段 1:1，标准不降 |
| `entry/src/main/ets/help/tts/MultiTtsYaml.ets` | 逻辑层 | 路径 `help/**` |
| `entry/src/main/ets/help/tts/MultiTtsVoicePack.ets` | 逻辑层 | 同上 |
| `entry/src/main/ets/help/tts/MultiTtsHttpSourceMapper.ets` | 逻辑层 | 同上 |
| `entry/src/main/ets/help/tts/MultiTtsVoicePackImporter.ets` | 逻辑层（装配面） | 只做端口编排 + 调仓储；本体不在 golden 覆盖内 |

上游依据：MultiTTS 1.8.3 反编译树（`Engine.java:10-17`、`EngineConfig.java:6-13`、`Speaker.java:12-29`、
`PairItem.java:10-11`、`VoiceItem.java:6-12`、`RoleRule.java:8-22`、`RoleConfig.java:6-13`）+
legado 侧 `help/readaloud/cast/VoicePoolTransfer.kt`（`parseMultiTts` 的音色池口径）。
MultiTTS 侧不是本仓的上游 pin 对象，属**数据格式兼容豁免**案例，登记见 `docs/known-deviations.md`。

## 到 HttpTTS 的映射（逐条）

| MultiTTS | 本端 | 判据 / 限制 |
|---|---|---|
| `Engine.type` 小写 = `http` 且 `url` 非空 | 可转成一条 `HttpTTS` | 上游按 type 分派（`D6/a.java:301-307`）；空 url 的 http 引擎在 `F6/l.java` 被整段跳过 |
| `Engine.name`（空则 `code`） | `HttpTTS.name` | 名称空值兜底，避免落库出现空名源 |
| `Engine.url` | `HttpTTS.url` | 模板变量改名后写入；未识别表达式原样保留并报出 |
| `Engine.header` | `HttpTTS.header` | 原样；上游是 header 的 JSON 串 |
| `{{speakText}}` / `{{speakSpeed}}` | 同名保留 | 本端 prelude 已有同名绑定（`model/tts/HttpTtsRequest.ets`） |
| `{{voiceCode}}` | `{{currentToneID}}` | 唯一改名项；本端朗读上下文用 `toneId` |
| 其它 `{{…}}`（含 `java.*`） | 不替换 + 记入 `unmappedVars` | `java.*` 在 `service/jsengine` 是 L3 未实现 stub（`JsEngineProtocol.ets:37-44`），不是可用能力 |
| `Speaker.code` | `HttpTtsSpeakerDraft.toneID` | 目录条目的音色键 |
| `Speaker.name` | `HttpTtsSpeakerDraft.speakerName` | 名字空时回落 `code` |
| `Speaker.{param,extendUI,sampleRate,speed,volume,pitch,locale}` | **不映射**，只随模型保留 | 任务口径：httptts 请求侧用途未验证 → 只存不假设语义（`unmappedSpeakerFields` 明示） |
| `VoiceItem.value` / `RoleRule.speakerId` | 不落 HttpTTS 源 | 音色池与角色规则属另外两张卡；本卡只做「引用一致性」校验（引擎 code 必须存在） |
| `Engine.count`（transient） | 恒 0 | 上游 Gson 不序列化该字段 |
| `RoleRule.pattern` | 不解析 | 上游运行期 `Pattern.compile` 的派生字段，yaml 不写 |

## 同包重复导入

去重判据是 `(name, url)` 全等且已存在同键源 → 跳过，不产生第二份。判据函数
`MultiTtsHttpSourceMapper.plan` 是纯函数，已被 case 覆盖（`dedupe.*` 四项）；
落库走既有唯一出口 `HttpTtsRepository.importWithCatalogs`（源与音色目录同一事务），不新建写库路径。

## C 类平台替身（登记在 `docs/known-deviations.md`）

| 项 | 替身 | 可证范围 | 失效范围 |
|---|---|---|---|
| zip 语音包解包 | `@ohos.zlib`（`@kit.BasicServicesKit`，SDK 26.0.0/26.0.1）经 `MultiTtsSourceReader` 端口 | 条目名清单与条目正文（本卡只依赖这两样） | 平台解包失败的错误码与磁盘占用；加密包、多分卷不在支持面 |
| 目录形态 | 直接读文件 | 与 zip 形态走同一解析链（同一批 fixture 双向覆盖） | 符号链接/权限异常归平台 |

回退路径：目录形态本身是回退路径；`help/config/BubblePackageArchive.ets` 内的手写中央目录解析
是另一处现成实现，但它是气泡包专用私有核（依赖 `bubble.json` 语义），未在本卡抽公共层——抽公共层要
改 `help/config/**` 与 `cases/help-bubble-package-archive/replay-plan.json`，均在本卡写域之外。

## 未验证项

- `sampleRate/speed/volume/pitch/locale/param/extendUI` 在 httptts 请求侧的真实用途（只存不假设）。
- `config.yaml` 的上游读取点：1.8.3 反编译树全库检索未命中，本端口径是「SnakeYAML 绑定 `Speaker` 字段」。
- 设备侧出声：导入 ≠ 出声，本卡不覆盖（见 issue 验收「设备/真机出声列未验证」）。
