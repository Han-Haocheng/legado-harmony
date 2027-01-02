// global_search_page.dart —— 全局搜索屏（#527；消费 search.book.run + search.book.addShelf +
// search.progress 事件 + search.history.list/save/delete + search.scope.groups/sources +
// rssSource.list + rss.article.listByOrigin + shelf.listBooks，registry 138）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/main/search/GlobalSearchScreen.ets（书籍/发现/订阅三域合并页）
//   entry/src/main/ets/ui/book/search/BookSearchRouteScreen.ets / BookSearchModel.ets /
//     BookSearchScreen.ets / SearchResultMerge.ets / ScopeSelectSheet.ets / SearchHistoryStore.ets
//   entry/src/main/ets/bridge/methods/SearchMethods.ets / RssMethods.ets / ShelfMethods.ets
// 路由：MainNavKey.ets:94 ROUTE_SEARCH='search' → '/search'；arguments = String 关键字 或
//   {key, scopeRaw}（MainNavKey.ets:222 SearchParam 同名形状）。
// 事件：BusHub.events 广播流（bus_hub.dart kBusTopics 已含 'search.progress'），init 订阅、dispose 取消。
//
// 契约（Dart typed client 见 bus/bus_typed.g.dart）：
//   search.book.run(keyword, page?, scope?:string[]) → 快返 {runId}；
//     search.progress 逐源 {runId,keyword,page,sourceUrl,sourceName,processedSources,totalSources,done:true,error,books}
//     + 整 run 终帧 {runId,keyword,page,totalSources,processedSources,succeededSources,failedSources,error}（帧级 done=true）
//   search.book.addShelf(book) → {bookUrl,added,status}（book=SearchBook 10 字段投影；status=added/exists）
//   search.history.list/save/delete(word) → {items:[{word,usage,lastUseTime}],total,nextCursor}
//   search.scope.groups → {items:[{name}],total,nextCursor}
//   search.scope.sources → {items:[{sourceUrl,name,group,enabled,customOrder,hasLoginUrl}],total,nextCursor}
//   rssSource.list(filter?, limit?, cursor?) → {items:[{sourceUrl,name,group,enabled}],total,nextCursor}
//   rss.article.listByOrigin(origin, sort?, limit?, cursor?) → {items:[{origin,link,title,sort,order,pubDate,description,image,group,read}],total,nextCursor}
//   shelf.listBooks() → Book[]（投影：bookUrl,name,author,coverUrl,latestChapterTitle,durChapterIndex,durChapterPos,group,type）
//
// 功能点映射（ArkTS 真源 → Flutter）：
//   1. 搜索输入/提交：顶部搜索框 + 搜索按钮（发现域搜索中变「停止」）；用户提交先 search.history.save，
//      再按当前域触发（书籍本地过滤 / 发现 search.book.run / 订阅本地文章检索）；空关键词清空本地结果并刷新历史。
//   2. 三域切换：顶部 SegmentedButton（书籍/发现/订阅），切到书籍/订阅时重读历史（同 ArkTS onSelect）；
//      历史栏只在书籍/订阅域渲染，发现域不显示（GlobalSearchScreen.ets:745-747）。
//   3. 搜索历史：search.history.list（limit=30）渲染 chips；点击回填并提交；× → search.history.delete
//      （回包整页更新）；「清空」二次确认后逐条 search.history.delete（契约无清空点，见缺口）。
//   4. 书籍域：shelf.listBooks 快照 + 关键词过滤 name/author 忽略大小写包含 + localRank 排序
//      （书名全等 > 书名前缀 > 其它）；短按阅读器 / 长按与「详情」→ /book；无命中提供「在发现源中搜索」。
//   5. 发现域：默认不挂载、不自动联网；范围条（全部书源/分组/书源 多选互斥，Scope 弹层）+ 已选 chips；
//      search.book.run + search.progress 逐源进度（n/total）与结果：多源合并（name+author / 同 bookUrl）、
//      搜索优先级排序（精确 > 分类 > 包含 > 其它，前三档按源数降序）、按主源分组 sections（可折叠）、
//      失败源折叠面板、加载更多（page+1，上限 10 页）、停止（作废 runId 后续事件，契约无取消）、
//      空态/重新搜索/范围提示、书架态（加书架/已在书架/书城有同名书）；结果行尾三段态按钮与详情弹框
//      「加入书架」→ search.book.addShelf，回包 added/status 决定成功/已在书架 SnackBar（失败带 arktsCode），
//      写后本地置书架态 + 回读 shelf.listBooks 刷新。
//   6. 订阅域：rssSource.list 全量分页 → 逐源 rss.article.listByOrigin 全量分页 → title/description 包含匹配，
//      显示命中 X / Y 篇 + 列表；点击弹文章详情（标题/源/链接 + 复制链接）。
//   7. 空态/加载/失败：boot LoadingView/ErrorView（retry）、书架错误行、范围空提示、订阅错误、RPC 错误透传。
//   8. 入口参数：String 关键字或 {key, scopeRaw}；带 scopeRaw → 发现域（解析 JSON/旧格式范围串），
//      直接挂发现域搜索且不写搜索历史（同 ArkTS mountDiscover，GlobalSearchScreen.ets:160-166）。
//   9. 读数行 globalSearchReadout：phase/domain/committed/history/scope/进度/结果/rss/最近动作。
//
// 缺口与取舍（如实登记、不伪造）：
//   - search.book.addShelf 回包只有 {bookUrl,added,status}、不带已在书架时的既有书名 → 「已在书架」提示
//     用当前结果行的书名（ArkTS BookShelfAddResult.existingName 在桥面未投影）。
//   - search.book.run 无取消契约 → 「停止」只作废本地 runId 的后续事件（同 ArkTS token 语义），不中止后端。
//   - 清空历史无批量契约 → 逐条 search.history.delete（先分页取全量词）。
//   - shelf.listBooks 只投影 9 字段：书籍域只能按 name/author 匹配（ArkTS 五字段含 originName/kind/customTag），
//     结果行不显示 originName。
//   - rss.article.listByOrigin 不返回 content/type：订阅域只按 title/description 匹配（ArkTS 含 content），
//     结果行不显示图片/视频类型标记。
//   - 发现域「打开书籍详情」：/book 只读书架书（shelf.getBook）→ 非书架书只在页内弹详情（页内可「加入书架」），
//     在架书可跳 /book。
//   - 订阅结果打开：网页查看 web/view 未迁 Flutter → 弹框展示链接 + 复制链接。
//   - 书籍域非正文类型：听书已迁 Flutter（/book/audio/play）；漫画/视频阅读器未迁 Flutter → 提示走 ArkTS 侧，不跳空路由。
//   - AppStorage 'searchEntryDomain' 入口域在 Flutter 无对应 → 默认书籍域（带 scopeRaw 时发现域）。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

// 统一分页信封（BusPage.ets）：limit 默认 50、上限 200；cursor 是不透明串，原样回传。
const int _kPageLimit = 200;
// 搜索历史展示上限（SearchHistoryStore.ets HISTORY_LIMIT = 30）。
const int _kHistoryLimit = 30;
// 翻页上限（BookSearchModel.ets MAX_SEARCH_PAGE = 10）。
const int _kMaxSearchPage = 10;
const String _kAllSourceLabel = '全部书源';
const String _kUnknownSourceLabel = '未知书源';
const int _kShelfInShelf = 1;
const int _kShelfSameNameAuthor = 2;
const int _kBookTypeVideo = 0x4;
const int _kBookTypeAudio = 0x20;
const int _kBookTypeImage = 0x40;

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return fallback;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return '';
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

class _SearchKeyword {
  const _SearchKeyword(this.word, this.usage, this.lastUseTime);

  factory _SearchKeyword.fromMap(Map<String, Object?> map) {
    return _SearchKeyword(
      _asString(map['word']),
      _asInt(map['usage']),
      _asInt(map['lastUseTime']),
    );
  }

  final String word;
  final int usage;
  final int lastUseTime;
}

class _ShelfBook {
  const _ShelfBook({
    required this.bookUrl,
    required this.name,
    required this.author,
    required this.latestChapterTitle,
    required this.type,
    required this.group,
  });

  factory _ShelfBook.fromMap(Map<String, Object?> map) {
    return _ShelfBook(
      bookUrl: _asString(map['bookUrl']),
      name: _asString(map['name']),
      author: _asString(map['author']),
      latestChapterTitle: _asString(map['latestChapterTitle']),
      type: _asInt(map['type']),
      group: _asInt(map['group']),
    );
  }

  final String bookUrl;
  final String name;
  final String author;
  final String latestChapterTitle;
  final int type;
  final int group;
}

