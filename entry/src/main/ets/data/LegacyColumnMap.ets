/**
 * 1.0 历史表 ↔ 上游 Room 列名双向映射。
 *
 * 本文件由生成器写出，禁止手改：
 *   node harmony/scripts/data/gen-legacy-column-map.mjs
 * 自检：
 *   node harmony/scripts/data/check-legacy-column-map.mjs
 * 上游 DAO SQL 改写：
 *   node harmony/scripts/data/rewrite-dao-sql.mjs <SQL>
 *
 * 数据来源：
 *  - 上游列名 app/schemas/io.legado.app.data.AppDatabase/133.json（fields[].columnName）
 *  - 本端列名 harmony/entry/src/main/ets/data/AppDatabaseSchema.ets（各表 createSql）
 *
 * 口径：显式例外表 → 同名直用 → camelCase→snake_case → 未命中即失败；
 * 本文件只在未映射数为 0 时才会被写出。
 *
 * 三张表的分工：
 *  - LEGACY_TABLE_NAME_MAP：上游表名 → 本端表名（只登记上游有对应表的历史表）
 *  - LEGACY_COLUMN_MAP：本端表名 → (上游列 → 本端列)
 *  - LEGACY_COLUMN_MAP_REVERSE：本端表名 → (本端列 → 上游列)，与上表逐对互逆
 *
 * book_markings 是本端独有的 1.0 遗留表（上游对应的是 book_marks，12 列 camelCase，
 * 本端已按上游建表），所以它没有上游列、两张映射表里都是空表；它的平铺数据由
 * data/BookMarkingMigration.ets 一次性搬到 book_marks。
 *
 * 用法：
 *   const localTable: string = LEGACY_TABLE_NAME_MAP.get('txtTocRules') ?? 'txtTocRules';
 *   const localColumn: string = LEGACY_COLUMN_MAP.get('books')?.get('group') ?? 'group';
 *   // localTable = 'txt_toc_rules'，localColumn = 'group_id'
 *
 * 统计：8 张表 / 123 个上游列 / 123 已映射 / 0 未映射；显式例外 8 条。
 */

function buildTableNameMap(): Map<string, string> {
  const map: Map<string, string> = new Map<string, string>();
  map.set('books', 'books');
  map.set('chapters', 'chapters');
  map.set('book_groups', 'book_groups');
  map.set('book_sources', 'book_sources');
  map.set('bookmarks', 'bookmarks');
  map.set('replace_rules', 'replace_rules');
  map.set('txtTocRules', 'txt_toc_rules');
  return map;
}

