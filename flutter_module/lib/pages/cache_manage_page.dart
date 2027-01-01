// cache_manage_page.dart —— 缓存管理屏（#527；消费 cache.overview / cache.chapters /
// cache.deleteChapters / cache.clearBook，registry 129 的批 3c 写路径）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/cache/manage/BookCacheManageScreen.ets
//   entry/src/main/ets/bridge/methods/CacheMethods.ets（契约）
// 契约（Dart typed client 见 bus/bus_typed.g.dart；统一分页信封 BusPage.ets：limit 默认 50、上限 200）：
//   cache.overview(filter?{searchKey?,bookUrl?}, limit?, cursor?) → {items:[{bookUrl,name,chapterCount,cacheBytes}],total,nextCursor}
//   cache.chapters(bookUrl, limit?, cursor?) → {items:[{url,title,isVolume,index}],total,nextCursor}
//   cache.deleteChapters(bookUrl, indexes:number[]) → {deleted}
//   cache.clearBook(bookUrl) → {bytes}
// 路由：MainNavKey.ets:43 ROUTE_BOOK_CACHE_MANAGE='book/cache/manage' → '/book/cache/manage'；
//   维护入口 → MainNavKey.ets:102 ROUTE_CACHE_MAINTENANCE='book/cache/maintenance' → '/book/cache/maintenance'。
//
// 功能点映射（ArkTS BookCacheManageScreen → Flutter）：
//   1. 书籍缓存列表：cache.overview 分页（limit=50、nextCursor 原样回传「加载更多」）；
//      行显示书名、总章数 chapterCount、缓存占用 cacheBytes、bookUrl；空态 EmptyState。
//   2. 搜索过滤：契约 cache.overview 支持 filter.searchKey（书名+作者忽略大小写包含）→
//      搜索框提交/清空后从服务端重拉第 1 页（不本地过滤；ArkTS 屏 reload 无搜索框）。
//   3. 章节缓存列表：点「展开」按书拉 cache.chapters 分页 + 加载更多；行显示 index/title，
//      isVolume 标「卷」；多选勾选 → cache.deleteChapters(bookUrl,indexes) 删除选中章节。
//   4. 删除整本：cache.clearBook(bookUrl) → bytes；二次确认后调用并重读列表。
//   5. 统计：读数行 total / 已加载本数 / 已加载占用字节；刷新按钮重拉当前搜索条件首页。
//   6. 维护入口：AppBar「维护」→ '/book/cache/maintenance'，返回后重读列表。
//   7. 加载/失败态：LoadingView / EmptyState / ErrorView（BusException.arktsCode 透传 + retry）。
//
// 缺口与取舍（不伪造、不发明契约外字段）：
//   - 下载/排队/暂停未移植（同 ArkTS 屏顶部提示条）：端上无下载引擎
//     （CacheBook / BookCacheDownloadPort 无实现），本页只做「看缓存、删缓存」，不摆下载按钮。
//   - cache.overview 不返回逐书 cachedCount / cachedFileCount / author：ArkTS 屏的
//     「已缓存 X / 总章数」进度条与文件数、作者行在本页不显示（不拿 book.all 另开第二通道）。
//   - cache.chapters 只返回 url/title/isVolume/index：ArkTS 屏逐章「已缓存/未缓存」标记与
//     逐章大小不在契约内 → 本页章节行不显示已缓存标记/大小，只列章节目录供勾选删除；
//     deleted 计数由 cache.deleteChapters 回包给出（实际删到正文文件的章数）。
//   - cache.deleteChapters 只删正文面（图片/语义缓存未移植，见 CacheMethods.ets 文件头）。
//   - cache.clearBook 为即时删除（CacheBook.remove 同步替身 + ClearBookCacheUseCase），
//     非排队、无等待运行中任务的取消语义。
//   - 写后重读：删除章节/清空整本成功后重拉 overview 第一页，并重读仍展开书的章节第一页；
//     不本地假删（删除成功也只以回包计数展示，列表以回读为准）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kCachePageLimit = 50;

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
  return '';
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}

