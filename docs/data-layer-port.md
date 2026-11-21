# 鸿蒙端数据层移植状态（W4）

> entity / createSql 全部由脚本从上游源码与 Room 导出 schema 机械提取，不手抄；校验方式见第 6 节。

## 1. 数字

| 项 | 上游 | 本端 | 说明 |
|---|---|---|---|
| 表 | 65 + 1 视图 | 66 | 65 张上游表对齐 + 1 张本端历史表 book_markings |
| 建表语句 | Room schema 133.json | 65 表逐字取自 Room，8 张 1.0 历史表保留旧列名 | 见 data/AppDatabaseSchema.ets |
| 实体类 | 65 | 65 | 58 个本批生成，7 个历史表沿用已有实体 |
| DAO | 48 文件 / 391 方法 | 接口 31（24 新 + 7 已有），实现 1 | 缺口见第 3 节 |

## 2. 表对照（上游实体 → 本端实体 → 建表 SQL 来源）

| # | 上游表 | 上游实体文件 | 本端实体 | 本端表名 | createSql 来源 | 状态 |
|---|---|---|---|---|---|---|
| 1 | ai_artifacts | data/entities/AiArtifact.kt | entities/AiArtifact.ets | ai_artifacts | Room schema 逐字 | 新建 |
| 2 | ai_chat_conversations | data/entities/AiChatConversation.kt | entities/AiChatConversation.ets | ai_chat_conversations | Room schema 逐字 | 新建 |
| 3 | ai_chat_messages | data/entities/AiChatMessage.kt | entities/AiChatMessage.ets | ai_chat_messages | Room schema 逐字 | 新建 |
| 4 | ai_memory | data/entities/AiMemory.kt | entities/AiMemory.ets | ai_memory | Room schema 逐字 | 新建 |
| 5 | ai_model_profiles | data/entities/AiModelProfile.kt | entities/AiModelProfile.ets | ai_model_profiles | Room schema 逐字 | 新建 |
| 6 | ai_prompt_presets | data/entities/AiPromptPreset.kt | entities/AiPromptPreset.ets | ai_prompt_presets | Room schema 逐字 | 新建 |
| 7 | ai_provider_profiles | data/entities/AiProviderProfile.kt | entities/AiProviderProfile.ets | ai_provider_profiles | Room schema 逐字 | 新建 |
| 8 | ai_task_presets | data/entities/AiTaskPreset.kt | entities/AiTaskPreset.ets | ai_task_presets | Room schema 逐字 | 新建 |
| 9 | bgm_pool_groups | data/entities/BgmPoolEntities.kt | entities/BgmPoolGroupEntity.ets | bgm_pool_groups | Room schema 逐字 | 新建 |
| 10 | bgm_pools | data/entities/BgmPoolEntities.kt | entities/BgmPoolEntity.ets | bgm_pools | Room schema 逐字 | 新建 |
| 11 | bgm_pool_members | data/entities/BgmPoolEntities.kt | entities/BgmPoolMember.ets | bgm_pool_members | Room schema 逐字 | 新建 |
| 12 | bgm_tracks | data/entities/BgmPoolEntities.kt | entities/BgmTrackEntity.ets | bgm_tracks | Room schema 逐字 | 新建 |
| 13 | bgm_scene_marks | data/entities/BgmSceneMark.kt | entities/BgmSceneMark.ets | bgm_scene_marks | Room schema 逐字 | 新建 |
| 14 | books | data/entities/Book.kt | entities/Book.ets | books | legacy 保留 | 历史表（列名与上游不同） |
| 15 | book_cast_memory | data/entities/BookCastMemory.kt | entities/BookCastMemory.ets | book_cast_memory | Room schema 逐字 | 新建 |
| 16 | chapters | data/entities/BookChapter.kt | entities/BookChapter.ets | chapters | legacy 保留 | 历史表（列名与上游不同） |
| 17 | book_content_processes | data/entities/BookContentProcess.kt | entities/BookContentProcess.ets | book_content_processes | Room schema 逐字 | 新建 |
| 18 | book_groups | data/entities/BookGroup.kt | entities/BookGroup.ets | book_groups | legacy 保留 | 历史表（列名与上游不同） |
| 19 | book_character_profiles | data/entities/BookKnowledge.kt | entities/BookCharacterProfile.ets | book_character_profiles | Room schema 逐字 | 新建 |
| 20 | book_character_events | data/entities/BookKnowledge.kt | entities/BookCharacterEvent.ets | book_character_events | Room schema 逐字 | 新建 |
| 21 | book_character_relations | data/entities/BookKnowledge.kt | entities/BookCharacterRelation.ets | book_character_relations | Room schema 逐字 | 新建 |
| 22 | book_knowledge_entries | data/entities/BookKnowledge.kt | entities/BookKnowledgeEntry.ets | book_knowledge_entries | Room schema 逐字 | 新建 |
| 23 | book_outline_nodes | data/entities/BookKnowledge.kt | entities/BookOutlineNode.ets | book_outline_nodes | Room schema 逐字 | 新建 |
| 24 | book_marks | data/entities/BookMarking.kt | entities/BookMarking.ets | book_marks | Room schema 逐字 | 新建 |
| 25 | book_sources | data/entities/BookSource.kt | entities/BookSource.ets | book_sources | legacy 保留 | 历史表（列名与上游不同） |
| 26 | bookmarks | data/entities/Bookmark.kt | entities/Bookmark.ets | bookmarks | legacy 保留 | 历史表（列名与上游不同） |
| 27 | caches | data/entities/Cache.kt | entities/Cache.ets | caches | Room schema 逐字 | 新建 |
| 28 | cast_characters | data/entities/CastCharacter.kt | entities/CastCharacter.ets | cast_characters | Room schema 逐字 | 新建 |
| 29 | chapter_role_assignments | data/entities/ChapterRoleAssignment.kt | entities/ChapterRoleAssignment.ets | chapter_role_assignments | Room schema 逐字 | 新建 |
| 30 | cloud_tts_engines | data/entities/CloudTtsEngineEntity.kt | entities/CloudTtsEngineEntity.ets | cloud_tts_engines | Room schema 逐字 | 新建 |
| 31 | cookies | data/entities/Cookie.kt | entities/Cookie.ets | cookies | Room schema 逐字 | 新建 |
| 32 | dictRules | data/entities/DictRule.kt | entities/DictRule.ets | dictRules | Room schema 逐字 | 新建 |
| 33 | exact_chapter_page_counts | data/entities/ExactChapterPageCountEntity.kt | entities/ExactChapterPageCountEntity.ets | exact_chapter_page_counts | Room schema 逐字 | 新建 |
| 34 | highlightRules | data/entities/HighlightRule.kt | entities/HighlightRule.ets | highlightRules | Room schema 逐字 | 新建 |
| 35 | highlight_tag_rules | data/entities/HighlightTagRule.kt | entities/HighlightTagRule.ets | highlight_tag_rules | Room schema 逐字 | 新建 |
| 36 | homepage_custom_sets | data/entities/HomepageCustomSet.kt | entities/HomepageCustomSet.ets | homepage_custom_sets | Room schema 逐字 | 新建 |
| 37 | homepage_modules | data/entities/HomepageModule.kt | entities/HomepageModule.ets | homepage_modules | Room schema 逐字 | 新建 |
| 38 | httpTTS | data/entities/HttpTTS.kt | entities/HttpTTS.ets | httpTTS | Room schema 逐字 | 新建 |
| 39 | keyboardAssists | data/entities/KeyboardAssist.kt | entities/KeyboardAssist.ets | keyboardAssists | Room schema 逐字 | 新建 |
| 40 | read_aloud_audio_downloads | data/entities/ReadAloudAudioDownload.kt | entities/ReadAloudAudioDownload.ets | read_aloud_audio_downloads | Room schema 逐字 | 新建 |
| 41 | read_aloud_voices | data/entities/ReadAloudSpeech.kt | entities/ReadAloudVoiceEntity.ets | read_aloud_voices | Room schema 逐字 | 新建 |
| 42 | book_voice_bindings | data/entities/ReadAloudSpeech.kt | entities/BookVoiceBindingEntity.ets | book_voice_bindings | Room schema 逐字 | 新建 |
| 43 | chapter_speech_analysis | data/entities/ReadAloudSpeech.kt | entities/ChapterSpeechAnalysisEntity.ets | chapter_speech_analysis | Room schema 逐字 | 新建 |
| 44 | chapter_speech_segments | data/entities/ReadAloudSpeech.kt | entities/ChapterSpeechSegmentEntity.ets | chapter_speech_segments | Room schema 逐字 | 新建 |
| 45 | regex_cast_groups | data/entities/RegexCastGroup.kt | entities/RegexCastGroup.ets | regex_cast_groups | Room schema 逐字 | 新建 |
| 46 | regex_cast_rules | data/entities/RegexCastRule.kt | entities/RegexCastRule.ets | regex_cast_rules | Room schema 逐字 | 新建 |
| 47 | replace_rules | data/entities/ReplaceRule.kt | entities/ReplaceRule.ets | replace_rules | legacy 保留 | 历史表（列名与上游不同） |
| 48 | rssArticles | data/entities/RssArticle.kt | entities/RssArticle.ets | rssArticles | Room schema 逐字 | 新建 |
| 49 | rssReadRecords | data/entities/RssReadRecord.kt | entities/RssReadRecord.ets | rssReadRecords | Room schema 逐字 | 新建 |
| 50 | rssSources | data/entities/RssSource.kt | entities/RssSource.ets | rssSources | Room schema 逐字 | 新建 |
| 51 | rssStars | data/entities/RssStar.kt | entities/RssStar.ets | rssStars | Room schema 逐字 | 新建 |
| 52 | ruleSubs | data/entities/RuleSub.kt | entities/RuleSub.ets | ruleSubs | Room schema 逐字 | 新建 |
| 53 | searchBooks | data/entities/SearchBook.kt | entities/SearchBook.ets | searchBooks | Room schema 逐字 | 新建 |
| 54 | search_content_history | data/entities/SearchContentHistory.kt | entities/SearchContentHistory.ets | search_content_history | Room schema 逐字 | 新建 |
| 55 | search_keywords | data/entities/SearchKeyword.kt | entities/SearchKeyword.ets | search_keywords | Room schema 逐字 | 新建 |
| 56 | servers | data/entities/Server.kt | entities/Server.ets | servers | Room schema 逐字 | 新建 |
| 57 | tag_group_rules | data/entities/TagGroupRule.kt | entities/TagGroupRule.ets | tag_group_rules | Room schema 逐字 | 新建 |
| 58 | txtTocRules | data/entities/TxtTocRule.kt | entities/TxtTocRule.ets | txtTocRules | 缺失 | 缺失 |
| 59 | voice_effect_presets | data/entities/VoiceEffectPreset.kt | entities/VoiceEffectPreset.ets | voice_effect_presets | Room schema 逐字 | 新建 |
| 60 | voice_pool_groups | data/entities/VoicePoolEntities.kt | entities/VoicePoolGroupEntity.ets | voice_pool_groups | Room schema 逐字 | 新建 |
| 61 | voice_pools | data/entities/VoicePoolEntities.kt | entities/VoicePoolEntity.ets | voice_pools | Room schema 逐字 | 新建 |
| 62 | voice_pool_members | data/entities/VoicePoolEntities.kt | entities/VoicePoolMember.ets | voice_pool_members | Room schema 逐字 | 新建 |
| 63 | readRecord | data/entities/readRecord/ReadRecord.kt | entities/ReadRecord.ets | readRecord | Room schema 逐字 | 新建 |
| 64 | readRecordDetail | data/entities/readRecord/ReadRecordDetail.kt | entities/ReadRecordDetail.ets | readRecordDetail | Room schema 逐字 | 新建 |
| 65 | readRecordSession | data/entities/readRecord/ReadRecordSession.kt | entities/ReadRecordSession.ets | readRecordSession | Room schema 逐字 | 新建 |