function buildColumnMap(): Map<string, Map<string, string>> {
  const map: Map<string, Map<string, string>> = new Map<string, Map<string, string>>();
  const columnsBooks: Map<string, string> = new Map<string, string>();
  columnsBooks.set('bookUrl', 'book_url');
  columnsBooks.set('tocUrl', 'toc_url');
  columnsBooks.set('origin', 'origin');
  columnsBooks.set('originName', 'origin_name');
  columnsBooks.set('name', 'name');
  columnsBooks.set('author', 'author');
  columnsBooks.set('kind', 'kind');
  columnsBooks.set('customTag', 'custom_tag');
  columnsBooks.set('coverUrl', 'cover_url');
  columnsBooks.set('customCoverUrl', 'custom_cover_url');
  columnsBooks.set('intro', 'intro');
  columnsBooks.set('customIntro', 'custom_intro');
  columnsBooks.set('remark', 'remark');
  columnsBooks.set('charset', 'charset');
  columnsBooks.set('type', 'type');
  columnsBooks.set('group', 'group_id');
  columnsBooks.set('isPrivate', 'is_private');
  columnsBooks.set('latestChapterTitle', 'latest_chapter_title');
  columnsBooks.set('latestChapterTime', 'latest_chapter_time');
  columnsBooks.set('lastCheckTime', 'last_check_time');
  columnsBooks.set('lastCheckCount', 'last_check_count');
  columnsBooks.set('totalChapterNum', 'total_chapter_num');
  columnsBooks.set('durChapterTitle', 'dur_chapter_title');
  columnsBooks.set('durChapterIndex', 'dur_chapter_index');
  columnsBooks.set('durChapterPos', 'dur_chapter_pos');
  columnsBooks.set('durChapterTime', 'dur_chapter_time');
  columnsBooks.set('wordCount', 'word_count');
  columnsBooks.set('canUpdate', 'can_update');
  columnsBooks.set('disableReadRecord', 'disable_read_record');
  columnsBooks.set('order', 'order_num');
  columnsBooks.set('originOrder', 'origin_order');
  columnsBooks.set('variable', 'variable');
  columnsBooks.set('readConfig', 'read_config');
  columnsBooks.set('syncTime', 'sync_time');
  columnsBooks.set('listIntro', 'list_intro');
  map.set('books', columnsBooks);
  const columnsChapters: Map<string, string> = new Map<string, string>();
  columnsChapters.set('url', 'url');
  columnsChapters.set('title', 'title');
  columnsChapters.set('isVolume', 'is_volume');
  columnsChapters.set('tocLevel', 'toc_level');
  columnsChapters.set('baseUrl', 'base_url');
  columnsChapters.set('bookUrl', 'book_url');
  columnsChapters.set('index', 'chapter_index');
  columnsChapters.set('isVip', 'is_vip');
  columnsChapters.set('isPay', 'is_pay');
  columnsChapters.set('resourceUrl', 'resource_url');
  columnsChapters.set('tag', 'tag');
  columnsChapters.set('wordCount', 'word_count');
  columnsChapters.set('start', 'chapter_start');
  columnsChapters.set('end', 'chapter_end');
  columnsChapters.set('startFragmentId', 'start_fragment_id');
  columnsChapters.set('endFragmentId', 'end_fragment_id');
  columnsChapters.set('variable', 'variable');
  columnsChapters.set('reviewImg', 'review_img');
  map.set('chapters', columnsChapters);
  const columnsBookGroups: Map<string, string> = new Map<string, string>();
  columnsBookGroups.set('groupId', 'group_id');
  columnsBookGroups.set('groupName', 'group_name');
  columnsBookGroups.set('cover', 'cover');
  columnsBookGroups.set('order', 'sort_order');
  columnsBookGroups.set('enableRefresh', 'enable_refresh');
  columnsBookGroups.set('show', 'show');
  columnsBookGroups.set('bookSort', 'book_sort');
  columnsBookGroups.set('isPrivate', 'is_private');
  map.set('book_groups', columnsBookGroups);
  const columnsBookSources: Map<string, string> = new Map<string, string>();
  columnsBookSources.set('bookSourceUrl', 'book_source_url');
  columnsBookSources.set('bookSourceName', 'book_source_name');
  columnsBookSources.set('bookSourceGroup', 'book_source_group');
  columnsBookSources.set('bookSourceType', 'book_source_type');
  columnsBookSources.set('bookUrlPattern', 'book_url_pattern');
  columnsBookSources.set('customOrder', 'custom_order');
  columnsBookSources.set('enabled', 'enabled');
  columnsBookSources.set('enabledExplore', 'enabled_explore');
  columnsBookSources.set('jsLib', 'js_lib');
  columnsBookSources.set('enabledCookieJar', 'enabled_cookie_jar');
  columnsBookSources.set('concurrentRate', 'concurrent_rate');
  columnsBookSources.set('header', 'header');
  columnsBookSources.set('loginUrl', 'login_url');
  columnsBookSources.set('loginUi', 'login_ui');
  columnsBookSources.set('loginCheckJs', 'login_check_js');
  columnsBookSources.set('coverDecodeJs', 'cover_decode_js');
  columnsBookSources.set('bookSourceComment', 'book_source_comment');
  columnsBookSources.set('variableComment', 'variable_comment');
  columnsBookSources.set('lastUpdateTime', 'last_update_time');
  columnsBookSources.set('respondTime', 'respond_time');
  columnsBookSources.set('weight', 'weight');
  columnsBookSources.set('exploreUrl', 'explore_url');
  columnsBookSources.set('exploreScreen', 'explore_screen');
  columnsBookSources.set('ruleExplore', 'rule_explore');
  columnsBookSources.set('searchUrl', 'search_url');
  columnsBookSources.set('ruleSearch', 'rule_search');
  columnsBookSources.set('ruleBookInfo', 'rule_book_info');
  columnsBookSources.set('ruleToc', 'rule_toc');
  columnsBookSources.set('ruleContent', 'rule_content');
  columnsBookSources.set('ruleReview', 'rule_review');
  columnsBookSources.set('eventListener', 'event_listener');
  columnsBookSources.set('customButton', 'custom_button');
  columnsBookSources.set('homepageModules', 'homepage_modules');
  map.set('book_sources', columnsBookSources);
  const columnsBookmarks: Map<string, string> = new Map<string, string>();
  columnsBookmarks.set('time', 'time');
  columnsBookmarks.set('bookName', 'book_name');
  columnsBookmarks.set('bookAuthor', 'book_author');
  columnsBookmarks.set('bookUrl', 'book_url');
  columnsBookmarks.set('chapterIndex', 'chapter_index');
  columnsBookmarks.set('chapterPos', 'chapter_pos');
  columnsBookmarks.set('chapterName', 'chapter_name');
  columnsBookmarks.set('bookText', 'book_text');
  columnsBookmarks.set('content', 'content');
  map.set('bookmarks', columnsBookmarks);
  const columnsReplaceRules: Map<string, string> = new Map<string, string>();
  columnsReplaceRules.set('id', 'id');
  columnsReplaceRules.set('name', 'name');
  columnsReplaceRules.set('group', 'rule_group');
  columnsReplaceRules.set('pattern', 'pattern');
  columnsReplaceRules.set('replacement', 'replacement');
  columnsReplaceRules.set('scope', 'scope');
  columnsReplaceRules.set('scopeTitle', 'scope_title');
  columnsReplaceRules.set('scopeContent', 'scope_content');
  columnsReplaceRules.set('excludeScope', 'exclude_scope');
  columnsReplaceRules.set('isEnabled', 'is_enabled');
  columnsReplaceRules.set('isRegex', 'is_regex');
  columnsReplaceRules.set('timeoutMillisecond', 'timeout_millisecond');
  columnsReplaceRules.set('sortOrder', 'sort_order');
  map.set('replace_rules', columnsReplaceRules);
  const columnsTxtTocRules: Map<string, string> = new Map<string, string>();
  columnsTxtTocRules.set('id', 'id');
  columnsTxtTocRules.set('name', 'name');
  columnsTxtTocRules.set('chapterRule', 'chapter_rule');
  columnsTxtTocRules.set('volumeRule', 'volume_rule');
  columnsTxtTocRules.set('example', 'example');
  columnsTxtTocRules.set('serialNumber', 'serial_number');
  columnsTxtTocRules.set('enable', 'enable');
  map.set('txt_toc_rules', columnsTxtTocRules);
  const columnsBookMarkings: Map<string, string> = new Map<string, string>();
  map.set('book_markings', columnsBookMarkings);
  return map;
}

