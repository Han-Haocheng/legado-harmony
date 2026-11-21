/**
 * 数据库 schema 单一真源：表清单 + 建表语句 + 索引 + 视图，对齐上游
 * app/src/main/java/io/legado/app/data/AppDatabase.kt（version = 133）及其
 * app/schemas/io.legado.app.data.AppDatabase/133.json。
 *
 * 两类来源，别混：
 *  1. 上游 65 张表：createSql 逐字取自 Room 导出的 schema JSON（含反引号标识符），列名保持上游
 *     camelCase，不做 snake_case 转换——这样上游 DAO 里的 SQL 可以整段照抄，改名才会引入偏差。
 *  2. 7 张 1.0 历史表（books / chapters / book_groups / book_sources / bookmarks /
 *     replace_rules / txt_toc_rules）与本端独有的 book_markings：列名与上游不同（历史改名：
 *     group→group_id、order→order_num、end→chapter_end、txtTocRules 表名→txt_toc_rules 等），
 *     建表语句原样保留并标 legacy = true；这些表不参与「按列补齐」，由 AppDatabase.ets 中的
 *     显式 ALTER 清单维护，避免同一张表出现两套列名。
 *
 * 迁移路径：AppDatabase.init 对非 legacy 表做「建表 → PRAGMA table_info 比对 → 缺列 ALTER」，
 * 后续上游加列时只要更新本文件的 createSql，老库启动时就会自动补列（幂等）。
 */

export interface TableSchema {
  /** 本端实际表名 */
  readonly name: string;
  /** 上游 Room 表名（legacy 表为空串） */
  readonly roomName: string;
  /** 建表语句（Room 的 ${TABLE_NAME} 已替换为本端表名） */
  readonly createSql: string;
  /** 索引建表语句 */
  readonly indices: string[];
  /** 1.0 历史表：列名与上游不同，不走按列补齐 */
  readonly legacy: boolean;
}

/** 对齐上游 Room 的 AppDatabase.version（上游当前 133，本端表结构同版） */
export const SCHEMA_VERSION: number = 133;