视图：上游 `book_sources_part`（BookSourcePart）已按 1.0 book_sources 的 snake_case 列名改写并起 camelCase 别名，
定义在 AppDatabaseSchema.ets 的 VIEWS。BookSourcePart 只有视图没有表，本批未生成实体文件。

## 3. DAO 状态

### 3.1 已生成接口（24 个，方法注释保留上游 @Query 原文）

| DAO | 上游方法数 | 接口 | 实现 |
|---|---|---|---|
| AiArtifactDao | 6 | dao/AiArtifactDao.ets | 缺 |
| AiMemoryDao | 7 | dao/AiMemoryDao.ets | 缺 |
| AiPromptPresetDao | 10 | dao/AiPromptPresetDao.ets | 缺 |
| BookCastMemoryDao | 2 | dao/BookCastMemoryDao.ets | 缺 |
| BookContentProcessDao | 8 | dao/BookContentProcessDao.ets | 缺 |
| BookKnowledgeDao | 18 | dao/BookKnowledgeDao.ets | 缺 |
| BookMarkingDao | 9 | dao/BookMarkingDao.ets | data/BookMarkingDaoImpl.ets |
| CacheDao | 6 | dao/CacheDao.ets | 缺 |
| CastCharacterDao | 10 | dao/CastCharacterDao.ets | 缺 |
| CloudTtsEngineDao | 5 | dao/CloudTtsEngineDao.ets | 缺 |
| CookieDao | 6 | dao/CookieDao.ets | data/CookieDaoImpl.ets |
| ExactChapterPageCountDao | 3 | dao/ExactChapterPageCountDao.ets | 缺 |
| HomepageCustomSetDao | 9 | dao/HomepageCustomSetDao.ets | 缺 |
| KeyboardAssistsDao | 5 | dao/KeyboardAssistsDao.ets | 缺 |
| ReadAloudAudioDownloadDao | 6 | dao/ReadAloudAudioDownloadDao.ets | 缺 |
| ReadAloudVoiceDao | 16 | dao/ReadAloudVoiceDao.ets | 缺 |
| RegexCastRuleDao | 16 | dao/RegexCastRuleDao.ets | 缺 |
| RssReadRecordDao | 3 | dao/RssReadRecordDao.ets | 缺 |
| RssSourceDao | 22 | dao/RssSourceDao.ets | 缺 |
| RuleSubDao | 5 | dao/RuleSubDao.ets | 缺 |
| SearchContentHistoryDao | 7 | dao/SearchContentHistoryDao.ets | 缺 |
| SearchKeywordDao | 8 | dao/SearchKeywordDao.ets | 缺 |
| ServerDao | 7 | dao/ServerDao.ets | 缺 |
| VoiceEffectDao | 7 | dao/VoiceEffectDao.ets | 缺 |

