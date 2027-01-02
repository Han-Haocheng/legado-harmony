// book_manage_page.dart —— 书架管理屏（#527 迁移批；消费 shelf.listBooks / shelf.groups.list /
// shelf.groups.assign / shelf.removeBooks + bookGroup.countByGroup + settings.read('bookshelf')，registry 139）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/manage/BookshelfManageRouteScreen.ets（路由宿主，groupId 参数）
//   + BookshelfManageScreen.ets（1371 行）+ BookshelfManageModels.ets（选择集合/排序纯函数）
//   + BookshelfManageController.ets（load/changeGroup/selection/move/delete/export…）
//   + ui/main/MainNavKey.ets:62 ROUTE_BOOK_MANAGE='book/manage'；:146-148 BookManageParam{groupId}
//   + ui/main/MainNavGraph.ets:396-419（ROUTE_BOOK_MANAGE/ROUTE_CACHE → BookshelfManageRouteScreen，
//     groupId 取 BookManageParam；cache 别名兜底 -1）。
// 契约：entry/src/main/ets/bridge/methods/ShelfMethods.ets / RuleMethods.ets / SettingsMethods.ets
//   shelf.listBooks(filter?, sort?) → Book[]（9 字段行投影：bookUrl,name,author,coverUrl,
//     latestChapterTitle,durChapterIndex,durChapterPos,group,type；filter 支持 group/type/nameLike/authorLike；
//     sort 支持 key=name|durChapterTime|order + order=asc|desc）
//   shelf.groups.list → BookGroup[] 投影（groupId,groupName,order,show,isPrivate）
//   shelf.groups.assign(bookUrl, groupId) → {bookUrl,groupId}（BookGroupDaoImpl.moveBook：UPDATE books SET group_id）
//   shelf.removeBooks(bookUrls) → {removed:string[]}（ShelfMethods.removeBooks：仅删 books 行）
//   bookGroup.countByGroup → {items:[{groupId,count}],total,nextCursor}（默认分页 50；分组计数）
//   settings.read('bookshelf') → {entity,values:{bookshelfSort,bookshelfSortOrder,...}}（排序设置）
//   Dart typed client 见 bus_typed.g.dart（shelfListBooks/shelfGroupsList/shelfGroupsAssign/
//   shelfRemoveBooks/bookGroupCountByGroup/settingsRead；生成物只读，禁手改）。
// 路由：MainNavKey.ets:62 'book/manage' → main.dart 命名路由 /book/manage；arguments = groupId（int）
//   或 Map{groupId}（MainNavKey.ets:146-148 BookManageParam 同名形状）；缺省 -1（全部）。
//
// 功能点映射（ArkTS 真源 → Flutter）：
//   1. 装载：settings.read('bookshelf') 取 bookshelfSort/bookshelfSortOrder → 映射为 shelf.listBooks 的
//      sort 入参；shelf.listBooks 拉全部书；shelf.groups.list 拉分组；bookGroup.countByGroup 拉分组计数。
//      boot 门沿用 ensureConnected+ensureSubscribed；加载中 LoadingView；失败 ErrorView（arktsCode + retry）。
//   2. 顶栏：返回（搜索态=退出搜索，同 ArkTS header）；标题「书架管理」；搜索开关（激活时输入框占位
//      「筛选书名/作者/书源/分组」，关闭清空关键字）；分组筛选菜单（全部/未分组/各分组 + 书数）；说明入口。
//   3. 分组筛选：选「全部」(-1) / 「未分组」(0) / 自定义 groupId → 本地 applyFilter（与 ArkTS 同口径：
//      group==0 只看未分组，custom 只看该书组，-1 全量）；切换时经 _switchGroup 重读 shelf.listBooks
//      后再过滤（对应 ArkTS BookshelfManageController.changeGroup → observeBooks 重读，Controller.ets:403,335）。
//   4. 搜索过滤（ArkTS visibleBooks）：书名/作者/分组名 包含（忽略大小写）；书源名不参与（投影无 origin）。
//   5. 排序（ArkTS sortBooks + bookshelfSort/Order）：0 阅读时间、1 书名由 bridge sort 入参落到
//      shelf.listBooks（key=durChapterTime|name，order 按 ArkTS 排序后再反转的口径换算）；2 添加时间
//      契约无对应 key/投影无 addTime → 不传 sort 保持库默认顺序，读数行/页内说明如实标注。
//   6. 多选（ArkTS selectionOfSelectVisible/InvertVisible + Controller）：行点击切换勾选；「全选」/「反选」
//      作用于当前分组过滤后的列表（state.books，不含搜索过滤，与控制器 visibleBookUrls 同口径），其它
//      分组已选保留；「清除选择」清空；选择集合以 bookUrl 为键跨分组保留；重载后剔除已不存在的书。
//   7. 书籍行（ArkTS bookRow）：☑/☐ + 书名 + 作者（空→未知作者）+ 分组名（group==0→未分组，缺组→分组 N）
//      + 最新章节（空→暂无最新章节）+ 已读进度（durChapterIndex+1 章、位置 durChapterPos；投影无
//      totalChapterNum 不显示百分比）+ 长按菜单「书籍信息」→ /book（arguments=bookUrl）。
//   8. 移入分组（ArkTS moveSelectedToGroup）：底栏「移入分组」→ 底单列「未分组 + 自定义分组（带书数）」→
//      对每本选中书调用 shelf.groups.assign(bookUrl, groupId) → 全成功「已移入分组」/ 部分失败计数 →
//      重载列表（重载后选中保留仍存在者；ArkTS 同款 resolveSelectedBooks）。
//   9. 批量删除（ArkTS DeleteBooks）：底栏「删除」→ 确认弹窗「删除书籍？」「确定要删除选中的 N 本书吗？」→
//      shelf.removeBooks(bookUrls=选中) → 以回包 removed.length 报「已删除 X 本书」→ 清空选择 + 重载。
//  10. 空态/失败：无书 → EmptyState（搜索关键字非空「没有匹配的书籍」/ 否则「该分组下没有书籍」）；
//      页内缺口说明条（manageGapNote）与说明弹窗（manageGapsDialog）列出未迁功能，不造按钮。
//  11. 事件联动：监听既有 notifyMain / sourceChanged 重读（与书架页同口径，计数进读数行）。
//  12. 读数行 bookManageReadout：phase / group / books / visible / selected / sort / counts / events / last。
//
// 缺口与取舍（如实登记、不伪造）：
//   - 下载/缓存（下载全部、缓存选中、行内缓存章数/失败文案、停止缓存、删除下载任务）：执行面/
//     下载队列无契约（无 cache.enqueue 与队列读取）→ 不迁、不造按钮；行内缓存章数可由 cache.overview
//     读 chapterCount，设置项与缓存读数本批未接；
//   - 导出（导出全部、导出设置面板、字符集/文件名模板/导出目录）：bookExport 设置项可经
//     settings.read/update 读写，但 book.export 仅单本、不带导出设置入参且无批量导出执行面 →
//     批量导出/设置面板不迁；
//   - 批量换源（换源弹层 + 逐本 changeTo）：契约无批量换源写路径 → 不迁；
//   - 运行日志弹层（Logger 缓冲）：契约无日志读取 → 不迁；
//   - 行内书源名（originName/origin）与搜索书源：shelf.listBooks 9 字段投影不含 → 不显示/不参与搜索；
//   - 行内进度百分比（totalChapterNum）：投影不含 → 只显示已读章号与位置；
//   - 删除时清理章节缓存：shelf.removeBooks 只删 books 行（ShelfMethods.ets removeBooks），不删章节
//     缓存；确认弹窗文案按实际行为写明，不照抄「章节缓存会一并清除」；
//   - 移入分组目标：ArkTS groupSheet 列了「全部」(-1)，moveBook 会写 group_id=-1（无效组）；Flutter 只列
//     0 与 >0 的合法组，不接受 -1，页内说明；
//   - 写后宿主书架刷新：ArkTS onBooksChanged → requestShelfRefresh；桥写不投 notifyMain（只有
//     shelf.upReadProgress 投），本页写后只重载自身；书架页在再次进入/收到既有事件时刷新；
//   - 分组计数 bookGroup.countByGroup 默认分页 50（契约无 cursor 入参）→ 只取第一页 items；未覆盖组
//     以本页已载书籍列表本地计数补齐，total>items 时页内说明；
//   - 分组增删改（bookGroup.save/delete）：BookshelfManageScreen 真源无分组 CRUD 入口（该能力在书架页/
//     高亮标签规则屏）→ 本屏不新增按钮，不重复第二套分组编辑；
//   - 添加书籍（shelf.addBook）：真源管理屏无「加书」入口 → 不迁（/book 加书入口在既有页）；
//   - 排序「添加时间」：bridge sort 无 addTime key、投影无 addTime → 保持默认顺序并注明；
//   - 排序「书名」桥用码点序（< 比较），ArkTS 用 localeCompare；排序方向按 ArkTS sortBooks +
//     bookshelfSortOrder 的反转口径换算（order==1 反转）；
//   - 排序设置读取失败时回落默认 阅读时间 ↑ 并在读数行标注 settings.read 失败原因。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

