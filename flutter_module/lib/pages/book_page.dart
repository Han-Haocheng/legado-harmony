// book_page.dart —— 书籍详情操作页（issue #527 批② + 批④ P4 收口；命名路由 /book，页面参数 = bookUrl 字符串）。
//
// 功能点（新 UI 自由组织，M3；数据面只消费既有 23 点 bus 契约，不改桥不改生成物）：
//   1. bus shelf.getBook 渲染：封面 / 书名 / 作者 / 进度（durChapterIndex/Pos）/ 分组（groupId→groupName）；
//   2. 操作入口：shelf.upReadProgress（+1 章演示 + 手动输入章节/进度位表单）、shelf.groups.assign（移动分组底单）、
//      shelf.updateBook（编辑书名/作者/分组，回包行对账）、shelf.removeBooks（删除确认后退出本页）；
//      朗读入口（/book/readaloud，常驻）与听书入口（/book/audio/play，仅 type & BookType.audio=0x20；#733 O-R4-4）；
//   3. shelf.addBook 加书入口（AppBar 加号）：命名/作者/URL 表单，SearchBook 形状信封（ShelfMethods.ets
//      addBook 参数：name/author/bookUrl，本地路径判 origin=local 由 ArkTS 侧做），成功后 pop 回调用方；
//   4. 事件消费：notifyMain（ArkTS 侧落库成功后投递）触发本页重拉；
//   5. 数据化句柄 bookReadout：phase / bookUrl / groupId / durIndex（设备点检断言面）；
//   6. 原始字段折叠区：shelf.getBook 投影全字段明细（对账用）。
//
// boot 门沿用 B1 口径：app.bootstrap.status ready 之前不调任何其它能力。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

