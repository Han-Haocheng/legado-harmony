// book_page.dart —— 书籍详情页（issue #527 批②；命名路由 /book，页面参数 = bookUrl 字符串）。
//
// 功能点（新 UI 自由组织，M3；数据面只消费既有 23 点 bus 契约，不改桥不改生成物）：
//   1. bus shelf.getBook 渲染：封面 / 书名 / 作者 / 进度（durChapterIndex/Pos）/ 分组（groupId→groupName）；
//   2. 操作入口：shelf.upReadProgress（+1 章演示回写）、shelf.groups.assign（移动分组底单）、
//      shelf.updateBook（编辑书名/作者，回包行对账）；
//   3. 事件消费：notifyMain（ArkTS 侧落库成功后投递）触发本页重拉；
//   4. 数据化句柄 bookReadout：phase / bookUrl / groupId / durIndex（设备点检断言面）；
//   5. 原始字段折叠区：shelf.getBook 投影全字段明细（对账用）。
//
// boot 门沿用 B1 口径：app.bootstrap.status ready 之前不调任何其它能力。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';

class BookPage extends StatefulWidget {
  const BookPage({super.key});

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  String _phase = 'booting';
  String _detail = '';
  String _bookUrl = '';
  bool _booted = false;
  Map<String, Object?>? _book;
  List<Map<String, Object?>> _groups = const <Map<String, Object?>>[];
  StreamSubscription<BusEvent>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    // 命名路由参数：Navigator.pushNamed('/book', arguments: <bookUrl 字符串>)。
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    _bookUrl = args is String ? args : '';
    _booted = true;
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
      if (event.topic == 'notifyMain' && mounted) {
        unawaited(_reload());
      }
    });
    await _reload();
  }

  Future<void> _reload() async {
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> row = await bus.shelfGetBook(bookUrl: _bookUrl);
      final List<Map<String, Object?>> groups = await bus.shelfGroupsList();
      if (!mounted) {
        return;
      }
      setState(() {
        _book = row;
        _groups = groups;
        _phase = BusHub.instance.phase;
        _detail = BusHub.instance.drift.isEmpty ? 'registry ok' : BusHub.instance.detail;
      });
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _book = null;
          _detail = 'shelf.getBook failed: $error';
        });
      }
    }
  }

  String _groupNameOf(int groupId) {
    for (final Map<String, Object?> group in _groups) {
      if (((group['groupId'] as num?) ?? 0).toInt() == groupId) {
        return (group['groupName'] as String?) ?? '分组 $groupId';
      }
    }
    return groupId == 0 ? '未分组' : '分组 $groupId（不在 groups.list）';
  }

  Future<void> _writeProgress() async {
    final BusClient bus = BusHub.instance.client;
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final int index = ((book['durChapterIndex'] as num?) ?? 0).toInt() + 1;
    try {
      final Map<String, Object?> ack =
          await bus.shelfUpReadProgress(bookUrl: _bookUrl, index: index, pos: 0);
      if (!mounted) {
        return;
      }
      final int ackIndex = ((ack['index'] as num?) ?? index).toInt();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('进度回写 ok：index=$ackIndex（ArkTS 已投 notifyMain，本页重拉）'),
      ));
      await _reload();
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('回写失败：$error')));
      }
    }
  }

  Future<void> _assignGroup() async {
    final BusClient bus = BusHub.instance.client;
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
            key: const Key('bookGroupSheet'),
            shrinkWrap: true,
            children: _groups
                .map((Map<String, Object?> group) => ListTile(
                      title: Text((group['groupName'] as String?) ?? ''),
                      subtitle: Text('groupId=${group['groupId'] ?? 0}'),
                      onTap: () =>
                          Navigator.of(context).pop(((group['groupId'] as num?) ?? 0).toInt()),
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
      await bus.shelfGroupsAssign(bookUrl: _bookUrl, groupId: picked);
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

  Future<void> _editBookInfo() async {
    final BusClient bus = BusHub.instance.client;
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final TextEditingController nameController =
        TextEditingController(text: (book['name'] as String?) ?? '');
    final TextEditingController authorController =
        TextEditingController(text: (book['author'] as String?) ?? '');
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          key: const Key('bookEditDialog'),
          title: const Text('编辑书籍信息（shelf.updateBook）'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: '书名'),
              ),
              TextField(
                controller: authorController,
                decoration: const InputDecoration(labelText: '作者'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('保存')),
          ],
        );
      },
    );
    if (saved != true) {
      return;
    }
    try {
      final Map<String, Object?> row = await bus.shelfUpdateBook(patch: <String, Object?>{
        'bookUrl': _bookUrl,
        'name': nameController.text,
        'author': authorController.text,
      });
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('updateBook ok：name=${row['name']} author=${row['author']}'),
      ));
      await _reload();
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('updateBook 失败：$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool ready = _phase == 'ready';
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final String name = (book['name'] as String?) ?? '书籍详情';
    final String author = (book['author'] as String?) ?? '';
    final String cover = (book['coverUrl'] as String?) ?? '';
    final int group = ((book['group'] as num?) ?? 0).toInt();
    final int durIndex = ((book['durChapterIndex'] as num?) ?? 0).toInt();
    final int durPos = ((book['durChapterPos'] as num?) ?? 0).toInt();
    final String latest = (book['latestChapterTitle'] as String?) ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '重拉（shelf.getBook）',
            onPressed: ready ? () => unawaited(_reload()) : null,
          ),
        ],
      ),
      body: !ready && _book == null
          ? Center(child: Text(_detail.isEmpty ? 'boot gate: $_phase' : 'boot gate: $_phase · $_detail'))
          : _book == null
              ? Center(child: Text('加载失败：$_detail'))
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: <Widget>[
                      Text(
                        'phase=$_phase book=$_bookUrl group=$group durIndex=$durIndex $_detail',
                        key: const Key('bookReadout'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: 96,
                            height: 128,
                            child: cover.isEmpty
                                ? ColoredBox(
                                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                    child: const Icon(Icons.menu_book_outlined, size: 40),
                                  )
                                : Image.network(
                                    cover,
                                    fit: BoxFit.cover,
                                    errorBuilder: (BuildContext context, Object error,
                                            StackTrace? stack) =>
                                        ColoredBox(
                                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                      child: const Icon(Icons.menu_book_outlined, size: 40),
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(name, style: Theme.of(context).textTheme.titleLarge),
                                if (author.isNotEmpty)
                                  Text(author, style: Theme.of(context).textTheme.bodyMedium),
                                const SizedBox(height: 8),
                                Text('进度：第 $durIndex 章 · 偏移 $durPos',
                                    style: Theme.of(context).textTheme.bodySmall),
                                if (latest.isNotEmpty)
                                  Text('最新：$latest',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.bodySmall),
                                const SizedBox(height: 8),
                                Chip(label: Text('分组：${_groupNameOf(group)}')),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          FilledButton.icon(
                            key: const Key('btnWriteProgress'),
                            onPressed: () => unawaited(_writeProgress()),
                            icon: const Icon(Icons.skip_next_outlined),
                            label: const Text('进度回写 +1 章'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btnAssignGroup'),
                            onPressed: () => unawaited(_assignGroup()),
                            icon: const Icon(Icons.drive_file_move_outlined),
                            label: const Text('移动分组'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btnEditBook'),
                            onPressed: () => unawaited(_editBookInfo()),
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('编辑书名/作者'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ExpansionTile(
                        title: const Text('原始字段（shelf.getBook 投影）'),
                        children: book.entries
                            .map((MapEntry<String, Object?> entry) => ListTile(
                                  dense: true,
                                  title: Text(entry.key),
                                  subtitle: Text(entry.value?.toString() ?? 'null'),
                                ))
                            .toList(),
                      ),
                    ],
                  ),
                ),
    );
  }
}