### 3.2 未生成（24 个）：缺口原因与建议

| DAO | 阻塞原因 | 处理建议 |
|---|---|---|
| AiChatDao | getBranchCounts: 返回 List<BranchCount> 无对应实体 | 先补投影类型（BranchCount/CastLastSeen 等） |
| AiProfileDao | upsertProfile: @Transaction | 用 beginTransaction 手工包 |
| BgmPoolDao | removeMembers: 集合参数 List<String> 需动态 IN，手工实现; setMembers: @Transaction | 用 beginTransaction 手工包 |
| BgmSceneDao | renameTrackInPools: 集合参数 List<String> 需动态 IN，手工实现 | 生成动态 IN 占位符后人工校 |
| BookChapterDao | search: SQL 引用 1.0 历史表; search: SQL 引用 1.0 历史表 | 先建上游列名→1.0 列名映射表，再机械改写 SQL |
| BookDao | setReadRecordDisabled: SQL 引用 1.0 历史表; flowRoot: SQL 引用 1.0 历史表 | 先建上游列名→1.0 列名映射表，再机械改写 SQL |
| BookGroupDao | getByID: SQL 引用 1.0 历史表; getByName: SQL 引用 1.0 历史表 | 先建上游列名→1.0 列名映射表，再机械改写 SQL |
| BookSourceDao | flowAll: 返回 Flow<List<BookSourcePart>> 无对应实体; flowSearch: 返回 Flow<List<BookSourcePart>> 无对应实体 | 先补投影类型（BranchCount/CastLastSeen 等） |
| BookmarkDao | flowAll: SQL 引用 1.0 历史表; flowByBook: SQL 引用 1.0 历史表 | 先建上游列名→1.0 列名映射表，再机械改写 SQL |
| ChapterRoleAssignmentDao | getLastSeenBefore: 返回 List<CastLastSeen> 无对应实体; countByCharacter: 返回 List<CharacterAssignmentCount> 无对应实体 | 先补投影类型（BranchCount/CastLastSeen 等） |
| ChapterSpeechDao | replaceSegments: @Transaction; saveAnalysis: @Transaction | 用 beginTransaction 手工包 |
| DictRuleDao | getByNames: 集合参数 Set<String> 需动态 IN，手工实现; updateEnabled: 集合参数 Set<String> 需动态 IN，手工实现 | 生成动态 IN 占位符后人工校 |
| HighlightRuleDao | replaceAll: @Transaction; replaceGlobal: @Transaction | 用 beginTransaction 手工包 |
| HighlightTagRuleDao | getByIds: 集合参数 Set<Long> 需动态 IN，手工实现 | 生成动态 IN 占位符后人工校 |
| HomepageModuleDao | deleteStale: 集合参数 List<String> 需动态 IN，手工实现 | 生成动态 IN 占位符后人工校 |
| HttpTTSDao | getAllSources: @Transaction; flowAll: @Transaction | 用 beginTransaction 手工包 |
| ReadRecordDao | observeRecentHomeBooks: 返回 Flow<List<HomeRecentBookRow>> 无对应实体 | 先补投影类型（BranchCount/CastLastSeen 等） |
| ReplaceRuleDao | flowAll: SQL 引用 1.0 历史表; flowAllAsc: SQL 引用 1.0 历史表 | 先建上游列名→1.0 列名映射表，再机械改写 SQL |
| RssArticleDao | insert: 实体 RssArticle 字段与 Room 列名不一致; append: 实体 RssArticle 字段与 Room 列名不一致 | 补生成器分支 |
| RssStarDao | insert: 实体 RssStar 字段与 Room 列名不一致; update: 实体 RssStar 字段与 Room 列名不一致 | 补生成器分支 |
| SearchBookDao | changeSourceByGroup: SQL 引用 1.0 历史表; changeSourceSearch: SQL 引用 1.0 历史表 | 先建上游列名→1.0 列名映射表，再机械改写 SQL |
| TagGroupRuleDao | getByIds: 集合参数 Set<Long> 需动态 IN，手工实现 | 生成动态 IN 占位符后人工校 |
| TxtTocRuleDao | getByIds: 集合参数 Set<Long> 需动态 IN，手工实现 | 生成动态 IN 占位符后人工校 |
| VoicePoolDao | removeMembers: 集合参数 List<String> 需动态 IN，手工实现; setMembers: @Transaction | 用 beginTransaction 手工包 |

