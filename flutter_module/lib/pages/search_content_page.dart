// search_content_page.dart —— 书内搜索屏（#527 迁移批；消费 searchContent.run（批 4a #653）+
// searchContent.history.list/save/delete（批 1a/3c）+ shelf.getBook，registry 129）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/searchContent/SearchContentScreen.ets（452 行，功能点清单见文件头）
//   entry/src/main/ets/bridge/methods/SearchMethods.ets（契约）
//   entry/src/main/ets/ui/main/MainNavKey.ets:96 ROUTE_SEARCH_CONTENT='book/searchContent'；
//     :255-259 SearchContentParam {bookUrl, searchWord}
//   entry/src/main/ets/ui/main/MainNavGraph.ets:266-280（onOpenChapter → ROUTE_READ_BOOK + ReadBookParam.chapterIndex）
// 契约（Dart typed client 见 bus/bus_typed.g.dart）：
//   searchContent.run(bookUrl, keyword) → [{chapterIndex, chapterTitle, resultText, queryIndexInChapter}]
//   searchContent.history.list(bookUrl?, limit?, cursor?) → {items:[{id,bookName,bookAuthor,query,time}],total,nextCursor}
//   searchContent.history.save(bookUrl, keyword) → SearchContentHistory
//   searchContent.history.delete(id?, bookUrl?, all?) → {removed}
//   shelf.getBook(bookUrl) → Book（本页用 durChapterIndex 标「当前章」；同 ArkTS AppModule.book.getBook）
// 路由：'/'+book/searchContent = /book/searchContent；arguments = Map{bookUrl, searchWord}
//   （兼容 arguments 直接为 bookUrl 字符串，searchWord 为空）。
//
// 功能点映射（ArkTS SearchContentScreen.ets 功能点清单 1-10 → Flutter）：
//   1. 搜索框提交（回车 / 「搜索」按钮；trim 后空串不发请求）→ _submit。
//   2. 命中结果列表：章节名（chapterTitle，空回落「第 N 章」）+ 命中片段（resultText，关键词高亮）。
//   3. 标题：已搜索且有结果 → 「共 N 条结果」，否则「搜索内容」。
//   4. 搜索中：顶部 LinearProgressIndicator + 「正在搜索…」/「停止」；停止 = token 自增，作废本次结果
//      （RPC 单次请求不可中断，同 ArkTS 文案「已停止（底层搜索不可中断，本次结果作废）」）。
//   5. 点击结果 → 打开对应章节：/reader arguments Map{bookUrl, chapterIndex}（reader_page 兼容 String）。
//   6. 搜索历史：列表（回填关键词并提交）/ 单条删除 / 全部清除（当前范围）。
//   7. 历史范围切换：「仅本书」/「全部书」（bookUrl 传/不传给 history.list / delete）。
//   8. 当前阅读章标记：结果行 chapterIndex == shelf.getBook.durChapterIndex → 强调色 + 「当前章」。
//   9. 「跳到当前章」：滚动到第一条当前章结果；没有 → SnackBar「结果里没有当前章节」。
//  10. 失败态：boot / 历史 / 搜索失败走 P6 ErrorView（BusException.arktsCode 透传 + retry）；
//      空态 EmptyState；加载态 LoadingView。
//  不迁移/不可用（同 ArkTS 文件头）：替换/正则开关（service 固定口径，契约无入参）、结果进度百分比
//  （SearchHit 无章节长度）、精确字符位置（reader 路由只到 chapterIndex）。
//
// 实现取舍：
//   - 历史分页：history.list 是统一分页信封（limit 默认 50、nextCursor 不透明游标），本页按
//     nextCursor 逐页拉全（同 ArkTS getAll/getByBook 整表语义），不做本地过滤/排序；行只取 id/query
//     （ArkTS 行只显示 query；bookName/bookAuthor/time 不在本屏渲染，不落状态）。
//   - 历史保存走 searchContent.history.save（契约口径：同（书,作者,关键词）覆盖 time）；保存失败不阻塞
//     搜索请求（同 ArkTS saveHistory catch 只记日志），失败记入读数行。
//   - 高亮词用最近一次已提交的 keyword（_lastKeyword），不用输入框当前文本：输入过程中结果与高亮词保持
//     一致；输入框清空时按分支显示历史面板（同 ArkTS query.trim().isEmpty 分支）。
//   - 不调用 reader.chapters.list：run 回包已带 chapterTitle（等价 ArkTS 用章节表反查 chapterTitle）。
//   - queryIndexInChapter 不参与 UI（同 service/BookSearchService.ets:29-33 注释：当前 UI 只用 chapterIndex）。
//
// 设备点检句柄：searchContentReadout / searchContentBack / searchContentInput /
//   searchContentSubmit / searchContentStop / searchContentClear / searchContentScopeToggle /
//   searchContentJump / searchContentResults / searchContentResult-<i> / searchContentResultTitle-<i> /
//   searchContentResultText-<i> / searchContentHistoryList / searchContentHistoryItem-<i> /
//   searchContentHistoryQuery-<i> / searchContentHistoryDelete-<i>。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封的默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kHistoryPageLimit = 50;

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