const int _kSortReadTime = 0;
const int _kSortName = 1;
const int _kSortAddTime = 2;

/// 页内缺口说明（不造按钮、不伪造契约外能力）。
const List<String> _kGapItems = <String>[
  '未迁操作（执行面/下载队列无契约）：下载全部 / 缓存选中 / 单本缓存·停止缓存·删除下载任务（无 cache.enqueue 与下载队列读取）；行内缓存章数（cache.overview.chapterCount）与失败文案本批未接。',
  '未迁操作（批量执行面无契约）：导出全部与导出设置面板（类型/字符集/导出目录/文件名模板/6 开关/漫画格式）——bookExport 设置项可经 settings.read/update 读写，但 book.export 仅单本且不带导出设置入参。',
  '未迁操作（批量写面无契约）：批量换源（换源弹层 + 逐本 changeTo）。',
  '未迁操作（日志读取无契约）：运行日志弹层（Logger 缓冲读取）。',
  '行内书源名（originName/origin）与搜索「书源」：shelf.listBooks 9 字段投影不含 origin/originName。',
  '行内进度百分比（totalChapterNum）：投影不含，仅显示已读章号与位置（durChapterIndex/durChapterPos）。',
  '排序「添加时间」：bridge sort 无 addTime key 且投影无 addTime → 保持库默认顺序（读数行 sort 仍显示设置值）。',
  '排序「书名」：桥按码点序（< 比较），ArkTS 真源用 localeCompare；方向按真源 sortBooks + bookshelfSortOrder 反转口径换算。',
  '删除时清章节缓存：shelf.removeBooks 只删 books 行（ShelfMethods.ets removeBooks），不删章节缓存；确认弹窗已按实际行为写明。',
  '移入分组不列「全部」(-1)：ArkTS groupSheet 的 -1 会把 book.group_id 写成 -1（无效组）；本页只列 0 与自定义组。',
  '写后书架页自动刷新：桥写不投 notifyMain（只有 shelf.upReadProgress 投），本页写后只重载自身；书架页收到既有事件/再次进入时刷新。',
  '分组增删改（bookGroup.save/delete）与加书（shelf.addBook）：BookshelfManageScreen 真源无这两类入口（分组增删改在书架页/高亮标签规则屏，加书在 /book）→ 本页不造按钮。',
  '分组计数 bookGroup.countByGroup 默认分页 50（契约无 cursor 入参）：优先取 DB 计数，分页外/未返回的组以本页已载书籍列表本地计数补齐。',
  '排序设置读取失败时回落默认 阅读时间 ↑（读数行标注 settings.read 失败原因）。',
];