### 3.3 已存在（上一批已移植，本批未动）

dao/BookChapterDao.ets、BookGroupDao.ets、BookmarkDao.ets、BookMarkingDao.ets、ReplaceRuleDao.ets、SearchContentHistoryDao.ets、TxtTocRuleDao.ets、AppConfigStoreDao.ets（本端独有）。

## 4. 升级路径（本端不用 Room 迁移链）

上游用 AutoMigration(from,to) 共 90+ 条；本端改成「schema 单一真源 + 启动比对」：

1. AppDatabaseSchema.TABLES 每张非 legacy 表带完整 createSql（Room 原文）；
2. AppDatabase.init 先 CREATE TABLE IF NOT EXISTS + 建索引 + 建视图；
3. 再对每张非 legacy 表跑 PRAGMA table_info，比对 createSql 声明的列，缺列自动 ALTER TABLE ADD COLUMN；
4. 7 张 1.0 历史表不参与比对（列名与上游不同，补列会造出第二套列名），由 LEGACY_MIGRATIONS 显式清单维护；
5. 最后写 store.version = SCHEMA_VERSION(133)，与上游 AppDatabase.version 同号。

后续跟随上游加列的常规动作 = 改 AppDatabaseSchema.ets 的 createSql，老库启动自愈，不用再写迁移脚本。