class _ScopeSource {
  const _ScopeSource({
    required this.sourceUrl,
    required this.name,
    required this.group,
    required this.enabled,
    required this.customOrder,
  });

  factory _ScopeSource.fromMap(Map<String, Object?> map) {
    return _ScopeSource(
      sourceUrl: _asString(map['sourceUrl']),
      name: _asString(map['name']),
      group: _asString(map['group']),
      enabled: map['enabled'] == true,
      customOrder: _asInt(map['customOrder']),
    );
  }

  final String sourceUrl;
  final String name;
  final String group;
  final bool enabled;
  final int customOrder;

  String get label => name.trim().isNotEmpty ? name.trim() : sourceUrl;
}

class _SearchBook {
  const _SearchBook({
    required this.name,
    required this.author,
    required this.kind,
    required this.intro,
    required this.coverUrl,
    required this.lastChapter,
    required this.wordCount,
    required this.bookUrl,
    required this.origin,
    required this.originName,
  });

  factory _SearchBook.fromMap(Map<String, Object?> map) {
    return _SearchBook(
      name: _asString(map['name']),
      author: _asString(map['author']),
      kind: _asString(map['kind']),
      intro: _asString(map['intro']),
      coverUrl: _asString(map['coverUrl']),
      lastChapter: _asString(map['lastChapter']),
      wordCount: _asString(map['wordCount']),
      bookUrl: _asString(map['bookUrl']),
      origin: _asString(map['origin']),
      originName: _asString(map['originName']),
    );
  }

  final String name;
  final String author;
  final String kind;
  final String intro;
  final String coverUrl;
  final String lastChapter;
  final String wordCount;
  final String bookUrl;
  final String origin;
  final String originName;
}

class _SearchItem {
  _SearchItem(this.book, this.origins, this.originNames);

  final _SearchBook book;
  final List<String> origins;
  final List<String> originNames;
  int shelfState = 0;
}

class _SourceSection {
  _SourceSection(this.origin, this.sourceName, this.items);

  final String origin;
  final String sourceName;
  final List<_SearchItem> items;
}

class _SourceFailure {
  const _SourceFailure(this.sourceUrl, this.sourceName, this.message);

  final String sourceUrl;
  final String sourceName;
  final String message;
}

class _RankedItem {
  const _RankedItem(this.index, this.item);

  final int index;
  final _SearchItem item;
}

class _IndexedShelfBook {
  const _IndexedShelfBook(this.index, this.book, this.rank);

  final int index;
  final _ShelfBook book;
  final int rank;
}

class _RssSource {
  const _RssSource(this.sourceUrl, this.name);

  final String sourceUrl;
  final String name;
}

class _RssHit {
  const _RssHit({
    required this.origin,
    required this.originName,
    required this.title,
    required this.link,
  });

  final String origin;
  final String originName;
  final String title;
  final String link;
}

