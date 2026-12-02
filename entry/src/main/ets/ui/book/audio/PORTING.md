# ui/book/audio 移植进度（视图侧）

上游：`ui/book/audio/AudioPlayScreen.kt`（870 行，pin 2e2c63c）+ AudioPlayViewModel（控制层已落地）。

## 导航形态差异（C 类，待 arbiter 登记）

上游用 `MainNavGraph.kt:2031-2131` 的 `AudioPlayerMorphOverlay`（DisposableEffect + `AudioPlay.register`）
以形变（Morph）overlay 呈现，不是 NavDestination。本端用 `ROUTE_AUDIO_PLAY` 的 NavDestination 承载
（本仓 81 个 ROUTE_ 均为该形态）。差异属导航形态，不影响功能点与操作结果；形变动画本端不做。

## 功能点

- [x] 1-13、16、17 见 `AudioPlayScreen.ets` 文件头清单（播放/暂停、上下章、进度、倍速、定时、播放模式、
  片头片尾、增益、目录、歌词、封面标题、复制地址、编辑书源、封面比例、唤醒锁/媒体控制）
- [ ] 14 换源：项存在，点击提示「换源页未移植」（上游 :189-199）
- [ ] 15 登录：项存在，点击提示「书源登录页未移植」（上游 :200-210）
- [ ] 18 日志/媒体控制兼容：项存在，点击提示「日志面板未移植」（上游 :274-300）
- 唤醒锁说明：鸿蒙无 `PowerManager.WakeLock` 等价物，由 `service/audio/AudioPlayBackgroundTask.ets`
  的 AUDIO_PLAYBACK 长时任务 + AVSession 覆盖。

## 断言

DB：`books.dur_chapter_index` / `books.dur_chapter_pos`（切章、拖进度后变化）。
状态：屏内 `position/duration/isPlaying/chapterIndex` 与 `AudioPlay` 状态机一致。
只能看 UI：歌词高亮、封面比例、sheet 展开态。