/** 全部表：上游 entities 声明顺序 + 末尾本端历史表 */
export const TABLES: TableSchema[] = [
  {
    name: "books",
    roomName: "books",
    createSql: `CREATE TABLE IF NOT EXISTS books(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  book_url TEXT NOT NULL DEFAULT '' UNIQUE,
  toc_url TEXT NOT NULL DEFAULT '',
  origin TEXT NOT NULL DEFAULT 'loc_book',
  origin_name TEXT NOT NULL DEFAULT '',
  name TEXT NOT NULL DEFAULT '',
  author TEXT NOT NULL DEFAULT '',
  kind TEXT,
  custom_tag TEXT,
  cover_url TEXT,
  custom_cover_url TEXT,
  intro TEXT,
  custom_intro TEXT,
  remark TEXT,
  charset TEXT,
  type INTEGER NOT NULL DEFAULT 0,
  group_id INTEGER NOT NULL DEFAULT 0,
  is_private INTEGER NOT NULL DEFAULT 0,
  latest_chapter_title TEXT,
  latest_chapter_time INTEGER NOT NULL DEFAULT 0,
  last_check_time INTEGER NOT NULL DEFAULT 0,
  last_check_count INTEGER NOT NULL DEFAULT 0,
  total_chapter_num INTEGER NOT NULL DEFAULT 0,
  dur_chapter_title TEXT,
  dur_chapter_index INTEGER NOT NULL DEFAULT 0,
  dur_chapter_pos REAL NOT NULL DEFAULT 0,
  dur_chapter_time INTEGER NOT NULL DEFAULT 0,
  word_count TEXT,
  can_update INTEGER NOT NULL DEFAULT 1,
  disable_read_record INTEGER NOT NULL DEFAULT 0,
  order_num INTEGER NOT NULL DEFAULT 0,
  origin_order INTEGER NOT NULL DEFAULT 0,
  variable TEXT,
  read_config TEXT,
  sync_time INTEGER NOT NULL DEFAULT 0,
  list_intro TEXT,
  add_time INTEGER,
  read_time INTEGER DEFAULT 0,
  origin_type INTEGER,
  cover_path TEXT)`,
    indices: [],
    legacy: true
  },
  {
    name: "book_groups",
    roomName: "book_groups",
    createSql: `CREATE TABLE IF NOT EXISTS book_groups(
  group_id INTEGER PRIMARY KEY AUTOINCREMENT,
  group_name TEXT,
  cover TEXT,
  sort_order INTEGER,
  enable_refresh INTEGER,
  show INTEGER,
  book_sort INTEGER,
  is_private INTEGER)`,
    indices: [],
    legacy: true
  },
  {
    name: "book_sources",
    roomName: "book_sources",
    createSql: `CREATE TABLE IF NOT EXISTS book_sources(
  book_source_url TEXT PRIMARY KEY,
  book_source_name TEXT NOT NULL DEFAULT '',
  book_source_group TEXT,
  book_source_type INTEGER NOT NULL DEFAULT 0,
  book_url_pattern TEXT,
  custom_order INTEGER NOT NULL DEFAULT 0,
  enabled INTEGER NOT NULL DEFAULT 1,
  enabled_explore INTEGER NOT NULL DEFAULT 1,
  js_lib TEXT,
  enabled_cookie_jar INTEGER DEFAULT 1,
  concurrent_rate TEXT,
  header TEXT,
  login_url TEXT,
  login_ui TEXT,
  login_check_js TEXT,
  cover_decode_js TEXT,
  book_source_comment TEXT,
  variable_comment TEXT,
  last_update_time INTEGER NOT NULL DEFAULT 0,
  respond_time INTEGER NOT NULL DEFAULT 180000,
  weight INTEGER NOT NULL DEFAULT 0,
  explore_url TEXT,
  explore_screen TEXT,
  rule_explore TEXT,
  search_url TEXT,
  rule_search TEXT,
  rule_book_info TEXT,
  rule_toc TEXT,
  rule_content TEXT,
  rule_review TEXT,
  event_listener INTEGER NOT NULL DEFAULT 0,
  custom_button INTEGER NOT NULL DEFAULT 0,
  homepage_modules TEXT)`,
    indices: [],
    legacy: true
  },
  {
    name: "chapters",
    roomName: "chapters",
    createSql: `CREATE TABLE IF NOT EXISTS chapters(
  book_url TEXT,
  chapter_index INTEGER,
  title TEXT,
  url TEXT,
  end_pos INTEGER,
  is_volume INTEGER NOT NULL DEFAULT 0,
  toc_level INTEGER NOT NULL DEFAULT 0,
  base_url TEXT NOT NULL DEFAULT '',
  is_vip INTEGER NOT NULL DEFAULT 0,
  is_pay INTEGER NOT NULL DEFAULT 0,
  resource_url TEXT,
  tag TEXT,
  word_count TEXT,
  chapter_start INTEGER,
  chapter_end INTEGER,
  start_fragment_id TEXT,
  end_fragment_id TEXT,
  variable TEXT,
  review_img TEXT,
  PRIMARY KEY(book_url, chapter_index))`,
    indices: [],
    legacy: true
  },
  {
    name: "replace_rules",
    roomName: "replace_rules",
    createSql: `CREATE TABLE IF NOT EXISTS replace_rules(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT,
  rule_group TEXT,
  pattern TEXT,
  replacement TEXT,
  scope TEXT,
  scope_title INTEGER,
  scope_content INTEGER,
  exclude_scope TEXT,
  is_enabled INTEGER,
  is_regex INTEGER,
  timeout_millisecond INTEGER,
  sort_order INTEGER)`,
    indices: [],
    legacy: true
  },
  {
    name: "searchBooks",
    roomName: "searchBooks",
    createSql: `CREATE TABLE IF NOT EXISTS \`searchBooks\` (\`bookUrl\` TEXT NOT NULL, \`origin\` TEXT NOT NULL, \`originName\` TEXT NOT NULL, \`type\` INTEGER NOT NULL, \`name\` TEXT NOT NULL, \`author\` TEXT NOT NULL, \`kind\` TEXT, \`coverUrl\` TEXT, \`intro\` TEXT, \`wordCount\` TEXT, \`latestChapterTitle\` TEXT, \`tocUrl\` TEXT NOT NULL, \`time\` INTEGER NOT NULL, \`variable\` TEXT, \`originOrder\` INTEGER NOT NULL, \`chapterWordCountText\` TEXT, \`chapterWordCount\` INTEGER NOT NULL DEFAULT -1, \`respondTime\` INTEGER NOT NULL DEFAULT -1, PRIMARY KEY(\`bookUrl\`), FOREIGN KEY(\`origin\`) REFERENCES \`book_sources\`(\`bookSourceUrl\`) ON UPDATE NO ACTION ON DELETE CASCADE )`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_searchBooks_bookUrl\` ON \`searchBooks\` (\`bookUrl\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_searchBooks_origin\` ON \`searchBooks\` (\`origin\`)`,
    ],
    legacy: false
  },
  {
    name: "search_keywords",
    roomName: "search_keywords",
    createSql: `CREATE TABLE IF NOT EXISTS \`search_keywords\` (\`word\` TEXT NOT NULL, \`usage\` INTEGER NOT NULL, \`lastUseTime\` INTEGER NOT NULL, PRIMARY KEY(\`word\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_search_keywords_word\` ON \`search_keywords\` (\`word\`)`,
    ],
    legacy: false
  },
  {
    name: "cookies",
    roomName: "cookies",
    createSql: `CREATE TABLE IF NOT EXISTS \`cookies\` (\`url\` TEXT NOT NULL, \`cookie\` TEXT NOT NULL, PRIMARY KEY(\`url\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_cookies_url\` ON \`cookies\` (\`url\`)`,
    ],
    legacy: false
  },
  {
    name: "rssSources",
    roomName: "rssSources",
    createSql: `CREATE TABLE IF NOT EXISTS \`rssSources\` (\`sourceUrl\` TEXT NOT NULL, \`sourceName\` TEXT NOT NULL, \`sourceIcon\` TEXT NOT NULL, \`sourceGroup\` TEXT, \`sourceComment\` TEXT, \`enabled\` INTEGER NOT NULL, \`variableComment\` TEXT, \`jsLib\` TEXT, \`enabledCookieJar\` INTEGER DEFAULT 0, \`concurrentRate\` TEXT, \`header\` TEXT, \`loginUrl\` TEXT, \`loginUi\` TEXT, \`loginCheckJs\` TEXT, \`coverDecodeJs\` TEXT, \`sortUrl\` TEXT, \`singleUrl\` INTEGER NOT NULL, \`articleStyle\` INTEGER NOT NULL DEFAULT 0, \`ruleArticles\` TEXT, \`ruleNextPage\` TEXT, \`ruleTitle\` TEXT, \`rulePubDate\` TEXT, \`ruleDescription\` TEXT, \`ruleImage\` TEXT, \`ruleLink\` TEXT, \`ruleContent\` TEXT, \`contentWhitelist\` TEXT, \`contentBlacklist\` TEXT, \`shouldOverrideUrlLoading\` TEXT, \`style\` TEXT, \`enableJs\` INTEGER NOT NULL DEFAULT 1, \`loadWithBaseUrl\` INTEGER NOT NULL DEFAULT 1, \`injectJs\` TEXT, \`preloadJs\` TEXT, \`startHtml\` TEXT, \`startStyle\` TEXT, \`startJs\` TEXT, \`showWebLog\` INTEGER NOT NULL DEFAULT 0, \`lastUpdateTime\` INTEGER NOT NULL DEFAULT 0, \`customOrder\` INTEGER NOT NULL DEFAULT 0, \`type\` INTEGER NOT NULL DEFAULT 0, \`preload\` INTEGER NOT NULL DEFAULT 0, \`cacheFirst\` INTEGER NOT NULL DEFAULT 0, \`searchUrl\` TEXT, \`redirectPolicy\` TEXT NOT NULL DEFAULT 'ASK_CROSS_ORIGIN', PRIMARY KEY(\`sourceUrl\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_rssSources_sourceUrl\` ON \`rssSources\` (\`sourceUrl\`)`,
    ],
    legacy: false
  },
  {
    name: "bookmarks",
    roomName: "bookmarks",
    createSql: `CREATE TABLE IF NOT EXISTS bookmarks(
  time INTEGER PRIMARY KEY,
  book_name TEXT,
  book_author TEXT,
  book_url TEXT,
  chapter_index INTEGER,
  chapter_pos INTEGER,
  chapter_name TEXT,
  book_text TEXT,
  content TEXT)`,
    indices: [],
    legacy: true
  },
  {
    name: "rssArticles",
    roomName: "rssArticles",
    createSql: `CREATE TABLE IF NOT EXISTS \`rssArticles\` (\`origin\` TEXT NOT NULL, \`sort\` TEXT NOT NULL, \`title\` TEXT NOT NULL, \`order\` INTEGER NOT NULL, \`link\` TEXT NOT NULL, \`pubDate\` TEXT, \`description\` TEXT, \`content\` TEXT, \`image\` TEXT, \`group\` TEXT NOT NULL DEFAULT '默认分组', \`read\` INTEGER NOT NULL, \`variable\` TEXT, \`type\` INTEGER NOT NULL DEFAULT 0, \`durPos\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`origin\`, \`link\`, \`sort\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "rssReadRecords",
    roomName: "rssReadRecords",
    createSql: `CREATE TABLE IF NOT EXISTS \`rssReadRecords\` (\`record\` TEXT NOT NULL, \`title\` TEXT, \`readTime\` INTEGER, \`read\` INTEGER NOT NULL, \`origin\` TEXT NOT NULL DEFAULT '', \`sort\` TEXT NOT NULL DEFAULT '', \`image\` TEXT, \`type\` INTEGER NOT NULL DEFAULT 0, \`durPos\` INTEGER NOT NULL DEFAULT 0, \`pubDate\` TEXT, PRIMARY KEY(\`record\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_rssReadRecords_origin\` ON \`rssReadRecords\` (\`origin\`)`,
    ],
    legacy: false
  },
  {
    name: "readRecordDetail",
    roomName: "readRecordDetail",
    createSql: `CREATE TABLE IF NOT EXISTS \`readRecordDetail\` (\`deviceId\` TEXT NOT NULL, \`bookName\` TEXT NOT NULL, \`bookAuthor\` TEXT NOT NULL DEFAULT '', \`date\` TEXT NOT NULL, \`readTime\` INTEGER NOT NULL DEFAULT 0, \`readWords\` INTEGER NOT NULL DEFAULT 0, \`firstReadTime\` INTEGER NOT NULL DEFAULT 0, \`lastReadTime\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`deviceId\`, \`bookName\`, \`bookAuthor\`, \`date\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "readRecordSession",
    roomName: "readRecordSession",
    createSql: `CREATE TABLE IF NOT EXISTS \`readRecordSession\` (\`id\` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, \`deviceId\` TEXT NOT NULL, \`bookName\` TEXT NOT NULL, \`bookAuthor\` TEXT NOT NULL DEFAULT '', \`bookUrl\` TEXT NOT NULL DEFAULT '', \`startTime\` INTEGER NOT NULL, \`endTime\` INTEGER NOT NULL, \`words\` INTEGER NOT NULL)`,
    indices: [],
    legacy: false
  },
  {
    name: "rssStars",
    roomName: "rssStars",
    createSql: `CREATE TABLE IF NOT EXISTS \`rssStars\` (\`origin\` TEXT NOT NULL, \`sort\` TEXT NOT NULL, \`title\` TEXT NOT NULL, \`starTime\` INTEGER NOT NULL, \`link\` TEXT NOT NULL, \`pubDate\` TEXT, \`description\` TEXT, \`content\` TEXT, \`image\` TEXT, \`group\` TEXT NOT NULL DEFAULT '默认分组', \`variable\` TEXT, \`type\` INTEGER NOT NULL DEFAULT 0, \`durPos\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`origin\`, \`link\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "txt_toc_rules",
    roomName: "txtTocRules",
    createSql: `CREATE TABLE IF NOT EXISTS txt_toc_rules(
  id INTEGER PRIMARY KEY,
  name TEXT,
  chapter_rule TEXT,
  volume_rule TEXT,
  example TEXT,
  serial_number INTEGER,
  enable INTEGER)`,
    indices: [],
    legacy: true
  },
  {
    name: "readRecord",
    roomName: "readRecord",
    createSql: `CREATE TABLE IF NOT EXISTS \`readRecord\` (\`deviceId\` TEXT NOT NULL, \`bookName\` TEXT NOT NULL, \`bookAuthor\` TEXT NOT NULL DEFAULT '', \`readTime\` INTEGER NOT NULL DEFAULT 0, \`lastRead\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`deviceId\`, \`bookName\`, \`bookAuthor\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "httpTTS",
    roomName: "httpTTS",
    createSql: `CREATE TABLE IF NOT EXISTS \`httpTTS\` (\`id\` INTEGER NOT NULL, \`name\` TEXT NOT NULL, \`url\` TEXT NOT NULL, \`contentType\` TEXT, \`concurrentRate\` TEXT DEFAULT '0', \`loginUrl\` TEXT, \`loginUi\` TEXT, \`header\` TEXT, \`jsLib\` TEXT, \`enabledCookieJar\` INTEGER DEFAULT 0, \`loginCheckJs\` TEXT, \`speed\` INTEGER, \`synthesisThreadCount\` INTEGER NOT NULL DEFAULT 1, \`lastUpdateTime\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "caches",
    roomName: "caches",
    createSql: `CREATE TABLE IF NOT EXISTS \`caches\` (\`key\` TEXT NOT NULL, \`value\` TEXT, \`deadline\` INTEGER NOT NULL, PRIMARY KEY(\`key\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_caches_key\` ON \`caches\` (\`key\`)`,
    ],
    legacy: false
  },
  {
    name: "ruleSubs",
    roomName: "ruleSubs",
    createSql: `CREATE TABLE IF NOT EXISTS \`ruleSubs\` (\`id\` INTEGER NOT NULL, \`name\` TEXT NOT NULL, \`url\` TEXT NOT NULL, \`type\` INTEGER NOT NULL, \`customOrder\` INTEGER NOT NULL, \`autoUpdate\` INTEGER NOT NULL, \`update\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "dictRules",
    roomName: "dictRules",
    createSql: `CREATE TABLE IF NOT EXISTS \`dictRules\` (\`name\` TEXT NOT NULL, \`urlRule\` TEXT NOT NULL, \`showRule\` TEXT NOT NULL, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`sortNumber\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`name\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "keyboardAssists",
    roomName: "keyboardAssists",
    createSql: `CREATE TABLE IF NOT EXISTS \`keyboardAssists\` (\`type\` INTEGER NOT NULL DEFAULT 0, \`key\` TEXT NOT NULL DEFAULT '', \`value\` TEXT NOT NULL DEFAULT '', \`serialNo\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`type\`, \`key\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "servers",
    roomName: "servers",
    createSql: `CREATE TABLE IF NOT EXISTS \`servers\` (\`id\` INTEGER NOT NULL, \`name\` TEXT NOT NULL, \`type\` TEXT NOT NULL, \`config\` TEXT, \`sortNumber\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "search_content_history",
    roomName: "search_content_history",
    createSql: `CREATE TABLE IF NOT EXISTS \`search_content_history\` (\`id\` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, \`bookName\` TEXT DEFAULT '', \`bookAuthor\` TEXT DEFAULT '', \`query\` TEXT NOT NULL, \`time\` INTEGER NOT NULL)`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_search_content_history_bookName_bookAuthor_query\` ON \`search_content_history\` (\`bookName\`, \`bookAuthor\`, \`query\`)`,
    ],
    legacy: false
  },
  {
    name: "homepage_modules",
    roomName: "homepage_modules",
    createSql: `CREATE TABLE IF NOT EXISTS \`homepage_modules\` (\`id\` TEXT NOT NULL, \`sourceUrl\` TEXT NOT NULL, \`moduleKey\` TEXT NOT NULL, \`type\` TEXT NOT NULL, \`title\` TEXT NOT NULL, \`args\` TEXT, \`layoutConfig\` TEXT, \`url\` TEXT, \`isEnabled\` INTEGER NOT NULL, \`sortOrder\` INTEGER NOT NULL, \`customSetId\` TEXT, \`isUserCreated\` INTEGER NOT NULL, \`customTitle\` TEXT, \`customSetTitle\` TEXT, \`sourceJsonHash\` TEXT, \`syncedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "homepage_custom_sets",
    roomName: "homepage_custom_sets",
    createSql: `CREATE TABLE IF NOT EXISTS \`homepage_custom_sets\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`sortOrder\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "highlightRules",
    roomName: "highlightRules",
    createSql: `CREATE TABLE IF NOT EXISTS \`highlightRules\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`pattern\` TEXT NOT NULL, \`sampleText\` TEXT NOT NULL, \`targetScope\` INTEGER NOT NULL, \`enabled\` INTEGER NOT NULL, \`position\` INTEGER NOT NULL, \`textColor\` INTEGER, \`bgColor\` INTEGER, \`underlineMode\` INTEGER NOT NULL, \`underlineColor\` INTEGER, \`underlineWidth\` REAL NOT NULL, \`underlineOffset\` REAL NOT NULL, \`underlineSvgPath\` TEXT, \`bgImage\` TEXT, \`bgImageFit\` INTEGER NOT NULL, \`bgImageScale\` REAL NOT NULL, \`configName\` TEXT, \`fontPath\` TEXT, \`fontWeight\` INTEGER NOT NULL, \`isItalic\` INTEGER NOT NULL, \`fontSizeOffset\` INTEGER NOT NULL, \`npLeft\` REAL NOT NULL, \`npRight\` REAL NOT NULL, \`npTop\` REAL NOT NULL, \`npBottom\` REAL NOT NULL, \`manualNineSlice\` INTEGER NOT NULL DEFAULT 1, \`letterSpacingBefore\` REAL NOT NULL DEFAULT 0, \`letterSpacingAfter\` REAL NOT NULL DEFAULT 0, \`lineSpacingTop\` REAL NOT NULL DEFAULT 0, \`lineSpacingBottom\` REAL NOT NULL DEFAULT 0, \`bgLengthOffsetLeft\` REAL NOT NULL DEFAULT 0, \`bgLengthOffsetRight\` REAL NOT NULL DEFAULT 0, \`borderColor\` INTEGER, \`borderWidth\` REAL NOT NULL DEFAULT 1, \`borderRadius\` REAL NOT NULL DEFAULT 4, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "ai_provider_profiles",
    roomName: "ai_provider_profiles",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_provider_profiles\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`protocol\` TEXT NOT NULL, \`baseUrl\` TEXT NOT NULL, \`modelsUrl\` TEXT, \`apiKey\` TEXT NOT NULL, \`authType\` TEXT NOT NULL, \`secretRef\` TEXT, \`headersJson\` TEXT, \`chatPath\` TEXT, \`responsesPath\` TEXT, \`messagesPath\` TEXT, \`modelsPath\` TEXT, \`customHeadersJson\` TEXT, \`enabled\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "ai_model_profiles",
    roomName: "ai_model_profiles",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_model_profiles\` (\`id\` TEXT NOT NULL, \`providerId\` TEXT NOT NULL, \`displayName\` TEXT NOT NULL, \`modelId\` TEXT NOT NULL, \`contextWindow\` INTEGER NOT NULL, \`maxOutputTokens\` INTEGER NOT NULL, \`capabilities\` TEXT NOT NULL, \`defaultParamsJson\` TEXT, \`enabled\` INTEGER NOT NULL, \`sortNumber\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_ai_model_profiles_providerId\` ON \`ai_model_profiles\` (\`providerId\`)`,
    ],
    legacy: false
  },
  {
    name: "ai_task_presets",
    roomName: "ai_task_presets",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_task_presets\` (\`id\` TEXT NOT NULL, \`taskType\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`modelProfileId\` TEXT NOT NULL, \`promptTemplate\` TEXT NOT NULL, \`paramsJson\` TEXT, \`chunkPolicyJson\` TEXT, \`enabled\` INTEGER NOT NULL, \`isDefault\` INTEGER NOT NULL, \`sortNumber\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_ai_task_presets_taskType\` ON \`ai_task_presets\` (\`taskType\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_ai_task_presets_modelProfileId\` ON \`ai_task_presets\` (\`modelProfileId\`)`,
    ],
    legacy: false
  },
  {
    name: "ai_artifacts",
    roomName: "ai_artifacts",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_artifacts\` (\`id\` TEXT NOT NULL, \`taskType\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER, \`contentHash\` TEXT NOT NULL, \`promptHash\` TEXT NOT NULL, \`modelProfileId\` TEXT NOT NULL, \`status\` INTEGER NOT NULL, \`output\` TEXT, \`errorMessage\` TEXT, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_ai_artifacts_bookUrl_chapterIndex_taskType\` ON \`ai_artifacts\` (\`bookUrl\`, \`chapterIndex\`, \`taskType\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_ai_artifacts_contentHash_promptHash_modelProfileId\` ON \`ai_artifacts\` (\`contentHash\`, \`promptHash\`, \`modelProfileId\`)`,
    ],
    legacy: false
  },
  {
    name: "ai_chat_conversations",
    roomName: "ai_chat_conversations",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_chat_conversations\` (\`id\` TEXT NOT NULL, \`title\` TEXT NOT NULL, \`reasoningLevel\` TEXT NOT NULL, \`modelProfileId\` TEXT, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "ai_chat_messages",
    roomName: "ai_chat_messages",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_chat_messages\` (\`id\` TEXT NOT NULL, \`conversationId\` TEXT NOT NULL, \`role\` TEXT NOT NULL, \`partsJson\` TEXT NOT NULL, \`createdAt\` INTEGER NOT NULL, \`branchIndex\` INTEGER NOT NULL, \`isSelected\` INTEGER NOT NULL, \`parentMessageId\` TEXT, \`thinkingDuration\` INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_ai_chat_messages_conversationId_createdAt\` ON \`ai_chat_messages\` (\`conversationId\`, \`createdAt\`)`,
    ],
    legacy: false
  },
  {
    name: "ai_memory",
    roomName: "ai_memory",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_memory\` (\`conversationId\` TEXT NOT NULL, \`key\` TEXT NOT NULL, \`value\` TEXT NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`conversationId\`, \`key\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_ai_memory_conversationId\` ON \`ai_memory\` (\`conversationId\`)`,
    ],
    legacy: false
  },
  {
    name: "highlight_tag_rules",
    roomName: "highlight_tag_rules",
    createSql: `CREATE TABLE IF NOT EXISTS \`highlight_tag_rules\` (\`id\` INTEGER NOT NULL, \`title\` TEXT NOT NULL, \`pattern\` TEXT NOT NULL, \`enabled\` INTEGER NOT NULL, \`order\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "tag_group_rules",
    roomName: "tag_group_rules",
    createSql: `CREATE TABLE IF NOT EXISTS \`tag_group_rules\` (\`id\` INTEGER NOT NULL, \`pattern\` TEXT NOT NULL, \`groupName\` TEXT NOT NULL, \`order\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "book_content_processes",
    roomName: "book_content_processes",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_content_processes\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER, \`kind\` TEXT NOT NULL, \`stage\` TEXT NOT NULL, \`target\` TEXT NOT NULL, \`anchorJson\` TEXT NOT NULL, \`actionJson\` TEXT NOT NULL, \`styleJson\` TEXT, \`source\` TEXT NOT NULL, \`aiArtifactId\` TEXT, \`sourceContentHash\` TEXT, \`enabled\` INTEGER NOT NULL, \`sortOrder\` INTEGER NOT NULL, \`status\` INTEGER NOT NULL, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_book_content_processes_bookUrl_chapterIndex_enabled_sortOrder\` ON \`book_content_processes\` (\`bookUrl\`, \`chapterIndex\`, \`enabled\`, \`sortOrder\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_content_processes_bookUrl_kind\` ON \`book_content_processes\` (\`bookUrl\`, \`kind\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_content_processes_aiArtifactId\` ON \`book_content_processes\` (\`aiArtifactId\`)`,
    ],
    legacy: false
  },
  {
    name: "ai_prompt_presets",
    roomName: "ai_prompt_presets",
    createSql: `CREATE TABLE IF NOT EXISTS \`ai_prompt_presets\` (\`id\` TEXT NOT NULL, \`taskType\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`instruction\` TEXT NOT NULL, \`enabled\` INTEGER NOT NULL, \`builtIn\` INTEGER NOT NULL, \`sortNumber\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_ai_prompt_presets_taskType_enabled_sortNumber\` ON \`ai_prompt_presets\` (\`taskType\`, \`enabled\`, \`sortNumber\`)`,
    ],
    legacy: false
  },
  {
    name: "book_character_profiles",
    roomName: "book_character_profiles",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_character_profiles\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`aliasesJson\` TEXT NOT NULL, \`avatarUri\` TEXT, \`tagsJson\` TEXT NOT NULL, \`role\` TEXT NOT NULL, \`voiceGender\` TEXT NOT NULL DEFAULT 'unknown', \`voiceAgeBand\` TEXT NOT NULL DEFAULT 'unknown', \`personality\` TEXT NOT NULL, \`summary\` TEXT NOT NULL, \`status\` INTEGER NOT NULL, \`source\` TEXT NOT NULL, \`confidence\` REAL NOT NULL, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_book_character_profiles_bookUrl_name\` ON \`book_character_profiles\` (\`bookUrl\`, \`name\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_character_profiles_bookUrl_updatedAt\` ON \`book_character_profiles\` (\`bookUrl\`, \`updatedAt\`)`,
    ],
    legacy: false
  },
  {
    name: "book_character_events",
    roomName: "book_character_events",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_character_events\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`characterId\` TEXT NOT NULL, \`chapterIndex\` INTEGER, \`chapterTitle\` TEXT NOT NULL, \`eventTimeText\` TEXT NOT NULL, \`content\` TEXT NOT NULL, \`importance\` INTEGER NOT NULL, \`sourceTextHash\` TEXT, \`evidenceJson\` TEXT NOT NULL, \`source\` TEXT NOT NULL, \`confidence\` REAL NOT NULL, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_book_character_events_bookUrl_characterId_chapterIndex\` ON \`book_character_events\` (\`bookUrl\`, \`characterId\`, \`chapterIndex\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_character_events_bookUrl_chapterIndex\` ON \`book_character_events\` (\`bookUrl\`, \`chapterIndex\`)`,
    ],
    legacy: false
  },
  {
    name: "book_character_relations",
    roomName: "book_character_relations",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_character_relations\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`fromCharacterId\` TEXT NOT NULL, \`toCharacterId\` TEXT NOT NULL, \`relationType\` TEXT NOT NULL, \`summary\` TEXT NOT NULL, \`attitude\` TEXT NOT NULL, \`evidenceJson\` TEXT NOT NULL, \`chapterIndex\` INTEGER, \`status\` INTEGER NOT NULL, \`source\` TEXT NOT NULL, \`confidence\` REAL NOT NULL, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_book_character_relations_bookUrl_fromCharacterId_toCharacterId\` ON \`book_character_relations\` (\`bookUrl\`, \`fromCharacterId\`, \`toCharacterId\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_character_relations_bookUrl_fromCharacterId\` ON \`book_character_relations\` (\`bookUrl\`, \`fromCharacterId\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_character_relations_bookUrl_toCharacterId\` ON \`book_character_relations\` (\`bookUrl\`, \`toCharacterId\`)`,
    ],
    legacy: false
  },
  {
    name: "book_knowledge_entries",
    roomName: "book_knowledge_entries",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_knowledge_entries\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`type\` TEXT NOT NULL, \`title\` TEXT NOT NULL, \`keywordsJson\` TEXT NOT NULL, \`content\` TEXT NOT NULL, \`scopeStartChapter\` INTEGER, \`scopeEndChapter\` INTEGER, \`priority\` INTEGER NOT NULL, \`source\` TEXT NOT NULL, \`confidence\` REAL NOT NULL, \`evidenceJson\` TEXT NOT NULL, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_book_knowledge_entries_bookUrl_type_priority\` ON \`book_knowledge_entries\` (\`bookUrl\`, \`type\`, \`priority\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_knowledge_entries_bookUrl_title\` ON \`book_knowledge_entries\` (\`bookUrl\`, \`title\`)`,
    ],
    legacy: false
  },
  {
    name: "book_outline_nodes",
    roomName: "book_outline_nodes",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_outline_nodes\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`parentId\` TEXT, \`nodeType\` TEXT NOT NULL, \`title\` TEXT NOT NULL, \`summary\` TEXT NOT NULL, \`startChapterIndex\` INTEGER, \`endChapterIndex\` INTEGER, \`order\` INTEGER NOT NULL, \`source\` TEXT NOT NULL, \`confidence\` REAL NOT NULL, \`schemaVersion\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_book_outline_nodes_bookUrl_nodeType_startChapterIndex_endChapterIndex\` ON \`book_outline_nodes\` (\`bookUrl\`, \`nodeType\`, \`startChapterIndex\`, \`endChapterIndex\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_outline_nodes_bookUrl_parentId_order\` ON \`book_outline_nodes\` (\`bookUrl\`, \`parentId\`, \`order\`)`,
    ],
    legacy: false
  },
  {
    name: "read_aloud_voices",
    roomName: "read_aloud_voices",
    createSql: `CREATE TABLE IF NOT EXISTS \`read_aloud_voices\` (\`id\` TEXT NOT NULL, \`engineType\` TEXT NOT NULL, \`engineId\` TEXT NOT NULL DEFAULT '', \`speakerId\` TEXT NOT NULL DEFAULT '', \`displayName\` TEXT NOT NULL, \`traitsJson\` TEXT NOT NULL DEFAULT '[]', \`emotionCatalogJson\` TEXT NOT NULL DEFAULT '[]', \`managedBy\` TEXT NOT NULL DEFAULT 'user', \`enabled\` INTEGER NOT NULL DEFAULT 1, \`available\` INTEGER NOT NULL DEFAULT 1, \`excluded\` INTEGER NOT NULL DEFAULT 0, \`revision\` INTEGER NOT NULL DEFAULT 0, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_read_aloud_voices_engineType_engineId_speakerId\` ON \`read_aloud_voices\` (\`engineType\`, \`engineId\`, \`speakerId\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_read_aloud_voices_enabled_displayName\` ON \`read_aloud_voices\` (\`enabled\`, \`displayName\`)`,
    ],
    legacy: false
  },
  {
    name: "book_voice_bindings",
    roomName: "book_voice_bindings",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_voice_bindings\` (\`bookUrl\` TEXT NOT NULL, \`subjectType\` TEXT NOT NULL, \`subjectId\` TEXT NOT NULL, \`voiceId\` TEXT NOT NULL, \`locked\` INTEGER NOT NULL DEFAULT 0, \`source\` TEXT NOT NULL DEFAULT 'user', \`confidence\` REAL NOT NULL DEFAULT 1, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`bookUrl\`, \`subjectType\`, \`subjectId\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_book_voice_bindings_bookUrl_subjectType\` ON \`book_voice_bindings\` (\`bookUrl\`, \`subjectType\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_book_voice_bindings_voiceId\` ON \`book_voice_bindings\` (\`voiceId\`)`,
    ],
    legacy: false
  },
  {
    name: "chapter_speech_analysis",
    roomName: "chapter_speech_analysis",
    createSql: `CREATE TABLE IF NOT EXISTS \`chapter_speech_analysis\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER NOT NULL, \`contentHash\` TEXT NOT NULL, \`resolverVersion\` TEXT NOT NULL, \`characterRevision\` TEXT NOT NULL DEFAULT '', \`status\` TEXT NOT NULL DEFAULT 'pending', \`error\` TEXT NOT NULL DEFAULT '', \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_chapter_speech_analysis_bookUrl_chapterIndex_contentHash_resolverVersion\` ON \`chapter_speech_analysis\` (\`bookUrl\`, \`chapterIndex\`, \`contentHash\`, \`resolverVersion\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_chapter_speech_analysis_bookUrl_chapterIndex_updatedAt\` ON \`chapter_speech_analysis\` (\`bookUrl\`, \`chapterIndex\`, \`updatedAt\`)`,
    ],
    legacy: false
  },
  {
    name: "chapter_speech_segments",
    roomName: "chapter_speech_segments",
    createSql: `CREATE TABLE IF NOT EXISTS \`chapter_speech_segments\` (\`id\` TEXT NOT NULL, \`analysisId\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER NOT NULL, \`paragraphIndex\` INTEGER NOT NULL, \`start\` INTEGER NOT NULL, \`end\` INTEGER NOT NULL, \`chapterPosition\` INTEGER NOT NULL, \`text\` TEXT NOT NULL, \`roleType\` TEXT NOT NULL, \`characterId\` TEXT, \`characterName\` TEXT NOT NULL DEFAULT '', \`emotion\` TEXT NOT NULL DEFAULT '', \`confidence\` REAL NOT NULL DEFAULT 0, \`source\` TEXT NOT NULL, \`userLocked\` INTEGER NOT NULL DEFAULT 0, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_chapter_speech_segments_analysisId_paragraphIndex_start_end\` ON \`chapter_speech_segments\` (\`analysisId\`, \`paragraphIndex\`, \`start\`, \`end\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_chapter_speech_segments_bookUrl_chapterIndex_paragraphIndex\` ON \`chapter_speech_segments\` (\`bookUrl\`, \`chapterIndex\`, \`paragraphIndex\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_chapter_speech_segments_characterId\` ON \`chapter_speech_segments\` (\`characterId\`)`,
    ],
    legacy: false
  },
  {
    name: "chapter_role_assignments",
    roomName: "chapter_role_assignments",
    createSql: `CREATE TABLE IF NOT EXISTS \`chapter_role_assignments\` (\`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER NOT NULL, \`quoteOrdinal\` INTEGER NOT NULL, \`characterId\` TEXT NOT NULL, \`characterName\` TEXT NOT NULL, \`voicePoolLabel\` TEXT NOT NULL, \`voiceEffect\` TEXT NOT NULL DEFAULT '', \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`bookUrl\`, \`chapterIndex\`, \`quoteOrdinal\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_chapter_role_assignments_bookUrl_chapterIndex\` ON \`chapter_role_assignments\` (\`bookUrl\`, \`chapterIndex\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_chapter_role_assignments_characterId\` ON \`chapter_role_assignments\` (\`characterId\`)`,
    ],
    legacy: false
  },
  {
    name: "cast_characters",
    roomName: "cast_characters",
    createSql: `CREATE TABLE IF NOT EXISTS \`cast_characters\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`poolLabel\` TEXT NOT NULL, \`voiceId\` TEXT NOT NULL, \`voiceEffect\` TEXT NOT NULL DEFAULT '', \`sortOrder\` INTEGER NOT NULL DEFAULT 0, \`bubbleRuleJson\` TEXT NOT NULL DEFAULT '', \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_cast_characters_bookUrl_name_poolLabel\` ON \`cast_characters\` (\`bookUrl\`, \`name\`, \`poolLabel\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_cast_characters_bookUrl\` ON \`cast_characters\` (\`bookUrl\`)`,
    ],
    legacy: false
  },
  {
    name: "book_cast_memory",
    roomName: "book_cast_memory",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_cast_memory\` (\`bookUrl\` TEXT NOT NULL, \`memory\` TEXT NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`bookUrl\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "voice_pools",
    roomName: "voice_pools",
    createSql: `CREATE TABLE IF NOT EXISTS \`voice_pools\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`groupId\` TEXT NOT NULL DEFAULT '', \`groupName\` TEXT NOT NULL, \`order\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL, \`isDefault\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_voice_pools_name\` ON \`voice_pools\` (\`name\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_voice_pools_groupId_order\` ON \`voice_pools\` (\`groupId\`, \`order\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_voice_pools_groupName_name\` ON \`voice_pools\` (\`groupName\`, \`name\`)`,
    ],
    legacy: false
  },
  {
    name: "voice_pool_members",
    roomName: "voice_pool_members",
    createSql: `CREATE TABLE IF NOT EXISTS \`voice_pool_members\` (\`poolId\` TEXT NOT NULL, \`voiceId\` TEXT NOT NULL, \`enabled\` INTEGER NOT NULL DEFAULT 1, PRIMARY KEY(\`poolId\`, \`voiceId\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_voice_pool_members_voiceId\` ON \`voice_pool_members\` (\`voiceId\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_voice_pool_members_poolId\` ON \`voice_pool_members\` (\`poolId\`)`,
    ],
    legacy: false
  },
  {
    name: "voice_pool_groups",
    roomName: "voice_pool_groups",
    createSql: `CREATE TABLE IF NOT EXISTS \`voice_pool_groups\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`parentId\` TEXT NOT NULL DEFAULT '', \`order\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_voice_pool_groups_parentId\` ON \`voice_pool_groups\` (\`parentId\`)`,
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_voice_pool_groups_parentId_name\` ON \`voice_pool_groups\` (\`parentId\`, \`name\`)`,
    ],
    legacy: false
  },
  {
    name: "cloud_tts_engines",
    roomName: "cloud_tts_engines",
    createSql: `CREATE TABLE IF NOT EXISTS \`cloud_tts_engines\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`provider\` TEXT NOT NULL, \`baseUrl\` TEXT NOT NULL DEFAULT '', \`apiKey\` TEXT NOT NULL DEFAULT '', \`secretKey\` TEXT NOT NULL DEFAULT '', \`region\` TEXT NOT NULL DEFAULT '', \`appId\` TEXT NOT NULL DEFAULT '', \`model\` TEXT NOT NULL DEFAULT '', \`optionsJson\` TEXT NOT NULL DEFAULT '{}', \`enabled\` INTEGER NOT NULL DEFAULT 1, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_cloud_tts_engines_provider_enabled\` ON \`cloud_tts_engines\` (\`provider\`, \`enabled\`)`,
    ],
    legacy: false
  },
  {
    name: "exact_chapter_page_counts",
    roomName: "exact_chapter_page_counts",
    createSql: `CREATE TABLE IF NOT EXISTS \`exact_chapter_page_counts\` (\`bookId\` TEXT NOT NULL, \`chapterId\` TEXT NOT NULL, \`chapterIndex\` INTEGER NOT NULL, \`contentHash\` INTEGER NOT NULL, \`layoutSignature\` INTEGER NOT NULL, \`engineVersion\` INTEGER NOT NULL, \`pageCount\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`bookId\`, \`chapterId\`, \`layoutSignature\`), FOREIGN KEY(\`bookId\`) REFERENCES \`books\`(\`bookUrl\`) ON UPDATE NO ACTION ON DELETE CASCADE )`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_exact_chapter_page_counts_bookId_layoutSignature\` ON \`exact_chapter_page_counts\` (\`bookId\`, \`layoutSignature\`)`,
    ],
    legacy: false
  },
  {
    name: "bgm_tracks",
    roomName: "bgm_tracks",
    createSql: `CREATE TABLE IF NOT EXISTS \`bgm_tracks\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`path\` TEXT NOT NULL, \`durationMs\` INTEGER NOT NULL DEFAULT 0, \`sizeBytes\` INTEGER NOT NULL DEFAULT 0, \`order\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`volume\` REAL NOT NULL DEFAULT 1.0, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_bgm_tracks_name\` ON \`bgm_tracks\` (\`name\`)`,
    ],
    legacy: false
  },
  {
    name: "bgm_pools",
    roomName: "bgm_pools",
    createSql: `CREATE TABLE IF NOT EXISTS \`bgm_pools\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`groupId\` TEXT NOT NULL DEFAULT '', \`order\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_bgm_pools_name\` ON \`bgm_pools\` (\`name\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_bgm_pools_groupId_order\` ON \`bgm_pools\` (\`groupId\`, \`order\`)`,
    ],
    legacy: false
  },
  {
    name: "bgm_pool_members",
    roomName: "bgm_pool_members",
    createSql: `CREATE TABLE IF NOT EXISTS \`bgm_pool_members\` (\`poolId\` TEXT NOT NULL, \`trackId\` TEXT NOT NULL, \`enabled\` INTEGER NOT NULL DEFAULT 1, PRIMARY KEY(\`poolId\`, \`trackId\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_bgm_pool_members_trackId\` ON \`bgm_pool_members\` (\`trackId\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_bgm_pool_members_poolId\` ON \`bgm_pool_members\` (\`poolId\`)`,
    ],
    legacy: false
  },
  {
    name: "bgm_pool_groups",
    roomName: "bgm_pool_groups",
    createSql: `CREATE TABLE IF NOT EXISTS \`bgm_pool_groups\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`parentId\` TEXT NOT NULL DEFAULT '', \`order\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_bgm_pool_groups_parentId\` ON \`bgm_pool_groups\` (\`parentId\`)`,
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_bgm_pool_groups_parentId_name\` ON \`bgm_pool_groups\` (\`parentId\`, \`name\`)`,
    ],
    legacy: false
  },
  {
    name: "bgm_scene_marks",
    roomName: "bgm_scene_marks",
    createSql: `CREATE TABLE IF NOT EXISTS \`bgm_scene_marks\` (\`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER NOT NULL, \`paragraphOrdinal\` INTEGER NOT NULL, \`poolName\` TEXT NOT NULL DEFAULT '', \`trackName\` TEXT NOT NULL DEFAULT '', \`enabled\` INTEGER NOT NULL DEFAULT 1, \`volume\` REAL NOT NULL DEFAULT 1.0, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`bookUrl\`, \`chapterIndex\`, \`paragraphOrdinal\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_bgm_scene_marks_bookUrl_chapterIndex\` ON \`bgm_scene_marks\` (\`bookUrl\`, \`chapterIndex\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_bgm_scene_marks_bookUrl\` ON \`bgm_scene_marks\` (\`bookUrl\`)`,
    ],
    legacy: false
  },
  {
    name: "voice_effect_presets",
    roomName: "voice_effect_presets",
    createSql: `CREATE TABLE IF NOT EXISTS \`voice_effect_presets\` (\`name\` TEXT NOT NULL, \`pitch\` REAL NOT NULL DEFAULT 1, \`speed\` REAL NOT NULL DEFAULT 1, \`reverbPreset\` INTEGER NOT NULL DEFAULT 0, \`metal\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`order\` INTEGER NOT NULL DEFAULT 0, \`builtin\` INTEGER NOT NULL DEFAULT 0, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`name\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_voice_effect_presets_enabled_order\` ON \`voice_effect_presets\` (\`enabled\`, \`order\`)`,
    ],
    legacy: false
  },
  {
    name: "book_marks",
    roomName: "book_marks",
    createSql: `CREATE TABLE IF NOT EXISTS \`book_marks\` (\`id\` TEXT NOT NULL, \`bookUrl\` TEXT NOT NULL, \`bookName\` TEXT NOT NULL DEFAULT '', \`bookAuthor\` TEXT NOT NULL DEFAULT '', \`chapterIndex\` INTEGER, \`anchorJson\` TEXT NOT NULL, \`styleJson\` TEXT, \`note\` TEXT NOT NULL, \`chapterName\` TEXT NOT NULL, \`enabled\` INTEGER NOT NULL, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_book_marks_bookUrl_chapterIndex\` ON \`book_marks\` (\`bookUrl\`, \`chapterIndex\`)`,
    ],
    legacy: false
  },
  {
    name: "read_aloud_audio_downloads",
    roomName: "read_aloud_audio_downloads",
    createSql: `CREATE TABLE IF NOT EXISTS \`read_aloud_audio_downloads\` (\`bookUrl\` TEXT NOT NULL, \`chapterIndex\` INTEGER NOT NULL, \`title\` TEXT NOT NULL, \`files\` TEXT NOT NULL, \`createTime\` INTEGER NOT NULL, PRIMARY KEY(\`bookUrl\`, \`chapterIndex\`))`,
    indices: [],
    legacy: false
  },
  {
    name: "regex_cast_rules",
    roomName: "regex_cast_rules",
    createSql: `CREATE TABLE IF NOT EXISTS \`regex_cast_rules\` (\`id\` INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL, \`name\` TEXT NOT NULL, \`pattern\` TEXT NOT NULL, \`useRegex\` INTEGER NOT NULL DEFAULT 1, \`poolKind\` TEXT NOT NULL DEFAULT 'role', \`poolId\` TEXT NOT NULL DEFAULT '', \`itemId\` TEXT NOT NULL DEFAULT '', \`voiceEffect\` TEXT NOT NULL DEFAULT '', \`groupId\` TEXT NOT NULL DEFAULT '', \`enabled\` INTEGER NOT NULL DEFAULT 1, \`order\` INTEGER NOT NULL DEFAULT 0, \`scope\` TEXT, \`excludeScope\` TEXT, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL)`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_regex_cast_rules_enabled_order\` ON \`regex_cast_rules\` (\`enabled\`, \`order\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_regex_cast_rules_groupId_order\` ON \`regex_cast_rules\` (\`groupId\`, \`order\`)`,
    ],
    legacy: false
  },
  {
    name: "regex_cast_groups",
    roomName: "regex_cast_groups",
    createSql: `CREATE TABLE IF NOT EXISTS \`regex_cast_groups\` (\`id\` TEXT NOT NULL, \`name\` TEXT NOT NULL, \`parentId\` TEXT NOT NULL DEFAULT '', \`order\` INTEGER NOT NULL DEFAULT 0, \`enabled\` INTEGER NOT NULL DEFAULT 1, \`createdAt\` INTEGER NOT NULL, \`updatedAt\` INTEGER NOT NULL, PRIMARY KEY(\`id\`))`,
    indices: [
      `CREATE INDEX IF NOT EXISTS \`index_regex_cast_groups_parentId\` ON \`regex_cast_groups\` (\`parentId\`)`,
      `CREATE UNIQUE INDEX IF NOT EXISTS \`index_regex_cast_groups_parentId_name\` ON \`regex_cast_groups\` (\`parentId\`, \`name\`)`,
      `CREATE INDEX IF NOT EXISTS \`index_regex_cast_groups_parentId_order\` ON \`regex_cast_groups\` (\`parentId\`, \`order\`)`,
    ],
    legacy: false
  },
  {
    name: "book_markings",
    roomName: "",
    createSql: `CREATE TABLE IF NOT EXISTS book_markings(
  time INTEGER PRIMARY KEY,
  book_name TEXT,
  book_author TEXT,
  book_url TEXT,
  chapter_index INTEGER,
  chapter_pos INTEGER,
  chapter_name TEXT,
  book_text TEXT,
  content TEXT,
  note TEXT)`,
    indices: [],
    legacy: true
  },
];

/** 视图：上游 views = [BookSourcePart::class]（先 DROP 再建，保证定义随本文件更新） */
export const VIEWS: string[] = [
  `CREATE VIEW \`book_sources_part\` AS select \`book_source_url\` as \`bookSourceUrl\`, \`book_source_name\` as \`bookSourceName\`, \`book_source_group\` as \`bookSourceGroup\`, \`custom_order\` as \`customOrder\`, \`enabled\` as \`enabled\`, \`enabled_explore\` as \`enabledExplore\`, (\`login_url\` is not null and trim(\`login_url\`) <> '') as \`hasLoginUrl\`, \`last_update_time\` as \`lastUpdateTime\`, \`respond_time\` as \`respondTime\`, \`weight\` as \`weight\`, (\`explore_url\` is not null and trim(\`explore_url\`) <> '') as \`hasExploreUrl\` from \`book_sources\``,
];