## 5. 遗留问题（按影响排序）

1. **实体方法体未搬**：本批实体只含字段与默认值（字段序列已逐表校验），上游 Book(515行)/BookSource(334)/BaseSource(352) 的方法体（规则解析、copy、getVariable）仍缺；已有手写实体（Book/BookChapter/BookSource/BookGroup/Bookmark/ReplaceRule/TxtTocRule/SearchContentHistory/BookMarking）保留原样未动。
2. **DAO 实现缺 23 个**：本批交付接口 24 个 + 实现 1 个（CookieDaoImpl，W5 依赖），其余实现的四类机械缺口见 3.2。
3. **双表并存**：上游 book_marks（12 列 camelCase）已建；本端历史 book_markings（10 列）仍被 BookMarkingDaoImpl 使用，未做数据搬迁——需要有意的迁移决定，不能悄悄二选一。
4. **列名风格分裂**：65 张新表严格照抄上游 camelCase，7 张历史表是 snake_case，分界线在 AppDatabaseSchema.ets 以 legacy 标记固化。
5. **编译未验证**：本批不跑构建（Lead 统一构建），ArkTS 严格模式细节（relationalStore.ValueType 数组、ResultSet 下标重载、readonly 字段）需首次构建时确认。

## 6. howto：产物怎么复现

