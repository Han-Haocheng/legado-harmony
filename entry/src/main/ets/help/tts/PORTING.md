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

## 产品接线（issue #392，2026-12-15）

| 文件 | 角色 | 判据 |
|---|---|---|
| `help/tts/MultiTtsZlibSourceReader.ets` | `MultiTtsSourceReader` 端口的真实平台实现 | 目录形态直接递归读；zip 形态（picker uri 或沙箱路径）先复制成沙箱 `.zip` 再走 **唯一解包入口** `utils/ZipUtils.ets` 的 `unZipToPath`，之后按目录形态读；`release(root)` 清临时目录（用户目录不动）。**不在本文件新写第二处解包逻辑**（`help/config/BubblePackageArchive.ets` 的手写中央目录解析是气泡包专用私有核，issue #393 的 canonical 判定未定，本卡不抽公共层、不改 `help/config/**`；卡内已留评论说明）。 |
| `help/tts/MultiTtsVoicePackImporter.ets` | 编排：读包 → 解析 → 转换 → 去重计划 → 落库 | 端口从 2 方法扩到 3（+`release`）——**释放是端口语义的一部分**（预检/导入结束后由调用方显式调用；目录形态无操作）。新增 `readPack` / `inspectFrom`（预检，不落库）与 `MultiTtsImportInspection`；`importFrom` 行为不变，只有主键分配改为逐个避让（见 `docs/known-deviations.md` 的本卡节）。 |
| `di/AppModule.ets` | 装配（DI） | `AppModule.multiTtsVoicePackImporter` = `new MultiTtsVoicePackImporter(new MultiTtsZlibSourceReader(context.cacheDir), httpTtsRepositoryInstance)`；未初始化时 fail-closed 抛错（与其他仓储 getter 同形态）。 |
| `ui/book/readaloud/multitts/MultiTtsImportScreen.ets` + `ui/main/MainNavKey.ets` / `MainNavGraph.ets` / `ui/book/readaloud/cast/MultiRoleRuleScreen.ets` | 视图面（HDS） | 入口 = 朗读设置 hub 的「导入 MultiTTS 语音包」→ `ROUTE_MULTITTS_IMPORT`；四段：选包（zip / 目录）→ 预检（列未支持引擎与阻断项）→ 确认导入 → 结果反馈（新增/跳过/音色/未支持/未映射）。判据是新 UI 功能点 + 点检，不产 golden。 |

本卡证据：`cases/multitts-import`（35 项手写期望）+ `bash scripts/build.sh` rc=0 / ERROR 0 + `gate-harmony-reach --product-tree`（含阳性对照）。

## 本卡未验证项（追加）

- 真机/模拟器上的 picker 两形态（zip / `DocumentSelectMode.FOLDER`）经 `fileIo` 打开与解包的实际行为。
- 导入后的出声链路：本卡只把源与音色目录落库，合成/播放不在本卡（#380 在飞）。