class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({super.key});

  static const Key keyBack = Key('globalSearchBack');
  static const Key keyReadout = Key('globalSearchReadout');
  static const Key keyQuery = Key('globalSearchQuery');
  static const Key keySubmit = Key('globalSearchSubmit');
  static const Key keyDomain = Key('globalSearchDomain');
  static const Key keyRefresh = Key('globalSearchRefresh');
  static const Key keyScopeDisplay = Key('globalSearchScopeDisplay');
  static const Key keyScopeChange = Key('globalSearchScopeChange');
  static const Key keyScopeSheet = Key('globalSearchScopeSheet');
  static const Key keyScopeAll = Key('globalSearchScopeAll');
  static const Key keyScopeDone = Key('globalSearchScopeDone');
  static const Key keyHistoryClear = Key('globalSearchHistoryClear');
  static const Key keyClearHistoryDialog = Key('globalSearchClearHistoryDialog');
  static const Key keyClearHistoryCancel = Key('globalSearchClearHistoryCancel');
  static const Key keyClearHistoryConfirm = Key('globalSearchClearHistoryConfirm');
  static const Key keyDiscoverStart = Key('globalSearchDiscoverStart');
  static const Key keyProgress = Key('globalSearchProgress');
  static const Key keyRunError = Key('globalSearchRunError');
  static const Key keyResubmit = Key('globalSearchResubmit');
  static const Key keySelectAllScope = Key('globalSearchSelectAllScope');
  static const Key keyFailurePanel = Key('globalSearchFailurePanel');
  static const Key keyFailureToggle = Key('globalSearchFailureToggle');
  static const Key keyLoadMore = Key('globalSearchLoadMore');
  static const Key keyRssStart = Key('globalSearchRssStart');
  static const Key keyRssError = Key('globalSearchRssError');
  static const Key keyRssHitDialog = Key('globalSearchRssHitDialog');
  static const Key keyRssHitCopy = Key('globalSearchRssHitCopy');
  static const Key keyDiscoverBookDialog = Key('globalSearchDiscoverBookDialog');
  static const Key keyDiscoverBookOpenShelf = Key('globalSearchDiscoverBookOpenShelf');
  static const Key keyDiscoverBookAddShelf = Key('globalSearchDiscoverBookAddShelf');

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;
  StreamSubscription<BusEvent>? _sub;

  final TextEditingController _searchController = TextEditingController();
  String _domain = 'books';
  String _committed = '';
  String _lastAction = '';

  String _initialKeyword = '';
  String _initialScopeRaw = '';
  bool _initialApplied = false;

  // 搜索历史
  List<_SearchKeyword> _history = <_SearchKeyword>[];
  int _historyTotal = 0;
  bool _historyBusy = false;
  String _historyError = '';

  // 书籍域（本地书架快照）
  List<_ShelfBook> _allBooks = <_ShelfBook>[];
  bool _booksLoading = false;
  String _bookLoadError = '';

  // 搜索范围（发现域）
  List<String> _groups = <String>[];
  List<_ScopeSource> _scopeSources = <_ScopeSource>[];
  bool _scopeAll = true;
  final Set<String> _selectedGroups = <String>{};
  final Map<String, String> _selectedSources = <String, String>{};
  String _scopeLoadError = '';

  // 发现域 run 状态
  bool _discoverMounted = false;
  bool _isSearching = false;
  bool _manualStop = false;
  int _currentPage = 0;
  bool _hasMore = true;
  String? _runId;
  int _runEpoch = 0;
  int _processedSources = 0;
  int _totalSources = 0;
  int _succeededSources = 0;
  int _failedSources = 0;
  int _pageCountBefore = 0;
  String? _runError;
  String? _scopeEmptyHint;
  final Map<String, _SearchItem> _results = <String, _SearchItem>{};
  final Map<String, String> _bookUrlIndex = <String, String>{};
  final List<_SourceFailure> _failures = <_SourceFailure>[];
  final List<BusEvent> _pendingEvents = <BusEvent>[];
  List<_SourceSection> _sections = <_SourceSection>[];
  final Set<String> _collapsedSections = <String>{};
  bool _failExpanded = false;
  // 加书架（search.book.addShelf）进行中的 bookUrl（防连点；回包到达后移除）
  final Set<String> _shelfBusyUrls = <String>{};

  // 订阅域
  bool _rssSearching = false;
  bool _rssDone = false;
  String _rssKeyword = '';
  int _rssScanned = 0;
  String? _rssError;
  List<_RssHit> _rssHits = <_RssHit>[];
  int _rssEpoch = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _initialKeyword = args;
    } else if (args is Map) {
      _initialKeyword = _asString(args['key']);
      _initialScopeRaw = _asString(args['scopeRaw']);
    }
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(onPhase: (String phase, String detail) {
        if (!mounted) {
          return;
        }
        setState(() {
          if (_phase != 'ready') {
            _phase = phase;
            _detail = detail;
          }
        });
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _detail = error.toString();
        _bootError = error;
      });
      return;
    }
    if (!mounted) {
      return;
    }
    if (hub.phase != 'ready') {
      setState(() {
        _phase = hub.phase;
        _detail = hub.detail;
        _bootError = null;
      });
      return;
    }
    try {
      await hub.ensureSubscribed();
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _detail = 'subscribe failed: $error';
        });
      }
    }
    if (!mounted) {
      return;
    }
    await _sub?.cancel();
    _sub = hub.events.listen(_onEvent);
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = 'ready';
      _detail = hub.detail;
      _bootError = null;
    });
    await _loadHistory();
    await _loadBooks();
    await _loadScopeData();
    if (!mounted) {
      return;
    }
    await _applyInitialArgs();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  Future<void> _refresh() async {
    if (_phase != 'ready') {
      return;
    }
    setState(() {
      _lastAction = '刷新 → 重读历史/书架/范围';
    });
    await _loadHistory();
    await _loadBooks();
    await _loadScopeData();
  }

  Future<void> _loadHistory() async {
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .searchHistoryList(limit: _kHistoryLimit);
      if (!mounted) {
        return;
      }
      setState(() {
        _applyHistoryPage(page);
        _historyError = '';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _historyError = '${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _historyError = '$error';
      });
    }
  }

  void _applyHistoryPage(Map<String, Object?> page) {
    _history = BusClient.asMapList(page['items']).map(_SearchKeyword.fromMap).toList();
    _historyTotal = _asInt(page['total']);
  }

  Future<void> _loadBooks() async {
    if (_booksLoading) {
      return;
    }
    setState(() {
      _booksLoading = true;
    });
    try {
      final List<Map<String, Object?>> rows = await BusHub.instance.client.shelfListBooks();
      if (!mounted) {
        return;
      }
      setState(() {
        _allBooks = rows.map(_ShelfBook.fromMap).toList();
        _bookLoadError = '';
        _booksLoading = false;
        _rebuildResults();
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _booksLoading = false;
        _bookLoadError = '${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _booksLoading = false;
        _bookLoadError = '$error';
      });
    }
  }

  Future<void> _loadScopeData() async {
    final BusClient client = BusHub.instance.client;
    try {
      final List<String> groups = <String>[];
      String? cursor;
      for (int i = 0; i < 100; i++) {
        final Map<String, Object?> page = await client.searchScopeGroups(
          limit: _kPageLimit,
          cursor: cursor,
        );
        for (final Map<String, Object?> row in BusClient.asMapList(page['items'])) {
          final String name = _asString(row['name']);
          if (name.isNotEmpty) {
            groups.add(name);
          }
        }
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null) {
          break;
        }
      }
      final List<_ScopeSource> sources = <_ScopeSource>[];
      cursor = null;
      for (int i = 0; i < 100; i++) {
        final Map<String, Object?> page = await client.searchScopeSources(
          limit: _kPageLimit,
          cursor: cursor,
        );
        for (final Map<String, Object?> row in BusClient.asMapList(page['items'])) {
          final _ScopeSource source = _ScopeSource.fromMap(row);
          if (source.sourceUrl.isNotEmpty) {
            sources.add(source);
          }
        }
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null) {
          break;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _groups = groups;
        _scopeSources = sources;
        _scopeLoadError = '';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _scopeLoadError = '${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _scopeLoadError = '$error';
      });
    }
  }

  Future<void> _applyInitialArgs() async {
    if (_initialApplied) {
      return;
    }
    _initialApplied = true;
    final String key = _initialKeyword.trim();
    final String rawScope = _initialScopeRaw.trim();
    if (rawScope.isNotEmpty) {
      setState(() {
        _applyScopeRaw(rawScope);
        _domain = 'discover';
        _discoverMounted = true;
        _lastAction = '带范围入口 → 发现域';
      });
    }
    if (key.isNotEmpty) {
      _searchController.text = key;
      await _submit(saveHistory: rawScope.isEmpty);
    } else if (rawScope.isNotEmpty && mounted) {
      setState(() {});
    }
  }

  Future<void> _submit({bool saveHistory = true}) async {
    if (_phase != 'ready') {
      return;
    }
    final String key = _searchController.text.trim();
    setState(() {
      _committed = key;
      _scopeEmptyHint = null;
    });
    if (key.isEmpty) {
      setState(() {
        _rssHits = <_RssHit>[];
        _rssDone = false;
        _rssKeyword = '';
        _rssScanned = 0;
        _rssError = null;
        _manualStop = false;
        _lastAction = '空关键词提交 → 清空本地结果并刷新历史';
      });
      await _loadHistory();
      return;
    }
    if (saveHistory) {
      try {
        final Map<String, Object?> page = await BusHub.instance.client
            .searchHistorySave(word: key, limit: _kHistoryLimit);
        if (mounted) {
          setState(() {
            _applyHistoryPage(page);
            _historyError = '';
          });
        }
      } on BusException catch (error) {
        if (!mounted) {
          return;
        }
        setState(() {
          _lastAction = '搜索历史写入失败：${error.message}（${error.arktsCode}）';
        });
        _showMessage('搜索历史写入失败：${error.message}');
      } catch (error) {
        if (!mounted) {
          return;
        }
        setState(() {
          _lastAction = '搜索历史写入失败：$error';
        });
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _lastAction = '提交「$key」→ $_domain';
    });
    if (_domain == 'rss') {
      await _startRssSearch(key);
    } else if (_domain == 'discover') {
      _discoverMounted = true;
      await _startDiscoverSearch(key, 1, reset: true);
    }
  }

  Future<void> _mountDiscover() async {
    final String key = _committed.trim();
    setState(() {
      _domain = 'discover';
      _discoverMounted = true;
      _lastAction = '切到发现域';
    });
    if (key.isNotEmpty) {
      await _startDiscoverSearch(key, 1, reset: true);
    }
  }

  void _useHistory(String word) {
    _searchController.text = word;
    unawaited(_submit());
  }

  Future<void> _deleteHistory(String word) async {
    if (_historyBusy) {
      return;
    }
    setState(() {
      _historyBusy = true;
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .searchHistoryDelete(word: word, limit: _kHistoryLimit);
      if (!mounted) {
        return;
      }
      setState(() {
        _applyHistoryPage(page);
        _historyError = '';
        _lastAction = '删除历史「$word」';
        _historyBusy = false;
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _historyBusy = false;
        _historyError = '${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _historyBusy = false;
        _historyError = '$error';
      });
    }
  }

  Future<List<String>> _fetchAllHistoryWords() async {
    final List<String> words = <String>[];
    String? cursor;
    for (int i = 0; i < 100; i++) {
      final Map<String, Object?> page = await BusHub.instance.client
          .searchHistoryList(limit: _kPageLimit, cursor: cursor);
      for (final Map<String, Object?> row in BusClient.asMapList(page['items'])) {
        final String word = _asString(row['word']);
        if (word.isNotEmpty) {
          words.add(word);
        }
      }
      cursor = _asCursor(page['nextCursor']);
      if (cursor == null) {
        break;
      }
    }
    return words;
  }

  Future<void> _clearHistory() async {
    if (_historyBusy) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: GlobalSearchPage.keyClearHistoryDialog,
        title: const Text('清空搜索历史'),
        content: const Text('搜索历史会全部删除，无法恢复'),
        actions: <Widget>[
          TextButton(
            key: GlobalSearchPage.keyClearHistoryCancel,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: GlobalSearchPage.keyClearHistoryConfirm,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _historyBusy = true;
    });
    try {
      final List<String> words = await _fetchAllHistoryWords();
      for (final String word in words) {
        await BusHub.instance.client.searchHistoryDelete(word: word, limit: _kHistoryLimit);
      }
      if (!mounted) {
        return;
      }
      await _loadHistory();
      if (!mounted) {
        return;
      }
      setState(() {
        _historyBusy = false;
        _lastAction = '清空历史 ${words.length} 条（逐条 search.history.delete，契约无清空点）';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _historyBusy = false;
        _historyError = '清空历史失败：${error.message}（${error.arktsCode}）';
      });
      await _loadHistory();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _historyBusy = false;
        _historyError = '清空历史失败：$error';
      });
    }
  }

  // ------------------------------------------------------------ 范围选择

  List<String> _selectedScopeNames() {
    if (_selectedGroups.isNotEmpty) {
      return _selectedGroups.toList();
    }
    if (_selectedSources.isNotEmpty) {
      return _selectedSources.values.toList();
    }
    return <String>[];
  }

  String _scopeDisplay() {
    if (_selectedGroups.isNotEmpty) {
      return _selectedGroups.join('、');
    }
    if (_selectedSources.isNotEmpty) {
      return _selectedSources.values.join('、');
    }
    return _kAllSourceLabel;
  }

  List<String>? _scopeArg() {
    if (_selectedGroups.isNotEmpty) {
      return _selectedGroups.toList();
    }
    if (_selectedSources.isNotEmpty) {
      return _selectedSources.keys.toList();
    }
    return null;
  }

  void _selectAllScope() {
    _selectedGroups.clear();
    _selectedSources.clear();
    _scopeAll = true;
  }

  void _toggleGroup(String name) {
    if (_selectedGroups.contains(name)) {
      _selectedGroups.remove(name);
    } else {
      _selectedGroups.add(name);
    }
    _selectedSources.clear();
    _scopeAll = _selectedGroups.isEmpty;
  }

  void _toggleSource(String url, String name) {
    if (_selectedSources.containsKey(url)) {
      _selectedSources.remove(url);
    } else {
      _selectedSources[url] = name.trim().isNotEmpty ? name.trim() : url;
    }
    _selectedGroups.clear();
    _scopeAll = _selectedSources.isEmpty;
  }

  void _removeScopeItem(String name) {
    if (_selectedGroups.contains(name)) {
      _selectedGroups.remove(name);
    } else {
      final List<String> toRemove = _selectedSources.entries
          .where((MapEntry<String, String> entry) => entry.value == name)
          .map((MapEntry<String, String> entry) => entry.key)
          .toList();
      for (final String url in toRemove) {
        _selectedSources.remove(url);
      }
    }
    _scopeAll = _selectedGroups.isEmpty && _selectedSources.isEmpty;
  }

  // 解析 SearchParam.scopeRaw（BookSearchScope.ets：JSON 优先，旧格式 name::url 全为源才按源）。
  void _applyScopeRaw(String raw) {
    final String text = raw.trim();
    if (text.isEmpty) {
      _selectAllScope();
      return;
    }
    final List<String> groups = <String>[];
    final Map<String, String> sources = <String, String>{};
    bool parsed = false;
    if (text.startsWith('{') && text.endsWith('}')) {
      try {
        final Object? decoded = jsonDecode(text);
        if (decoded is Map) {
          final Object? type = decoded['type'];
          if (type == 'source') {
            final Object? rawSources = decoded['sources'];
            if (rawSources is List) {
              for (final Object? element in rawSources) {
                if (element is Map) {
                  final String url = _asString(element['url']);
                  if (url.trim().isEmpty) {
                    continue;
                  }
                  final String name = _asString(element['name']);
                  sources[url] = name.trim().isNotEmpty ? name.trim() : url;
                }
              }
              parsed = true;
            }
          } else if (type == 'group') {
            final Object? rawGroups = decoded['groups'];
            if (rawGroups is List) {
              for (final Object? element in rawGroups) {
                if (element == null) {
                  continue;
                }
                final String name = element.toString();
                if (name.trim().isNotEmpty) {
                  groups.add(name);
                }
              }
              parsed = true;
            }
          }
        }
      } catch (error) {
        parsed = false;
      }
    }
    if (!parsed) {
      final List<String> rawItems = <String>[];
      for (final String part in text.split(',')) {
        if (part.trim().isNotEmpty) {
          rawItems.add(part);
        }
      }
      final List<MapEntry<String, String>> legacySources = <MapEntry<String, String>>[];
      for (final String item in rawItems) {
        final int splitIndex = item.indexOf('::');
        if (splitIndex <= 0 || splitIndex >= item.length - 2) {
          continue;
        }
        legacySources.add(MapEntry<String, String>(
          item.substring(0, splitIndex),
          item.substring(splitIndex + 2),
        ));
      }
      if (rawItems.isNotEmpty && legacySources.length == rawItems.length) {
        for (final MapEntry<String, String> entry in legacySources) {
          sources[entry.key] = entry.value;
        }
      } else {
        for (final String part in text.split(',')) {
          final String name = part.trim();
          if (name.isNotEmpty) {
            groups.add(name);
          }
        }
      }
    }
    _selectedGroups
      ..clear()
      ..addAll(groups);
    _selectedSources
      ..clear()
      ..addAll(sources);
    _scopeAll = _selectedGroups.isEmpty && _selectedSources.isEmpty;
  }

  Future<void> _openScopeSheet() async {
    if (_scopeLoadError.isNotEmpty) {
      await _loadScopeData();
    }
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(context);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 8),
                child: Column(
                  key: GlobalSearchPage.keyScopeSheet,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const SizedBox(width: 16),
                        Expanded(child: Text('搜索范围', style: theme.textTheme.titleMedium)),
                        TextButton(
                          key: GlobalSearchPage.keyScopeDone,
                          onPressed: () => Navigator.of(sheetContext).pop(),
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: <Widget>[
                          CheckboxListTile(
                            key: GlobalSearchPage.keyScopeAll,
                            title: const Text('全部书源'),
                            value: _scopeAll,
                            onChanged: (bool? value) {
                              setState(() {
                                _selectAllScope();
                                _lastAction = '范围 → 全部书源';
                              });
                              setSheetState(() {});
                            },
                          ),
                          if (_scopeLoadError.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                              child: Text(
                                '范围读取失败：$_scopeLoadError',
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                              ),
                            ),
                          if (_groups.isNotEmpty) ...<Widget>[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                              child: Text(
                                '按分组',
                                style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                            for (final String group in _groups)
                              CheckboxListTile(
                                key: Key('globalSearchScopeGroup-$group'),
                                dense: true,
                                title: Text(group, maxLines: 1, overflow: TextOverflow.ellipsis),
                                value: _selectedGroups.contains(group),
                                onChanged: (bool? value) {
                                  setState(() {
                                    _toggleGroup(group);
                                    _lastAction = '范围切换分组 $group → ${_scopeDisplay()}';
                                  });
                                  setSheetState(() {});
                                },
                              ),
                          ],
                          if (_scopeSources.isNotEmpty) ...<Widget>[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                              child: Text(
                                '按书源',
                                style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                            for (final _ScopeSource source in _scopeSources)
                              CheckboxListTile(
                                key: Key('globalSearchScopeSource-${source.sourceUrl}'),
                                dense: true,
                                title: Text(source.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                                value: _selectedSources.containsKey(source.sourceUrl),
                                onChanged: (bool? value) {
                                  setState(() {
                                    _toggleSource(source.sourceUrl, source.label);
                                    _lastAction = '范围切换书源 ${source.label} → ${_scopeDisplay()}';
                                  });
                                  setSheetState(() {});
                                },
                              ),
                          ],
                          if (_groups.isEmpty && _scopeSources.isEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
                              child: Text(
                                '还没有书源分组或启用中的书源',
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ------------------------------------------------------------ 发现域（search.book.run + search.progress）

  String _sourceNameOf(String url) {
    final String trimmed = url.trim();
    if (trimmed.isEmpty) {
      return _kUnknownSourceLabel;
    }
    for (final _ScopeSource source in _scopeSources) {
      if (source.sourceUrl == url) {
        return source.label;
      }
    }
    return trimmed;
  }

  String _resolveSourceName(String sourceUrl, String eventName) {
    final String trimmed = eventName.trim();
    if (trimmed.isNotEmpty) {
      return trimmed;
    }
    return _sourceNameOf(sourceUrl);
  }

  void _onEvent(BusEvent event) {
    if (event.topic != 'search.progress') {
      return;
    }
    final String runId = _asString(event.payload['runId']);
    if (_runId == null) {
      if (_isSearching) {
        _pendingEvents.add(event);
      }
      return;
    }
    if (runId != _runId) {
      return;
    }
    _applyProgress(event);
  }

  void _applyProgress(BusEvent event) {
    if (!mounted) {
      return;
    }
    final Map<String, Object?> payload = event.payload;
    if (event.done) {
      setState(() {
        _totalSources = _asInt(payload['totalSources'], _totalSources);
        _processedSources = _asInt(payload['processedSources'], _processedSources);
        _succeededSources = _asInt(payload['succeededSources'], _succeededSources);
        _failedSources = _asInt(payload['failedSources'], _failedSources);
        final String terminalError = _asString(payload['error']);
        if (terminalError.isNotEmpty) {
          _runError = terminalError;
        }
        _isSearching = false;
        _hasMore = _results.length > _pageCountBefore;
        if (_results.isEmpty && !_scopeAll) {
          _scopeEmptyHint = _scopeDisplay();
        }
        _rebuildResults();
        _lastAction = '终帧 runId=${_asString(payload['runId'])}：成功 $_succeededSources / 失败 $_failedSources'
            '${terminalError.isNotEmpty ? ' / 错误：$terminalError' : ''}';
      });
      return;
    }
    final String sourceUrl = _asString(payload['sourceUrl']);
    final String sourceName = _resolveSourceName(sourceUrl, _asString(payload['sourceName']));
    final String sourceError = _asString(payload['error']);
    final List<_SearchBook> books =
        BusClient.asMapList(payload['books']).map(_SearchBook.fromMap).toList();
    setState(() {
      _processedSources = _asInt(payload['processedSources'], _processedSources);
      _totalSources = _asInt(payload['totalSources'], _totalSources);
      if (sourceError.isNotEmpty) {
        _failedSources += 1;
        _failures.add(_SourceFailure(sourceUrl, sourceName, sourceError));
        _lastAction = '逐源 $sourceName 失败：$sourceError';
      } else {
        _succeededSources += 1;
        _mergeBooks(books);
        _lastAction = '逐源 $sourceName 完成：${books.length} 本';
      }
      _rebuildResults();
    });
  }

  void _mergeBooks(List<_SearchBook> books) {
    for (final _SearchBook book in books) {
      final String key = '${book.name}\u0000${book.author}';
      final String? existingUrlKey = _bookUrlIndex[book.bookUrl];
      if (existingUrlKey != null && existingUrlKey != key) {
        final _SearchItem? existing = _results[existingUrlKey];
        if (existing != null) {
          _addOrigin(existing, book.origin, _sourceNameOf(book.origin));
          continue;
        }
      }
      final _SearchItem? current = _results[key];
      if (current == null) {
        final _SearchItem item = _SearchItem(
          book,
          <String>[book.origin],
          <String>[_sourceNameOf(book.origin)],
        );
        _results[key] = item;
        _bookUrlIndex[book.bookUrl] = key;
      } else {
        _addOrigin(current, book.origin, _sourceNameOf(book.origin));
      }
    }
  }

  void _addOrigin(_SearchItem item, String origin, String originName) {
    if (origin.isEmpty) {
      return;
    }
    if (item.origins.contains(origin)) {
      return;
    }
    item.origins.add(origin);
    item.originNames.add(originName);
  }

  void _rebuildResults() {
    final Set<String> shelfUrls = _allBooks
        .map((_ShelfBook book) => book.bookUrl)
        .where((String url) => url.isNotEmpty)
        .toSet();
    final Set<String> shelfNames = _allBooks
        .map((_ShelfBook book) => '${book.name.trim().toLowerCase()}\u0000${book.author.trim().toLowerCase()}')
        .toSet();
    final List<_SearchItem> items = _results.values.toList();
    for (final _SearchItem item in items) {
      item.shelfState = _resolveShelfState(item.book, shelfUrls, shelfNames);
    }
    final String keyword = _committed.trim().toLowerCase();
    final List<_RankedItem> equalBooks = <_RankedItem>[];
    final List<_RankedItem> tagsBooks = <_RankedItem>[];
    final List<_RankedItem> containsBooks = <_RankedItem>[];
    final List<_RankedItem> otherBooks = <_RankedItem>[];
    for (int i = 0; i < items.length; i++) {
      final _SearchItem item = items[i];
      final _SearchBook book = item.book;
      final String lowerName = book.name.toLowerCase();
      final String lowerAuthor = book.author.toLowerCase();
      if (lowerName == keyword || lowerAuthor == keyword) {
        equalBooks.add(_RankedItem(i, item));
      } else if (book.kind.trim().isNotEmpty && book.kind.toLowerCase().contains(keyword)) {
        tagsBooks.add(_RankedItem(i, item));
      } else if (lowerName.contains(keyword) || lowerAuthor.contains(keyword)) {
        containsBooks.add(_RankedItem(i, item));
      } else {
        otherBooks.add(_RankedItem(i, item));
      }
    }
    int byCountThenIndex(_RankedItem left, _RankedItem right) {
      final int countCmp = right.item.origins.length.compareTo(left.item.origins.length);
      return countCmp != 0 ? countCmp : left.index.compareTo(right.index);
    }
    equalBooks.sort(byCountThenIndex);
    tagsBooks.sort(byCountThenIndex);
    containsBooks.sort(byCountThenIndex);
    final List<_SearchItem> sorted = <_SearchItem>[
      ...equalBooks.map((_RankedItem ranked) => ranked.item),
      ...tagsBooks.map((_RankedItem ranked) => ranked.item),
      ...containsBooks.map((_RankedItem ranked) => ranked.item),
      ...otherBooks.map((_RankedItem ranked) => ranked.item),
    ];
    final List<_SourceSection> sections = <_SourceSection>[];
    final Map<String, int> indexByOrigin = <String, int>{};
    for (final _SearchItem item in sorted) {
      final String origin = item.book.origin;
      final int? existing = indexByOrigin[origin];
      if (existing != null) {
        sections[existing].items.add(item);
        continue;
      }
      String sourceName = item.book.originName.trim();
      if (sourceName.isEmpty) {
        sourceName = origin.trim();
      }
      if (sourceName.isEmpty) {
        sourceName = _kUnknownSourceLabel;
      }
      indexByOrigin[origin] = sections.length;
      sections.add(_SourceSection(origin, sourceName, <_SearchItem>[item]));
    }
    _sections = sections;
  }

  int _resolveShelfState(_SearchBook book, Set<String> shelfUrls, Set<String> shelfNames) {
    if (shelfUrls.contains(book.bookUrl)) {
      return _kShelfInShelf;
    }
    final String key = '${book.name.trim().toLowerCase()}\u0000${book.author.trim().toLowerCase()}';
    if (shelfNames.contains(key)) {
      return _kShelfSameNameAuthor;
    }
    return 0;
  }

  Future<void> _startDiscoverSearch(String keyword, int page, {required bool reset}) async {
    if (_phase != 'ready') {
      return;
    }
    final int epoch = ++_runEpoch;
    final List<String>? scopeArg = _scopeArg();
    setState(() {
      if (reset) {
        _results.clear();
        _bookUrlIndex.clear();
        _sections = <_SourceSection>[];
        _collapsedSections.clear();
        _hasMore = true;
        _failExpanded = false;
      }
      _failures.clear();
      _runError = null;
      _scopeEmptyHint = null;
      _manualStop = false;
      _pageCountBefore = _results.length;
      _currentPage = page;
      _isSearching = true;
      _processedSources = 0;
      _totalSources = 0;
      _succeededSources = 0;
      _failedSources = 0;
      _runId = null;
      _pendingEvents.clear();
      _lastAction = 'search.book.run「$keyword」page=$page 发起';
    });
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .searchBookRun(keyword: keyword, page: page, scope: scopeArg);
      if (!mounted || epoch != _runEpoch) {
        return;
      }
      final String runId = _asString(ack['runId']);
      setState(() {
        _runId = runId;
        _lastAction = 'search.book.run「$keyword」page=$page → runId=$runId';
      });
      final List<BusEvent> buffered = _pendingEvents
          .where((BusEvent event) => _asString(event.payload['runId']) == runId)
          .toList();
      _pendingEvents.clear();
      for (final BusEvent event in buffered) {
        if (!mounted || _runId != runId) {
          break;
        }
        _applyProgress(event);
      }
    } on BusException catch (error) {
      if (!mounted || epoch != _runEpoch) {
        return;
      }
      setState(() {
        _isSearching = false;
        _runError = '搜索失败：${error.message}（${error.arktsCode}）';
        _hasMore = false;
        _lastAction = 'search.book.run 失败：${error.message}（${error.arktsCode}）';
      });
      _showMessage('搜索失败：${error.message}');
    } catch (error) {
      if (!mounted || epoch != _runEpoch) {
        return;
      }
      setState(() {
        _isSearching = false;
        _runError = '搜索失败：$error';
        _hasMore = false;
        _lastAction = 'search.book.run 失败：$error';
      });
    }
  }

  Future<void> _stopDiscover() async {
    _runEpoch += 1;
    setState(() {
      _runId = null;
      _pendingEvents.clear();
      _isSearching = false;
      _manualStop = true;
      _lastAction = '停止搜索（作废当前 run 后续事件，契约无取消）';
    });
  }

  Future<void> _loadMore() async {
    if (_isSearching || _committed.isEmpty || !_hasMore) {
      return;
    }
    if (_currentPage >= _kMaxSearchPage) {
      setState(() {
        _hasMore = false;
        _lastAction = '达到翻页上限 $_kMaxSearchPage 页';
      });
      return;
    }
    await _startDiscoverSearch(_committed, _currentPage + 1, reset: false);
  }

  /// 加书架成功后本地置书架态（search.book.addShelf 回包确认落架，不等慢回读）：
  /// 按 bookUrl 补一条合成 _ShelfBook，_rebuildResults 即刻把该书行置「已在书架」、
  /// 同名同作者行置「书城有同名书」（同 ArkTS reloadBookshelf + publish 的落点）。
  void _markShelfBook(_SearchBook book, String ackUrl) {
    final String url = ackUrl.isNotEmpty ? ackUrl : book.bookUrl;
    if (url.isEmpty) {
      return;
    }
    if (_allBooks.any((_ShelfBook shelfBook) => shelfBook.bookUrl == url)) {
      return;
    }
    _allBooks.add(_ShelfBook(
      bookUrl: url,
      name: book.name,
      author: book.author,
      latestChapterTitle: book.lastChapter,
      type: 0,
      group: 0,
    ));
  }

  /// 加入书架（search.book.addShelf）：入参 book 为 SearchBook 10 字段投影（与 search.progress.books 同形），
  /// 回包 {bookUrl,added,status}（status=added/exists；已在书架不报错）。写后本地置态 + shelf.listBooks 回读校准。
  Future<void> _addToShelf(_SearchItem item) async {
    final _SearchBook book = item.book;
    final String bookUrl = book.bookUrl;
    if (bookUrl.trim().isEmpty) {
      _showMessage('书籍地址为空，无法加入书架');
      return;
    }
    if (_shelfBusyUrls.contains(bookUrl)) {
      return;
    }
    setState(() {
      _shelfBusyUrls.add(bookUrl);
    });
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.searchBookAddShelf(
        book: <String, Object?>{
          'bookUrl': book.bookUrl,
          'origin': book.origin,
          'originName': book.originName,
          'name': book.name,
          'author': book.author,
          'kind': book.kind,
          'intro': book.intro,
          'coverUrl': book.coverUrl,
          'wordCount': book.wordCount,
          'lastChapter': book.lastChapter,
        },
      );
      final bool added = ack['added'] == true;
      final String status = _asString(ack['status']);
      final String ackUrl = _asString(ack['bookUrl']);
      final String name = book.name.trim().isNotEmpty
          ? book.name.trim()
          : (ackUrl.isNotEmpty ? ackUrl : bookUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _markShelfBook(book, ackUrl);
        _rebuildResults();
        _lastAction = '加书架《$name》→ ${added ? '已加入书架' : '已在书架'}（status=$status added=$added）';
      });
      await _loadBooks();
      if (!mounted) {
        return;
      }
      _showMessage(added ? '《$name》已加入书架' : '《$name》已在书架');
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = '加书架失败：${error.arktsCode} · ${error.message}';
      });
      _showMessage('加入书架失败：${error.arktsCode} · ${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = '加书架失败：$error';
      });
      _showMessage('加入书架失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _shelfBusyUrls.remove(bookUrl);
        });
      }
    }
  }

  // ------------------------------------------------------------ 书籍域（shelf.listBooks 本地过滤）

  int _localRank(String name, String key) {
    final String lower = name.toLowerCase();
    if (lower == key) {
      return 2;
    }
    if (lower.startsWith(key)) {
      return 1;
    }
    return 0;
  }

  List<_ShelfBook> _bookHits() {
    final String key = _committed.trim().toLowerCase();
    if (key.isEmpty) {
      return <_ShelfBook>[];
    }
    final List<_IndexedShelfBook> hits = <_IndexedShelfBook>[];
    for (int i = 0; i < _allBooks.length; i++) {
      final _ShelfBook book = _allBooks[i];
      final bool matched = book.name.toLowerCase().contains(key) ||
          book.author.toLowerCase().contains(key);
      if (matched) {
        hits.add(_IndexedShelfBook(i, book, _localRank(book.name, key)));
      }
    }
    hits.sort((_IndexedShelfBook left, _IndexedShelfBook right) {
      final int rankCmp = right.rank.compareTo(left.rank);
      return rankCmp != 0 ? rankCmp : left.index.compareTo(right.index);
    });
    return hits.map((_IndexedShelfBook hit) => hit.book).toList();
  }

  Future<void> _openLocalBook(_ShelfBook book) async {
    if (book.bookUrl.isEmpty) {
      return;
    }
    if ((book.type & _kBookTypeVideo) != 0) {
      _showMessage('视频阅读器未迁移到 Flutter（走 ArkTS 侧）');
      return;
    }
    if ((book.type & _kBookTypeImage) != 0) {
      _showMessage('漫画阅读器未迁移到 Flutter（走 ArkTS 侧）');
      return;
    }
    if ((book.type & _kBookTypeAudio) != 0) {
      // 听书播放器已迁 Flutter（pages/audio_play_page.dart）；arguments 直接传 bookUrl 字符串。
      await Navigator.of(context).pushNamed('/book/audio/play', arguments: book.bookUrl);
      return;
    }
    await Navigator.of(context).pushNamed('/reader', arguments: book.bookUrl);
  }

  void _openBookDetail(String bookUrl) {
    if (bookUrl.isEmpty) {
      return;
    }
    unawaited(Navigator.of(context).pushNamed('/book', arguments: bookUrl));
  }

  Future<void> _openDiscoverBookDetail(_SearchItem item) async {
    final _SearchBook book = item.book;
    final bool inShelf = item.shelfState == _kShelfInShelf;
    final bool sameNameAuthor = item.shelfState == _kShelfSameNameAuthor;
    final ThemeData theme = Theme.of(context);
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: GlobalSearchPage.keyDiscoverBookDialog,
        title: Text(book.name.isEmpty ? '书籍详情' : book.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('作者：${book.author.isEmpty ? '-' : book.author}'),
              Text('书源：${book.originName.isEmpty ? _sourceNameOf(book.origin) : book.originName}'),
              if (book.kind.trim().isNotEmpty) Text('分类：${book.kind.trim()}'),
              if (book.wordCount.trim().isNotEmpty) Text('字数：${book.wordCount.trim()}'),
              if (book.lastChapter.trim().isNotEmpty) Text('最新：${book.lastChapter.trim()}'),
              if (book.intro.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(book.intro.trim()),
              ],
              const SizedBox(height: 8),
              Text('命中源：${item.originNames.join('、')}', style: theme.textTheme.bodySmall),
              if (book.bookUrl.isNotEmpty)
                Text('地址：${book.bookUrl}', style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        actions: <Widget>[
          if (!inShelf && !sameNameAuthor)
            FilledButton.tonal(
              key: GlobalSearchPage.keyDiscoverBookAddShelf,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                unawaited(_addToShelf(item));
              },
              child: const Text('加入书架'),
            )
          else if (sameNameAuthor)
            const TextButton(
              onPressed: null,
              child: Text('书城有同名书'),
            )
          else if (inShelf)
            TextButton(
              key: GlobalSearchPage.keyDiscoverBookOpenShelf,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                _openBookDetail(book.bookUrl);
              },
              child: const Text('打开书架详情'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ 订阅域（rssSource.list + rss.article.listByOrigin）

  Future<List<_RssSource>> _fetchAllRssSources() async {
    final List<_RssSource> sources = <_RssSource>[];
    String? cursor;
    for (int i = 0; i < 100; i++) {
      final Map<String, Object?> page = await BusHub.instance.client
          .rssSourceList(limit: _kPageLimit, cursor: cursor);
      for (final Map<String, Object?> row in BusClient.asMapList(page['items'])) {
        final String sourceUrl = _asString(row['sourceUrl']);
        if (sourceUrl.isEmpty) {
          continue;
        }
        final String name = _asString(row['name']);
        sources.add(_RssSource(sourceUrl, name.trim().isNotEmpty ? name.trim() : sourceUrl));
      }
      cursor = _asCursor(page['nextCursor']);
      if (cursor == null) {
        break;
      }
    }
    return sources;
  }

  Future<List<Map<String, Object?>>> _fetchAllArticles(String origin) async {
    final List<Map<String, Object?>> articles = <Map<String, Object?>>[];
    String? cursor;
    for (int i = 0; i < 100; i++) {
      final Map<String, Object?> page = await BusHub.instance.client.rssArticleListByOrigin(
        origin: origin,
        sort: '',
        limit: _kPageLimit,
        cursor: cursor,
      );
      articles.addAll(BusClient.asMapList(page['items']));
      cursor = _asCursor(page['nextCursor']);
      if (cursor == null) {
        break;
      }
    }
    return articles;
  }

  Future<void> _startRssSearch(String keyword) async {
    final String trimmed = keyword.trim();
    final String key = trimmed.toLowerCase();
    if (key.isEmpty || _rssSearching) {
      return;
    }
    final int epoch = ++_rssEpoch;
    setState(() {
      _rssSearching = true;
      _rssDone = false;
      _rssHits = <_RssHit>[];
      _rssScanned = 0;
      _rssError = null;
      _rssKeyword = trimmed;
      _lastAction = '订阅检索「$trimmed」开始';
    });
    try {
      final List<_RssSource> sources = await _fetchAllRssSources();
      final Map<String, String> nameOf = <String, String>{
        for (final _RssSource source in sources) source.sourceUrl: source.name,
      };
      final List<_RssHit> hits = <_RssHit>[];
      int scanned = 0;
      for (final _RssSource source in sources) {
        if (!mounted || epoch != _rssEpoch) {
          return;
        }
        final List<Map<String, Object?>> articles = await _fetchAllArticles(source.sourceUrl);
        scanned += articles.length;
        for (final Map<String, Object?> article in articles) {
          final String title = _asString(article['title']);
          final String description = _asString(article['description']);
          final bool matched = title.toLowerCase().contains(key) ||
              description.toLowerCase().contains(key);
          if (matched) {
            hits.add(_RssHit(
              origin: source.sourceUrl,
              originName: nameOf[source.sourceUrl] ?? source.sourceUrl,
              title: title,
              link: _asString(article['link']),
            ));
          }
        }
        if (!mounted || epoch != _rssEpoch) {
          return;
        }
        setState(() {
          _rssScanned = scanned;
        });
      }
      if (!mounted || epoch != _rssEpoch) {
        return;
      }
      setState(() {
        _rssHits = hits;
        _rssScanned = scanned;
        _rssDone = true;
        _rssSearching = false;
        _lastAction = '订阅检索完成：命中 ${hits.length} / $scanned 篇';
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _rssEpoch) {
        return;
      }
      setState(() {
        _rssSearching = false;
        _rssDone = true;
        _rssHits = <_RssHit>[];
        _rssError = '订阅检索失败：${error.message}（${error.arktsCode}）';
        _lastAction = '订阅检索失败：${error.message}（${error.arktsCode}）';
      });
      _showMessage('订阅检索失败：${error.message}');
    } catch (error) {
      if (!mounted || epoch != _rssEpoch) {
        return;
      }
      setState(() {
        _rssSearching = false;
        _rssDone = true;
        _rssHits = <_RssHit>[];
        _rssError = '订阅检索失败：$error';
        _lastAction = '订阅检索失败：$error';
      });
    }
  }

  Future<void> _openRssHit(_RssHit hit) async {
    final ThemeData theme = Theme.of(context);
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: GlobalSearchPage.keyRssHitDialog,
        title: Text(hit.title.isEmpty ? '订阅文章' : hit.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(hit.originName, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            SelectableText(hit.link),
            const SizedBox(height: 8),
            Text(
              '网页查看（web/view）未迁移到 Flutter；可复制链接后到浏览器打开。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            key: GlobalSearchPage.keyRssHitCopy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: hit.link));
              if (!mounted) {
                return;
              }
              _showMessage('链接已复制');
            },
            child: const Text('复制链接'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _readout() {
    return 'phase=$_phase · domain=$_domain · committed=${_committed.isEmpty ? '-' : _committed}'
        ' · history=${_history.length}/$_historyTotal'
        ' · scope=${_scopeAll ? 'all' : _scopeDisplay()}'
        ' · searching=$_isSearching'
        ' · sources=$_processedSources/$_totalSources'
        ' · succeeded=$_succeededSources failed=$_failedSources'
        ' · results=${_results.length} sections=${_sections.length}'
        ' · rssScanned=$_rssScanned rssHits=${_rssHits.length}'
        ' · $_lastAction';
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: GlobalSearchPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('全局搜索'),
        actions: <Widget>[
          IconButton(
            key: GlobalSearchPage.keyRefresh,
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: _phase == 'ready' ? () => unawaited(_refresh()) : null,
          ),
        ],
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (hubFailed) {
      return ErrorView(
        message: 'bus 引导失败：${_detail.isEmpty ? _phase : _detail}',
        error: _bootError,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_phase != 'ready') {
      return LoadingView(
        label: 'boot gate: $_phase${_detail.isEmpty ? '' : ' · $_detail'}',
      );
    }
    return Column(
      children: <Widget>[
        _buildSearchRow(),
        _buildDomainRow(),
        if (_domain == 'discover') ..._buildScopeBar(),
        if (_domain != 'discover' &&
            (_history.isNotEmpty || _historyError.isNotEmpty || _historyBusy))
          _buildHistoryBar(),
        _buildReadoutBar(),
        Expanded(child: _buildDomainPane()),
      ],
    );
  }

  Widget _buildSearchRow() {
    final bool canStop = _isSearching && _domain == 'discover';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              key: GlobalSearchPage.keyQuery,
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (String value) => unawaited(_submit()),
              decoration: const InputDecoration(
                isDense: true,
                hintText: '搜索书籍 / 源内容 / 订阅文章',
                prefixIcon: Icon(Icons.search, size: 20),
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: GlobalSearchPage.keySubmit,
            onPressed: () => unawaited(canStop ? _stopDiscover() : _submit()),
            child: Text(canStop ? '停止' : '搜索'),
          ),
        ],
      ),
    );
  }

  Widget _buildDomainRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: SegmentedButton<String>(
        key: GlobalSearchPage.keyDomain,
        segments: const <ButtonSegment<String>>[
          ButtonSegment<String>(value: 'books', label: Text('书籍')),
          ButtonSegment<String>(value: 'discover', label: Text('发现')),
          ButtonSegment<String>(value: 'rss', label: Text('订阅')),
        ],
        selected: <String>{_domain},
        onSelectionChanged: (Set<String> selection) {
          if (selection.isEmpty) {
            return;
          }
          setState(() {
            _domain = selection.first;
            _lastAction = '切换域 → $_domain';
          });
          if (_domain == 'books' || _domain == 'rss') {
            unawaited(_loadHistory());
          }
        },
      ),
    );
  }

  List<Widget> _buildScopeBar() {
    final ThemeData theme = Theme.of(context);
    final List<String> selectedNames = _selectedScopeNames();
    return <Widget>[
      Row(
        children: <Widget>[
          Text(
            '范围',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _scopeDisplay(),
              key: GlobalSearchPage.keyScopeDisplay,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(
            key: GlobalSearchPage.keyScopeChange,
            onPressed: () => unawaited(_openScopeSheet()),
            child: const Text('更改'),
          ),
        ],
      ),
      if (selectedNames.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final String name in selectedNames)
                  InputChip(
                    key: Key('globalSearchScopeChip-$name'),
                    label: Text(name),
                    onPressed: () {
                      setState(() {
                        _removeScopeItem(name);
                        _lastAction = '移除范围 $name';
                      });
                    },
                    onDeleted: () {
                      setState(() {
                        _removeScopeItem(name);
                        _lastAction = '移除范围 $name';
                      });
                    },
                    deleteButtonTooltipMessage: '移除范围 $name',
                  ),
              ],
            ),
          ),
        ),
    ];
  }

  Widget _buildHistoryBar() {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '搜索历史',
                style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
              const Spacer(),
              if (_history.isNotEmpty)
                TextButton(
                  key: GlobalSearchPage.keyHistoryClear,
                  onPressed: _historyBusy ? null : () => unawaited(_clearHistory()),
                  child: const Text('清空'),
                ),
            ],
          ),
          if (_history.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final _SearchKeyword item in _history)
                    InputChip(
                      key: Key('globalSearchHistory-${item.word}'),
                      label: Text(item.word),
                      onPressed: () => _useHistory(item.word),
                      onDeleted: _historyBusy ? null : () => unawaited(_deleteHistory(item.word)),
                      deleteButtonTooltipMessage: '删除历史 ${item.word}',
                    ),
                ],
              ),
            ),
          if (_historyError.isNotEmpty)
            Text(
              '搜索历史错误：$_historyError',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
            ),
        ],
      ),
    );
  }

  Widget _buildReadoutBar() {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            _readout(),
            key: GlobalSearchPage.keyReadout,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    );
  }

  Widget _buildDomainPane() {
    if (_domain == 'books') {
      return _buildBooksPane();
    }
    if (_domain == 'discover') {
      return _buildDiscoverPane();
    }
    return _buildRssPane();
  }

  // ------------------------------------------------------------ 书籍域

  Widget _buildBooksPane() {
    final ThemeData theme = Theme.of(context);
    if (_bookLoadError.isNotEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            '书架读不出来：$_bookLoadError',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonal(
              onPressed: () => unawaited(_loadBooks()),
              child: const Text('重试'),
            ),
          ),
        ],
      );
    }
    if (_committed.isEmpty) {
      return const EmptyState(
        icon: Icons.search,
        message: '输入关键字搜索本地书架（零网络，即时出结果）',
      );
    }
    final List<_ShelfBook> hits = _bookHits();
    if (hits.isEmpty) {
      return EmptyState(
        icon: Icons.search_off,
        message: '书架没有匹配「$_committed」的书籍',
        actionLabel: '在发现源中搜索「$_committed」',
        onAction: () => unawaited(_mountDiscover()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
          child: Text(
            '本地命中 ${hits.length} / ${_allBooks.length} 本 · 短按阅读，长按详情',
            key: const Key('globalSearchBooksSummary'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: hits.length,
            itemBuilder: (BuildContext context, int index) => _buildShelfRow(hits[index]),
          ),
        ),
      ],
    );
  }

  Widget _buildShelfRow(_ShelfBook book) {
    return Card(
      key: Key('globalSearchBook-${book.bookUrl}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        title: Text(
          book.name.isEmpty ? '(未命名)' : book.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          book.author.isEmpty ? '未知作者' : book.author,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => unawaited(_openLocalBook(book)),
        onLongPress: () => _openBookDetail(book.bookUrl),
        trailing: TextButton(
          key: Key('globalSearchBookDetail-${book.bookUrl}'),
          onPressed: () => _openBookDetail(book.bookUrl),
          child: const Text('详情'),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ 发现域

  Widget _buildDiscoverPane() {
    final ThemeData theme = Theme.of(context);
    final bool showPrompt =
        !_isSearching && _results.isEmpty && (!_discoverMounted || _committed.isEmpty);
    if (showPrompt) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('搜索书源需要联网', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Text(
            '默认不自动发网络请求；点击下面的按钮才开始（复用搜书链路，多源并发）',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: GlobalSearchPage.keyDiscoverStart,
              onPressed: _committed.isEmpty ? null : () => unawaited(_mountDiscover()),
              child: Text(_committed.isNotEmpty ? '在发现源中搜索「$_committed」' : '输入关键字后在发现源中搜索'),
            ),
          ),
        ],
      );
    }
    final List<Widget> children = <Widget>[];
    if (_isSearching) {
      children.add(_buildProgressRow(theme));
    }
    if (_runError != null && _runError!.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Text(
          _runError!,
          key: GlobalSearchPage.keyRunError,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
        ),
      ));
    }
    if (!_isSearching && _results.isEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
        child: Column(
          children: <Widget>[
            Text(
              _manualStop ? '已停止搜索' : '没有找到「$_committed」',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              '已处理 $_processedSources 个源，成功 $_succeededSources 个',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (_scopeEmptyHint != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                '当前范围：$_scopeEmptyHint，可以切回「全部书源」再试一次',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
              ),
              TextButton(
                key: GlobalSearchPage.keySelectAllScope,
                onPressed: () {
                  setState(() {
                    _selectAllScope();
                    _lastAction = '切回全部书源';
                  });
                },
                child: const Text('切回全部书源'),
              ),
            ],
            const SizedBox(height: 8),
            FilledButton.tonal(
              key: GlobalSearchPage.keyResubmit,
              onPressed: () => unawaited(_startDiscoverSearch(_committed, 1, reset: true)),
              child: const Text('重新搜索'),
            ),
          ],
        ),
      ));
    } else {
      if (_results.isNotEmpty && !_isSearching) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(
            '已处理 $_processedSources 个源，成功 $_succeededSources 个 · 命中 ${_results.length} 本',
            key: const Key('globalSearchDiscoverSummary'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ));
      }
      for (final _SourceSection section in _sections) {
        children.add(_buildSection(theme, section));
      }
    }
    if (_failures.isNotEmpty) {
      children.add(_buildFailurePanel(theme));
    }
    if (_results.isNotEmpty) {
      children.add(_buildDiscoverFooter(theme));
    }
    return ListView(children: children);
  }

  Widget _buildProgressRow(ThemeData theme) {
    final double value = _totalSources > 0 ? _processedSources / _totalSources : 0;
    return Padding(
      key: GlobalSearchPage.keyProgress,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('正在搜索「$_committed」', style: theme.textTheme.bodyMedium)),
              Text(
                '$_processedSources / $_totalSources',
                key: const Key('globalSearchProgressCount'),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: _totalSources > 0 ? value.clamp(0.0, 1.0).toDouble() : null),
        ],
      ),
    );
  }

  Widget _buildSection(ThemeData theme, _SourceSection section) {
    final bool collapsed = _collapsedSections.contains(section.origin);
    return Column(
      key: Key('globalSearchSection-${section.origin}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InkWell(
          key: Key('globalSearchSectionToggle-${section.origin}'),
          onTap: () {
            setState(() {
              if (collapsed) {
                _collapsedSections.remove(section.origin);
              } else {
                _collapsedSections.add(section.origin);
              }
            });
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: <Widget>[
                Icon(collapsed ? Icons.expand_more : Icons.expand_less, size: 18),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    section.sourceName.isEmpty ? _kUnknownSourceLabel : section.sourceName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  '${section.items.length} 本',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        if (!collapsed)
          for (final _SearchItem item in section.items) _buildSearchBookRow(theme, item),
      ],
    );
  }

  Widget _buildSearchBookRow(ThemeData theme, _SearchItem item) {
    final _SearchBook book = item.book;
    final List<String> parts = <String>[];
    if (book.author.trim().isNotEmpty) {
      parts.add(book.author.trim());
    }
    if (book.originName.trim().isNotEmpty) {
      parts.add(book.originName.trim());
    }
    if (book.wordCount.trim().isNotEmpty) {
      parts.add(book.wordCount.trim());
    }
    String shelfLabel = '加书架';
    if (item.shelfState == _kShelfInShelf) {
      shelfLabel = '已在书架';
    } else if (item.shelfState == _kShelfSameNameAuthor) {
      shelfLabel = '书城有同名书';
    }
    final bool shelfEnabled = item.shelfState == 0 && !_shelfBusyUrls.contains(book.bookUrl);
    return Card(
      key: Key('globalSearchResult-${book.bookUrl}'),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: ListTile(
        trailing: TextButton(
          key: Key('globalSearchAddShelf-${book.bookUrl}'),
          onPressed: shelfEnabled ? () => unawaited(_addToShelf(item)) : null,
          child: Text(shelfLabel),
        ),
        title: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                book.name.isEmpty ? '(未命名)' : book.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (item.origins.length > 1) ...<Widget>[
              const SizedBox(width: 8),
              Text(
                '${item.origins.length} 个源',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (parts.isNotEmpty)
              Text(parts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
            if (book.kind.trim().isNotEmpty)
              Text(book.kind.trim(), maxLines: 1, overflow: TextOverflow.ellipsis),
            if (book.lastChapter.trim().isNotEmpty)
              Text('最新：${book.lastChapter.trim()}', maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        onTap: () => unawaited(_openDiscoverBookDetail(item)),
      ),
    );
  }

  Widget _buildFailurePanel(ThemeData theme) {
    return Padding(
      key: GlobalSearchPage.keyFailurePanel,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${_failures.length} 个源失败',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ),
              TextButton(
                key: GlobalSearchPage.keyFailureToggle,
                onPressed: () {
                  setState(() {
                    _failExpanded = !_failExpanded;
                  });
                },
                child: Text(_failExpanded ? '收起' : '展开原因'),
              ),
            ],
          ),
          if (_failExpanded)
            for (final _SourceFailure failure in _failures)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(failure.sourceName, style: theme.textTheme.bodySmall),
                    Text(
                      failure.message,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildDiscoverFooter(ThemeData theme) {
    Widget child;
    if (_isSearching) {
      child = Text(
        '搜索中…',
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      );
    } else if (_hasMore) {
      child = FilledButton.tonal(
        key: GlobalSearchPage.keyLoadMore,
        onPressed: () => unawaited(_loadMore()),
        child: const Text('加载更多'),
      );
    } else {
      child = Text(
        '没有更多了',
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Center(child: child),
    );
  }

  // ------------------------------------------------------------ 订阅域

  Widget _buildRssPane() {
    final ThemeData theme = Theme.of(context);
    if (_committed.isEmpty) {
      return const EmptyState(
        icon: Icons.rss_feed,
        message: '在已订阅文章的标题与描述里查找（本地检索，零网络）',
      );
    }
    if (_rssSearching) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              '正在检索订阅文章…${_rssScanned > 0 ? '（已扫描 $_rssScanned 篇）' : ''}',
              key: const Key('globalSearchRssProgress'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    if (_rssError != null && _rssError!.isNotEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            _rssError!,
            key: GlobalSearchPage.keyRssError,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
        ),
      );
    }
    if (!_rssDone || _rssKeyword != _committed) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text('在订阅文章中查找「$_committed」', style: theme.textTheme.titleSmall),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: GlobalSearchPage.keyRssStart,
              onPressed: () => unawaited(_startRssSearch(_committed)),
              child: Text('在订阅文章中搜索「$_committed」'),
            ),
          ),
        ],
      );
    }
    if (_rssHits.isEmpty) {
      return EmptyState(
        icon: Icons.search_off,
        message: '订阅文章（$_rssScanned 篇）里没有匹配「$_committed」的内容',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            '命中 ${_rssHits.length} / $_rssScanned 篇',
            key: const Key('globalSearchRssSummary'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: _rssHits.length,
            itemBuilder: (BuildContext context, int index) {
              final _RssHit hit = _rssHits[index];
              return Card(
                key: Key('globalSearchRssHit-$index'),
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: ListTile(
                  title: Text(
                    hit.title.isEmpty ? hit.link : hit.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(hit.originName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => unawaited(_openRssHit(hit)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}