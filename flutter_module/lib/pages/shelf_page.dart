// shelf_page.dart —— 书架页闭环（issue #518 B1 第一批；#527 批② 加分组视图与 /book 详情路由）。
//
// 功能点（新 UI 自由组织，M3）：
//   1. boot 门（BusHub.ensureConnected）+ shelf.listBooks 渲染（封面/书名/作者/最新章/进度）；
//   2. shelf.upReadProgress 进度回写（卡片菜单「进度回写 +1 章」），写后重拉列表对账；
//   3. 分组视图（#527 批②）：shelf.groups.list 渲染分组抽屉，选定分组用 shelf.listBooks
//      (filter:{group:id}) 服务端过滤重拉，抽屉显示本组本书数；全部视图不带 filter；
//   4. 卡片点击 / 菜单「书籍详情」→ 命名路由 /book（arguments = bookUrl 字符串），
//      详情承载移入 pages/book_page.dart，本页内嵌详情弹窗删除（§5.2 替换即删除）；
//      听书类书籍（type & BookType.audio=0x20）卡片点击 → 命名路由 /book/audio/play（arguments = bookUrl 字符串）；
//   5. shelf.groups.assign 移动分组（长按卡片或卡片菜单），写后重拉对账；
//   6. bus.subscribe 事件消费：sourceChanged / notifyMain 触发书架重拉（消费 ArkTS 落库成功
//      后投递的通知，维持当前分组视图语义），事件计数进读数行；
//   7. bus 读数行：phase / caps / 书本数 / 当前视图 / drift / subscribed / received（句柄 busReadout）；
//   8. 加书入口（#527 批④）：AppBar 加号 → 命名路由 /book（哨兵参数 '__add__'）→
//      book_page 的 addBook 表单；pop 携带新 bookUrl 时接着落到详情页，取消原样回书架。
//   9. 卡片角标三件（#377）：
//      - 未读角标：max(totalChapterNum - durChapterIndex - 1, 0) > 0 时显示数字
//        （语义对齐 BookshelfModels.ets:68-69 getUnreadChapterNum() / 上游 BookShelfItem.kt:52）；
//      - 更新圆点：lastCheckCount > 0 时显示（BookshelfModels.ets:63-65 isNew() / 上游 BookShelfItem.kt:50）；
//      - 类型标签：按上游 BookItem.kt:767-779 when 顺序取位（视频→音频→漫画→网页文件→本地→小说），
//        位定义见 constant/BookType.ets；
//      - 位置：未读角标/更新圆点贴封面左上角（避让右上角 PopupMenuButton ⋯），类型标签贴封面左下角带半透明底；
//      - 字段均以 (book[key] as num?) 容错，缺失/null 保守不渲染；键 Key('shelfUnreadBadge') /
//        Key('shelfUpdateDot') / Key('shelfTypeLabel') 供设备点检。
//      - 与上游差异登记：上游受设置门控（showUnread / showUnreadNew / showTip，默认 true/true/false，
//        见 BookItem.kt:766-778：未读需 showUnread、更新圆点需 showUnread && showUnreadNew、类型标签需 showTip）；
//        Flutter 书架当前不读这些设置键，三件默认渲染（按 #377 卡片判据要求可见可断言）；因此默认状态
//        下类型标签与上游默认（showTip=false 不显示）不同，后续接设置键时再对齐门控。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

class ShelfPage extends StatefulWidget {
  const ShelfPage({super.key});

  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _error;
  int _capabilities = -1;
  int _received = 0;
  int _subscribedCount = 0;
  List<Map<String, Object?>> _books = const <Map<String, Object?>>[];
  List<Map<String, Object?>> _groups = const <Map<String, Object?>>[];
  /// 当前分组视图：-1 = 全部书籍；其余 = 抽屉里选定的 groupId（listBooks filter.group）。
  int _viewGroup = -1;
  StreamSubscription<BusEvent>? _sub;

