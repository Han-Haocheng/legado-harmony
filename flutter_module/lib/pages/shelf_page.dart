// shelf_page.dart —— 书架页闭环（issue #518 B1 第一批）。
//
// 功能点（新 UI 自由组织，M3）：
//   1. boot 门（BusHub.ensureConnected）+ shelf.listBooks 渲染（封面/书名/作者/最新章/进度）；
//   2. shelf.upReadProgress 进度回写（卡片菜单「进度回写 +1 章」），写后重拉列表对账；
//   3. shelf.getBook 详情弹窗；shelf.groups.list + shelf.groups.assign 移动分组；
//   4. bus.subscribe 事件消费：sourceChanged / notifyMain 触发书架重拉，事件计数进读数行；
//   5. bus 读数行：phase / caps / 书本数 / drift / subscribed / received（数据化句柄 busReadout）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';

class ShelfPage extends StatefulWidget {
  const ShelfPage({super.key});

  @override
  State<ShelfPage> createState() => _ShelfPageState();
}

class _ShelfPageState extends State<ShelfPage> {
  String _phase = 'booting';
  String _detail = '';
  int _capabilities = -1;
  int _received = 0;
  int _subscribedCount = 0;
  List<Map<String, Object?>> _books = const <Map<String, Object?>>[];
  List<Map<String, Object?>> _groups = const <Map<String, Object?>>[];
  StreamSubscription<BusEvent>? _sub;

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

  Future<void> _reload() async {
    final BusClient bus = BusHub.instance.client;
    try {
      final List<Map<String, Object?>> books = await bus.shelfListBooks();
      final List<Map<String, Object?>> groups = await bus.shelfGroupsList();
      if (!mounted) {
        return;
      }
      setState(() {
        _books = books;
        _groups = groups;
        _phase = BusHub.instance.phase;
        _detail = BusHub.instance.drift.isEmpty ? 'registry ok' : BusHub.instance.detail;
        _capabilities = BusHub.instance.capabilities;
        _received = BusHub.instance.received;
        _subscribedCount = BusHub.instance.subscribed.length;
      });
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _detail = 'shelf.listBooks failed: $error';
        });
      }
    }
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

  Future<void> _showBookDetails(Map<String, Object?> book) async {
    final BusClient bus = BusHub.instance.client;
    final String bookUrl = (book['bookUrl'] as String?) ?? '';
    try {
      final Map<String, Object?> row = await bus.shelfGetBook(bookUrl: bookUrl);
      if (!mounted) {
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) {
          return AlertDialog(
            title: Text((row['name'] as String?) ?? bookUrl),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView(
                shrinkWrap: true,
                children: row.entries
                    .map((MapEntry<String, Object?> entry) => ListTile(
                          dense: true,
                          title: Text(entry.key),
                          subtitle: Text(entry.value?.toString() ?? 'null'),
                        ))
                    .toList(),
              ),
            ),
            actions: <Widget>[
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('关闭')),
            ],
          );
        },
      );
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('getBook 失败：$error')));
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

  @override
  Widget build(BuildContext context) {
    final bool ready = _phase == 'ready';
    return Scaffold(
      appBar: AppBar(
        title: const Text('书架'),
        actions: <Widget>[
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
                  'phase=$_phase caps=$_capabilities books=${_books.length} '
                  'subscribed=$_subscribedCount events=$_received $_detail',
                  key: const Key('busReadout'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ),
          Expanded(
            child: !ready && _books.isEmpty
                ? Center(child: Text(_detail.isEmpty ? 'boot gate: $_phase' : 'boot gate: $_phase · $_detail'))
                : _books.isEmpty
                    ? const Center(child: Text('书架为空（bus 已通）'))
                    : RefreshIndicator(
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
                              onWriteProgress: () => unawaited(_writeProgress(book)),
                              onDetails: () => unawaited(_showBookDetails(book)),
                              onAssignGroup: () => unawaited(_assignGroup(book)),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

class _BookCard extends StatelessWidget {
  const _BookCard({
    required this.book,
    required this.onWriteProgress,
    required this.onDetails,
    required this.onAssignGroup,
  });

  final Map<String, Object?> book;
  final VoidCallback onWriteProgress;
  final VoidCallback onDetails;
  final VoidCallback onAssignGroup;

  @override
  Widget build(BuildContext context) {
    final String name = (book['name'] as String?) ?? '';
    final String author = (book['author'] as String?) ?? '';
    final String latest = (book['latestChapterTitle'] as String?) ?? '';
    final String cover = (book['coverUrl'] as String?) ?? '';
    final int durIndex = ((book['durChapterIndex'] as num?) ?? 0).toInt();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onDetails,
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
                      : Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder:
                              (BuildContext context, Object error, StackTrace? stack) => const ColoredBox(
                            color: Color(0x11800000),
                            child: Icon(Icons.menu_book_outlined, size: 40),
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
                          onDetails();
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