class _CacheBook {
  const _CacheBook({
    required this.bookUrl,
    required this.name,
    required this.chapterCount,
    required this.cacheBytes,
  });

  factory _CacheBook.fromMap(Map<String, Object?> map) {
    return _CacheBook(
      bookUrl: _asString(map['bookUrl']),
      name: _asString(map['name']),
      chapterCount: _asInt(map['chapterCount']),
      cacheBytes: _asInt(map['cacheBytes']),
    );
  }

  final String bookUrl;
  final String name;
  final int chapterCount;
  final int cacheBytes;
}

class _ChapterInfo {
  const _ChapterInfo({
    required this.index,
    required this.title,
    required this.isVolume,
  });

  factory _ChapterInfo.fromMap(Map<String, Object?> map) {
    return _ChapterInfo(
      index: _asInt(map['index']),
      title: _asString(map['title']),
      isVolume: map['isVolume'] == true,
    );
  }

  final int index;
  final String title;
  final bool isVolume;
}

class _ChapterState {
  List<_ChapterInfo> items = <_ChapterInfo>[];
  int total = 0;
  String? nextCursor;
  bool loading = false;
  bool loadingMore = false;
  BusException? error;
  String errorText = '';
  String moreErrorText = '';
  final Set<int> selectedIndexes = <int>{};
}

class CacheManagePage extends StatefulWidget {
  const CacheManagePage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('cacheManageReadout');
  static const Key keyBack = Key('cacheManageBack');
  static const Key keyRefresh = Key('cacheManageRefresh');
  static const Key keyMaintenance = Key('cacheManageMaintenance');
  static const Key keySearch = Key('cacheManageSearch');
  static const Key keySearchClear = Key('cacheManageSearchClear');
  static const Key keyNotice = Key('cacheManageNotice');
  static const Key keyList = Key('cacheManageList');
  static const Key keyFooter = Key('cacheManageFooter');
  static const Key keyMore = Key('cacheManageMore');
  static const Key keyMoreRetry = Key('cacheManageMoreRetry');

  @override
  State<CacheManagePage> createState() => _CacheManagePageState();
}