  /// 分组抽屉打开句柄（device 点检 UiTest 也可用 key 找到本键后免坐标驱动抽屉）。
  static final GlobalKey<ScaffoldState> _scaffoldKey =
      GlobalKey<ScaffoldState>(debugLabel: 'shelfGroupDrawerScaffold');

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    await hub.ensureConnected(onPhase: (String phase, String detail) {
      if (mounted) {
        setState(() {
          _phase = phase;
          _detail = detail;
        });
      }
    });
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
      _received += 1;
      final bool refresh = event.topic == 'sourceChanged' || event.topic == 'notifyMain';
      if (!mounted) {
        return;
      }
      setState(() {});
      if (refresh) {
        unawaited(_reload());
      }
    });
    await _reload();
  }

  /// 失败态重试：重置门状态后重跑 boot（ensureConnected 幂等，订阅监听先取消防重复）。
  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _error = null;
    });
    await _boot();
  }

  Future<void> _reload() async {
    final BusClient bus = BusHub.instance.client;
    try {
      // 分组视图走服务端过滤：filter:{group:id}（ShelfMethods.ets matches() 的 group 判定）。
      final Map<String, Object?>? filter = _viewGroup >= 0
          ? <String, Object?>{'group': _viewGroup}
          : null;
      final List<Map<String, Object?>> books =
          await bus.shelfListBooks(filter: filter);
      final List<Map<String, Object?>> groups = await bus.shelfGroupsList();
      if (!mounted) {
        return;
      }
      setState(() {
        _books = books;
        _groups = groups;
        _error = null;
        _phase = BusHub.instance.phase;
        _detail = BusHub.instance.drift.isEmpty ? 'registry ok' : BusHub.instance.detail;
        _capabilities = BusHub.instance.capabilities;
        _received = BusHub.instance.received;
        _subscribedCount = BusHub.instance.subscribed.length;
      });
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _error = error;
          _detail = 'shelf.listBooks failed: $error';
        });
      }
    }
  }

  /// 抽屉里的分组角标计数：浅匹配 book.group == groupId（多值分组书只计入「全部」视图）。
  int _countOfGroup(int groupId) {
    int count = 0;
    for (final Map<String, Object?> book in _books) {
      if (((book['group'] as num?) ?? 0).toInt() == groupId) {
        count += 1;
      }
    }
    return count;
  }

  Future<void> _switchGroup(int groupId) async {
    if (_viewGroup == groupId) {
      return;
    }
    setState(() {
      _viewGroup = groupId;
    });
    await _reload();
  }

  void _openGroupDrawer() {
    // 用 ScaffoldStateKey 开抽屉：State 的 context 在 Scaffold 之上，直接 Scaffold.of(context)
    // 会抛 no Scaffold 异常（AppBar actions 点击无响应，点检缺陷 #530 复检）；leading 汉堡键是
    // Scaffold 内部实现不走这条路径，故同一抽屉它一直正常。
    _scaffoldKey.currentState?.openDrawer();
  }

  String _groupNameOf(int groupId) {
    for (final Map<String, Object?> group in _groups) {
      if (((group['groupId'] as num?) ?? 0).toInt() == groupId) {
        return (group['groupName'] as String?) ?? '分组 $groupId';
      }
    }
    return groupId == 0 ? '未分组' : '分组 $groupId（不在 groups.list）';
  }

  Future<void> _openBook(Map<String, Object?> book) async {
    final String bookUrl = (book['bookUrl'] as String?) ?? '';
    // shelf.listBooks bookRow 含 type；BookType.audio = 0b100000（constant/BookType.ets）。
    final int type = ((book['type'] as num?) ?? 0).toInt();
    if ((type & 0x20) != 0) {
      await Navigator.of(context).pushNamed('/book/audio/play', arguments: bookUrl);
      return;
    }
    await _openBookFlow(bookUrl);
  }

  /// /book 详情流（#527 批④ 扩展）：pushNamed 等返回；
  /// updateBook 不投 notifyMain（真源 ShelfMethods.ets 只在 upReadProgress 后投），
  /// 返回本页时主动重拉一次，避免详情页改名后书架网格显示旧名。
  Future<void> _openBookFlow(String bookUrl) async {
    await Navigator.of(context).pushNamed('/book', arguments: bookUrl);
    if (mounted) {
      unawaited(_reload());
    }
  }

  /// 加书流（#527 批④）：/book 哨兵参数 '__add__' 进添加模式；
  /// book_page 的 addBook 表单成功时 pop 回新 bookUrl（非空再落详情页），取消返回 null。
  Future<void> _openAddBookFlow() async {
    final Object? created =
        await Navigator.of(context).pushNamed('/book', arguments: '__add__');
    if (!mounted || created is! String || created.isEmpty) {
      return;
    }
    await _openBookFlow(created);
  }

  Future<void> _writeProgress(Map<String, Object?> book) async {
    final BusClient bus = BusHub.instance.client;
    final String bookUrl = (book['bookUrl'] as String?) ?? '';
    final int index = ((book['durChapterIndex'] as num?) ?? 0).toInt() + 1;
    try {
      final Map<String, Object?> ack =
          await bus.shelfUpReadProgress(bookUrl: bookUrl, index: index, pos: 0);
      if (!mounted) {
        return;
      }
      final int ackIndex = ((ack['index'] as num?) ?? index).toInt();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('进度回写 ok：$bookUrl → index=$ackIndex'),
      ));
      await _reload();
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('回写失败：$error')));
      }
    }
  }

  Future<void> _assignGroup(Map<String, Object?> book) async {
    final BusClient bus = BusHub.instance.client;
    final String bookUrl = (book['bookUrl'] as String?) ?? '';
    if (_groups.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('暂无分组（groups.list 为空）')));
      }
      return;
    }
    final int? picked = await showModalBottomSheet<int>(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: _groups
                .map((Map<String, Object?> group) => ListTile(
                      title: Text((group['groupName'] as String?) ?? ''),
                      subtitle: Text('groupId=${group['groupId'] ?? 0}'),
                      onTap: () => Navigator.of(context).pop(((group['groupId'] as num?) ?? 0).toInt()),
                    ))
                .toList(),
          ),
        );
      },
    );
    if (picked == null) {
      return;
    }
    try {
      await bus.shelfGroupsAssign(bookUrl: bookUrl, groupId: picked);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('分组已改为 groupId=$picked')));
      await _reload();
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('groups.assign 失败：$error')));
      }
    }
  }

  /// 页面内容态：P6 组件统一消费（失败→ErrorView 重试=重拉 / 加载→LoadingView / 空→EmptyState）。
  Widget _buildBody(BuildContext context) {
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (hubFailed) {
      return ErrorView(
        message: _detail.isEmpty ? '书架加载失败' : _detail,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_error != null) {
      return ErrorView(
        message: _detail.isEmpty ? '书架加载失败' : _detail,
        error: _error,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_phase != 'ready') {
      return LoadingView(
        label: _detail.isEmpty
            ? 'boot gate: $_phase'
            : 'boot gate: $_phase · $_detail',
      );
    }
    if (_books.isEmpty) {
      final bool inGroup = _viewGroup >= 0;
      return EmptyState(
        icon: Icons.menu_book_outlined,
        message: inGroup
            ? '分组「${_groupNameOf(_viewGroup)}」暂无书籍'
            : '书架为空（bus 已通）',
        actionLabel: inGroup ? null : '添加书籍',
        onAction: inGroup ? null : () => unawaited(_openAddBookFlow()),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: GridView.builder(
        padding: const EdgeInsets.all(12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 180,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 0.62,
        ),
        itemCount: _books.length,
        itemBuilder: (BuildContext context, int index) {
          final Map<String, Object?> book = _books[index];
          return _BookCard(
            book: book,
            onOpen: () => unawaited(_openBook(book)),
            onWriteProgress: () => unawaited(_writeProgress(book)),
            onAssignGroup: () => unawaited(_assignGroup(book)),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      drawer: _buildGroupDrawer(context),
      appBar: AppBar(
        title: Text(_viewGroup < 0 ? '书架' : '书架 · ${_groupNameOf(_viewGroup)}'),
        actions: <Widget>[
          IconButton(
            key: const Key('btnAddBook'),
            icon: const Icon(Icons.add),
            tooltip: '添加书籍（shelf.addBook）',
            onPressed: () => unawaited(_openAddBookFlow()),
          ),
          IconButton(
            key: const Key('btnGroupDrawer'),
            icon: const Icon(Icons.folder_copy_outlined),
            tooltip: '分组视图',
            onPressed: _openGroupDrawer,
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: '设置',
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'phase=$_phase caps=$_capabilities books=${_books.length} view=$_viewGroup '
                  'subscribed=$_subscribedCount events=$_received $_detail',
                  key: const Key('busReadout'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: <Widget>[
                FilterChip(
                  key: const Key('chipViewAll'),
                  selected: _viewGroup < 0,
                  label: const Text('全部书籍'),
                  onSelected: (bool selected) =>
                      selected ? unawaited(_switchGroup(-1)) : null,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _viewGroup < 0
                        ? '视图：全部（${_books.length} 本）'
                        : '视图：${_groupNameOf(_viewGroup)}（${_books.length} 本，filter.group=$_viewGroup）',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _buildBody(context),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupDrawer(BuildContext context) {
    return Drawer(
      key: const Key('groupDrawer'),
      child: SafeArea(
        child: ListView(
          padding: EdgeInsets.zero,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('分组视图（shelf.groups.list）',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            ListTile(
              key: const Key('drawerAll'),
              leading: const Icon(Icons.all_inbox_outlined),
              title: const Text('全部书籍'),
              trailing: _viewGroup < 0 ? const Icon(Icons.check) : null,
              selected: _viewGroup < 0,
              onTap: () {
                Navigator.of(context).pop();
                unawaited(_switchGroup(-1));
              },
            ),
            const Divider(),
            if (_groups.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: EmptyState(
                  icon: Icons.folder_off_outlined,
                  message: '暂无分组（groups.list 为空）',
                ),
              )
            else
              ..._groups.map((Map<String, Object?> group) {
                final int groupId = ((group['groupId'] as num?) ?? 0).toInt();
                return ListTile(
                  leading: const Icon(Icons.folder_outlined),
                  title: Text((group['groupName'] as String?) ?? ''),
                  subtitle: Text('groupId=$groupId · 本书 ${_countOfGroup(groupId)}'),
                  trailing: _viewGroup == groupId ? const Icon(Icons.check) : null,
                  selected: _viewGroup == groupId,
                  onTap: () {
                    Navigator.of(context).pop();
                    unawaited(_switchGroup(groupId));
                  },
                );
              }),
          ],
        ),
      ),
    );
  }
}

// #377 类型标签：按上游 BookItem.kt:767-779 when 顺序取位（位定义见 constant/BookType.ets）。
String _bookTypeLabel(int type) {
  if ((type & 0x4) != 0) {
    return '视频';
  }
  if ((type & 0x20) != 0) {
    return '音频';
  }
  if ((type & 0x40) != 0) {
    return '漫画';
  }
  if ((type & 0x80) != 0) {
    return '网页文件';
  }
  if ((type & 0x100) != 0) {
    return '本地';
  }
  return '小说';
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.onOpen,
    required this.onWriteProgress,
    required this.onAssignGroup,
  });

  final Map<String, Object?> book;
  final VoidCallback onOpen;
  final VoidCallback onWriteProgress;
  final VoidCallback onAssignGroup;

  @override
  Widget build(BuildContext context) {
    final String name = (book['name'] as String?) ?? '';
    final String author = (book['author'] as String?) ?? '';
    final String latest = (book['latestChapterTitle'] as String?) ?? '';
    final String cover = (book['coverUrl'] as String?) ?? '';
    final num? durRaw = book['durChapterIndex'] as num?;
    final int durIndex = (durRaw ?? 0).toInt();
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    // #377 角标数据：全部 as num? 容错，缺失/null 保守不渲染。
    final num? totalRaw = book['totalChapterNum'] as num?;
    final num? lastCheckRaw = book['lastCheckCount'] as num?;
    final num? typeRaw = book['type'] as num?;
    final int diff = (totalRaw == null || durRaw == null)
        ? 0
        : totalRaw.toInt() - durRaw.toInt() - 1;
    final int unread = diff > 0 ? diff : 0;
    final bool showUnread = unread > 0;
    final bool showUpdateDot = lastCheckRaw != null && lastCheckRaw.toInt() > 0;
    final String? typeLabel = typeRaw == null ? null : _bookTypeLabel(typeRaw.toInt());
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onAssignGroup,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  cover.isEmpty
                      ? const ColoredBox(
                          color: Color(0x11800000),
                          child: Icon(Icons.menu_book_outlined, size: 40),
                        )
                      : Image(
                          image: NetworkImage(cover),
                          fit: BoxFit.cover,
                          errorBuilder:
                              (BuildContext context, Object error, StackTrace? stack) => const ColoredBox(
                            color: Color(0x11800000),
                            child: Icon(Icons.menu_book_outlined, size: 40),
                          ),
                        ),
                  if (showUnread || showUpdateDot)
                    Positioned(
                      left: 4,
                      top: 4,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (showUnread)
                            Container(
                              key: const Key('shelfUnreadBadge'),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              constraints: const BoxConstraints(minWidth: 20),
                              decoration: BoxDecoration(
                                color: scheme.error,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '$unread',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onError,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          if (showUnread && showUpdateDot) const SizedBox(width: 4),
                          if (showUpdateDot)
                            Container(
                              key: const Key('shelfUpdateDot'),
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (typeLabel != null)
                    Positioned(
                      left: 0,
                      bottom: 0,
                      child: Container(
                        key: const Key('shelfTypeLabel'),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: scheme.inverseSurface.withValues(alpha: 0.78),
                          borderRadius: const BorderRadius.only(
                            topRight: Radius.circular(6),
                          ),
                        ),
                        child: Text(
                          typeLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onInverseSurface,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    right: 4,
                    top: 4,
                    child: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_vert),
                      onSelected: (String action) {
                        if (action == 'progress') {
                          onWriteProgress();
                        } else if (action == 'details') {
                          onOpen();
                        } else if (action == 'group') {
                          onAssignGroup();
                        }
                      },
                      itemBuilder: (BuildContext context) => const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(value: 'progress', child: Text('进度回写 +1 章')),
                        PopupMenuItem<String>(value: 'details', child: Text('书籍详情')),
                        PopupMenuItem<String>(value: 'group', child: Text('移动分组')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 2),
                  Text(author, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(latest.isEmpty ? '已读第 $durIndex 章' : '已读第 $durIndex 章 · $latest',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
