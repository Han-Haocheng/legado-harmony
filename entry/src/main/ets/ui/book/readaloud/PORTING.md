# ui/book/readaloud 移植进度（视图侧）

判据：功能点清单勾选 + 操作结果可断言；不按行数计完成度。数据一律走既有设置/仓储，缺数据处写「不可用 + 原因」。

## 朗读设置内容（ReadAloudConfigContent.ets）

上游：`ui/book/readaloud/config/ReadAloudConfigContent.kt`。

- [x] 语速（ttsSpeechRate 1-10，ReadAloudSettings.ets:76）
- [x] 段落间隔（ttsParagraphInterval）
- [x] 定时停止（ttsTimer 分钟）
- [x] 显示朗读悬浮胶囊（showReadAloudCapsule）
- [x] 胶囊自动收起（capsuleAutoCollapse）
- [x] 退出阅读页继续朗读（keepReadAloudOnExit）
- [x] 媒体键控制朗读（readAloudByMediaButton）
- [ ] 朗读引擎选择：不可用 —— 引擎注册表未移植（无 ttsEngineList 数据源）
- [ ] AI 语音分析（speechAnalysisMode）：不可用 —— AI 分析器未接入朗读链路
- 宿主：`CastVoicePoolScreen`（设置 → 朗读 / 音色池）顶部；音色与试听仍在音色池页。

## 朗读设置 hub（cast/MultiRoleRuleScreen.ets）

上游 `cast/MultiRoleRuleScreen.kt`（pin 2e2c63c，114 行）就是设置侧的朗读设置菜单页，不含增删改；
增删改在 `cast/RegexCastRuleScreen.kt`（本端已有 cast/RegexCastRuleScreen.ets 247 行）与 `VoicePoolScreen.kt`。

- [x] 角色声音池 → ROUTE_CAST_VOICES
- [x] 正则角色规则 → ROUTE_CAST_REGEX（落 RegexCastRuleDaoImpl）
- [x] TTS 缓存 → ROUTE_TTS_CACHE
- [x] 背景音乐池 / 变声 / 角色列表：改「需从阅读页进入」说明（设置上下文无 bookUrl，放进来是空页）
- [ ] 胶囊外观：不可用（无 CastCapsuleStyle 存储）
- [ ] 朗读引擎与音色：不可用（无引擎注册表）
- [ ] 多角色识别：不可用（只有 multiRoleCast 布尔）

## 多角色识别（cast/MultiRoleRecognitionScreen.ets）

上游 `cast/MultiRoleRecognitionScreen.kt`（157 行）。四个符号（开始/结束/池开始/池结束）编辑 + 保存 + 恢复默认 + 预览，
校验与存储全在 `feature/reader/core/cast/CastSyntaxStore.ets`（cast_prefs 4 键：castMarkStart / castMarkEnd / castPoolStart / castPoolEnd）。

- [x] 1-6 见 `MultiRoleRecognitionScreen.ets` 文件头清单
- 入口：设置 → 朗读（`ConfigRoutes.ALOUD` → `MultiRoleRuleScreen`）里的「多角色识别」项 → `ROUTE_CAST_RECOGNITION`
- 断言：改符号 → cast_prefs 对应键变化；非法输入（空/超 4 字符/重复）→ 键值不变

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