class _CacheManagePageState extends State<CacheManagePage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  final TextEditingController _searchController = TextEditingController();
  String _searchKey = '';

  List<_CacheBook> _books = <_CacheBook>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  BusException? _listError;
  String _listErrorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  final Set<String> _expanded = <String>{};
  final Map<String, _ChapterState> _chaptersByBook = <String, _ChapterState>{};
  final Set<String> _mutating = <String>{};
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(
        onPhase: (String phase, String detail) {
          if (!mounted) {
            return;
          }
          setState(() {
            if (_phase != 'ready') {
              _phase = phase;
              _detail = detail;
            }
          });
        },
      );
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
    await _resetAndLoad();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _listError = null;
      _listErrorText = '';
    });
    await _boot();
  }

  Future<void> _resetAndLoad() async {
    _epoch += 1;
    setState(() {
      _books = <_CacheBook>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _loadingMore = false;
      _listError = null;
      _listErrorText = '';
      _moreErrorText = '';
    });
    await _loadOverview(append: false);
  }

  Future<void> _refresh() async {
    setState(() {
      _lastAction = '刷新 → 重拉第 1 页';
    });
    await _resetAndLoad();
  }

  Future<void> _applySearch(String value) async {
    final String next = value.trim();
    setState(() {
      _searchKey = next;
      if (next.isEmpty) {
        _searchController.clear();
      }
      _lastAction = next.isEmpty ? '清空搜索 → 重拉第 1 页' : '搜索「$next」→ 重拉第 1 页';
    });
    await _resetAndLoad();
  }

  Future<void> _loadOverview({required bool append}) async {
    if (append) {
      if (_loading || _loadingMore || _nextCursor == null) {
        return;
      }
    } else if (_loading) {
      return;
    }
    final int epoch = _epoch;
    final String? cursor = append ? _nextCursor : null;
    setState(() {
      if (append) {
        _loadingMore = true;
        _moreErrorText = '';
      } else {
        _loading = true;
        _listError = null;
        _listErrorText = '';
        _moreErrorText = '';
      }
    });
    try {
      final Map<String, Object?>? filter =
          _searchKey.isEmpty ? null : <String, Object?>{'searchKey': _searchKey};
      final Map<String, Object?> page = await BusHub.instance.client
          .cacheOverview(filter: filter, limit: _kCachePageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<_CacheBook> parsed =
          BusClient.asMapList(page['items']).map(_CacheBook.fromMap).toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (append) {
          _books = <_CacheBook>[..._books, ...parsed];
        } else {
          _books = parsed;
          _pruneExpansions();
        }
        _total = total;
        _nextCursor = next;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMore = false;
          _moreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _loading = false;
          _listError = error;
          _listErrorText = '缓存列表加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMore = false;
          _moreErrorText = '加载更多失败：$error';
        } else {
          _loading = false;
          _listErrorText = '缓存列表加载失败：$error';
        }
      });
    }
  }

  void _pruneExpansions() {
    final Set<String> present = _books.map((_CacheBook book) => book.bookUrl).toSet();
    _expanded.removeWhere((String url) => !present.contains(url));
    _chaptersByBook.removeWhere((String url, _ChapterState state) => !present.contains(url));
  }

  void _toggleExpand(String bookUrl) {
    if (_expanded.contains(bookUrl)) {
      setState(() {
        _expanded.remove(bookUrl);
        _chaptersByBook.remove(bookUrl);
      });
      return;
    }
    setState(() {
      _expanded.add(bookUrl);
      _chaptersByBook[bookUrl] = _ChapterState();
    });
    unawaited(_loadChapters(bookUrl));
  }

  Future<void> _loadChapters(String bookUrl, {bool append = false}) async {
    final _ChapterState? state = _chaptersByBook[bookUrl];
    if (state == null) {
      return;
    }
    if (append) {
      if (state.loading || state.loadingMore || state.nextCursor == null) {
        return;
      }
    } else if (state.loading) {
      return;
    }
    final String? cursor = append ? state.nextCursor : null;
    setState(() {
      if (append) {
        state.loadingMore = true;
        state.moreErrorText = '';
      } else {
        state.loading = true;
        state.error = null;
        state.errorText = '';
        state.moreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .cacheChapters(bookUrl: bookUrl, limit: _kCachePageLimit, cursor: cursor);
      if (!mounted || !identical(_chaptersByBook[bookUrl], state)) {
        return;
      }
      final List<_ChapterInfo> parsed =
          BusClient.asMapList(page['items']).map(_ChapterInfo.fromMap).toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        state.loading = false;
        state.loadingMore = false;
        if (append) {
          state.items = <_ChapterInfo>[...state.items, ...parsed];
        } else {
          state.items = parsed;
          state.selectedIndexes.clear();
        }
        state.total = total;
        state.nextCursor = next;
        final Set<int> validIndexes =
            state.items.map((_ChapterInfo chapter) => chapter.index).toSet();
        state.selectedIndexes.removeWhere((int index) => !validIndexes.contains(index));
      });
    } on BusException catch (error) {
      if (!mounted || !identical(_chaptersByBook[bookUrl], state)) {
        return;
      }
      setState(() {
        if (append) {
          state.loadingMore = false;
          state.moreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          state.loading = false;
          state.error = error;
          state.errorText = '章节缓存读取失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || !identical(_chaptersByBook[bookUrl], state)) {
        return;
      }
      setState(() {
        if (append) {
          state.loadingMore = false;
          state.moreErrorText = '加载更多失败：$error';
        } else {
          state.loading = false;
          state.errorText = '章节缓存读取失败：$error';
        }
      });
    }
  }

  void _selectAllChapters(String bookUrl, bool selectAll) {
    final _ChapterState? state = _chaptersByBook[bookUrl];
    if (state == null) {
      return;
    }
    setState(() {
      if (selectAll) {
        state.selectedIndexes
          ..clear()
          ..addAll(state.items.map((_ChapterInfo chapter) => chapter.index));
      } else {
        state.selectedIndexes.clear();
      }
    });
  }

  Future<void> _reloadAfterWrite() async {
    await _resetAndLoad();
    if (!mounted) {
      return;
    }
    for (final String url in _expanded.toList()) {
      if (_chaptersByBook.containsKey(url)) {
        await _loadChapters(url);
      }
    }
  }

  Future<void> _confirmDeleteChapters(String bookUrl, String bookName) async {
    final _ChapterState? state = _chaptersByBook[bookUrl];
    if (state == null || state.selectedIndexes.isEmpty || _mutating.contains(bookUrl)) {
      return;
    }
    final List<int> indexes = state.selectedIndexes.toList()..sort();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: const Key('cacheChapterDeleteDialog'),
          title: const Text('删除章节缓存'),
          content: Text('确定删除《$bookName》选中的 ${indexes.length} 章缓存吗？只删正文缓存文件，不动书与章节记录。'),
          actions: <Widget>[
            TextButton(
              key: const Key('cacheChapterDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('cacheChapterDeleteConfirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _deleteChapters(bookUrl, bookName, indexes);
  }

  Future<void> _deleteChapters(String bookUrl, String bookName, List<int> indexes) async {
    setState(() {
      _mutating.add(bookUrl);
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .cacheDeleteChapters(bookUrl: bookUrl, indexes: indexes);
      if (!mounted) {
        return;
      }
      final int deleted = _asInt(result['deleted']);
      final _ChapterState? state = _chaptersByBook[bookUrl];
      setState(() {
        state?.selectedIndexes.clear();
        _lastAction = 'cache.deleteChapters《$bookName》选 ${indexes.length} 章 → deleted=$deleted';
      });
      _showMessage(deleted > 0 ? '已删除 $deleted 章缓存' : '没有可删除的章节缓存');
      await _reloadAfterWrite();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'cache.deleteChapters 失败：${error.message}（${error.arktsCode}）';
      });
      _showMessage('删除章节缓存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'cache.deleteChapters 失败：$error';
      });
      _showMessage('删除章节缓存失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _mutating.remove(bookUrl);
        });
      }
    }
  }

  Future<void> _confirmClearBook(_CacheBook book) async {
    if (_mutating.contains(book.bookUrl)) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: const Key('cacheClearBookDialog'),
          title: Text('删除《${book.name}》的缓存'),
          content: Text('是否确认删除? 将清空该书全部缓存（约 ${_formatBytes(book.cacheBytes)}，即时删除、非排队）。'),
          actions: <Widget>[
            TextButton(
              key: const Key('cacheClearBookCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('cacheClearBookConfirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('确认'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _clearBook(book);
  }

  Future<void> _clearBook(_CacheBook book) async {
    setState(() {
      _mutating.add(book.bookUrl);
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .cacheClearBook(bookUrl: book.bookUrl);
      if (!mounted) {
        return;
      }
      final int bytes = _asInt(result['bytes']);
      setState(() {
        _lastAction = 'cache.clearBook《${book.name}》→ bytes=$bytes';
      });
      _showMessage(bytes > 0 ? '缓存已删除，释放 ${_formatBytes(bytes)}' : '没有可删除的缓存');
      await _reloadAfterWrite();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'cache.clearBook 失败：${error.message}（${error.arktsCode}）';
      });
      _showMessage('删除缓存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'cache.clearBook 失败：$error';
      });
      _showMessage('删除缓存失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _mutating.remove(book.bookUrl);
        });
      }
    }
  }

  Future<void> _openMaintenance() async {
    await Navigator.of(context).pushNamed('/book/cache/maintenance');
    if (!mounted) {
      return;
    }
    setState(() {
      _lastAction = '维护页返回 → 重读列表';
    });
    await _resetAndLoad();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _readout() {
    final int loadedBytes =
        _books.fold<int>(0, (int sum, _CacheBook book) => sum + book.cacheBytes);
    return 'cache.overview · phase=$_phase · 已加载 ${_books.length}/$_total 本'
        ' · 已加载占用 ${_formatBytes(loadedBytes)}'
        ' · nextCursor=${_nextCursor ?? 'null'}'
        ' · searchKey=${_searchKey.isEmpty ? '-' : _searchKey}'
        ' · $_lastAction';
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
        Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: CacheManagePage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(child: _buildReadyBody(context)),
      ],
    );
  }

  Widget _buildReadyBody(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            key: CacheManagePage.keySearch,
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (String value) {
              setState(() {});
            },
            onSubmitted: (String value) => unawaited(_applySearch(value)),
            decoration: InputDecoration(
              isDense: true,
              hintText: '搜索书名/作者（服务端 filter.searchKey）',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      key: CacheManagePage.keySearchClear,
                      tooltip: '清空搜索',
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: () => unawaited(_applySearch('')),
                    ),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        _buildNotice(theme, scheme),
        Expanded(child: _buildListArea(context)),
      ],
    );
  }

  Widget _buildNotice(ThemeData theme, ColorScheme scheme) {
    return Container(
      key: CacheManagePage.keyNotice,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '下载 / 排队 / 暂停未移植',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '端上没有下载引擎（CacheBook / BookCacheDownloadPort 无实现），本页只做「看缓存、删缓存」；排队与下载进度不会出现。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            '契约缺口：cache.overview 无逐书已缓存章数/文件数（进度条不显示）；cache.chapters 无逐章已缓存标记/大小；cache.clearBook 为即时删除（非排队）。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildListArea(BuildContext context) {
    if (_listError != null || _listErrorText.isNotEmpty) {
      return ErrorView(
        message: _listErrorText,
        error: _listError,
        onRetry: () => unawaited(_resetAndLoad()),
      );
    }
    if (_loading && _books.isEmpty) {
      return const LoadingView(label: '正在读取缓存列表…');
    }
    if (_books.isEmpty) {
      final bool searching = _searchKey.isNotEmpty;
      return EmptyState(
        icon: Icons.sd_storage_outlined,
        message: searching ? '没有匹配「$_searchKey」的已缓存书籍' : '没有已缓存的书籍',
        actionLabel: searching ? '清空搜索' : '刷新',
        onAction: () => unawaited(searching ? _applySearch('') : _refresh()),
      );
    }
    return RefreshIndicator(
      onRefresh: _resetAndLoad,
      child: ListView(
        key: CacheManagePage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          for (final _CacheBook book in _books) _buildBookCard(context, book),
          _buildFooter(context),
        ],
      ),
    );
  }

  Widget _buildBookCard(BuildContext context, _CacheBook book) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool expanded = _expanded.contains(book.bookUrl);
    final bool busy = _mutating.contains(book.bookUrl);
    return Card(
      key: Key('cacheBookRow-${book.bookUrl}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        book.name.isEmpty ? book.bookUrl : book.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${book.chapterCount} 章 · 缓存占用 ${_formatBytes(book.cacheBytes)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        book.bookUrl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: Key('cacheBookExpand-${book.bookUrl}'),
                  onPressed: () => _toggleExpand(book.bookUrl),
                  child: Text(expanded ? '收起' : '展开'),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                OutlinedButton.icon(
                  key: Key('cacheBookClear-${book.bookUrl}'),
                  onPressed: busy ? null : () => unawaited(_confirmClearBook(book)),
                  icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                  label: const Text('删除整本缓存'),
                ),
              ],
            ),
            if (expanded) _buildChapterSection(context, book, busy),
          ],
        ),
      ),
    );
  }

  Widget _buildChapterSection(BuildContext context, _CacheBook book, bool busy) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _ChapterState? state = _chaptersByBook[book.bookUrl];
    if (state == null) {
      return const SizedBox.shrink();
    }
    final bool allSelected =
        state.items.isNotEmpty && state.selectedIndexes.length == state.items.length;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '章节缓存（cache.chapters）· 已加载 ${state.items.length}/${state.total} 章 · 已勾选 ${state.selectedIndexes.length} 章',
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            '逐章「已缓存」标记与大小不在契约内；勾选后删除只删正文缓存（图片/语义缓存未移植），deleted 计数以回包为准。',
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
          ),
          if (state.errorText.isNotEmpty)
            ErrorView(
              message: state.errorText,
              error: state.error,
              onRetry: () => unawaited(_loadChapters(book.bookUrl)),
            )
          else if (state.loading && state.items.isEmpty)
            const SizedBox(
              height: 120,
              child: LoadingView(label: '正在读取章节缓存…'),
            )
          else if (state.items.isEmpty)
            const EmptyState(
              icon: Icons.menu_book_outlined,
              message: '该书没有章节记录',
            )
          else ...<Widget>[
            if (state.loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 4),
                child: LinearProgressIndicator(),
              ),
            Row(
              children: <Widget>[
                TextButton(
                  key: Key('cacheChapterSelectAll-${book.bookUrl}'),
                  onPressed: busy
                      ? null
                      : () => _selectAllChapters(book.bookUrl, !allSelected),
                  child: Text(allSelected ? '取消全选' : '全选已加载'),
                ),
                const Spacer(),
                TextButton(
                  key: Key('cacheChapterDelete-${book.bookUrl}'),
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  onPressed: busy || state.selectedIndexes.isEmpty
                      ? null
                      : () => unawaited(_confirmDeleteChapters(
                            book.bookUrl,
                            book.name.isEmpty ? book.bookUrl : book.name,
                          )),
                  child: Text('删除选中（${state.selectedIndexes.length}）'),
                ),
              ],
            ),
            for (final _ChapterInfo chapter in state.items)
              Row(
                key: Key('cacheChapterRow-${book.bookUrl}-${chapter.index}'),
                children: <Widget>[
                  Checkbox(
                    key: Key('cacheChapterCheck-${book.bookUrl}-${chapter.index}'),
                    value: state.selectedIndexes.contains(chapter.index),
                    onChanged: busy
                        ? null
                        : (bool? value) {
                            setState(() {
                              if (value == true) {
                                state.selectedIndexes.add(chapter.index);
                              } else {
                                state.selectedIndexes.remove(chapter.index);
                              }
                            });
                          },
                  ),
                  Expanded(
                    child: Text(
                      '#${chapter.index} ${chapter.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface),
                    ),
                  ),
                  if (chapter.isVolume)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '卷',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                ],
              ),
            _buildChapterFooter(context, book, state, busy),
          ],
        ],
      ),
    );
  }

  Widget _buildChapterFooter(
    BuildContext context,
    _CacheBook book,
    _ChapterState state,
    bool busy,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool blocked = busy || state.loadingMore;
    return Column(
      key: Key('cacheChapterFooter-${book.bookUrl}'),
      children: <Widget>[
        if (state.moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            state.moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          TextButton(
            key: Key('cacheChapterMoreRetry-${book.bookUrl}'),
            onPressed: blocked
                ? null
                : () => unawaited(_loadChapters(book.bookUrl, append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (state.nextCursor != null) ...<Widget>[
          TextButton(
            key: Key('cacheChapterMore-${book.bookUrl}'),
            onPressed: blocked
                ? null
                : () => unawaited(_loadChapters(book.bookUrl, append: true)),
            child: state.loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多章节（已加载 ${state.items.length} / 共 ${state.total} 章）'),
          ),
        ] else if (state.items.isNotEmpty)
          Text(
            '已加载全部 ${state.items.length} 章',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      key: CacheManagePage.keyFooter,
      children: <Widget>[
        if (_moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: CacheManagePage.keyMoreRetry,
            onPressed: _loadingMore ? null : () => unawaited(_loadOverview(append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (_nextCursor != null) ...<Widget>[
          OutlinedButton(
            key: CacheManagePage.keyMore,
            onPressed: _loadingMore ? null : () => unawaited(_loadOverview(append: true)),
            child: _loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 ${_books.length} / 共 $_total 本）'),
          ),
        ] else
          Text(
            '已加载全部 ${_books.length} 本',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: CacheManagePage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('缓存管理'),
        actions: <Widget>[
          TextButton(
            key: CacheManagePage.keyMaintenance,
            onPressed: _phase == 'ready' ? () => unawaited(_openMaintenance()) : null,
            child: const Text('维护'),
          ),
          IconButton(
            key: CacheManagePage.keyRefresh,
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
}
