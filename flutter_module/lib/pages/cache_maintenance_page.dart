// cache_maintenance_page.dart —— 缓存维护屏（#527；消费 cache.maintenance.run 四 action，
// registry 125 的批 3c 写路径）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/cache/manage/CacheMaintenanceScreen.ets
//   entry/src/main/ets/bridge/methods/CacheMethods.ets（契约）
// 契约：cache.maintenance.run(action, bookUrl?, entryNames:string[], bookUrls:string[], limit?, cursor?) → {result}
//   scanOrphans → result={action, items:[{bookUrl,bookName,entryNames,bytes,containsImages}], total, nextCursor}（分页信封）
//   deleteOrphans（bookUrl+entryNames）→ result={action, deletedEntries, freedBytes, skippedBooks}
//   scanRecountTargets → result={action, items:[{bookUrl,bookName,recountableChapters,unsolvedChapters}], total, nextCursor}
//   recountWordCounts（bookUrls）→ result={action, updatedChapters, updatedBooks, skippedChapters}
// 路由：MainNavKey.ets:102 ROUTE_CACHE_MAINTENANCE='book/cache/maintenance' → '/book/cache/maintenance'。
//
// 功能点映射（ArkTS CacheMaintenanceScreen → Flutter）：
//   1. 页签「孤儿章节 / 字数重算」：TabBar 切换即作废旧任务并清空扫描态/结果/勾选（同 ArkTS switchTab）。
//   2. 扫描孤儿章节：action=scanOrphans 分页（limit=50 + nextCursor「加载更多」）；空态 EmptyState。
//   3. 孤儿行：书名 / 条目数 / 占用空间 / 含图片标记 / 勾选；row 点击同样切换勾选（同 ArkTS）。
//   4. 全选 / 取消全选（作用域 = 已加载行；已加载/总数在读数行标注）。
//   5. 删除选中孤儿章节（二次确认）：逐本 action=deleteOrphans(bookUrl, entryNames)，汇总
//      deletedEntries / freedBytes / skippedBooks（跳过书提示同 ArkTS「正在读/缓存中」）。
//   6. 扫描字数重算目标：action=scanRecountTargets 分页；行显示可重算章数 / 不可解章数
//      （>0 标红并提示整书字数不更新）。
//   7. 勾选 + 全选（已加载行）。
//   8. 重算字数：action=recountWordCounts(bookUrls) 提交选中书集合；展示 updatedChapters /
//      updatedBooks / skippedChapters；失败时把错误原文与 arktsCode 留在结果区（不吞错、不伪造结果）。
//   9. 执行期禁用列表勾选与动作按钮，并提供「取消」入口（作废本次结果，同 ArkTS 无取消令牌语义）。
//  10. 结果行留在页面（不走 toast 承载完成信息）；写成功后重扫当前页签第一页（写后重读）。
//  11. 空态文案：未扫描提示 / 扫描后为空（没有孤儿章节缓存 / 没有需要重算字数的书）。
//
// 缺口与取舍（不伪造）：
//   - 扫描进度 n/total：ArkTS 屏靠仓储回调显示「正在扫描 n/total」；cache.maintenance.run 无进度流/事件，
//     Flutter 只显示「正在扫描…」占位文字，不凭空造进度。
//   - 取消：契约是单次 RPC，无取消令牌/中止通道；「取消」= 自增代数作废本次回包（同 ArkTS 注释
//     「不采纳本次结果」而非「中止 IO」），底层调用仍会跑完。
//   - recountWordCounts：叶子 countReadableTextLength / upChapterWordCount 未转写，命中时仓储抛 Gap，
//     桥层走 BMC-GAP 回 ARKTS_ERROR 原样透传（CacheMethods.ets 文件头口径）；本页展示错误文本与错误码，
//     不展示假结果。
//   - 删除/重算成功后的重读：ArkTS 扫描结果常驻内存；Flutter 无本地仓储，写成功后重扫当前页签第一页
//     （deleteOrphans 另以回包汇总为 lastDeletion 展示并本地移出已删组），保证列表以服务端回读为准。
//   - 字数重算进度条、单章/整本下载相关动作不在本屏契约内，不提供。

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
const int _kMaintenancePageLimit = 50;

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

