// explore_page.dart —— 发现页（书源发现书单，MainNavKey.ets ROUTE_EXPLORE_SHOW='explore/show'）（#527 迁移批）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/main/explore/ExploreSourcePage.ets（页签=书源发现地址规则标题 + 3 列书籍网格 +
//   分页加载/下拉刷新/非 url 分类明示不可用/错误与空态）；
//   ui/main/explore/FindScreen.ets（源列表口径：enabled 停用、enabledExplore 开关、分组/类型文案）；
//   ui/main/MainNavKey.ets:104 ROUTE_EXPLORE_SHOW='explore/show'、:227-230 ExploreShowParam{bookSourceUrl}；
//   ui/main/MainNavGraph.ets:707-726（ExploreSourcePage 宿主：传 bookSourceUrl；点书→BookInfo 带 origin/coverPath）。
// 契约：entry/src/main/ets/bridge/methods/ExploreMethods.ets
//   explore.kinds(bookSourceUrl:string, limit?:int, cursor?:string)
//     → {items:[ExploreKind{title,url,type,action,chars,default,viewName,style}],total,nextCursor}
//   explore.books(bookSourceUrl:string, kindUrl:string, page?:int) → SearchBook[]（按 page 分页；命中写 searchBooks 缓存）
//   另消费 source.list(limit?,cursor?) → {items:[BookSource{sourceUrl,name,group,type,enabled,customOrder,enabledExplore}],
//   total,nextCursor}（书源名/发现开关/换源选择；不调 source.get）与
//   shelf.addBook(name,author,bookUrl) → {bookUrl,inserted,order[,reason]}（点书 Sheet 的「加入书架」）。
//   Dart typed client 见 bus/bus_typed.g.dart 的 exploreKinds / exploreBooks / sourceList / shelfAddBook（生成物只读，禁手改）。
// 路由：main.dart 命名路由 '/explore/show'，参数取 ExploreShowParam 形状 Map{bookSourceUrl} 或 String bookSourceUrl；
//   未带源参数时页内先列 source.list 选源（是否可用由 init 校验给出 ArkTS 同文案）。
//
// 功能点映射（ArkTS 真源 → Flutter）：
//   1. 初始化链：书源解析（source.list 分页拉全后按 sourceUrl 命中；缺失 → 「书源不存在或已删除：<url>」）→
//      enabledExplore=false → 「这个书源的『发现』已被关闭（enabledExplore = false），可在书源编辑里打开」→
//      explore.kinds 全量分页拉取（limit=200 逐页 nextCursor 拉全）→ 空 → 「这个书源没有配置发现规则（exploreUrl 为空）」→
//      默认选第 0 个分类并取 explore.books 第 1 页；异常 → 「打开发现页失败：<message>」。
//   2. 分类页签：exploreKinds 全量（含非 url 类型）；标题空 → 「分类 N」；切换即清空书单重取第 1 页；
//      type != url（text/button/toggle/select）不发请求，明示「这个分类不是网址分类 / 需要书源 JS 绑定…」。
//   3. 书单网格：3 列网格（封面 + 书名 2 行 + 作者空→「佚名」；封面首字占位，http(s) 走 NetworkImage）；
//      触底自动加载下一页（hasMore=本页非空，空页即到底；页脚「正在加载…」/「已经到底了」）+ 页脚「加载更多」直点；
//      下拉刷新重取第 1 页；取页失败「取书单失败：<message>」+ 重试（重跑初始化）。
//   4. 点书：书籍预览 Sheet（封面/书名/作者/来源/分类/最新章/简介）→「加入书架」= shelf.addBook(name,author,bookUrl)
//      → 回包 inserted 真/假（alreadyOnShelf）提示，SnackBar 动作「查看详情」→ /book（shelf.getBook 只认识在架书）；
//      ArkTS 等价路径是点书 → ROUTE_BOOK_INFO（含「加入书架」菜单），Flutter /book 仅承接在架书。
//   5. 换源：AppBar「换源」→ source.list 全量分页列表（源名 + 分组/类型/可用停用/发现开关）→ 选中即重建当前页；
//      未带 bookSourceUrl 进入时主体直接是同一源列表。
//   6. 空/加载/失败全部走 P6 组件：LoadingView / EmptyState / ErrorView（BusException.arktsCode 透传 + retry=重跑初始化），
//      文案沿用 ArkTS：「发现页没有打开 / 书单没有取回来 / 取书单失败：… / 打开发现页失败：…」。
//   7. 读数行：exploreReadout（phase/source/name/kinds/kind/books/page/hasMore/busy）。
//
// 设备点检句柄：exploreReadout / explorePickSource / exploreKind-<idx> / exploreKindsBar /
//   exploreBook-<bookUrl> / exploreLoadMore / exploreLoadingMore / exploreEnd / exploreBookSheet /
//   exploreAddShelf / exploreSourceList / exploreSource-<sourceUrl> / exploreSourceSheetList。
//
// 取舍（如实登记，不伪造契约外能力）：
//   - ArkTS 源二级页无「换源」入口（从 FindScreen 选源进入）；Flutter 将 FindScreen 的源列表选择收敛进本页
//     「未带参进入 → 选源」+ AppBar「换源」；FindScreen 的源卡片 ⋮（置顶/编辑/搜索/登录/刷新/删除）与批量模式、
//     书源导入不在本页范围（属书源管理能力）。
//   - FindScreen 的 ruleSheet（exploreUrl 原文 / 停用启用 / 为什么进不了，FindScreen.ets:398-411,1006-1050）
//     不迁：本页不提供规则说明与启停入口，以选源后初始化错误态同文案承接。
//   - 源「有没有配置发现规则（exploreUrl）」未在 source.list 投影里开放 → 选源后由 explore.kinds 空结果给出
//     ArkTS 同文案；不使用 source.list 之外的新契约。
//   - 简介：ArkTS 网格不展示 intro（点书→BookInfo 展示）；Flutter /book 仅承接在架书，故发现页点书先给预览
//     Sheet（intro 来自 explore.books 返回的 SearchBook 全字段投影），承接 ArkTS BookInfo 的「加入书架」能力。
//   - 书源类型文案（文本/音频/图片/文件/视频）照 FindScreen.typeLabel 的 BookSourceType 数值口径。
//   - 本地封面路径：ArkTS 走 FileUtils.fileUrl；Flutter 仅渲染 http(s) 封面，其余回落首字占位（本地文件不读）。
//   - 触底自动加载 + 页脚「加载更多」为对齐 ExploreSourcePage.ets:14 头注释意图的增强
//     （ArkTS loadMore() :257-264 无调用点，超出 ArkTS 现行代码，已登记）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封最大 limit（BusPage.ets MAX_LIMIT = 200）：explore.kinds / source.list 逐页拉全。
const int _kExplorePageLimit = 200;

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