function buildReverseMap(): Map<string, Map<string, string>> {
  const map: Map<string, Map<string, string>> = new Map<string, Map<string, string>>();
  const columnsBooksReverse: Map<string, string> = new Map<string, string>();
  columnsBooksReverse.set('book_url', 'bookUrl');
  columnsBooksReverse.set('toc_url', 'tocUrl');
  columnsBooksReverse.set('origin', 'origin');
  columnsBooksReverse.set('origin_name', 'originName');
  columnsBooksReverse.set('name', 'name');
  columnsBooksReverse.set('author', 'author');
  columnsBooksReverse.set('kind', 'kind');
  columnsBooksReverse.set('custom_tag', 'customTag');
  columnsBooksReverse.set('cover_url', 'coverUrl');
  columnsBooksReverse.set('custom_cover_url', 'customCoverUrl');
  columnsBooksReverse.set('intro', 'intro');
  columnsBooksReverse.set('custom_intro', 'customIntro');
  columnsBooksReverse.set('remark', 'remark');
  columnsBooksReverse.set('charset', 'charset');
  columnsBooksReverse.set('type', 'type');
  columnsBooksReverse.set('group_id', 'group');
  columnsBooksReverse.set('is_private', 'isPrivate');
  columnsBooksReverse.set('latest_chapter_title', 'latestChapterTitle');
  columnsBooksReverse.set('latest_chapter_time', 'latestChapterTime');
  columnsBooksReverse.set('last_check_time', 'lastCheckTime');
  columnsBooksReverse.set('last_check_count', 'lastCheckCount');
  columnsBooksReverse.set('total_chapter_num', 'totalChapterNum');
  columnsBooksReverse.set('dur_chapter_title', 'durChapterTitle');
  columnsBooksReverse.set('dur_chapter_index', 'durChapterIndex');
  columnsBooksReverse.set('dur_chapter_pos', 'durChapterPos');
  columnsBooksReverse.set('dur_chapter_time', 'durChapterTime');
  columnsBooksReverse.set('word_count', 'wordCount');
  columnsBooksReverse.set('can_update', 'canUpdate');
  columnsBooksReverse.set('disable_read_record', 'disableReadRecord');
  columnsBooksReverse.set('order_num', 'order');
  columnsBooksReverse.set('origin_order', 'originOrder');
  columnsBooksReverse.set('variable', 'variable');
  columnsBooksReverse.set('read_config', 'readConfig');
  columnsBooksReverse.set('sync_time', 'syncTime');
  columnsBooksReverse.set('list_intro', 'listIntro');
  map.set('books', columnsBooksReverse);
  const columnsChaptersReverse: Map<string, string> = new Map<string, string>();
  columnsChaptersReverse.set('url', 'url');
  columnsChaptersReverse.set('title', 'title');
  columnsChaptersReverse.set('is_volume', 'isVolume');
  columnsChaptersReverse.set('toc_level', 'tocLevel');
  columnsChaptersReverse.set('base_url', 'baseUrl');
  columnsChaptersReverse.set('book_url', 'bookUrl');
  columnsChaptersReverse.set('chapter_index', 'index');
  columnsChaptersReverse.set('is_vip', 'isVip');
  columnsChaptersReverse.set('is_pay', 'isPay');
  columnsChaptersReverse.set('resource_url', 'resourceUrl');
  columnsChaptersReverse.set('tag', 'tag');
  columnsChaptersReverse.set('word_count', 'wordCount');
  columnsChaptersReverse.set('chapter_start', 'start');
  columnsChaptersReverse.set('chapter_end', 'end');
  columnsChaptersReverse.set('start_fragment_id', 'startFragmentId');
  columnsChaptersReverse.set('end_fragment_id', 'endFragmentId');
  columnsChaptersReverse.set('variable', 'variable');
  columnsChaptersReverse.set('review_img', 'reviewImg');
  map.set('chapters', columnsChaptersReverse);
  const columnsBookGroupsReverse: Map<string, string> = new Map<string, string>();
  columnsBookGroupsReverse.set('group_id', 'groupId');
  columnsBookGroupsReverse.set('group_name', 'groupName');
  columnsBookGroupsReverse.set('cover', 'cover');
  columnsBookGroupsReverse.set('sort_order', 'order');
  columnsBookGroupsReverse.set('enable_refresh', 'enableRefresh');
  columnsBookGroupsReverse.set('show', 'show');
  columnsBookGroupsReverse.set('book_sort', 'bookSort');
  columnsBookGroupsReverse.set('is_private', 'isPrivate');
  map.set('book_groups', columnsBookGroupsReverse);
  const columnsBookSourcesReverse: Map<string, string> = new Map<string, string>();
  columnsBookSourcesReverse.set('book_source_url', 'bookSourceUrl');
  columnsBookSourcesReverse.set('book_source_name', 'bookSourceName');
  columnsBookSourcesReverse.set('book_source_group', 'bookSourceGroup');
  columnsBookSourcesReverse.set('book_source_type', 'bookSourceType');
  columnsBookSourcesReverse.set('book_url_pattern', 'bookUrlPattern');
  columnsBookSourcesReverse.set('custom_order', 'customOrder');
  columnsBookSourcesReverse.set('enabled', 'enabled');
  columnsBookSourcesReverse.set('enabled_explore', 'enabledExplore');
  columnsBookSourcesReverse.set('js_lib', 'jsLib');
  columnsBookSourcesReverse.set('enabled_cookie_jar', 'enabledCookieJar');
  columnsBookSourcesReverse.set('concurrent_rate', 'concurrentRate');
  columnsBookSourcesReverse.set('header', 'header');
  columnsBookSourcesReverse.set('login_url', 'loginUrl');
  columnsBookSourcesReverse.set('login_ui', 'loginUi');
  columnsBookSourcesReverse.set('login_check_js', 'loginCheckJs');
  columnsBookSourcesReverse.set('cover_decode_js', 'coverDecodeJs');
  columnsBookSourcesReverse.set('book_source_comment', 'bookSourceComment');
  columnsBookSourcesReverse.set('variable_comment', 'variableComment');
  columnsBookSourcesReverse.set('last_update_time', 'lastUpdateTime');
  columnsBookSourcesReverse.set('respond_time', 'respondTime');
  columnsBookSourcesReverse.set('weight', 'weight');
  columnsBookSourcesReverse.set('explore_url', 'exploreUrl');
  columnsBookSourcesReverse.set('explore_screen', 'exploreScreen');
  columnsBookSourcesReverse.set('rule_explore', 'ruleExplore');
  columnsBookSourcesReverse.set('search_url', 'searchUrl');
  columnsBookSourcesReverse.set('rule_search', 'ruleSearch');
  columnsBookSourcesReverse.set('rule_book_info', 'ruleBookInfo');
  columnsBookSourcesReverse.set('rule_toc', 'ruleToc');
  columnsBookSourcesReverse.set('rule_content', 'ruleContent');
  columnsBookSourcesReverse.set('rule_review', 'ruleReview');
  columnsBookSourcesReverse.set('event_listener', 'eventListener');
  columnsBookSourcesReverse.set('custom_button', 'customButton');
  columnsBookSourcesReverse.set('homepage_modules', 'homepageModules');
  map.set('book_sources', columnsBookSourcesReverse);
  const columnsBookmarksReverse: Map<string, string> = new Map<string, string>();
  columnsBookmarksReverse.set('time', 'time');
  columnsBookmarksReverse.set('book_name', 'bookName');
  columnsBookmarksReverse.set('book_author', 'bookAuthor');
  columnsBookmarksReverse.set('book_url', 'bookUrl');
  columnsBookmarksReverse.set('chapter_index', 'chapterIndex');
  columnsBookmarksReverse.set('chapter_pos', 'chapterPos');
  columnsBookmarksReverse.set('chapter_name', 'chapterName');
  columnsBookmarksReverse.set('book_text', 'bookText');
  columnsBookmarksReverse.set('content', 'content');
  map.set('bookmarks', columnsBookmarksReverse);
  const columnsReplaceRulesReverse: Map<string, string> = new Map<string, string>();
  columnsReplaceRulesReverse.set('id', 'id');
  columnsReplaceRulesReverse.set('name', 'name');
  columnsReplaceRulesReverse.set('rule_group', 'group');
  columnsReplaceRulesReverse.set('pattern', 'pattern');
  columnsReplaceRulesReverse.set('replacement', 'replacement');
  columnsReplaceRulesReverse.set('scope', 'scope');
  columnsReplaceRulesReverse.set('scope_title', 'scopeTitle');
  columnsReplaceRulesReverse.set('scope_content', 'scopeContent');
  columnsReplaceRulesReverse.set('exclude_scope', 'excludeScope');
  columnsReplaceRulesReverse.set('is_enabled', 'isEnabled');
  columnsReplaceRulesReverse.set('is_regex', 'isRegex');
  columnsReplaceRulesReverse.set('timeout_millisecond', 'timeoutMillisecond');
  columnsReplaceRulesReverse.set('sort_order', 'sortOrder');
  map.set('replace_rules', columnsReplaceRulesReverse);
  const columnsTxtTocRulesReverse: Map<string, string> = new Map<string, string>();
  columnsTxtTocRulesReverse.set('id', 'id');
  columnsTxtTocRulesReverse.set('name', 'name');
  columnsTxtTocRulesReverse.set('chapter_rule', 'chapterRule');
  columnsTxtTocRulesReverse.set('volume_rule', 'volumeRule');
  columnsTxtTocRulesReverse.set('example', 'example');
  columnsTxtTocRulesReverse.set('serial_number', 'serialNumber');
  columnsTxtTocRulesReverse.set('enable', 'enable');
  map.set('txt_toc_rules', columnsTxtTocRulesReverse);
  const columnsBookMarkingsReverse: Map<string, string> = new Map<string, string>();
  map.set('book_markings', columnsBookMarkingsReverse);
  return map;
}

/** 上游表名 → 本端表名；非历史表不在表里，查不到就按上游表名直接使用。 */
export const LEGACY_TABLE_NAME_MAP: Map<string, string> = buildTableNameMap();

/** 本端表名 → (上游列 → 本端列)；value 为空表表示该表没有上游对应表。 */
export const LEGACY_COLUMN_MAP: Map<string, Map<string, string>> = buildColumnMap();

/** 本端表名 → (本端列 → 上游列)，与 LEGACY_COLUMN_MAP 逐对互逆。 */
export const LEGACY_COLUMN_MAP_REVERSE: Map<string, Map<string, string>> = buildReverseMap();