/// searchContent.run 一行（契约 4 字段的消费面；queryIndexInChapter 不参与 UI，见文件头）。
class _SearchHit {
  const _SearchHit({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.resultText,
  });

  factory _SearchHit.fromMap(Map<String, Object?> map) {
    return _SearchHit(
      chapterIndex: _asInt(map['chapterIndex']),
      chapterTitle: _asString(map['chapterTitle']),
      resultText: _asString(map['resultText']),
    );
  }

  final int chapterIndex;
  final String chapterTitle;
  final String resultText;
}

/// searchContent.history.list 一行（本屏只消费 id / query，见文件头）。
class _HistoryItem {
  const _HistoryItem({required this.id, required this.query});

  factory _HistoryItem.fromMap(Map<String, Object?> map) {
    return _HistoryItem(
      id: _asInt(map['id']),
      query: _asString(map['query']),
    );
  }

  final int id;
  final String query;
}

class SearchContentPage extends StatefulWidget {
  const SearchContentPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('searchContentReadout');
  static const Key keyBack = Key('searchContentBack');
  static const Key keyInput = Key('searchContentInput');
  static const Key keySubmit = Key('searchContentSubmit');
  static const Key keyStop = Key('searchContentStop');
  static const Key keyClear = Key('searchContentClear');
  static const Key keyScopeToggle = Key('searchContentScopeToggle');
  static const Key keyJump = Key('searchContentJump');
  static const Key keyResults = Key('searchContentResults');
  static const Key keyHistoryList = Key('searchContentHistoryList');

  @override
  State<SearchContentPage> createState() => _SearchContentPageState();
}

class _SearchContentPageState extends State<SearchContentPage> {
  String _phase = 'booting';
  String _detail = '';
  String _bootErrorText = '';
  BusException? _bootError;

  final TextEditingController _queryController = TextEditingController();
  final GlobalKey _currentChapterKey = GlobalKey();
  bool _booted = false;
  String _bookUrl = '';
  String _initialSearchWord = '';
  int _durChapterIndex = -1;

  bool _onlyThisBook = true;
  List<_HistoryItem> _history = <_HistoryItem>[];
  int _historyTotal = 0;
  int _historyPages = 0;
  bool _historyLoading = false;
  BusException? _historyError;
  String _historyErrorText = '';
  int _historyEpoch = 0;
  String _historyNote = 'save 未执行';

  bool _searching = false;
  bool _hasSearched = false;
  String _lastKeyword = '';
  List<_SearchHit> _results = <_SearchHit>[];
  BusException? _searchError;
  String _searchErrorText = '';
  int _token = 0;