/// ExploreKind.type：缺省/空串按实体默认 'url'（ExploreKind.ets:25）。
String _kindTypeOf(Map<String, Object?> kind) {
  final String type = _asString(kind['type']);
  return type.isEmpty ? 'url' : type;
}

String _kindTitleOf(Map<String, Object?> kind, int index) {
  final String title = _asString(kind['title']);
  return title.isEmpty ? '分类 ${index + 1}' : title;
}

/// BookSourceType 数值 → 中文文案（FindScreen.ets:106-123 同口径：0 文本/1 音频/2 图片/3 文件/4 视频）。
String _sourceTypeLabel(int type) {
  switch (type) {
    case 0:
      return '文本';
    case 1:
      return '音频';
    case 2:
      return '图片';
    case 3:
      return '文件';
    case 4:
      return '视频';
    default:
      return '未知';
  }
}

/// 路由参数：ExploreShowParam 形状 Map{bookSourceUrl} 或 String bookSourceUrl。
String _routeSourceUrlOf(BuildContext context) {
  final Object? args = ModalRoute.of(context)?.settings.arguments;
  if (args is String) {
    return args.trim();
  }
  if (args is Map) {
    final Object? raw = args['bookSourceUrl'];
    if (raw is String) {
      return raw.trim();
    }
  }
  return '';
}