int _asInt(Object? value, {int fallback = 0}) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  if (value == null) {
    return '';
  }
  return value.toString();
}

class BookManagePage extends StatefulWidget {
  const BookManagePage({super.key});

  @override
  State<BookManagePage> createState() => _BookManagePageState();
}

class _BookManagePageState extends State<BookManagePage> {
  final TextEditingController _searchController = TextEditingController();
  StreamSubscription<BusEvent>? _sub;

  String _phase = 'booting';
  String _detail = '';
  BusException? _error;
  String _errorText = '';
  bool _booted = false;
  bool _loading = true;
  bool _loadedOnce = false;
  bool _busy = false;
  String _busyLabel = '';

  int _groupId = -1;
  List<Map<String, Object?>> _allBooks = const <Map<String, Object?>>[];
  List<Map<String, Object?>> _groups = const <Map<String, Object?>>[];
  Map<int, int> _groupCounts = <int, int>{};
  int _groupCountsLoaded = 0;
  int _groupCountTotal = 0;
  String _countsNote = '';
  int _sortMode = _kSortReadTime;
  int _sortOrder = 1;
  String _sortSettingsError = '';
  bool _searchMode = false;
  String _searchKey = '';
  final Set<String> _selected = <String>{};
  int _events = 0;
  String _lastAction = 'init';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is num) {
      _groupId = args.toInt();
    } else if (args is Map) {
      _groupId = _asInt(args['groupId'], fallback: -1);
    }
    _booted = true;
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
    await hub.ensureConnected(
      onPhase: (String phase, String detail) {
        if (mounted) {
          setState(() {
            _phase = phase;
            _detail = detail;
          });
        }
      },
    );
    if (hub.phase != 'ready') {
      if (mounted) {
        setState(() {
          _phase = hub.phase;
          _detail = hub.detail;
        });
      }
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
    await _sub?.cancel();
    _sub = hub.events.listen((BusEvent event) {
      _events += 1;
      if (!mounted) {
        return;
      }
      final bool refresh =
          event.topic == 'notifyMain' || event.topic == 'sourceChanged';
      if (refresh) {
        unawaited(_reload());
      } else {
        setState(() {});
      }
    });
    await _reload(initial: true);
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _error = null;
      _errorText = '';
    });
    await _boot();
  }

  /// 真源 controller.load() + observeGroups/observeBooks：排序设置 + 全部书 + 分组 + 分组计数。
  Future<void> _reload({bool initial = false, String? action}) async {
    if (!mounted) {
      return;
    }
    final BusHub hub = BusHub.instance;
    setState(() {
      _loading = true;
      _error = null;
      _errorText = '';
    });
    try {
      int mode = _kSortReadTime;
      int order = 1;
      bool settingsOk = false;
      String settingsError = '';
      try {
        final Map<String, Object?> resp = await hub.client.settingsRead(
          entity: 'bookshelf',
        );
        final Object? raw = resp['values'];
        final Map<String, Object?> values = raw is Map
            ? Map<String, Object?>.from(raw)
            : const <String, Object?>{};
        if (values.containsKey('bookshelfSort')) {
          mode = _asInt(values['bookshelfSort'], fallback: 0);
          settingsOk = true;
        }
        if (values.containsKey('bookshelfSortOrder')) {
          order = _asInt(values['bookshelfSortOrder'], fallback: 1);
          settingsOk = true;
        }
      } on BusException catch (error) {
        settingsError =
            'settings.read(bookshelf) 失败（${error.arktsCode}）：${error.message}';
      } catch (error) {
        settingsError = 'settings.read(bookshelf) 失败：$error';
      }
      final List<Map<String, Object?>> books = await hub.client.shelfListBooks(
        sort: _sortParamFor(mode, order),
      );
      final List<Map<String, Object?>> groups = await hub.client
          .shelfGroupsList();
      final Map<int, int> counts = <int, int>{};
      int countTotal = 0;
      String countsNote = '';
      try {
        final Map<String, Object?> page = await hub.client
            .bookGroupCountByGroup();
        final Object? rawItems = page['items'];
        if (rawItems is List) {
          for (final Object? entry in rawItems) {
            if (entry is Map) {
              final Map<String, Object?> row = Map<String, Object?>.from(entry);
              counts[_asInt(row['groupId'])] = _asInt(row['count']);
            }
          }
        }
        countTotal = _asInt(page['total'], fallback: counts.length);
      } on BusException catch (error) {
        countsNote =
            'bookGroup.countByGroup 失败（${error.arktsCode}）：${error.message}';
      } catch (error) {
        countsNote = 'bookGroup.countByGroup 失败：$error';
      }
      if (!mounted) {
        return;
      }
      final Set<String> existing = <String>{};
      for (final Map<String, Object?> book in books) {
        existing.add(_asString(book['bookUrl']));
      }
      setState(() {
        _allBooks = books;
        _groups = groups;
        _groupCounts = counts;
        _groupCountsLoaded = counts.length;
        _groupCountTotal = countTotal;
        _countsNote = countsNote;
        _sortMode = mode;
        _sortOrder = order;
        _sortSettingsError = settingsOk ? '' : settingsError;
        _loading = false;
        _loadedOnce = true;
        _error = null;
        _errorText = '';
        _phase = hub.phase;
        _detail = hub.drift.isEmpty ? 'registry ok' : hub.detail;
        _selected.removeWhere((String url) => !existing.contains(url));
        _lastAction = action ?? (initial ? 'load' : 'reload');
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error;
        _errorText = '读取书架管理数据失败：${error.message}';
        _phase = hub.phase;
        _detail = 'shelf.listBooks/groups failed: $error';
        _lastAction = 'load-failed';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = null;
        _errorText = '读取书架管理数据失败：$error';
        _lastAction = 'load-failed';
      });
    }
  }

  /// ArkTS sortBooks + bookshelfSortOrder → bridge shelf.listBooks sort 入参。
  /// ArkTS 先按固定方向排、order==1 时再 reverse；桥按 order 直接翻转比较结果：
  /// - 书名：ArkTS 升序后 order==1 反转 → 降序；桥 key=name, order=desc。
  /// - 阅读时间：ArkTS 降序后 order==1 反转 → 升序；桥 key=durChapterTime, order=asc。
  /// - 添加时间：桥无 addTime key → 不传 sort（保持库默认顺序）。
  Map<String, Object?>? _sortParamFor(int mode, int order) {
    if (mode == _kSortName) {
      return <String, Object?>{
        'key': 'name',
        'order': order == 1 ? 'desc' : 'asc',
      };
    }
    if (mode == _kSortReadTime) {
      return <String, Object?>{
        'key': 'durChapterTime',
        'order': order == 1 ? 'asc' : 'desc',
      };
    }
    return null;
  }

  String _sortModeLabel(int mode) {
    if (mode == _kSortName) {
      return '书名';
    }
    if (mode == _kSortAddTime) {
      return '添加时间';
    }
    return '阅读时间';
  }

  String _sortLabel() =>
      '${_sortModeLabel(_sortMode)}${_sortOrder == 1 ? ' ↑' : ' ↓'}';

  List<Map<String, Object?>> _selectableGroups() {
    final List<Map<String, Object?>> out = <Map<String, Object?>>[];
    for (final Map<String, Object?> group in _groups) {
      if (_asInt(group['groupId']) > 0) {
        out.add(group);
      }
    }
    return out;
  }

  String _groupNameOf(int groupId) {
    if (groupId < 0) {
      return '全部';
    }
    if (groupId == 0) {
      return '未分组';
    }
    for (final Map<String, Object?> group in _groups) {
      if (_asInt(group['groupId']) == groupId) {
        return _asString(group['groupName']);
      }
    }
    return '分组 $groupId';
  }

  /// 分组书数：优先 bookGroup.countByGroup 的 DB 计数，未覆盖的组用本页已载书籍本地补齐。
  int _groupBookCount(int groupId) {
    if (groupId < 0) {
      return _allBooks.length;
    }
    final int? fromDb = _groupCounts[groupId];
    if (fromDb != null) {
      return fromDb;
    }
    int local = 0;
    for (final Map<String, Object?> book in _allBooks) {
      if (_asInt(book['group']) == groupId) {
        local += 1;
      }
    }
    return local;
  }

  /// ArkTS applyFilter：-1 全量 / 0 未分组 / 自定义 groupId 精确匹配。
  List<Map<String, Object?>> _groupFilteredBooks() {
    if (_groupId < 0) {
      return _allBooks;
    }
    return _allBooks
        .where((Map<String, Object?> book) => _asInt(book['group']) == _groupId)
        .toList();
  }

  /// ArkTS visibleBooks：书名/作者/分组名包含（忽略大小写）；书源名投影不含不参与。
  List<Map<String, Object?>> _visibleBooks() {
    final List<Map<String, Object?>> grouped = _groupFilteredBooks();
    final String key = _searchKey.trim().toLowerCase();
    if (key.isEmpty) {
      return grouped;
    }
    final List<Map<String, Object?>> out = <Map<String, Object?>>[];
    for (final Map<String, Object?> book in grouped) {
      final String name = _asString(book['name']).toLowerCase();
      final String author = _asString(book['author']).toLowerCase();
      final String groupLabel = _groupNameOf(
        _asInt(book['group']),
      ).toLowerCase();
      if (name.contains(key) ||
          author.contains(key) ||
          groupLabel.contains(key)) {
        out.add(book);
      }
    }
    return out;
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _toggleSearch() {
    setState(() {
      _searchMode = !_searchMode;
      if (!_searchMode) {
        _searchKey = '';
        _searchController.clear();
      }
      _lastAction = _searchMode ? 'search-on' : 'search-off';
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _searchKey = '';
      _lastAction = 'clear-search';
    });
  }

  void _toggleBook(String bookUrl) {
    if (_busy) {
      return;
    }
    setState(() {
      if (_selected.contains(bookUrl)) {
        _selected.remove(bookUrl);
      } else {
        _selected.add(bookUrl);
      }
      _lastAction = 'toggle';
    });
  }

  /// ArkTS controller.selectVisibleBooks：全选「当前分组列表」（不含搜索过滤），跨组已选保留。
  void _selectAllVisible() {
    if (_busy) {
      return;
    }
    final List<String> urls = _groupFilteredBooks()
        .map((Map<String, Object?> book) => _asString(book['bookUrl']))
        .toList();
    setState(() {
      _selected.addAll(urls);
      _lastAction = 'selectAll';
    });
  }

  /// ArkTS controller.invertVisibleBooks：只翻转当前分组列表，其它分组已选保留。
  void _invertVisible() {
    if (_busy) {
      return;
    }
    final List<String> urls = _groupFilteredBooks()
        .map((Map<String, Object?> book) => _asString(book['bookUrl']))
        .toList();
    setState(() {
      for (final String url in urls) {
        if (_selected.contains(url)) {
          _selected.remove(url);
        } else {
          _selected.add(url);
        }
      }
      _lastAction = 'invert';
    });
  }

  void _clearSelection() {
    if (_busy) {
      return;
    }
    setState(() {
      _selected.clear();
      _lastAction = 'clearSelection';
    });
  }

  Future<void> _openGroupFilter() async {
    if (_busy) {
      return;
    }
    final List<Map<String, Object?>> groups = _selectableGroups();
    final int? picked = await showModalBottomSheet<int>(
      context: context,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: ListView(
            key: const Key('manageGroupFilterSheet'),
            shrinkWrap: true,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  '分组筛选（当前 ${_groupNameOf(_groupId)} · 共 ${_allBooks.length} 本）',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              _groupFilterTile(sheetContext, -1, '全部'),
              _groupFilterTile(sheetContext, 0, '未分组'),
              for (final Map<String, Object?> group in groups)
                _groupFilterTile(
                  sheetContext,
                  _asInt(group['groupId']),
                  _asString(group['groupName']),
                ),
              if (_groupCountTotal > _groupCountsLoaded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    'bookGroup.countByGroup 默认分页 $_groupCountsLoaded/$_groupCountTotal，'
                    '未覆盖的组以本页已载书籍本地计数补齐。',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) {
      return;
    }
    await _switchGroup(picked);
  }

  /// 切换分组（ArkTS changeGroup → setGroup + observeBooks 重读 + refreshGroupName）：
  /// 先改 _groupId，再重读 shelf.listBooks（契约 filter 支持 group，本页沿用「全量重读后本地
  /// applyFilter」，与 ArkTS observeBooks 的 books.getAll()+applyFilter 同口径）。
  Future<void> _switchGroup(int groupId) async {
    setState(() {
      _groupId = groupId;
    });
    if (!mounted) {
      return;
    }
    await _reload(action: 'group=$groupId');
  }

  Widget _groupFilterTile(
    BuildContext sheetContext,
    int groupId,
    String label,
  ) {
    final bool selected = _groupId == groupId;
    final ThemeData theme = Theme.of(sheetContext);
    return ListTile(
      key: Key('manageGroupFilter-$groupId'),
      title: Row(
        children: <Widget>[
          Expanded(child: Text(label)),
          Text(
            '${_groupBookCount(groupId)} 本',
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
      trailing: selected
          ? Icon(Icons.check, color: theme.colorScheme.primary)
          : null,
      selected: selected,
      onTap: () => Navigator.of(sheetContext).pop(groupId),
    );
  }

  Future<void> _openMoveGroupSheet() async {
    if (_busy) {
      return;
    }
    if (_selected.isEmpty) {
      _showMessage('请先选择书籍');
      return;
    }
    final List<int> targets = <int>[0];
    for (final Map<String, Object?> group in _selectableGroups()) {
      targets.add(_asInt(group['groupId']));
    }
    final int? picked = await showModalBottomSheet<int>(
      context: context,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        return SafeArea(
          child: ListView(
            key: const Key('manageMoveGroupSheet'),
            shrinkWrap: true,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  '移入分组（选中 ${_selected.length} 本 · shelf.groups.assign）',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  '目标写入 book.group（未分组=0，自定义组>0）；不列「全部」(-1)。',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              for (final int id in targets)
                ListTile(
                  key: Key('manageMoveGroup-$id'),
                  title: Text(_groupNameOf(id)),
                  subtitle: Text('${_groupBookCount(id)} 本'),
                  onTap: () => Navigator.of(sheetContext).pop(id),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) {
      return;
    }
    await _moveSelectedToGroup(picked);
  }

  /// ArkTS moveSelectedToGroup：逐本 shelf.groups.assign（桥内 BookGroupDaoImpl.moveBook）。
  Future<void> _moveSelectedToGroup(int groupId) async {
    if (_busy || _selected.isEmpty) {
      return;
    }
    final List<String> urls = _selected.toList();
    setState(() {
      _busy = true;
      _busyLabel = 'move→$groupId';
      _lastAction = 'move→$groupId';
    });
    int ok = 0;
    final List<String> failed = <String>[];
    for (final String url in urls) {
      try {
        await BusHub.instance.client.shelfGroupsAssign(
          bookUrl: url,
          groupId: groupId,
        );
        ok += 1;
      } on BusException catch (error) {
        failed.add('${error.arktsCode}:${error.message}');
      } catch (error) {
        failed.add('$error');
      }
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _busyLabel = '';
    });
    if (failed.isEmpty) {
      _showMessage('已移入分组：${_groupNameOf(groupId)}（$ok 本）');
    } else {
      _showMessage('移入分组：成功 $ok 本，失败 ${failed.length} 本（${failed.first}）');
    }
    await _reload();
  }

  Future<void> _confirmDelete() async {
    if (_busy) {
      return;
    }
    if (_selected.isEmpty) {
      _showMessage('请先选择书籍');
      return;
    }
    final int count = _selected.length;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        return AlertDialog(
          key: const Key('manageDeleteDialog'),
          title: const Text('删除书籍？'),
          content: Text(
            '确定要删除选中的 $count 本书吗？\n\n'
            '契约说明：shelf.removeBooks 仅删除书架记录，不清理章节缓存（ArkTS 真源会一并清除章节缓存，本契约未覆盖）。',
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('manageDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('manageDeleteConfirm'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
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
    await _deleteSelected();
  }

  /// ArkTS deleteSelectedBooks：shelf.removeBooks(选中 urls) → removed 计数 → 清选择 + 重载。
  Future<void> _deleteSelected() async {
    if (_busy) {
      return;
    }
    final List<String> urls = _selected.toList();
    setState(() {
      _busy = true;
      _busyLabel = 'delete';
      _lastAction = 'delete';
    });
    String message;
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .shelfRemoveBooks(bookUrls: urls);
      final Object? rawRemoved = ack['removed'];
      final int removed = rawRemoved is List ? rawRemoved.length : urls.length;
      _selected.clear();
      message = '已删除 $removed 本书';
    } on BusException catch (error) {
      message = '删除失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '删除失败：$error';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _busyLabel = '';
    });
    _showMessage(message);
    await _reload();
  }

  /// ArkTS 书籍行菜单「书籍信息」（OpenBookInfoPreview → 宿主打开 ROUTE_BOOK_INFO）：
  /// Flutter 跳既有 /book 详情（arguments=bookUrl），返回后重载（详情页可能改名/删除）。
  Future<void> _openBookMenu(Map<String, Object?> book) async {
    final String bookUrl = _asString(book['bookUrl']);
    final String name = _asString(book['name']);
    final bool? openInfo = await showModalBottomSheet<bool>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(title: Text(name), subtitle: Text('bookUrl=$bookUrl')),
              ListTile(
                key: Key('manageBookInfo-$bookUrl'),
                leading: const Icon(Icons.info_outline),
                title: const Text('书籍信息'),
                subtitle: const Text('跳 /book 详情（ROUTE_BOOK_INFO）'),
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text('缓存 / 停止缓存 / 删除下载任务：未迁移（执行面/下载队列无契约，见页内说明）'),
              ),
            ],
          ),
        );
      },
    );
    if (openInfo != true || !mounted) {
      return;
    }
    await Navigator.of(context).pushNamed('/book', arguments: bookUrl);
    if (mounted) {
      unawaited(_reload());
    }
  }

  void _showGapsDialog() {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (BuildContext dialogContext) {
          final ThemeData theme = Theme.of(dialogContext);
          return AlertDialog(
            key: const Key('manageGapsDialog'),
            title: const Text('未迁移功能与契约缺口'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (final String item in _kGapItems)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '· $item',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                key: const Key('manageGapsClose'),
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('关闭'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _readoutBar(ThemeData theme, int visibleCount) {
    final String sortErr = _sortSettingsError.isEmpty
        ? ''
        : ' sortErr=$_sortSettingsError';
    final String countsErr = _countsNote.isEmpty
        ? ''
        : ' countsNote=$_countsNote';
    return Material(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'phase=$_phase group=$_groupId books=${_allBooks.length} '
            'visible=$visibleCount selected=${_selected.length} sort=$_sortLabel() '
            'mode=$_sortMode order=$_sortOrder '
            'counts=$_groupCountsLoaded/$_groupCountTotal events=$_events '
            'busy=${_busy ? _busyLabel : '-'} last=$_lastAction'
            '$sortErr$countsErr $_detail',
            key: const Key('bookManageReadout'),
            style: theme.textTheme.bodySmall,
          ),
        ),
      ),
    );
  }

  Widget _summaryBar(ThemeData theme, List<Map<String, Object?>> visible) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          ActionChip(
            key: const Key('manageGroupChip'),
            avatar: const Icon(Icons.folder_outlined, size: 18),
            label: Text(
              '分组：${_groupNameOf(_groupId)}（${_groupBookCount(_groupId)} 本）',
            ),
            onPressed: () {
              unawaited(_openGroupFilter());
            },
          ),
          Text(
            '已选 ${_selected.length} 项 · ${_sortLabel()}',
            key: const Key('manageSelectionSummary'),
            style: theme.textTheme.labelMedium,
          ),
          Text(
            '共 ${_allBooks.length} 本 · 当前 ${visible.length} 本',
            style: theme.textTheme.labelSmall,
          ),
          if (_sortMode == _kSortAddTime)
            Text(
              '添加时间排序契约不支持（保持默认顺序）',
              key: const Key('manageSortFallback'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
        ],
      ),
    );
  }

  Widget _selectionBar(ThemeData theme, List<Map<String, Object?>> visible) {
    final bool disabled = _busy || visible.isEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: OutlinedButton(
              key: const Key('manageSelectAll'),
              onPressed: disabled ? null : _selectAllVisible,
              child: const Text('全选'),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: OutlinedButton(
              key: const Key('manageInvertSelection'),
              onPressed: disabled ? null : _invertVisible,
              child: const Text('反选'),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: OutlinedButton(
              key: const Key('manageClearSelection'),
              onPressed: (_busy || _selected.isEmpty) ? null : _clearSelection,
              child: const Text('清除选择'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: TextField(
        key: const Key('manageSearchField'),
        controller: _searchController,
        onChanged: (String value) {
          setState(() {
            _searchKey = value;
          });
        },
        decoration: InputDecoration(
          isDense: true,
          prefixIcon: const Icon(Icons.filter_list),
          hintText: '筛选书名/作者/书源/分组',
          border: const OutlineInputBorder(),
          suffixIcon: _searchKey.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: '清空关键字',
                  onPressed: _clearSearch,
                ),
        ),
      ),
    );
  }

  Widget _body(
    ThemeData theme,
    List<Map<String, Object?>> visible,
    bool hubFailed,
  ) {
    if (hubFailed) {
      return ErrorView(
        message: _detail.isEmpty ? '书架管理加载失败' : _detail,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_error != null || _errorText.isNotEmpty) {
      return ErrorView(
        message: _errorText.isEmpty ? '书架管理加载失败' : _errorText,
        error: _error,
        onRetry: () => unawaited(_reload()),
      );
    }
    if (_phase != 'ready' || (_loading && !_loadedOnce)) {
      return LoadingView(
        label: _phase == 'ready' ? '加载书架管理…' : 'boot gate: $_phase · $_detail',
      );
    }
    if (visible.isEmpty) {
      final bool searching = _searchKey.trim().isNotEmpty;
      return EmptyState(
        icon: Icons.menu_book_outlined,
        message: searching ? '没有匹配的书籍' : '该分组下没有书籍',
        actionLabel: searching ? '清除搜索' : (_groupId >= 0 ? '查看全部' : null),
        onAction: searching
            ? _clearSearch
            : (_groupId >= 0
                  ? () {
                      unawaited(_switchGroup(-1));
                    }
                  : null),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _reload(),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        itemCount: visible.length,
        itemBuilder: (BuildContext context, int index) {
          return _bookRow(theme, visible[index]);
        },
      ),
    );
  }

  Widget _bookRow(ThemeData theme, Map<String, Object?> book) {
    final String bookUrl = _asString(book['bookUrl']);
    final String name = _asString(book['name']);
    final String author = _asString(book['author']);
    final String latest = _asString(book['latestChapterTitle']);
    final int group = _asInt(book['group']);
    final int durIndex = _asInt(book['durChapterIndex']);
    final int durPos = _asInt(book['durChapterPos']);
    final bool selected = _selected.contains(bookUrl);
    return Card(
      key: Key('manageBookRow-$bookUrl'),
      color: selected ? theme.colorScheme.secondaryContainer : null,
      child: InkWell(
        onTap: _busy ? null : () => _toggleBook(bookUrl),
        onLongPress: _busy ? null : () => unawaited(_openBookMenu(book)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Checkbox(
                key: Key('manageBookCheck-$bookUrl'),
                value: selected,
                onChanged: _busy ? null : (bool? value) => _toggleBook(bookUrl),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${author.isEmpty ? '未知作者' : author} · ${_groupNameOf(group)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      latest.isEmpty ? '暂无最新章节' : latest,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '已读第 ${durIndex + 1} 章 · 位置 $durPos',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gapNoteBar(ThemeData theme) {
    return InkWell(
      key: const Key('manageGapNote'),
      onTap: _showGapsDialog,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.info_outline,
              size: 16,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '未迁移：下载/缓存·批量导出·批量换源·运行日志等（执行面/队列/日志读取无契约，点此查看说明）',
                style: theme.textTheme.labelSmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(ThemeData theme) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('manageMoveToGroup'),
                onPressed: _busy
                    ? null
                    : () {
                        unawaited(_openMoveGroupSheet());
                      },
                icon: const Icon(Icons.drive_file_move_outline),
                label: const Text('移入分组'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                key: const Key('manageDelete'),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: _busy
                    ? null
                    : () {
                        unawaited(_confirmDelete());
                      },
                icon: const Icon(Icons.delete_outline),
                label: const Text('删除'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<Map<String, Object?>> visible = _visibleBooks();
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    return Scaffold(
      appBar: AppBar(
        title: const Text('书架管理'),
        leading: _searchMode
            ? IconButton(
                key: const Key('manageSearchClose'),
                icon: const Icon(Icons.close),
                tooltip: '退出搜索',
                onPressed: _toggleSearch,
              )
            : null,
        actions: <Widget>[
          IconButton(
            key: const Key('manageSearchToggle'),
            icon: Icon(_searchMode ? Icons.search_off : Icons.search),
            tooltip: '搜索（筛选书名/作者/书源/分组）',
            onPressed: _toggleSearch,
          ),
          IconButton(
            key: const Key('manageGroupFilter'),
            icon: const Icon(Icons.folder_copy_outlined),
            tooltip: '分组筛选',
            onPressed: () {
              unawaited(_openGroupFilter());
            },
          ),
          IconButton(
            key: const Key('manageInfoButton'),
            icon: const Icon(Icons.info_outline),
            tooltip: '未迁移功能与契约缺口',
            onPressed: _showGapsDialog,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          _readoutBar(theme, visible.length),
          _summaryBar(theme, visible),
          _selectionBar(theme, visible),
          if (_searchMode) _searchField(),
          if (_busy || (_loading && _loadedOnce))
            const LinearProgressIndicator(),
          Expanded(child: _body(theme, visible, hubFailed)),
          _gapNoteBar(theme),
          _bottomBar(theme),
        ],
      ),
    );
  }
}