List<String> _asStringList(Object? value) {
  if (value is List) {
    return value.whereType<String>().toList();
  }
  return <String>[];
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

/// 与 ArkTS CacheMaintenanceScreen.formatBytes 同口径：bytes / 1024^2，>=1024MB 显示 GB（两位小数）。
String _formatBytes(int bytes) {
  final double mb = bytes / (1024 * 1024);
  if (mb >= 1024) {
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }
  return '${mb.toStringAsFixed(1)} MB';
}

class _OrphanGroup {
  const _OrphanGroup({
    required this.bookUrl,
    required this.bookName,
    required this.entryNames,
    required this.bytes,
    required this.containsImages,
  });

  factory _OrphanGroup.fromMap(Map<String, Object?> map) {
    return _OrphanGroup(
      bookUrl: _asString(map['bookUrl']),
      bookName: _asString(map['bookName']),
      entryNames: _asStringList(map['entryNames']),
      bytes: _asInt(map['bytes']),
      containsImages: map['containsImages'] == true,
    );
  }

  final String bookUrl;
  final String bookName;
  final List<String> entryNames;
  final int bytes;
  final bool containsImages;
}

class _RecountTarget {
  const _RecountTarget({
    required this.bookUrl,
    required this.bookName,
    required this.recountableChapters,
    required this.unsolvedChapters,
  });

  factory _RecountTarget.fromMap(Map<String, Object?> map) {
    return _RecountTarget(
      bookUrl: _asString(map['bookUrl']),
      bookName: _asString(map['bookName']),
      recountableChapters: _asInt(map['recountableChapters']),
      unsolvedChapters: _asInt(map['unsolvedChapters']),
    );
  }

  final String bookUrl;
  final String bookName;
  final int recountableChapters;
  final int unsolvedChapters;
}

class _DeletedSummary {
  const _DeletedSummary({
    required this.deletedEntries,
    required this.freedBytes,
    required this.skippedBooks,
  });

  final int deletedEntries;
  final int freedBytes;
  final int skippedBooks;
}

class _RecountSummary {
  const _RecountSummary({
    required this.updatedChapters,
    required this.updatedBooks,
    required this.skippedChapters,
  });

  final int updatedChapters;
  final int updatedBooks;
  final int skippedChapters;
}

class CacheMaintenancePage extends StatefulWidget {
  const CacheMaintenancePage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('cacheMaintenanceReadout');
  static const Key keyBack = Key('cacheMaintenanceBack');
  static const Key keyScan = Key('cacheMaintenanceScan');
  static const Key keySelectAll = Key('cacheMaintenanceSelectAll');
  static const Key keyDelete = Key('cacheMaintenanceDelete');
  static const Key keyRecount = Key('cacheMaintenanceRecount');
  static const Key keyCancel = Key('cacheMaintenanceCancel');
  static const Key keyBusy = Key('cacheMaintenanceBusy');
  static const Key keyList = Key('cacheMaintenanceList');
  static const Key keyFooter = Key('cacheMaintenanceFooter');
  static const Key keyMore = Key('cacheMaintenanceMore');
  static const Key keyMoreRetry = Key('cacheMaintenanceMoreRetry');
  static const Key keyDeletionResult = Key('cacheMaintenanceDeletionResult');
  static const Key keyRecountResult = Key('cacheMaintenanceRecountResult');
  static const Key keyDeleteFailure = Key('cacheMaintenanceDeleteFailure');
  static const Key keyRecountFailure = Key('cacheMaintenanceRecountFailure');
  static const Key keyHint = Key('cacheMaintenanceHint');

  @override
  State<CacheMaintenancePage> createState() => _CacheMaintenancePageState();
}

class _CacheMaintenancePageState extends State<CacheMaintenancePage>
    with SingleTickerProviderStateMixin {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  late final TabController _tabController;
  int _tab = 0;
  String _busy = '';
  int _generation = 0;

  List<_OrphanGroup> _orphans = <_OrphanGroup>[];
  int _orphanTotal = 0;
  String? _orphanNextCursor;
  bool _orphanLoading = false;
  bool _orphanLoadingMore = false;
  BusException? _orphanError;
  String _orphanErrorText = '';
  String _orphanMoreErrorText = '';
  bool _orphanScanned = false;
  Set<String> _selectedOrphans = <String>{};

  List<_RecountTarget> _targets = <_RecountTarget>[];
  int _targetTotal = 0;
  String? _targetNextCursor;
  bool _targetLoading = false;
  bool _targetLoadingMore = false;
  BusException? _targetError;
  String _targetErrorText = '';
  String _targetMoreErrorText = '';
  bool _targetScanned = false;
  Set<String> _selectedTargets = <String>{};

  _DeletedSummary? _lastDeletion;
  _RecountSummary? _lastRecount;
  String _deleteFailure = '';
  String _recountFailure = '';
  String _lastAction = '尚未执行动作';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    unawaited(_boot());
  }

  @override
  void dispose() {
    _tabController.dispose();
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
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _switchTab(int index) {
    if (index == _tab) {
      return;
    }
    _generation += 1;
    setState(() {
      _tab = index;
      _busy = '';
      _orphans = <_OrphanGroup>[];
      _orphanTotal = 0;
      _orphanNextCursor = null;
      _orphanLoading = false;
      _orphanLoadingMore = false;
      _orphanError = null;
      _orphanErrorText = '';
      _orphanMoreErrorText = '';
      _orphanScanned = false;
      _selectedOrphans = <String>{};
      _targets = <_RecountTarget>[];
      _targetTotal = 0;
      _targetNextCursor = null;
      _targetLoading = false;
      _targetLoadingMore = false;
      _targetError = null;
      _targetErrorText = '';
      _targetMoreErrorText = '';
      _targetScanned = false;
      _selectedTargets = <String>{};
      _lastDeletion = null;
      _lastRecount = null;
      _deleteFailure = '';
      _recountFailure = '';
      _lastAction = '切换页签 → 清空扫描态与结果';
    });
    if (_tabController.index != index) {
      _tabController.animateTo(index);
    }
  }

  void _cancel() {
    if (_busy.isEmpty) {
      return;
    }
    _generation += 1;
    setState(() {
      _busy = '';
      _orphanLoading = false;
      _orphanLoadingMore = false;
      _targetLoading = false;
      _targetLoadingMore = false;
      _lastAction = '取消 → 作废本次结果（底层调用不会中止）';
    });
    _showMessage('已取消（请求无法中止，本次结果作废）');
  }

  Future<void> _startScan() async {
    if (_busy.isNotEmpty) {
      return;
    }
    final int generation = _generation + 1;
    _generation = generation;
    setState(() {
      _busy = 'scan';
      if (_tab == 0) {
        _orphanLoading = true;
        _orphanLoadingMore = false;
        _orphanError = null;
        _orphanErrorText = '';
        _orphanMoreErrorText = '';
      } else {
        _targetLoading = true;
        _targetLoadingMore = false;
        _targetError = null;
        _targetErrorText = '';
        _targetMoreErrorText = '';
      }
    });
    if (_tab == 0) {
      await _fetchOrphans(generation, reset: true);
    } else {
      await _fetchTargets(generation, reset: true);
    }
  }

  Future<void> _fetchOrphans(int generation, {required bool reset}) async {
    final String? cursor = reset ? null : _orphanNextCursor;
    try {
      final Map<String, Object?> wrapper = await BusHub.instance.client
          .cacheMaintenanceRun(
        action: 'scanOrphans',
        entryNames: const <String>[],
        bookUrls: const <String>[],
        limit: _kMaintenancePageLimit,
        cursor: cursor,
      );
      if (!mounted || generation != _generation) {
        return;
      }
      final Map<String, Object?> result = BusClient.asMap(wrapper['result']);
      final List<_OrphanGroup> parsed =
          BusClient.asMapList(result['items']).map(_OrphanGroup.fromMap).toList();
      final int total = _asInt(result['total']);
      final String? next = _asCursor(result['nextCursor']);
      setState(() {
        if (reset) {
          _orphans = parsed;
          _selectedOrphans = <String>{};
          _orphanError = null;
          _orphanErrorText = '';
          _orphanScanned = true;
          _busy = '';
          _orphanLoading = false;
        } else {
          _orphans = <_OrphanGroup>[..._orphans, ...parsed];
          _orphanLoadingMore = false;
        }
        _orphanTotal = total;
        _orphanNextCursor = next;
        _lastAction = 'scanOrphans · 已加载 ${_orphans.length}/$total 组';
      });
    } on BusException catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        if (reset) {
          _busy = '';
          _orphanLoading = false;
          _orphanError = error;
          _orphanErrorText = '扫描失败：${error.message}';
        } else {
          _orphanLoadingMore = false;
          _orphanMoreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        }
      });
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        if (reset) {
          _busy = '';
          _orphanLoading = false;
          _orphanErrorText = '扫描失败：$error';
        } else {
          _orphanLoadingMore = false;
          _orphanMoreErrorText = '加载更多失败：$error';
        }
      });
    }
  }

  Future<void> _fetchTargets(int generation, {required bool reset}) async {
    final String? cursor = reset ? null : _targetNextCursor;
    try {
      final Map<String, Object?> wrapper = await BusHub.instance.client
          .cacheMaintenanceRun(
        action: 'scanRecountTargets',
        entryNames: const <String>[],
        bookUrls: const <String>[],
        limit: _kMaintenancePageLimit,
        cursor: cursor,
      );
      if (!mounted || generation != _generation) {
        return;
      }
      final Map<String, Object?> result = BusClient.asMap(wrapper['result']);
      final List<_RecountTarget> parsed =
          BusClient.asMapList(result['items']).map(_RecountTarget.fromMap).toList();
      final int total = _asInt(result['total']);
      final String? next = _asCursor(result['nextCursor']);
      setState(() {
        if (reset) {
          _targets = parsed;
          _selectedTargets = <String>{};
          _targetError = null;
          _targetErrorText = '';
          _targetScanned = true;
          _busy = '';
          _targetLoading = false;
        } else {
          _targets = <_RecountTarget>[..._targets, ...parsed];
          _targetLoadingMore = false;
        }
        _targetTotal = total;
        _targetNextCursor = next;
        _lastAction = 'scanRecountTargets · 已加载 ${_targets.length}/$total 本';
      });
    } on BusException catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        if (reset) {
          _busy = '';
          _targetLoading = false;
          _targetError = error;
          _targetErrorText = '扫描失败：${error.message}';
        } else {
          _targetLoadingMore = false;
          _targetMoreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        }
      });
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        if (reset) {
          _busy = '';
          _targetLoading = false;
          _targetErrorText = '扫描失败：$error';
        } else {
          _targetLoadingMore = false;
          _targetMoreErrorText = '加载更多失败：$error';
        }
      });
    }
  }

  Future<void> _loadMoreOrphans() async {
    if (_busy.isNotEmpty || _orphanLoading || _orphanLoadingMore || _orphanNextCursor == null) {
      return;
    }
    setState(() {
      _orphanLoadingMore = true;
      _orphanMoreErrorText = '';
    });
    await _fetchOrphans(_generation, reset: false);
  }

  Future<void> _loadMoreTargets() async {
    if (_busy.isNotEmpty || _targetLoading || _targetLoadingMore || _targetNextCursor == null) {
      return;
    }
    setState(() {
      _targetLoadingMore = true;
      _targetMoreErrorText = '';
    });
    await _fetchTargets(_generation, reset: false);
  }

  void _toggleOrphanSelection(String bookUrl) {
    if (_busy.isNotEmpty) {
      return;
    }
    setState(() {
      if (_selectedOrphans.contains(bookUrl)) {
        _selectedOrphans.remove(bookUrl);
      } else {
        _selectedOrphans.add(bookUrl);
      }
    });
  }

  void _toggleTargetSelection(String bookUrl) {
    if (_busy.isNotEmpty) {
      return;
    }
    setState(() {
      if (_selectedTargets.contains(bookUrl)) {
        _selectedTargets.remove(bookUrl);
      } else {
        _selectedTargets.add(bookUrl);
      }
    });
  }

  void _toggleSelectAllOrphans() {
    if (_busy.isNotEmpty) {
      return;
    }
    setState(() {
      if (_orphans.isNotEmpty && _selectedOrphans.length == _orphans.length) {
        _selectedOrphans = <String>{};
      } else {
        _selectedOrphans = _orphans.map((_OrphanGroup group) => group.bookUrl).toSet();
      }
    });
  }

  void _toggleSelectAllTargets() {
    if (_busy.isNotEmpty) {
      return;
    }
    setState(() {
      if (_targets.isNotEmpty && _selectedTargets.length == _targets.length) {
        _selectedTargets = <String>{};
      } else {
        _selectedTargets = _targets.map((_RecountTarget target) => target.bookUrl).toSet();
      }
    });
  }

  Future<void> _confirmDeleteOrphans() async {
    if (_selectedOrphans.isEmpty || _busy.isNotEmpty) {
      return;
    }
    final List<_OrphanGroup> groups = _orphans
        .where((_OrphanGroup group) => _selectedOrphans.contains(group.bookUrl))
        .toList();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: const Key('cacheOrphanDeleteDialog'),
          title: const Text('删除孤儿章节缓存'),
          content: Text('确定删除选中的 ${groups.length} 本书的孤儿缓存吗？只删缓存目录，不动书与正文。'),
          actions: <Widget>[
            TextButton(
              key: const Key('cacheOrphanDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('cacheOrphanDeleteConfirm'),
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
    await _deleteOrphans(groups);
  }

  Future<void> _deleteOrphans(List<_OrphanGroup> groups) async {
    if (groups.isEmpty || _busy.isNotEmpty) {
      return;
    }
    final int generation = _generation + 1;
    _generation = generation;
    setState(() {
      _busy = 'delete';
      _deleteFailure = '';
    });
    int deletedEntries = 0;
    int freedBytes = 0;
    int skippedBooks = 0;
    try {
      for (final _OrphanGroup group in groups) {
        final Map<String, Object?> wrapper = await BusHub.instance.client
            .cacheMaintenanceRun(
          action: 'deleteOrphans',
          bookUrl: group.bookUrl,
          entryNames: group.entryNames,
          bookUrls: const <String>[],
        );
        if (!mounted || generation != _generation) {
          return;
        }
        final Map<String, Object?> result = BusClient.asMap(wrapper['result']);
        deletedEntries += _asInt(result['deletedEntries']);
        freedBytes += _asInt(result['freedBytes']);
        skippedBooks += _asInt(result['skippedBooks']);
      }
      if (!mounted || generation != _generation) {
        return;
      }
      final Set<String> removed = groups.map((_OrphanGroup group) => group.bookUrl).toSet();
      setState(() {
        _lastDeletion = _DeletedSummary(
          deletedEntries: deletedEntries,
          freedBytes: freedBytes,
          skippedBooks: skippedBooks,
        );
        _orphans = _orphans
            .where((_OrphanGroup group) => !removed.contains(group.bookUrl))
            .toList();
        _orphanTotal = _orphanTotal >= groups.length ? _orphanTotal - groups.length : 0;
        _selectedOrphans = <String>{};
        _busy = '';
        _lastAction = 'deleteOrphans · 书=${groups.length} → deletedEntries=$deletedEntries'
            ' freedBytes=$freedBytes skippedBooks=$skippedBooks';
      });
      _showMessage('已删除 $deletedEntries 个缓存条目，释放 ${_formatBytes(freedBytes)}');
      await _startScan();
    } on BusException catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _busy = '';
        _deleteFailure = '删除失败：${error.message}（${error.arktsCode}）';
        _lastAction = 'deleteOrphans 失败：${error.arktsCode}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
      await _startScan();
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _busy = '';
        _deleteFailure = '删除失败：$error';
        _lastAction = 'deleteOrphans 失败：$error';
      });
      _showMessage('删除失败：$error');
      await _startScan();
    }
  }

  Future<void> _startRecount() async {
    if (_selectedTargets.isEmpty || _busy.isNotEmpty) {
      return;
    }
    final List<String> urls = _targets
        .where((_RecountTarget target) => _selectedTargets.contains(target.bookUrl))
        .map((_RecountTarget target) => target.bookUrl)
        .toList();
    final int generation = _generation + 1;
    _generation = generation;
    setState(() {
      _busy = 'recount';
      _recountFailure = '';
    });
    try {
      final Map<String, Object?> wrapper = await BusHub.instance.client
          .cacheMaintenanceRun(
        action: 'recountWordCounts',
        bookUrls: urls,
        entryNames: const <String>[],
      );
      if (!mounted || generation != _generation) {
        return;
      }
      final Map<String, Object?> result = BusClient.asMap(wrapper['result']);
      final _RecountSummary summary = _RecountSummary(
        updatedChapters: _asInt(result['updatedChapters']),
        updatedBooks: _asInt(result['updatedBooks']),
        skippedChapters: _asInt(result['skippedChapters']),
      );
      setState(() {
        _lastRecount = summary;
        _selectedTargets = <String>{};
        _busy = '';
        _lastAction = 'recountWordCounts · 书=${urls.length}'
            ' → updatedChapters=${summary.updatedChapters}'
            ' updatedBooks=${summary.updatedBooks} skippedChapters=${summary.skippedChapters}';
      });
      _showMessage('已重算 ${summary.updatedChapters} 章，更新 ${summary.updatedBooks} 本书字数');
      await _startScan();
    } on BusException catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _busy = '';
        _recountFailure = '重算失败：${error.message}（${error.arktsCode}）';
        _lastAction = 'recountWordCounts 失败：${error.arktsCode}';
      });
      _showMessage('重算失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _busy = '';
        _recountFailure = '重算失败：$error';
        _lastAction = 'recountWordCounts 失败：$error';
      });
      _showMessage('重算失败：$error');
    }
  }

  String _readout() {
    final String cursor = (_tab == 0 ? _orphanNextCursor : _targetNextCursor) ?? 'null';
    return 'cache.maintenance.run · phase=$_phase · 页签=${_tab == 0 ? '孤儿章节' : '字数重算'}'
        ' · 孤儿 ${_orphans.length}/$_orphanTotal · 重算目标 ${_targets.length}/$_targetTotal'
        ' · busy=${_busy.isEmpty ? 'none' : _busy} · nextCursor=$cursor · $_lastAction';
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
                key: CacheMaintenancePage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        _buildActionRow(context),
        _buildResults(context),
        Expanded(child: _buildTabContent(context)),
        _buildHint(context),
      ],
    );
  }

  Widget _buildActionRow(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (_busy.isNotEmpty) {
      final String label = _busy == 'scan'
          ? '正在扫描…'
          : (_busy == 'delete' ? '正在删除…' : '正在重算…');
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                key: CacheMaintenancePage.keyBusy,
                style: theme.textTheme.titleSmall,
              ),
            ),
            TextButton(
              key: CacheMaintenancePage.keyCancel,
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              onPressed: _cancel,
              child: const Text('取消'),
            ),
          ],
        ),
      );
    }
    final bool isOrphanTab = _tab == 0;
    final bool hasRows = isOrphanTab ? _orphans.isNotEmpty : _targets.isNotEmpty;
    final int rowCount = isOrphanTab ? _orphans.length : _targets.length;
    final int selectedCount = isOrphanTab ? _selectedOrphans.length : _selectedTargets.length;
    final bool allSelected = hasRows && selectedCount == rowCount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
      child: Wrap(
        spacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          TextButton(
            key: CacheMaintenancePage.keyScan,
            onPressed: () => unawaited(_startScan()),
            child: const Text('立即扫描'),
          ),
          if (hasRows)
            TextButton(
              key: CacheMaintenancePage.keySelectAll,
              onPressed: isOrphanTab ? _toggleSelectAllOrphans : _toggleSelectAllTargets,
              child: Text(allSelected ? '取消全选' : '全选'),
            ),
          if (isOrphanTab && selectedCount > 0)
            TextButton(
              key: CacheMaintenancePage.keyDelete,
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              onPressed: () => unawaited(_confirmDeleteOrphans()),
              child: const Text('删除'),
            ),
          if (!isOrphanTab && selectedCount > 0)
            TextButton(
              key: CacheMaintenancePage.keyRecount,
              onPressed: () => unawaited(_startRecount()),
              child: const Text('重算'),
            ),
        ],
      ),
    );
  }

  Widget _buildResults(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<Widget> rows = <Widget>[];
    final _DeletedSummary? deletion = _lastDeletion;
    if (deletion != null) {
      rows.add(
        Text(
          '已删除 ${deletion.deletedEntries} 个缓存条目，释放 ${_formatBytes(deletion.freedBytes)}'
          '${deletion.skippedBooks > 0 ? '；跳过 ${deletion.skippedBooks} 本书（正在读/缓存中）' : ''}',
          key: CacheMaintenancePage.keyDeletionResult,
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface),
        ),
      );
    }
    final _RecountSummary? recount = _lastRecount;
    if (recount != null) {
      rows.add(
        Text(
          '已重算 ${recount.updatedChapters} 章，更新 ${recount.updatedBooks} 本书字数'
          '${recount.skippedChapters > 0 ? '；跳过 ${recount.skippedChapters} 章' : ''}',
          key: CacheMaintenancePage.keyRecountResult,
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurface),
        ),
      );
    }
    if (_deleteFailure.isNotEmpty) {
      rows.add(
        Text(
          _deleteFailure,
          key: CacheMaintenancePage.keyDeleteFailure,
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
        ),
      );
    }
    if (_recountFailure.isNotEmpty) {
      rows.add(
        Text(
          _recountFailure,
          key: CacheMaintenancePage.keyRecountFailure,
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
        ),
      );
    }
    if (rows.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final Widget row in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: row,
            ),
        ],
      ),
    );
  }

  Widget _buildTabContent(BuildContext context) {
    if (_tab == 0) {
      return _buildOrphanContent(context);
    }
    return _buildRecountContent(context);
  }

  Widget _buildOrphanContent(BuildContext context) {
    if (_orphanError != null || _orphanErrorText.isNotEmpty) {
      return ErrorView(
        message: _orphanErrorText,
        error: _orphanError,
        onRetry: () => unawaited(_startScan()),
      );
    }
    if (_orphanLoading && _orphans.isEmpty) {
      return const LoadingView(label: '正在扫描孤儿章节…');
    }
    if (_orphans.isEmpty) {
      return EmptyState(
        icon: Icons.folder_off_outlined,
        message: _orphanScanned
            ? '没有孤儿章节缓存。'
            : '尚未扫描。点「立即扫描」查找书已删但仍保留的章节缓存目录。',
      );
    }
    return ListView(
      key: CacheMaintenancePage.keyList,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      children: <Widget>[
        for (final _OrphanGroup group in _orphans) _buildOrphanRow(context, group),
        _buildOrphanFooter(context),
      ],
    );
  }

  Widget _buildRecountContent(BuildContext context) {
    if (_targetError != null || _targetErrorText.isNotEmpty) {
      return ErrorView(
        message: _targetErrorText,
        error: _targetError,
        onRetry: () => unawaited(_startScan()),
      );
    }
    if (_targetLoading && _targets.isEmpty) {
      return const LoadingView(label: '正在扫描字数重算目标…');
    }
    if (_targets.isEmpty) {
      return EmptyState(
        icon: Icons.calculate_outlined,
        message: _targetScanned
            ? '没有需要重算字数的书。'
            : '尚未扫描。点「立即扫描」查找需要重算字数的书。',
      );
    }
    return ListView(
      key: CacheMaintenancePage.keyList,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      children: <Widget>[
        for (final _RecountTarget target in _targets) _buildRecountRow(context, target),
        _buildRecountFooter(context),
      ],
    );
  }

  Widget _buildOrphanRow(BuildContext context, _OrphanGroup group) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _busy.isNotEmpty;
    final bool selected = _selectedOrphans.contains(group.bookUrl);
    return Card(
      key: Key('cacheOrphanRow-${group.bookUrl}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => _toggleOrphanSelection(group.bookUrl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
          child: Row(
            children: <Widget>[
              Checkbox(
                key: Key('cacheOrphanCheck-${group.bookUrl}'),
                value: selected,
                onChanged: busy
                    ? null
                    : (bool? value) => _toggleOrphanSelection(group.bookUrl),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      group.bookName.isEmpty ? group.bookUrl : group.bookName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${group.entryNames.length} 条 · ${_formatBytes(group.bytes)}'
                      '${group.containsImages ? ' · 含图片' : ''}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      group.bookUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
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

  Widget _buildRecountRow(BuildContext context, _RecountTarget target) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _busy.isNotEmpty;
    final bool selected = _selectedTargets.contains(target.bookUrl);
    final bool unsolved = target.unsolvedChapters > 0;
    final String summary = unsolved
        ? '需重算 ${target.recountableChapters} 章，其中 ${target.unsolvedChapters} 章字数不可解（整书字数不更新）'
        : '可重算 ${target.recountableChapters} 章';
    return Card(
      key: Key('cacheRecountRow-${target.bookUrl}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => _toggleTargetSelection(target.bookUrl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 12, 6),
          child: Row(
            children: <Widget>[
              Checkbox(
                key: Key('cacheRecountCheck-${target.bookUrl}'),
                value: selected,
                onChanged: busy
                    ? null
                    : (bool? value) => _toggleTargetSelection(target.bookUrl),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      target.bookName.isEmpty ? target.bookUrl : target.bookName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: unsolved ? scheme.error : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      target.bookUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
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

  Widget _buildOrphanFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool blocked = _orphanLoadingMore || _busy.isNotEmpty;
    return Column(
      key: CacheMaintenancePage.keyFooter,
      children: <Widget>[
        if (_orphanMoreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _orphanMoreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: CacheMaintenancePage.keyMoreRetry,
            onPressed: blocked ? null : () => unawaited(_loadMoreOrphans()),
            child: const Text('重试加载更多'),
          ),
        ] else if (_orphanNextCursor != null) ...<Widget>[
          OutlinedButton(
            key: CacheMaintenancePage.keyMore,
            onPressed: blocked ? null : () => unawaited(_loadMoreOrphans()),
            child: _orphanLoadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 ${_orphans.length} / 共 $_orphanTotal 组）'),
          ),
        ] else
          Text(
            '已加载全部 ${_orphans.length} 组',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget _buildRecountFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool blocked = _targetLoadingMore || _busy.isNotEmpty;
    return Column(
      key: CacheMaintenancePage.keyFooter,
      children: <Widget>[
        if (_targetMoreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _targetMoreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: CacheMaintenancePage.keyMoreRetry,
            onPressed: blocked ? null : () => unawaited(_loadMoreTargets()),
            child: const Text('重试加载更多'),
          ),
        ] else if (_targetNextCursor != null) ...<Widget>[
          OutlinedButton(
            key: CacheMaintenancePage.keyMore,
            onPressed: blocked ? null : () => unawaited(_loadMoreTargets()),
            child: _targetLoadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 ${_targets.length} / 共 $_targetTotal 本）'),
          ),
        ] else
          Text(
            '已加载全部 ${_targets.length} 本',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget _buildHint(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: Text(
        '孤儿章节 = 书已删、但 book_cache 下仍保留章节正文的缓存目录；删除只动这些目录，不动正在读的书。'
        '字数重算依赖正文解析，缺依赖的章节计入「不可解」并阻止整书字数更新；'
        '命中未转写叶子时桥层回 ARKTS_ERROR（原样透传）。'
        '取消 = 作废本次回包，底层调用无法中止；扫描无进度流（不显示 n/total）。',
        key: CacheMaintenancePage.keyHint,
        style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.outline),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: CacheMaintenancePage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('缓存维护'),
        bottom: TabBar(
          controller: _tabController,
          onTap: _switchTab,
          tabs: const <Widget>[
            Tab(text: '孤儿章节'),
            Tab(text: '字数重算'),
          ],
        ),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}