  String _lastAction = '尚未执行操作';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _bookUrl = args;
    } else if (args is Map) {
      final Object? bookUrl = args['bookUrl'];
      final Object? searchWord = args['searchWord'];
      _bookUrl = bookUrl is String ? bookUrl : '';
      _initialSearchWord = searchWord is String ? searchWord : '';
    }
    unawaited(_boot());
  }

  @override
  void dispose() {
    _queryController.dispose();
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
    await _loadBookAndHistory();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _bootErrorText = '';
    });
    await _boot();
  }

  Future<void> _loadBookAndHistory() async {
    if (_bookUrl.isEmpty) {
      setState(() {
        _phase = 'bus-error';
        _detail = '缺少 bookUrl 参数';
        _bootError = null;
        _bootErrorText = '缺少 bookUrl 参数（arguments = Map{bookUrl, searchWord}）';
      });
      return;
    }
    try {
      final Map<String, Object?> book =
          await BusHub.instance.client.shelfGetBook(bookUrl: _bookUrl);
      final Object? dur = book['durChapterIndex'];
      _durChapterIndex = dur is num ? dur.toInt() : -1;
      _bootError = null;
      _bootErrorText = '';
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _detail = error.toString();
        _bootError = error;
        _bootErrorText = '读取书籍失败：${error.message}';
      });
      return;
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _detail = '$error';
        _bootError = null;
        _bootErrorText = '读取书籍失败：$error';
      });
      return;
    }
    if (!mounted) {
      return;
    }
    await _reloadHistory();
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = 'ready';
    });
    if (_initialSearchWord.isNotEmpty) {
      _queryController.text = _initialSearchWord;
      _queryController.selection = TextSelection.collapsed(
        offset: _initialSearchWord.length,
      );
      await _submit();
    }
  }

  /// 整表重读搜索历史：history.list 按 nextCursor 逐页拉全（limit=50），同 ArkTS reloadHistory。
  Future<void> _reloadHistory() async {
    if (!mounted) {
      return;
    }
    _historyEpoch += 1;
    final int epoch = _historyEpoch;
    setState(() {
      _historyLoading = true;
      _historyError = null;
      _historyErrorText = '';
    });
    try {
      final List<_HistoryItem> all = <_HistoryItem>[];
      String? cursor;
      int total = 0;
      int pages = 0;
      while (true) {
        final Map<String, Object?> page = await BusHub
            .instance.client
            .searchContentHistoryList(
          bookUrl: _onlyThisBook ? _bookUrl : null,
          limit: _kHistoryPageLimit,
          cursor: cursor,
        );
        all.addAll(
          BusClient.asMapList(page['items'])
              .map((Map<String, Object?> row) => _HistoryItem.fromMap(row)),
        );
        total = _asInt(page['total']);
        pages += 1;
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null) {
          break;
        }
      }
      if (!mounted || epoch != _historyEpoch) {
        return;
      }
      setState(() {
        _history = all;
        _historyTotal = total;
        _historyPages = pages;
        _historyLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _historyEpoch) {
        return;
      }
      setState(() {
        _history = <_HistoryItem>[];
        _historyLoading = false;
        _historyError = error;
        _historyErrorText = '搜索历史加载失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _historyEpoch) {
        return;
      }
      setState(() {
        _history = <_HistoryItem>[];
        _historyLoading = false;
        _historyError = null;
        _historyErrorText = '搜索历史加载失败：$error';
      });
    }
  }

  Future<void> _submit() async {
    final String keyword = _queryController.text.trim();
    if (keyword.isEmpty || _bookUrl.isEmpty) {
      return;
    }
    final int generation = _token + 1;
    _token = generation;
    setState(() {
      _searching = true;
      _hasSearched = true;
      _lastKeyword = keyword;
      _searchError = null;
      _searchErrorText = '';
      _results = <_SearchHit>[];
      _lastAction = 'searchContent.run(keyword=$keyword) 发起';
    });
    await _recordHistory(keyword);
    if (generation != _token || !mounted) {
      return;
    }
    try {
      final List<Map<String, Object?>> rows =
          await BusHub.instance.client.searchContentRun(
        bookUrl: _bookUrl,
        keyword: keyword,
      );
      if (generation != _token || !mounted) {
        return;
      }
      setState(() {
        _results = rows.map(_SearchHit.fromMap).toList();
        _searching = false;
        _lastAction = 'searchContent.run(keyword=$keyword) 完成：${_results.length} 条';
      });
    } on BusException catch (error) {
      if (generation != _token || !mounted) {
        return;
      }
      setState(() {
        _results = <_SearchHit>[];
        _searching = false;
        _searchError = error;
        _searchErrorText = error.message.isEmpty ? '搜索失败' : error.message;
        _lastAction =
            'searchContent.run 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
    } catch (error) {
      if (generation != _token || !mounted) {
        return;
      }
      setState(() {
        _results = <_SearchHit>[];
        _searching = false;
        _searchError = null;
        _searchErrorText = '$error';
        _lastAction = 'searchContent.run 失败 $error';
      });
    }
  }

  /// 搜索历史保存（失败不阻塞搜索；写后重读历史）。
  Future<void> _recordHistory(String keyword) async {
    try {
      await BusHub.instance.client.searchContentHistorySave(
        bookUrl: _bookUrl,
        keyword: keyword,
      );
      _historyNote = 'save ok ($keyword)';
    } on BusException catch (error) {
      _historyNote =
          'save 失败 arktsCode=${error.arktsCode} message=${error.message}';
    } catch (error) {
      _historyNote = 'save 失败 $error';
    }
    if (mounted) {
      await _reloadHistory();
    }
  }

  void _stop() {
    _token += 1;
    setState(() {
      _searching = false;
      _lastAction = '停止：作废本次结果（token=$_token）';
    });
    _showMessage('已停止（底层搜索不可中断，本次结果作废）');
  }

  Future<void> _toggleHistoryScope() async {
    setState(() {
      _onlyThisBook = !_onlyThisBook;
    });
    await _reloadHistory();
  }

  Future<void> _deleteHistory(_HistoryItem item) async {
    String message = '';
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .searchContentHistoryDelete(id: item.id);
      if (mounted) {
        setState(() {
          _lastAction =
              'searchContent.history.delete(id=${item.id}) ok removed=${_asInt(ack['removed'])}';
        });
      }
    } on BusException catch (error) {
      message = '删除历史失败：${error.message}';
      if (mounted) {
        setState(() {
          _lastAction =
              'searchContent.history.delete 失败 arktsCode=${error.arktsCode} message=${error.message}';
        });
      }
    } catch (error) {
      message = '删除历史失败：$error';
    }
    if (!mounted) {
      return;
    }
    if (message.isEmpty) {
      await _reloadHistory();
    } else {
      _showMessage(message);
    }
  }

  Future<void> _clearHistory() async {
    final bool byBook = _onlyThisBook;
    String message = '已清除搜索历史';
    bool ok = false;
    try {
      final Map<String, Object?> ack = byBook
          ? await BusHub.instance.client
              .searchContentHistoryDelete(bookUrl: _bookUrl)
          : await BusHub.instance.client
              .searchContentHistoryDelete(all: true);
      ok = true;
      if (mounted) {
        setState(() {
          _lastAction =
              'searchContent.history.delete(${byBook ? 'bookUrl' : 'all'}) ok removed=${_asInt(ack['removed'])}';
        });
      }
    } on BusException catch (error) {
      message = '清除失败：${error.message}';
      if (mounted) {
        setState(() {
          _lastAction =
              'searchContent.history.delete 失败 arktsCode=${error.arktsCode} message=${error.message}';
        });
      }
    } catch (error) {
      message = '清除失败：$error';
    }
    if (!mounted) {
      return;
    }
    if (ok) {
      await _reloadHistory();
    }
    if (!mounted) {
      return;
    }
    _showMessage(message);
  }

  int _currentChapterResultIndex() {
    return _results.indexWhere(
      (_SearchHit hit) => hit.chapterIndex == _durChapterIndex,
    );
  }

  void _locateCurrentChapter() {
    final int index = _currentChapterResultIndex();
    if (index < 0) {
      _showMessage('结果里没有当前章节');
      return;
    }
    final BuildContext? target = _currentChapterKey.currentContext;
    if (target != null) {
      unawaited(Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 200),
        alignment: 0.0,
      ));
    }
    setState(() {
      _lastAction = '跳到当前章：chapterIndex=$_durChapterIndex 结果序号=$index';
    });
  }

  void _openChapter(_SearchHit hit) {
    if (hit.chapterIndex < 0) {
      return;
    }
    setState(() {
      _lastAction = '打开章节：chapterIndex=${hit.chapterIndex}';
    });
    unawaited(
      Navigator.of(context).pushNamed(
        '/reader',
        arguments: <String, Object?>{
          'bookUrl': _bookUrl,
          'chapterIndex': hit.chapterIndex,
        },
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _readout() {
    return 'searchContent · phase=$_phase'
        ' · bookUrl=$_bookUrl'
        ' · keyword=${_lastKeyword.isEmpty ? '-' : _lastKeyword}'
        ' · 结果 ${_results.length} 条（hasSearched=$_hasSearched · searching=$_searching · token=$_token）'
        ' · 历史 ${_history.length}/$_historyTotal 条（scope=${_onlyThisBook ? '仅本书' : '全部书'} · $_historyPages 页）'
        ' · durChapterIndex=$_durChapterIndex'
        ' · $_historyNote'
        ' · $_lastAction';
  }

  Widget _buildSearchRow(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              key: SearchContentPage.keyInput,
              controller: _queryController,
              textInputAction: TextInputAction.search,
              onChanged: (String value) {
                setState(() {});
              },
              onSubmitted: (String value) => unawaited(_submit()),
              decoration: InputDecoration(
                hintText: '搜索正文…',
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: SearchContentPage.keySubmit,
            onPressed: () => unawaited(_submit()),
            child: const Text('搜索'),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchingRow(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '正在搜索…',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(
            key: SearchContentPage.keyStop,
            onPressed: _stop,
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            child: const Text('停止'),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (_searchError != null || _searchErrorText.isNotEmpty) {
      return ErrorView(
        message: '搜索失败：$_searchErrorText',
        error: _searchError,
        onRetry: () => unawaited(_submit()),
      );
    }
    if (_queryController.text.trim().isEmpty) {
      return _buildHistoryPanel(context);
    }
    if (_hasSearched && !_searching && _results.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off,
        message: '没有找到相关内容！',
      );
    }
    return _buildResults(context);
  }

  Widget _buildHistoryPanel(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Widget listArea;
    if (_historyLoading) {
      listArea = const LoadingView(label: '正在读取搜索历史…');
    } else if (_historyError != null || _historyErrorText.isNotEmpty) {
      listArea = ErrorView(
        message: _historyErrorText.isEmpty ? '搜索历史加载失败' : _historyErrorText,
        error: _historyError,
        onRetry: () => unawaited(_reloadHistory()),
      );
    } else if (_history.isEmpty) {
      listArea = const EmptyState(
        icon: Icons.history,
        message: '暂无搜索历史',
      );
    } else {
      listArea = ListView(
        key: SearchContentPage.keyHistoryList,
        padding: const EdgeInsets.only(bottom: 24),
        children: <Widget>[
          for (int i = 0; i < _history.length; i++)
            _buildHistoryRow(context, i),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: TextButton(
                key: SearchContentPage.keyClear,
                onPressed: () => unawaited(_clearHistory()),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                child: const Text('清除搜索历史'),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '搜索历史',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.primary,
                  ),
                ),
              ),
              OutlinedButton(
                key: SearchContentPage.keyScopeToggle,
                onPressed: () => unawaited(_toggleHistoryScope()),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                ),
                child: Text(_onlyThisBook ? '仅本书' : '全部书'),
              ),
            ],
          ),
        ),
        Expanded(child: listArea),
      ],
    );
  }

  Widget _buildHistoryRow(BuildContext context, int index) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _HistoryItem item = _history[index];
    return InkWell(
      key: Key('searchContentHistoryItem-$index'),
      onTap: () {
        _queryController.text = item.query;
        _queryController.selection = TextSelection.collapsed(
          offset: item.query.length,
        );
        unawaited(_submit());
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                item.query,
                key: Key('searchContentHistoryQuery-$index'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            IconButton(
              key: Key('searchContentHistoryDelete-$index'),
              tooltip: '删除历史',
              icon: Icon(Icons.close, size: 18, color: scheme.onSurfaceVariant),
              onPressed: () => unawaited(_deleteHistory(item)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int currentIndex = _currentChapterResultIndex();
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '替换开关 / 正则开关不可用（service 固定口径）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (_results.isNotEmpty)
                TextButton(
                  key: SearchContentPage.keyJump,
                  onPressed: _locateCurrentChapter,
                  child: const Text('跳到当前章'),
                ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            key: SearchContentPage.keyResults,
            padding: const EdgeInsets.only(bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < _results.length; i++)
                  _buildResultRow(context, i, currentIndex),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultRow(BuildContext context, int index, int currentIndex) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _SearchHit hit = _results[index];
    final bool isCurrent = hit.chapterIndex == _durChapterIndex;
    final String title = hit.chapterTitle.isNotEmpty
        ? hit.chapterTitle
        : '第 ${hit.chapterIndex + 1} 章';
    final Widget row = InkWell(
      key: Key('searchContentResult-$index'),
      onTap: hit.chapterIndex >= 0 ? () => _openChapter(hit) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    title,
                    key: Key('searchContentResultTitle-$index'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isCurrent
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (isCurrent)
                  Text(
                    '当前章',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            _buildHitText(context, hit, index),
          ],
        ),
      ),
    );
    if (index == currentIndex) {
      return Container(key: _currentChapterKey, child: row);
    }
    return row;
  }

  Widget _buildHitText(BuildContext context, _SearchHit hit, int index) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TextStyle? baseStyle = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurface,
    );
    final String text = hit.resultText;
    final String keyword = _lastKeyword;
    final int hitIndex = keyword.isEmpty
        ? -1
        : text.toLowerCase().indexOf(keyword.toLowerCase());
    if (hitIndex < 0) {
      return Text(
        text,
        key: Key('searchContentResultText-$index'),
        style: baseStyle,
      );
    }
    final int end = (hitIndex + keyword.length) <= text.length
        ? hitIndex + keyword.length
        : text.length;
    final String before = text.substring(0, hitIndex);
    final String match = text.substring(hitIndex, end);
    final String after = text.substring(end);
    return Text.rich(
      TextSpan(
        children: <InlineSpan>[
          TextSpan(text: before),
          TextSpan(text: match, style: TextStyle(color: scheme.primary)),
          TextSpan(text: after),
        ],
      ),
      key: Key('searchContentResultText-$index'),
      style: baseStyle,
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_phase == 'bus-error' || _phase == 'boot-timeout') {
      return ErrorView(
        message: _bootErrorText.isNotEmpty
            ? _bootErrorText
            : '页面引导失败：${_detail.isEmpty ? _phase : _detail}',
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
                key: SearchContentPage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        _buildSearchRow(context),
        if (_searching) ...<Widget>[
          const LinearProgressIndicator(),
          _buildSearchingRow(context),
        ],
        Expanded(
          child: Builder(
            builder: (BuildContext contentContext) =>
                _buildContent(contentContext),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final String title = _hasSearched && _results.isNotEmpty
        ? '共 ${_results.length} 条结果'
        : '搜索内容';
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: SearchContentPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(title),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}