中间脚本在 gitignore 的 .agents/tmp-w4/：

- parse2.mjs：解析上游 entities → registry.json（类名/表名/字段），并用 Room schema 交叉校验列集合与顺序；
- gen2.mjs：按 Kotlin 主构造顺序生成 entities/*.ets（类型映射 + 默认值/枚举/常量解析）；
- dump-schema.mjs + fmt2.mjs：从 133.json 取 createSql/index/view，从旧 AppDatabase.ets 取 legacy DDL，合成 AppDatabaseSchema.ets；
- gen-iface2.mjs：解析上游 @Dao → dao/*.ets，支持判定写在 classify 内，不满足就进 blocked 清单，不产出半成品；
- check.mjs：逐实体比对字段序列与 Room 列序列（58 个新生成实体全部一致）。


---

## 7. 第二轮更新（book_marks 迁移 + DAO 实现）

| 项 | 状态 | 文件 |
|---|---|---|
| book_marks 一次性迁移 | 完成（幂等） | data/BookMarkingMigration.ets，AppDatabase.init 内调用 |
| BookMarking 实体 | 改上游 12 字段 | entities/BookMarking.ets |
| BookMarkingDao | 上游 10 方法契约 + 实现 | dao/BookMarkingDao.ets、BookMarkingDaoImpl.ets |
| ConfigPrefStore（W6 端口） | 完成 | AppConfigStoreDaoImpl.ets（loadAll / persist） |
| DAO 覆盖 | 48 个上游 DAO：30 接口+实现 / 1 仅接口 / 17 无 | 见下 |

仍缺的 18 个及归因：

- @Transaction 组合（6）：AiProfileDao、BgmPoolDao、ChapterSpeechDao、HighlightRuleDao、HttpTTSDao、VoicePoolDao
- 投影类型未定义（3）：AiChatDao、ChapterRoleAssignmentDao、ReadRecordDao
- 集合参数动态 IN（4）：DictRuleDao、HighlightTagRuleDao、TagGroupRuleDao、HomepageModuleDao
- 引用 1.0 历史表（3）：BookDao、BookSourceDao、SearchBookDao
- 实体字段声明在基类（1）：RssStarDao
- 接口形态过时（1）：SearchContentHistoryDao（同步 void，需整批重写）

Kotlin 重载改名（ArkTS 不支持重载）：CacheDao.getValue、RssSourceDao.flowEnabledSearch / deleteByUrl、ServerDao.deleteById。


---

## 8. 第三轮更新（划线与备份双向兼容）

| 项 | 状态 |
|---|---|
| data/BookMarkingCodec.ets（唯一格式映射器） | 新增，143 行 |
| 迁移复用同一映射器 | BookMarkingMigration 改为走 Codec.fromLegacy，删掉自带的 anchor 构造 |
| 备份写出 | Backup 写上游 HEAD 12 列（Codec.toJson） |
| 备份读入 | Restore 两套格式都认（Codec.fromJson 判定 anchorJson 键），bookUrl 反查逻辑保留 |
| 1.0 字段兼容投影 | entities/BookMarking.ets 末尾 4 组 get/set（time/bookText/chapterPos/content） |
| Kotlin 重载改名对照 | 写在 CacheDaoImpl / ServerDaoImpl / RssSourceDaoImpl 文件头 |

消费者改动：Backup.ets、Restore.ets、view/ReaderView.ets（2 处 DAO 调用）。
MarkingSheet.ets / di/AppModule.ets / service/backup/BackupSupport.ets 无需改动——它们的字段访问由实体兼容投影覆盖，
AppModule 只是 new BookMarkingDaoImpl(store)（构造签名未变）。

下一块按 Lead 定的顺序：D（上游列名→1.0 列名映射表 + BookDao/BookSourceDao/SearchBookDao + SearchContentRepository）→ A → C → B → E → F。

