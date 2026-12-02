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

## 音频缓存（cache/TtsCacheScreen.ets）

- [x] 缓存保留时长（audioCacheCleanTime，真实读写）
- [ ] 缓存文件列表 / 清空 / 日志：不可用 —— 朗读走 HTTP 流，无落盘缓存索引与 TTS 日志通道
