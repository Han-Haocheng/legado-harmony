# ui/book/readaloud 移植进度（视图侧）

判据：功能点清单勾选 + 操作结果可断言；不按行数计完成度。数据一律走既有设置/仓储，缺数据处写「不可用 + 原因」。

## 朗读设置内容（ReadAloudConfigContent.ets）

上游：`ui/book/read/sheet/ReadAloudConfigContent.kt`（pin 2e2c63c，619 行；三 tab = 常规 `:94` / 引擎与音色 `:95` / 角色与配乐 `:96`）。

三 tab 行面（2026-12-15 issue #405 波2-b；逐行上游锚点见 .ets 文件头，判据见 `cases/readaloud-config-rows/`）：

- tab 0 常规（上游 :118-246）
  - [x] 默认朗读界面（defaultInterface）
  - [x] 忽略音频焦点（ignoreAudioFocus）
  - [x] 来电时暂停朗读（pauseReadAloudWhilePhoneCalls；开关随 ignoreAudioFocus 可用）
  - [x] 朗读时保持唤醒（readAloudWakeLock）
  - [x] 显示朗读悬浮胶囊（showReadAloudCapsule）/ 胶囊自动收起（capsuleAutoCollapse）
  - [x] 胶囊外观 → ROUTE_CAST_CAPSULE_STYLE（仅胶囊开启时）
  - [x] 重置胶囊位置（capsuleOffsetX / capsuleOffsetY = 0）
  - [x] 退出阅读页继续朗读（keepReadAloudOnExit）
  - [x] 媒体键控制朗读（readAloudByMediaButton）/ 媒体键按一下到下一章（mediaButtonPerNext）
  - [x] 系统媒体控制兼容开关（systemMediaControlCompatibilityChange）/ Android 媒体控制（androidMediaControlEnabled）
  - [x] 流式直读音频（streamReadAloudAudio）
  - [x] 语速（ttsSpeechRate 1-10）/ 定时停止（ttsTimer 分钟）——本端额外保留行（上游值项在播放器面板）
  - [ ] 播放器背景模式 / 悬浮窗权限入口 / 电池优化入口：登记不建（见 docs/known-deviations.md「朗读设置行（#405）」节）
- tab 1 引擎与音色（上游 :247-442）
  - [x] 朗读引擎选择（ttsEngine）：数据源 = `help/audio/ReadAloudEngineCatalog.ets`（系统源能力项 + `HttpTtsEngineRepository` 的 HTTP 源，上游 `ReadAloudDelegate.kt:142-178`）；选择落 `PreferKey.ttsEngine`（上游 `ReadAloudPlayerCoordinator.kt:424`）。系统项在本 SDK 恒不可用，行内标注「不可用」+ 原因（不隐藏、不冒充可用）
  - [x] TTS 缓存入口 → ROUTE_TTS_CACHE
  - [x] 预下载段数（audioPreDownloadNum）/ 预合成并发（ttsPreSynthesisConcurrency）
  - [x] 段落间隔（ttsParagraphInterval，0-10 秒；单位口径差异见 known-deviations）
  - [x] 音频缓存保留时长（audioCacheCleanTime，天）
  - [x] 语音分析方式（speechAnalysisMode）/ 推理等级（speechAnalysisReasoningLevel）
  - [x] 内容划分方式（contentSplitMode）/ 按符号划分的标点（contentSplitSymbols，至少保留一个）
  - [ ] 系统 TTS 配置 / 引擎与音色独立子页 / 清空缓存：登记不建（同上节）
- tab 2 角色与配乐（上游 :444-514）
  - [x] 使用多音色朗读（useMultiSpeaker）/ 多角色分配（multiRoleCast）
  - [x] 本书角色配音 → ROUTE_CAST_ROLES；角色声音池 → ROUTE_CAST_VOICES
  - [x] 背景音乐分配（bgmAssign）；背景音乐池 → ROUTE_CAST_EFFECTS（focus=bgm）
  - [ ] 本章配乐总览 / AI 识别配乐场景：登记不建（阅读器浮层与 AI 链路未建）

- 读写断言：每行 → ReadAloudSettings 字段 → PreferKey 两向在场（`node cases/readaloud-config-rows/verify.mjs --stage all`）
- 宿主：`CastVoicePoolScreen`（设置 → 朗读 / 音色池）顶部；音色与试听仍在音色池页。
- 未验证（设备项）：逐行读写落库、三 tab 切换、胶囊外观与三个跳转入口的实际效果（归 device 角色）。

## 朗读设置 hub（cast/MultiRoleRuleScreen.ets）

上游 `cast/MultiRoleRuleScreen.kt`（pin 2e2c63c，114 行）就是设置侧的朗读设置菜单页，不含增删改；
增删改在 `cast/RegexCastRuleScreen.kt`（本端已有 cast/RegexCastRuleScreen.ets 247 行）与 `VoicePoolScreen.kt`。