class BookPage extends StatefulWidget {
  const BookPage({super.key});

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _error;
  String _bookUrl = '';
  bool _booted = false;
  bool _addMode = false;
  int _unassignedCount = -1;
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
    // 哨兵参数 '__add__' = 添加模式（书架 AppBar 加号入口，#527 批④）：本页不渲染详情，只弹 addBook 表单。
    _addMode = _bookUrl == '__add__';
    _booted = true;
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _boot() async {
    // 添加模式：不进详情渲染链路，只弹表单（bus 经书架页已 ensureConnected，此处直接复用单例）。
    if (_addMode) {
      await _openAddBookSheet();
      return;
    }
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
      if (event.topic == 'notifyMain' && mounted) {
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
      _book = null;
    });
    await _boot();
  }

  /// addBook 表单底单（#527 批④）：name/author/bookUrl 三字段，SearchBook 形状信封交 bus；
  /// 提交成功 pop 回调用方（书架按返回的新 bookUrl 落到详情页），取消原样退出。
  Future<void> _openAddBookSheet() async {
    final BusClient bus = BusHub.instance.client;
    final TextEditingController nameController = TextEditingController();
    final TextEditingController authorController = TextEditingController();
    final TextEditingController urlController = TextEditingController();
    final Map<String, Object?>? created = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 16,
            bottom: 16 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: Column(
            key: const Key('addBookSheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('添加书籍（shelf.addBook）',
                  style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: 12),
              TextField(
                key: const Key('addNameField'),
                controller: nameController,
                decoration: const InputDecoration(labelText: '书名'),
              ),
              TextField(
                key: const Key('addAuthorField'),
                controller: authorController,
                decoration: const InputDecoration(labelText: '作者'),
              ),
              TextField(
                key: const Key('addUrlField'),
                controller: urlController,
                decoration: const InputDecoration(labelText: 'bookUrl（本地路径或网络 URL）'),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    key: const Key('btnAddBookSubmit'),
                    onPressed: () => Navigator.of(sheetContext).pop(<String, Object?>{
                      'name': nameController.text,
                      'author': authorController.text,
                      'bookUrl': urlController.text,
                    }),
                    child: const Text('加入书架'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
    if (created == null) {
      // 取消：原样退出 /book（未动 bus）。
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      return;
    }
    try {
      final Map<String, Object?> ack = await bus.shelfAddBook(
        name: (created['name'] as String?) ?? '',
        author: (created['author'] as String?) ?? '',
        bookUrl: (created['bookUrl'] as String?) ?? '',
      );
      final bool inserted = (ack['inserted'] as bool?) ?? false;
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(inserted
            ? '已加入书架：${ack['bookUrl']}'
            : '已在书架（alreadyOnShelf）：${ack['bookUrl']}'),
      ));
      // 成功 pop 回书架并携带新 bookUrl（返回值非 null 才会继续落详情页）。
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop((ack['bookUrl'] as String?) ?? '');
      }
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('addBook 失败：$error')));
      }
    }
  }

  Future<void> _reload() async {
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> row = await bus.shelfGetBook(bookUrl: _bookUrl);
      final List<Map<String, Object?>> groups = await bus.shelfGroupsList();
      // 删除确认对话框里报「未分组书 N 本」用（与上游 group=0 语义一致）。
      final List<Map<String, Object?>> unassigned =
          await bus.shelfListBooks(filter: const <String, Object?>{'group': 0});
      if (!mounted) {
        return;
      }
      setState(() {
        _book = row;
        _groups = groups;
        _error = null;
        _unassignedCount = unassigned.length;
        _phase = BusHub.instance.phase;
        _detail = BusHub.instance.drift.isEmpty ? 'registry ok' : BusHub.instance.detail;
      });
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _book = null;
          _error = error;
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
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final int index = ((book['durChapterIndex'] as num?) ?? 0).toInt() + 1;
    await _writeProgressAt(index, 0);
  }

  /// 进度回写公共出口：index/pos 提交后回包行对账（notifyMain 由 ArkTS 落库成功后投递）。
  Future<void> _writeProgressAt(int index, int pos) async {
    final BusClient bus = BusHub.instance.client;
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

  /// 手动输入章节/进度位回写（#527 批④）：index/pos 都走表单，非空整数校验后提交。
  Future<void> _editProgress() async {
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final int currentIndex = ((book['durChapterIndex'] as num?) ?? 0).toInt();
    final int currentPos = ((book['durChapterPos'] as num?) ?? 0).toInt();
    final TextEditingController indexController =
        TextEditingController(text: '$currentIndex');
    final TextEditingController posController =
        TextEditingController(text: '$currentPos');
    final Map<String, Object?>? picked = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          key: const Key('progressFormDialog'),
          title: const Text('指定章节/进度位（shelf.upReadProgress）'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                key: const Key('progressIndexField'),
                controller: indexController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '章节序号 index'),
              ),
              TextField(
                key: const Key('progressPosField'),
                controller: posController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: '进度位 pos'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
            FilledButton(
              key: const Key('btnProgressSubmit'),
              onPressed: () => Navigator.of(context).pop(<String, Object?>{
                'index': indexController.text,
                'pos': posController.text,
              }),
              child: const Text('回写'),
            ),
          ],
        );
      },
    );
    if (picked == null) {
      return;
    }
    final int? index = int.tryParse((picked['index'] as String?) ?? '');
    final int? pos = int.tryParse((picked['pos'] as String?) ?? '');
    if (index == null || pos == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('index/pos 须为整数，未提交')));
      }
      return;
    }
    await _writeProgressAt(index, pos);
  }

  /// 删除本页书籍（#527 批④）：确认对话框（显示书名/URL/未分组计数）→ shelf.removeBooks →
  /// 成功 pop 回书架（书架收 notifyMain 自动重拉）。
  Future<void> _removeBook() async {
    final BusClient bus = BusHub.instance.client;
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final String name = (book['name'] as String?) ?? _bookUrl;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          key: const Key('removeConfirmDialog'),
          title: const Text('删除书籍（shelf.removeBooks）'),
          content: Text('确定删除「$name」？\nbookUrl：$_bookUrl\n（未分组书 ${_unassignedCount < 0 ? '…' : _unassignedCount} 本）'),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
            FilledButton(
              key: const Key('btnRemoveConfirm'),
              style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) {
      return;
    }
    try {
      final Map<String, Object?> ack =
          await bus.shelfRemoveBooks(bookUrls: <String>[_bookUrl]);
      final List<dynamic> removed =
          (ack['removed'] as List?) ?? const <dynamic>[];
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('已删除 ${removed.length} 本：$name（书架收 notifyMain 重拉）'),
      ));
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } on BusException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('removeBooks 失败：$error')));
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
    final int currentGroup = ((book['group'] as num?) ?? 0).toInt();
    int selectedGroup = currentGroup;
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
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const Key('editGroupDropdown'),
                initialValue: currentGroup,
                decoration: const InputDecoration(labelText: '分组（book.group）'),
                items: _groups
                    .map((Map<String, Object?> group) => DropdownMenuItem<int>(
                          value: ((group['groupId'] as num?) ?? 0).toInt(),
                          child: Text(
                              '${(group['groupName'] as String?) ?? ''} (id=${group['groupId']})'),
                        ))
                    .toList(),
                onChanged: (int? value) {
                  if (value != null) {
                    selectedGroup = value;
                  }
                },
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
        'group': selectedGroup,
      });
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('updateBook ok：name=${row['name']} author=${row['author']} group=${row['group']}'),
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
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (_addMode) {
      // 添加模式：表单已在 initState 后弹出，这里只给一个占位壳（pop 由表单收口）。
      return const Scaffold(
        body: EmptyState(
          icon: Icons.library_add_outlined,
          message: '添加书籍…',
        ),
      );
    }
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final String name = (book['name'] as String?) ?? '书籍详情';
    final String author = (book['author'] as String?) ?? '';
    final String cover = (book['coverUrl'] as String?) ?? '';
    final int group = ((book['group'] as num?) ?? 0).toInt();
    final int durIndex = ((book['durChapterIndex'] as num?) ?? 0).toInt();
    final int durPos = ((book['durChapterPos'] as num?) ?? 0).toInt();
    final String latest = (book['latestChapterTitle'] as String?) ?? '';
    // shelf.getBook bookRow 含 type；BookType.audio = 0b100000（constant/BookType.ets）。
    final int type = ((book['type'] as num?) ?? 0).toInt();
    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: '删除本书（shelf.removeBooks）',
            onPressed: ready ? () => unawaited(_removeBook()) : null,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: '重拉（shelf.getBook）',
            onPressed: ready ? () => unawaited(_reload()) : null,
          ),
        ],
      ),
      body: hubFailed
          ? ErrorView(
              message: _detail.isEmpty ? '书籍加载失败' : _detail,
              onRetry: () => unawaited(_retryBoot()),
            )
          : _error != null
              ? ErrorView(
                  message: _detail.isEmpty ? '书籍加载失败' : _detail,
                  error: _error,
                  onRetry: () => unawaited(_retryBoot()),
                )
              : !ready && _book == null
                  ? LoadingView(
                      label: _detail.isEmpty
                          ? 'boot gate: $_phase'
                          : 'boot gate: $_phase · $_detail',
                    )
                  : _book == null
                      ? ErrorView(
                          message: '加载失败：$_detail',
                          onRetry: () => unawaited(_retryBoot()),
                        )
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
                                : Image(
                                    image: NetworkImage(cover),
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
                      // issue #540 B2 入口补批：/reader 主入口（进度文案区分继续/开始阅读）。
                      FilledButton.icon(
                        key: const Key('btnStartReading'),
                        // 进入阅读总可用；文案按已有投影 durChapterIndex 区分（shelf.getBook
                        // bookRow 不含 durChapterTitle，不发明字段——章标题在 /reader 页内消费）。
                        onPressed: () => unawaited(
                          Navigator.of(context).pushNamed('/reader', arguments: _bookUrl),
                        ),
                        icon: const Icon(Icons.auto_stories_outlined),
                        label: Text(
                          durIndex > 0 ? '继续阅读 · 第 ${durIndex + 1} 章' : '开始阅读',
                        ),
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
                            key: const Key('btnEditProgress'),
                            onPressed: () => unawaited(_editProgress()),
                            icon: const Icon(Icons.tune_outlined),
                            label: const Text('指定章节/进度位'),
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
                            label: const Text('编辑书名/作者/分组'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('btnReadAloud'),
                            onPressed: () => unawaited(
                              Navigator.of(context).pushNamed(
                                '/book/readaloud',
                                arguments: <String, Object?>{
                                  'bookUrl': _bookUrl,
                                  'bookTitle': name,
                                  'autoPlay': false,
                                },
                              ),
                            ),
                            icon: const Icon(Icons.record_voice_over_outlined),
                            label: const Text('朗读'),
                          ),
                          if ((type & 0x20) != 0)
                            OutlinedButton.icon(
                              key: const Key('btnAudioPlay'),
                              onPressed: () => unawaited(
                                Navigator.of(context).pushNamed(
                                  '/book/audio/play',
                                  arguments: _bookUrl,
                                ),
                              ),
                              icon: const Icon(Icons.headphones_outlined),
                              label: const Text('听书'),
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