class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  final ScrollController _scrollController = ScrollController();
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;

  String _sourceUrl = '';
  String _sourceName = '';
  List<Map<String, Object?>> _sources = const <Map<String, Object?>>[];
  bool _sourcesLoading = false;
  BusException? _sourcesError;
  String _sourcesErrorText = '';

  List<Map<String, Object?>> _kinds = const <Map<String, Object?>>[];
  int _kindIndex = -1;
  List<Map<String, Object?>> _books = const <Map<String, Object?>>[];
  int _page = 1;
  bool _hasMore = true;
  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  BusException? _error;
  String _errorText = '';
  int _epoch = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    _sourceUrl = _routeSourceUrlOf(context);
    unawaited(_boot());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// boot 门（同 shelf/book/reader 页）：ensureConnected 幂等；ready 后才调其它能力。
  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(onPhase: (String phase, String detail) {
        if (!mounted) {
          return;
        }
        setState(() {
          _phase = phase;
          _detail = detail;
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
    setState(() {
      _phase = hub.phase;
      _detail = hub.detail;
      _bootError = null;
    });
    if (hub.phase != 'ready') {
      return;
    }
    await _startFromArgumentOrPick();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  Future<void> _startFromArgumentOrPick() async {
    if (_sourceUrl.isEmpty) {
      await _loadSources();
      return;
    }
    await _startSource(_sourceUrl);
  }

  /// 未指定源/选源列表：source.list 逐页拉全。
  Future<void> _loadSources() async {
    setState(() {
      _sourcesLoading = true;
      _sourcesError = null;
      _sourcesErrorText = '';
    });
    try {
      final List<Map<String, Object?>> rows = await _fetchAllSources();
      if (!mounted) {
        return;
      }
      setState(() {
        _sources = rows;
        _sourcesLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sourcesError = error;
        _sourcesErrorText = '读取书源失败：${error.message}';
        _sourcesLoading = false;
      });
    }
  }

  Future<List<Map<String, Object?>>> _fetchAllSources() async {
    final BusClient bus = BusHub.instance.client;
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    String? cursor;
    do {
      final Map<String, Object?> page =
          await bus.sourceList(limit: _kExplorePageLimit, cursor: cursor);
      rows.addAll(BusClient.asMapList(page['items']));
      cursor = _asCursor(page['nextCursor']);
    } while (cursor != null);
    return rows;
  }

  Future<List<Map<String, Object?>>> _fetchAllKinds(String sourceUrl) async {
    final BusClient bus = BusHub.instance.client;
    final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    String? cursor;
    do {
      final Map<String, Object?> page = await bus.exploreKinds(
        bookSourceUrl: sourceUrl,
        limit: _kExplorePageLimit,
        cursor: cursor,
      );
      rows.addAll(BusClient.asMapList(page['items']));
      cursor = _asCursor(page['nextCursor']);
    } while (cursor != null);
    return rows;
  }

  Future<void> _startSource(String url) async {
    final String target = url.trim();
    if (target.isEmpty) {
      return;
    }
    _epoch += 1;
    final int epoch = _epoch;
    setState(() {
      _sourceUrl = target;
      _sourceName = '';
      _kinds = const <Map<String, Object?>>[];
      _kindIndex = -1;
      _books = const <Map<String, Object?>>[];
      _page = 1;
      _hasMore = true;
      _loading = true;
      _loadingMore = false;
      _refreshing = false;
      _error = null;
      _errorText = '';
    });
    try {
      final List<Map<String, Object?>> sources = await _fetchAllSources();
      if (!mounted || epoch != _epoch) {
        return;
      }
      Map<String, Object?>? row;
      for (final Map<String, Object?> item in sources) {
        if (_asString(item['sourceUrl']) == target) {
          row = item;
          break;
        }
      }
      if (row == null) {
        setState(() {
          _errorText = '书源不存在或已删除：$target';
          _loading = false;
        });
        return;
      }
      final String name = _asString(row['name']);
      final String resolvedName = name.isEmpty ? target : name;
      setState(() {
        _sourceName = resolvedName;
      });
      if (row['enabledExplore'] == false) {
        setState(() {
          _errorText = '这个书源的「发现」已被关闭（enabledExplore = false），可在书源编辑里打开';
          _loading = false;
        });
        return;
      }
      final List<Map<String, Object?>> kinds = await _fetchAllKinds(target);
      if (!mounted || epoch != _epoch) {
        return;
      }
      if (kinds.isEmpty) {
        setState(() {
          _errorText = '这个书源没有配置发现规则（exploreUrl 为空）';
          _loading = false;
        });
        return;
      }
      setState(() {
        _kinds = kinds;
        _kindIndex = 0;
      });
      await _loadPage(1, replace: true);
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _error = error;
        _errorText = '打开发现页失败：${error.message}';
        _loading = false;
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _error = null;
        _errorText = '打开发现页失败：$error';
        _loading = false;
      });
    }
  }

  Future<void> _selectKind(int index) async {
    if (index == _kindIndex || index < 0 || index >= _kinds.length) {
      return;
    }
    final bool isUrl = _kindTypeOf(_kinds[index]) == 'url';
    _epoch += 1;
    final int epoch = _epoch;
    setState(() {
      _kindIndex = index;
      _books = const <Map<String, Object?>>[];
      _page = 1;
      _hasMore = true;
      _error = null;
      _errorText = '';
      _loadingMore = false;
      _refreshing = false;
      _loading = isUrl;
    });
    if (!isUrl) {
      return;
    }
    await _loadPage(1, replace: true);
    if (!mounted || epoch != _epoch) {
      return;
    }
    setState(() {
      _loading = false;
    });
  }

  Map<String, Object?>? _currentKind() {
    if (_kindIndex < 0 || _kindIndex >= _kinds.length) {
      return null;
    }
    return _kinds[_kindIndex];
  }

  bool _currentKindIsNonUrl() {
    final Map<String, Object?>? kind = _currentKind();
    return kind != null && _kindTypeOf(kind) != 'url';
  }

  Future<void> _loadPage(int nextPage, {required bool replace}) async {
    final Map<String, Object?>? kind = _currentKind();
    if (kind == null || _kindTypeOf(kind) != 'url') {
      return;
    }
    final int epoch = _epoch;
    final String kindUrl = _asString(kind['url']);
    try {
      final List<Map<String, Object?>> rows =
          await BusHub.instance.client.exploreBooks(
        bookSourceUrl: _sourceUrl,
        kindUrl: kindUrl,
        page: nextPage,
      );
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _books = replace ? rows : <Map<String, Object?>>[..._books, ...rows];
        _page = nextPage;
        _hasMore = rows.isNotEmpty;
        _error = null;
        _errorText = '';
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _error = error;
        _errorText = '取书单失败：${error.message}';
      });
    }
  }

  Future<void> _refreshList() async {
    if (_loading || _refreshing) {
      return;
    }
    if (_currentKind() == null || _currentKindIsNonUrl()) {
      return;
    }
    final int epoch = _epoch;
    setState(() {
      _refreshing = true;
    });
    await _loadPage(1, replace: true);
    if (!mounted || epoch != _epoch) {
      return;
    }
    setState(() {
      _refreshing = false;
    });
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _loading || _refreshing) {
      return;
    }
    if (_errorText.isNotEmpty) {
      return;
    }
    final int epoch = _epoch;
    setState(() {
      _loadingMore = true;
    });
    await _loadPage(_page + 1, replace: false);
    if (!mounted || epoch != _epoch) {
      return;
    }
    setState(() {
      _loadingMore = false;
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    final ScrollPosition position = _scrollController.position;
    if (position.maxScrollExtent - position.pixels <= 200) {
      unawaited(_loadMore());
    }
  }

  /// 失败态重试 = ArkTS init()：重跑当前源的初始化链（源解析 → kinds → 第 1 页）。
  Future<void> _retryInit() async {
    if (_sourceUrl.isEmpty) {
      await _loadSources();
      return;
    }
    await _startSource(_sourceUrl);
  }

  String get _busyLabel {
    if (_phase != 'ready') {
      return _phase;
    }
    if (_sourcesLoading) {
      return 'sources';
    }
    if (_loading) {
      return 'loading';
    }
    if (_refreshing) {
      return 'refreshing';
    }
    if (_loadingMore) {
      return 'loadMore';
    }
    return 'idle';
  }

  Future<void> _openBookSheet(Map<String, Object?> book) async {
    final String bookUrl = _asString(book['bookUrl']);
    if (bookUrl.isEmpty) {
      return;
    }
    final String? action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _BookPreviewSheet(book: book),
    );
    if (action == 'add' && mounted) {
      await _addToShelf(book);
    }
  }

  /// 加入书架（shelf.addBook）：name/author/bookUrl 三字段；回包 inserted 真/假 + reason（alreadyOnShelf）。
  Future<void> _addToShelf(Map<String, Object?> book) async {
    final String bookUrl = _asString(book['bookUrl']);
    if (bookUrl.isEmpty) {
      return;
    }
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.shelfAddBook(
        name: _asString(book['name']),
        author: _asString(book['author']),
        bookUrl: bookUrl,
      );
      if (!mounted) {
        return;
      }
      final bool inserted = ack['inserted'] == true;
      final String ackUrl = _asString(ack['bookUrl']);
      final String shownUrl = ackUrl.isEmpty ? bookUrl : ackUrl;
      final String reason = _asString(ack['reason']);
      final String message = inserted
          ? '已加入书架：$shownUrl'
          : '已在书架${reason.isEmpty ? '' : '（$reason）'}：$shownUrl';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: '查看详情',
          onPressed: () => unawaited(_openBookDetail(shownUrl)),
        ),
      ));
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('加入书架失败：${error.arktsCode} · ${error.message}'),
      ));
    }
  }

  Future<void> _openBookDetail(String bookUrl) async {
    if (!mounted) {
      return;
    }
    await Navigator.of(context).pushNamed('/book', arguments: bookUrl);
  }

  /// 换源：source.list 现行拉全后弹层选源；选中即 _startSource 重建当前页。
  Future<void> _openSourceSheet() async {
    List<Map<String, Object?>> rows;
    try {
      rows = await _fetchAllSources();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取书源失败：${error.message}')),
      );
      return;
    }
    if (!mounted) {
      return;
    }
    if (rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('还没有任何书源')),
      );
      return;
    }
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => _buildSourceSheet(sheetContext, rows),
    );
    if (picked == null || !mounted) {
      return;
    }
    if (picked == _sourceUrl) {
      return;
    }
    await _startSource(picked);
  }

  Widget _buildSourceSheet(BuildContext sheetContext, List<Map<String, Object?>> rows) {
    final ThemeData theme = Theme.of(sheetContext);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(sheetContext).size.height * 0.7,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('换源 · 书源列表（source.list）', style: theme.textTheme.titleMedium),
              ),
            ),
            Expanded(
              child: ListView.builder(
                key: const Key('exploreSourceSheetList'),
                itemCount: rows.length,
                itemBuilder: (BuildContext context, int index) {
                  final Map<String, Object?> source = rows[index];
                  return _buildSourceTile(context, source, () {
                    Navigator.of(context).pop(_asString(source['sourceUrl']));
                  });
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceTile(
      BuildContext context, Map<String, Object?> source, VoidCallback onTap) {
    final ThemeData theme = Theme.of(context);
    final String url = _asString(source['sourceUrl']);
    final String name = _asString(source['name']);
    final bool exploreOn = source['enabledExplore'] != false;
    return ListTile(
      key: Key('exploreSource-$url'),
      dense: true,
      leading: Icon(exploreOn ? Icons.explore_outlined : Icons.explore_off_outlined),
      title: Text(name.isEmpty ? url : name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        _sourceMeta(source),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
      onTap: onTap,
    );
  }

  String _sourceMeta(Map<String, Object?> source) {
    final List<String> parts = <String>[];
    final String group = _asString(source['group']);
    if (group.isNotEmpty) {
      parts.add(group);
    }
    parts.add(_sourceTypeLabel(_asInt(source['type'])));
    parts.add(source['enabled'] == false ? '停用' : '可用');
    if (source['enabledExplore'] == false) {
      parts.add('发现已关闭');
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_sourceName.isEmpty ? '发现' : _sourceName),
        actions: <Widget>[
          IconButton(
            key: const Key('explorePickSource'),
            tooltip: '换源（source.list）',
            icon: const Icon(Icons.swap_horiz),
            onPressed: _phase == 'ready' ? () => unawaited(_openSourceSheet()) : null,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Material(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'phase=$_phase source=${_sourceUrl.isEmpty ? '-' : _sourceUrl} name=$_sourceName '
                  'kinds=${_kinds.length} kind=$_kindIndex books=${_books.length} page=$_page '
                  'hasMore=$_hasMore busy=$_busyLabel',
                  key: const Key('exploreReadout'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ),
          Expanded(child: _buildBody(context)),
        ],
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
    if (_sourceUrl.isEmpty) {
      return _buildSourcePicker(context);
    }
    return _buildSourceBody(context);
  }

  Widget _buildSourcePicker(BuildContext context) {
    if (_sourcesLoading) {
      return const LoadingView(label: '正在读取书源…');
    }
    if (_sourcesErrorText.isNotEmpty) {
      return ErrorView(
        message: _sourcesErrorText,
        error: _sourcesError,
        onRetry: () => unawaited(_loadSources()),
      );
    }
    if (_sources.isEmpty) {
      return const EmptyState(
        icon: Icons.source_outlined,
        message: '还没有任何书源\n通过备份恢复或书源导入写入书源后，这里会列出每个书源的发现规则',
      );
    }
    return ListView.builder(
      key: const Key('exploreSourceList'),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
      itemCount: _sources.length,
      itemBuilder: (BuildContext context, int index) {
        final Map<String, Object?> source = _sources[index];
        return _buildSourceTile(context, source, () {
          unawaited(_startSource(_asString(source['sourceUrl'])));
        });
      },
    );
  }

  Widget _buildSourceBody(BuildContext context) {
    if (_kinds.isNotEmpty && _kindIndex >= 0 && _kindIndex < _kinds.length) {
      final ThemeData theme = Theme.of(context);
      return Column(
        children: <Widget>[
          SizedBox(
            height: 44,
            child: ListView.builder(
              key: const Key('exploreKindsBar'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: _kinds.length,
              itemBuilder: (BuildContext context, int index) {
                final bool selected = index == _kindIndex;
                final Color textColor = selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  child: InkWell(
                    key: Key('exploreKind-$index'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => unawaited(_selectKind(index)),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: selected ? theme.colorScheme.secondaryContainer : null,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        _kindTitleOf(_kinds[index], index),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: textColor,
                          fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(child: _buildKindBody(context)),
        ],
      );
    }
    if (_loading) {
      return const LoadingView(label: '加载发现分类…');
    }
    if (_errorText.isNotEmpty) {
      return ErrorView(
        message: '发现页没有打开\n$_errorText',
        error: _error,
        onRetry: () => unawaited(_retryInit()),
      );
    }
    return const EmptyState(
      icon: Icons.explore_outlined,
      message: '这个书源还没有可展示的分类',
    );
  }

  Widget _buildKindBody(BuildContext context) {
    if (_loading) {
      return const LoadingView(label: '加载书单…');
    }
    if (_errorText.isNotEmpty) {
      return ErrorView(
        message: '书单没有取回来\n$_errorText',
        error: _error,
        onRetry: () => unawaited(_retryInit()),
      );
    }
    if (_currentKindIsNonUrl()) {
      return const EmptyState(
        icon: Icons.touch_app_outlined,
        message: '这个分类不是网址分类\ntext / button / toggle / select 分类需要书源 JS 绑定，端上没有 JS 引擎，暂时无法展示',
      );
    }
    if (_books.isEmpty) {
      return const EmptyState(
        icon: Icons.menu_book_outlined,
        message: '这个分类还没有书\n下拉可以重取；也可能是书源这一页确实为空',
      );
    }
    return RefreshIndicator(
      onRefresh: _refreshList,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 12,
                crossAxisSpacing: 10,
                childAspectRatio: 0.46,
              ),
              delegate: SliverChildBuilderDelegate(
                (BuildContext context, int index) {
                  final Map<String, Object?> book = _books[index];
                  return _ExploreBookCard(
                    key: Key('exploreBook-${_asString(book['bookUrl'])}'),
                    book: book,
                    onTap: () => unawaited(_openBookSheet(book)),
                  );
                },
                childCount: _books.length,
              ),
            ),
          ),
          SliverToBoxAdapter(child: _buildFooter(context)),
        ],
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    Widget child;
    if (_loadingMore) {
      child = Row(
        key: const Key('exploreLoadingMore'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text('正在加载…', style: theme.textTheme.bodySmall),
        ],
      );
    } else if (!_hasMore && _page > 1) {
      child = Text(
        '已经到底了',
        key: const Key('exploreEnd'),
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
      );
    } else if (_hasMore) {
      child = TextButton(
        key: const Key('exploreLoadMore'),
        onPressed: () => unawaited(_loadMore()),
        child: const Text('加载更多'),
      );
    } else {
      child = const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      child: Center(child: child),
    );
  }
}

class _ExploreBookCard extends StatelessWidget {
  const _ExploreBookCard({super.key, required this.book, required this.onTap});

  final Map<String, Object?> book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String name = _asString(book['name']);
    final String author = _asString(book['author']);
    final String coverUrl = _asString(book['coverUrl']);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AspectRatio(
                aspectRatio: 3 / 4,
                child: _BookCover(name: name, coverUrl: coverUrl),
              ),
              const SizedBox(height: 4),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 2),
              Text(
                author.isEmpty ? '佚名' : author,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BookCover extends StatelessWidget {
  const _BookCover({required this.name, required this.coverUrl});

  final String name;
  final String coverUrl;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String initial = name.isEmpty ? '书' : name.substring(0, 1);
    final bool networkCover = coverUrl.startsWith('http');
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(
            color: theme.colorScheme.surfaceContainerHighest,
            child: Center(
              child: Text(
                initial,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (networkCover)
            Image(
              image: NetworkImage(coverUrl),
              fit: BoxFit.cover,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stackTrace) {
                return const SizedBox.shrink();
              },
            ),
        ],
      ),
    );
  }
}

class _BookPreviewSheet extends StatelessWidget {
  const _BookPreviewSheet({required this.book});

  final Map<String, Object?> book;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String name = _asString(book['name']);
    final String author = _asString(book['author']);
    final String coverUrl = _asString(book['coverUrl']);
    final String intro = _asString(book['intro']);
    final String originName = _asString(book['originName']);
    final String kind = _asString(book['kind']);
    final String latest = _asString(book['latestChapterTitle']);
    return SafeArea(
      key: const Key('exploreBookSheet'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: 108,
                  child: AspectRatio(
                    aspectRatio: 3 / 4,
                    child: _BookCover(name: name, coverUrl: coverUrl),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        name.isEmpty ? '未命名' : name,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        author.isEmpty ? '佚名' : author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (originName.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          originName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                      if (kind.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          kind,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                      if (latest.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          '最新：$latest',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (intro.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text('简介', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(intro, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('exploreAddShelf'),
                    onPressed: () => Navigator.of(context).pop('add'),
                    icon: const Icon(Icons.library_add_outlined),
                    label: const Text('加入书架'),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('关闭'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