- [x] 角色声音池 → ROUTE_CAST_VOICES
- [x] 正则角色规则 → ROUTE_CAST_REGEX（落 RegexCastRuleDaoImpl）
- [x] TTS 缓存 → ROUTE_TTS_CACHE
- [x] 背景音乐池 / 变声 / 角色列表：改「需从阅读页进入」说明（设置上下文无 bookUrl，放进来是空页）
- [ ] 胶囊外观：不可用（无 CastCapsuleStyle 存储）
- [x] 朗读引擎：清单与选择已接线（`help/audio/ReadAloudEngineCatalog.ets`；系统源本 SDK 不可用，行内给出原因）
- [ ] 音色路由 / 多角色：本卡只做引擎清单，音色路由仍缺
- [ ] 多角色识别：不可用（只有 multiRoleCast 布尔）

## 多角色识别（cast/MultiRoleRecognitionScreen.ets）

上游 `cast/MultiRoleRecognitionScreen.kt`（157 行）。四个符号（开始/结束/池开始/池结束）编辑 + 保存 + 恢复默认 + 预览，
校验与存储全在 `feature/reader/core/cast/CastSyntaxStore.ets`（cast_prefs 4 键：castMarkStart / castMarkEnd / castPoolStart / castPoolEnd）。

- [x] 1-6 见 `MultiRoleRecognitionScreen.ets` 文件头清单
- 入口：设置 → 朗读（`ConfigRoutes.ALOUD` → `MultiRoleRuleScreen`）里的「多角色识别」项 → `ROUTE_CAST_RECOGNITION`
- 断言：改符号 → cast_prefs 对应键变化；非法输入（空/超 4 字符/重复）→ 键值不变

## 朗读接线（2026-12-15，issue #396 波1）

- 组合根装配：`di/AppModule.init` 末尾一次 `ReadAloudDeps.shared().configure(voiceDao, castDao, httpSourceStore, httpEngines, chapterLoader, context)`，
  并 `BaseReadAloudService.setProgressSink(new WriteFunctionProgressSink(...))`；
- 阅读器起播注入点：`view/ReaderView.ets` 的 `startAloud()` → `ReadAloudDeps.shared().applyTo(ReadAloud.shared())`（幂等，缺项不覆盖）；
- 进度回写：`service/audio/BaseReadAloudService.ets` 的 `updateProgress` → `BookDao.upReadAloudProgress`（段末节流 1s + pause/换章/章末/stop 强制落盘）；
- 未验证（设备项，装机与点检归 device 角色）：起播能读出正文、章末 `books.durChapterPos` 变化。

## 音频缓存（cache/TtsCacheScreen.ets）

- [x] 缓存保留时长（audioCacheCleanTime，真实读写）
- [ ] 缓存文件列表 / 清空 / 日志：不可用 —— 朗读走 HTTP 流，无落盘缓存索引与 TTS 日志通道

## 服务侧波 2-a：章节标题朗读 + 后台通知/锁屏媒体键（#403，2026-12-15）

本节是服务侧（`service/audio/**`、`help/audio/**`、`model/audio/**`）的对应物，视图功能点不在此变更。

- [x] 章首念章节标题：`help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets`（108 行）+ `service/audio/BaseReadAloudService.ets`（标题条插入与游标归零）；证据 `cases/readaloud-media-control` g1（7 场景）+ g3（上游 4 条锚点）
- [x] 后台通知栏条目：`service/audio/ReadAloudBackgroundTask.ets` 的 `updateMetadata` / `updatePlaybackState` / `setLaunchAbility`，由 `model/audio/ReadAloud.ets` 的 `syncBackgroundNotification`（订阅会话状态）推送；证据 g4（元数据/播放态/点按回跳 3 条接线）
- [x] 锁屏 / 播控中心 / 耳机键：`ReadAloudBackgroundTask.registerMediaControl` 注册 `play`/`pause`/`stop`/`playNext`/`playPrevious`/`handleKeyEvent`；决策在 `service/audio/ReadAloudMediaControl.ets`（158 行）
- [x] `mediaButtonPerNext` / `readAloudByMediaButton` / `mediaButtonOnExit` 三条偏好各有非设置类消费者；证据 g2（16 场景）+ g4（每条偏好 ≥1 个消费者）
- [ ] 真机通知栏 / 锁屏键 / 蓝牙键 / 耳机键的实际键码与抢占：**未验证**（设备项，见 `docs/known-deviations.md`「朗读波 2-a」节）
- [ ] 通知点按直开阅读页（带 bookUrl）：**未做**（鸿蒙侧只能回本 UIAbility，平台替身已登记）
- [ ] 通知书名显示：当前回落 `bookUrl`（会话存储不带书名，已登记为数据缺口）
