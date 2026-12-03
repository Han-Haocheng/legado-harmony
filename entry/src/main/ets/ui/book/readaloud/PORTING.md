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
