// rss_subscription_page.dart —— 规则订阅屏（#527 迁移批；消费 rssRuleSub.list / rssRuleSub.save /
// rssRuleSub.delete，registry 99）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/rss/subscription/RuleSubScreen.ets（本屏唯一 ArkTS 源文件；同目录无 ViewModel）
//   + 上游 RuleSubViewModel.kt（save 判重 / ResetOrder / Add customOrder 语义）
//   + 上游 data/entities/RuleSub.kt（7 字段与默认值）+ data/dao/RuleSubDao.kt（order by customOrder）。
// 契约：entry/src/main/ets/bridge/methods/RssMethods.ets（rssRuleSub.list / save / delete；
//   统一分页信封 {items,total,nextCursor}，limit 默认 50，cursor 不透明串原样回传）；
//   Dart typed client 见 bus_typed.g.dart 的 rssRuleSubList / rssRuleSubSave / rssRuleSubDelete。
// 路由：MainNavKey.ets:110 ROUTE_RULE_SUB='rss/subscription' → main.dart 命名路由 /rss/subscription。
//
// 功能点映射（ArkTS RuleSubScreen.ets → Flutter；语义以 ArkTS 真源 + 上游 RuleSubViewModel 为准）：
//   1. 列表（名称 / URL / 类型 / 更新时间 / 自动更新标记）：rssRuleSub.list 分页加载（limit=50，
//      nextCursor 加载更多）；行数据仅取契约 7 字段 {id,name,url,type,customOrder,autoUpdate,update}。
//   2. 名称/URL 搜索过滤：契约无搜索入参 → 仅过滤已加载项（不区分大小写，同 ArkTS visible / 上游
//      uiState 过滤口径）；关闭搜索时清空关键字（上游 ToggleSearch(false)）。
//   3. 多选勾选 + 全选 / 反选 / 清空勾选：全选=可见项 id 集合、反选=可见项集合 − 已选（上游
//      SelectAll / InvertSelection）。
//   4. 新增订阅：名称（留空取 URL）+ URL + 类型四选一（书源/订阅源/替换规则/自动识别 = 0/1/2/3，
//      文案同上游 values-zh-rCN arrays rule_type）；customOrder = 当前条目数 + 1（上游 RuleSubIntent.Add
//      RuleSub(customOrder = items.size + 1)；无搜索时取 list 回包 total 计全量，搜索中取可见项数）。
//   5. 编辑订阅：同一表单回填；只改 name/url/type，customOrder / autoUpdate / update 原样保留
//      （上游 RuleSubEditDialog copy(name,url,type)）。ArkTS 真源 saveDraft 会把 customOrder 重置 0
//      并把 update 改为当前时间 —— 按上游数据语义取保留，属有意取舍。
//   6. 删除单条 → rssRuleSub.delete(id)，回包 removed=0/1 分别提示。
//   7. 删除选中 → 逐条 rssRuleSub.delete(id)（上游 DeleteSelected 只删可见项中被选中的）。
//   8. 类型切换：仅编辑表单内四选一；列表行展示 type 标签（越界显示「未知(n)」同 ArkTS typeLabel）。
//   9. 重置排序 → 上游 ResetOrder：先分页读全表（list 逐页），按回包顺序逐条 rssRuleSub.save 写回
//      customOrder = index + 1（1 起，同上游 index + 1；ArkTS 真源写 0 起，按上游语义取 1 起）。
//  10. 返回：Scaffold AppBar 返回（命名路由 pop）。
//  11. 打开订阅内容 / 立即更新：契约无导入/下载链路 → 不迁移、不造按钮（同 ArkTS 真源置灰说明）。
//  12. 自动更新开关：上游页面无开关入口（ArkTS 的 toggleAutoUpdate 无调用点）→ 仅展示 autoUpdate
//      标记，不新增契约外写路径。
//  13. 读数行 ruleSubReadout：phase / loaded / shown / selected / next / busy，设备点检对读。
//
// 操作反馈：保存 → 弹窗内进度 + 内联错误（arktsCode 透传），成功关闭对话框并 SnackBar「已保存」后
// 重读列表；删除/重置排序 → 顶部 LinearProgressIndicator + busy 文案，失败 SnackBar（arktsCode 透传），
// 成功后重读列表。写入一律「回包判结果 → 重读 list」，不本地拼状态（不新建第二套 bus client 或状态）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封的默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kRuleSubPageLimit = 50;

/// 订阅类型文案（上游 values-zh-rCN arrays.xml rule_type；RuleSubType 0/1/2/3）。
const List<String> _kRuleSubTypeLabels = <String>['书源', '订阅源', '替换规则', '自动识别'];

int _asInt(Object? value) {
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value') ?? 0;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

bool _asBool(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  return value == 'true' || value == '1';
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

String _ruleSubTypeLabel(int type) {
  if (type >= 0 && type < _kRuleSubTypeLabels.length) {
    return _kRuleSubTypeLabels[type];
  }
  return '未知($type)';
}

/// ArkTS timeLabel 等价：本地时区 yyyy-MM-dd。
String _formatRuleSubDate(int ms) {
  final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
  final String month = date.month < 10 ? '0${date.month}' : '${date.month}';
  final String day = date.day < 10 ? '0${date.day}' : '${date.day}';
  return '${date.year}-$month-$day';
}

/// rssRuleSub.list 的一行（契约 7 字段，不额外读字段）。
class _RuleSubRow {
  const _RuleSubRow({
    required this.id,
    required this.name,
    required this.url,
    required this.type,
    required this.customOrder,
    required this.autoUpdate,
    required this.update,
  });

  final int id;
  final String name;
  final String url;
  final int type;
  final int customOrder;
  final bool autoUpdate;
  final int update;

  String get displayName => name.isEmpty ? '（未命名）' : name;
}

/// 编辑表单提交值（仅 name/url/type 三个可改字段，同上游 RuleSubEditDialog）。
class _RuleSubDraft {
  const _RuleSubDraft({
    required this.name,
    required this.url,
    required this.type,
  });

  final String name;
  final String url;
  final int type;
}

List<_RuleSubRow> _parseRuleSubItems(Object? raw) {
  if (raw is! List) {
    return <_RuleSubRow>[];
  }
  final List<_RuleSubRow> items = <_RuleSubRow>[];
  for (final Object? entry in raw) {
    if (entry is! Map) {
      continue;
    }
    final Map<String, Object?> row = Map<String, Object?>.from(entry);
    items.add(
      _RuleSubRow(
        id: _asInt(row['id']),
        name: _asString(row['name']),
        url: _asString(row['url']),
        type: _asInt(row['type']),
        customOrder: _asInt(row['customOrder']),
        autoUpdate: _asBool(row['autoUpdate']),
        update: _asInt(row['update']),
      ),
    );
  }
  return items;
}

/// 列表页脚：nextCursor 分页加载（加载更多 / 加载中 / 失败重试 / 已加载全部）。
class _RuleSubFooter extends StatelessWidget {
  const _RuleSubFooter({
    required this.loaded,
    required this.total,
    required this.hasMore,
    required this.loadingMore,
    required this.moreErrorText,
    required this.onLoadMore,
  });

  final int loaded;
  final int total;
  final bool hasMore;
  final bool loadingMore;
  final String moreErrorText;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (moreErrorText.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: <Widget>[
            Text(
              moreErrorText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 4),
            OutlinedButton(
              key: const Key('ruleSubLoadMoreRetry'),
              onPressed: loadingMore ? null : onLoadMore,
              child: const Text('重试加载更多'),
            ),
          ],
        ),
      );
    }
    if (hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: OutlinedButton(
            key: const Key('ruleSubLoadMore'),
            onPressed: loadingMore ? null : onLoadMore,
            child: loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 $loaded / 共 $total 条）'),
          ),
        ),
      );
    }
    if (loaded > 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(
            '已加载全部 $loaded 条',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 新增 / 编辑订阅表单（弹窗）。提交由页面回调执行；失败信息（含 arktsCode）内联展示。
class _RuleSubEditorDialog extends StatefulWidget {
  const _RuleSubEditorDialog({
    required this.existing,
    required this.onSubmit,
  });

  /// null = 新增；非 null = 编辑该行。
  final _RuleSubRow? existing;

  /// 返回 null 表示成功；非 null 为错误文案（由页面拼好 arktsCode）。
  final Future<String?> Function(_RuleSubDraft draft) onSubmit;

  @override
  State<_RuleSubEditorDialog> createState() => _RuleSubEditorDialogState();
}

class _RuleSubEditorDialogState extends State<_RuleSubEditorDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _urlController = TextEditingController(
    text: widget.existing?.url ?? '',
  );
  late int _type = widget.existing?.type ?? 0;
  bool _saving = false;
  String _errorText = '';

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    final String url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() {
        _errorText = '订阅 URL 不能为空';
      });
      return;
    }
    setState(() {
      _saving = true;
      _errorText = '';
    });
    final String? error = await widget.onSubmit(
      _RuleSubDraft(name: _nameController.text, url: url, type: _type),
    );
    if (!mounted) {
      return;
    }
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _errorText = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return AlertDialog(
      key: const Key('ruleSubEditor'),
      title: Text(widget.existing == null ? '新增订阅' : '编辑订阅'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              key: const Key('ruleSubNameField'),
              controller: _nameController,
              enabled: !_saving,
              decoration: const InputDecoration(
                isDense: true,
                labelText: '名称（留空取 URL）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('ruleSubUrlField'),
              controller: _urlController,
              enabled: !_saving,
              decoration: const InputDecoration(
                isDense: true,
                labelText: '订阅 URL',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => unawaited(_submit()),
            ),
            const SizedBox(height: 12),
            Text('订阅类型', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                for (int i = 0; i < _kRuleSubTypeLabels.length; i++)
                  ChoiceChip(
                    key: Key('ruleSubType-$i'),
                    label: Text(_kRuleSubTypeLabels[i]),
                    selected: _type == i,
                    onSelected: _saving
                        ? null
                        : (bool selected) {
                            if (selected) {
                              setState(() {
                                _type = i;
                              });
                            }
                          },
                  ),
              ],
            ),
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _errorText,
                key: const Key('ruleSubEditorError'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('ruleSubCancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('ruleSubSave'),
          onPressed: _saving ? null : () => unawaited(_submit()),
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('保存'),
        ),
      ],
    );
  }
}

class RssSubscriptionPage extends StatefulWidget {
  const RssSubscriptionPage({super.key});

  @override
  State<RssSubscriptionPage> createState() => _RssSubscriptionPageState();
}

class _RssSubscriptionPageState extends State<RssSubscriptionPage> {
  final TextEditingController _searchController = TextEditingController();
  final Set<int> _selected = <int>{};

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  bool _showSearch = false;
  String _query = '';

  List<_RuleSubRow> _items = <_RuleSubRow>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _moreLoading = false;
  BusException? _error;
  String _errorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  bool _busy = false;
  String _busyLabel = '';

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

  /// boot 门（同 shelf/book/reader 页）：ensureConnected 幂等；ready 后才调 rssRuleSub.list。
  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(
        onPhase: (String phase, String detail) {
          if (!mounted) {
            return;
          }
          setState(() {
            _phase = phase;
            _detail = detail;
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
    await _reload();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  /// 全量重读第一页（写入成功后 / 下拉刷新 / 重试共用）。
  Future<void> _reload() async {
    _epoch += 1;
    setState(() {
      _items = <_RuleSubRow>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _moreLoading = false;
      _error = null;
      _errorText = '';
      _moreErrorText = '';
      _selected.clear();
    });
    await _loadPage();
  }

  Future<void> _loadPage({bool append = false}) async {
    if (append) {
      if (_loading || _moreLoading || _nextCursor == null) {
        return;
      }
    } else if (_loading) {
      return;
    }
    final int epoch = _epoch;
    final String? cursor = append ? _nextCursor : null;
    setState(() {
      if (append) {
        _moreLoading = true;
        _moreErrorText = '';
      } else {
        _loading = true;
        _error = null;
        _errorText = '';
        _moreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .rssRuleSubList(limit: _kRuleSubPageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<_RuleSubRow> rows = _parseRuleSubItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _items = append ? <_RuleSubRow>[..._items, ...rows] : rows;
        _total = total;
        _nextCursor = next;
        _loading = false;
        _moreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _moreLoading = false;
          _moreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _loading = false;
          _error = error;
          _errorText = '读取订阅失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _moreLoading = false;
          _moreErrorText = '加载更多失败：$error';
        } else {
          _loading = false;
          _error = null;
          _errorText = '读取订阅失败：$error';
        }
      });
    }
  }

  /// 重置排序读全表：逐页拉 list（cursor 原样回传，直至 nextCursor=null）。
  Future<List<_RuleSubRow>> _fetchAllRows() async {
    final List<_RuleSubRow> rows = <_RuleSubRow>[];
    String? cursor;
    while (true) {
      final Map<String, Object?> page = await BusHub.instance.client
          .rssRuleSubList(limit: _kRuleSubPageLimit, cursor: cursor);
      rows.addAll(_parseRuleSubItems(page['items']));
      cursor = _asCursor(page['nextCursor']);
      if (cursor == null) {
        return rows;
      }
    }
  }

  List<_RuleSubRow> _visible(List<_RuleSubRow> items) {
    if (!_showSearch) {
      return items;
    }
    final String keyword = _query.trim().toLowerCase();
    if (keyword.isEmpty) {
      return items;
    }
    return items
        .where(
          (_RuleSubRow row) =>
              row.name.toLowerCase().contains(keyword) ||
              row.url.toLowerCase().contains(keyword),
        )
        .toList();
  }

  void _toggleSearch() {
    setState(() {
      _showSearch = !_showSearch;
      if (!_showSearch) {
        _query = '';
        _searchController.clear();
      }
    });
  }

  void _toggleSelection(int id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  void _selectAll() {
    final Set<int> ids = _visible(_items)
        .map((_RuleSubRow row) => row.id)
        .toSet();
    setState(() {
      _selected
        ..clear()
        ..addAll(ids);
    });
  }

  void _invertSelection() {
    final Set<int> visibleIds = _visible(_items)
        .map((_RuleSubRow row) => row.id)
        .toSet();
    final Set<int> next = visibleIds.difference(Set<int>.of(_selected));
    setState(() {
      _selected
        ..clear()
        ..addAll(next);
    });
  }

  void _clearSelection() {
    setState(() {
      _selected.clear();
    });
  }

  void _setBusy(String label) {
    setState(() {
      _busy = true;
      _busyLabel = label;
    });
  }

  void _clearBusy() {
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _busyLabel = '';
    });
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// 新增 customOrder：上游 RuleSubIntent.Add = items.size + 1（无搜索计全量 total，搜索中计可见项）。
  int _nextCustomOrder() {
    final bool searching = _showSearch && _query.trim().isNotEmpty;
    return (searching ? _visible(_items).length : _total) + 1;
  }

  Future<void> _openEditor(_RuleSubRow? existing) async {
    if (_busy) {
      return;
    }
    final int newCustomOrder = existing == null ? _nextCustomOrder() : 0;
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _RuleSubEditorDialog(
        existing: existing,
        onSubmit: (_RuleSubDraft draft) =>
            _submitEditor(existing, newCustomOrder, draft),
      ),
    );
    if (saved == true && mounted) {
      _showMessage('已保存');
    }
  }

  /// 保存：新增省略 id/update（桥接由 RuleSub 默认值 Date.now() 补齐）；编辑保留 id/customOrder/
  /// autoUpdate/update（上游 copy() 只改 name/url/type；ArkTS saveDraft 重置 customOrder / 改 update 不跟）。
  Future<String?> _submitEditor(
    _RuleSubRow? existing,
    int newCustomOrder,
    _RuleSubDraft draft,
  ) async {
    final String name = draft.name.trim();
    final String url = draft.url.trim();
    if (url.isEmpty) {
      return '订阅 URL 不能为空';
    }
    final String effectiveName = name.isEmpty ? url : name;
    final Map<String, Object?> rule = <String, Object?>{
      'name': effectiveName,
      'url': url,
      'type': draft.type,
      'customOrder': existing == null ? newCustomOrder : existing.customOrder,
      'autoUpdate': existing == null ? false : existing.autoUpdate,
    };
    if (existing != null) {
      rule['id'] = existing.id;
      rule['update'] = existing.update;
    }
    try {
      await BusHub.instance.client.rssRuleSubSave(rule: rule);
    } on BusException catch (error) {
      return '保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      return '保存失败：$error';
    }
    if (!mounted) {
      return null;
    }
    await _reload();
    return null;
  }

  Future<void> _deleteRule(_RuleSubRow row) async {
    if (_busy) {
      return;
    }
    _setBusy('删除订阅：${row.displayName}');
    String message = '已删除';
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .rssRuleSubDelete(id: row.id);
      final int removed = _asInt(ack['removed']);
      message = removed > 0 ? '已删除' : '未找到该订阅（removed=0，可能已被删除）';
    } on BusException catch (error) {
      message = '删除失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '删除失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reload();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(message);
  }

  Future<void> _deleteSelected() async {
    if (_busy) {
      return;
    }
    final List<_RuleSubRow> targets = _visible(_items)
        .where((_RuleSubRow row) => _selected.contains(row.id))
        .toList();
    if (targets.isEmpty) {
      _showMessage('先勾选要删除的订阅');
      return;
    }
    _setBusy('删除选中的 ${targets.length} 条订阅…');
    String message = '已删除 ${targets.length} 条订阅';
    try {
      int removed = 0;
      for (final _RuleSubRow row in targets) {
        final Map<String, Object?> ack = await BusHub.instance.client
            .rssRuleSubDelete(id: row.id);
        removed += _asInt(ack['removed']);
      }
      message = '已删除 $removed 条订阅';
    } on BusException catch (error) {
      message = '删除失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '删除失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reload();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(message);
  }

  /// 重置排序（上游 ResetOrder）：repo.all() 顺序逐条写 customOrder = index + 1。
  Future<void> _resetOrder() async {
    if (_busy) {
      return;
    }
    _setBusy('重置排序：读取全部订阅…');
    String message = '排序已重置';
    try {
      final List<_RuleSubRow> all = await _fetchAllRows();
      for (int i = 0; i < all.length; i++) {
        if (!mounted) {
          return;
        }
        setState(() {
          _busyLabel = '重置排序：保存 ${i + 1}/${all.length}…';
        });
        final _RuleSubRow row = all[i];
        await BusHub.instance.client.rssRuleSubSave(
          rule: <String, Object?>{
            'id': row.id,
            'name': row.name,
            'url': row.url,
            'type': row.type,
            'customOrder': i + 1,
            'autoUpdate': row.autoUpdate,
            'update': row.update,
          },
        );
      }
    } on BusException catch (error) {
      message = '重置排序失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '重置排序失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reload();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(message);
  }

  void _onMenuSelected(String value) {
    switch (value) {
      case 'selectAll':
        _selectAll();
      case 'invert':
        _invertSelection();
      case 'clear':
        _clearSelection();
      case 'resetOrder':
        unawaited(_resetOrder());
      case 'deleteSelected':
        unawaited(_deleteSelected());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('规则订阅'),
        actions: <Widget>[
          IconButton(
            key: const Key('ruleSubSearchToggle'),
            tooltip: _showSearch ? '收起搜索' : '搜索',
            icon: Icon(_showSearch ? Icons.search_off : Icons.search),
            onPressed: _toggleSearch,
          ),
          PopupMenuButton<String>(
            key: const Key('ruleSubMenu'),
            tooltip: '更多',
            onSelected: _onMenuSelected,
            itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
              const PopupMenuItem<String>(
                key: Key('ruleSubMenuSelectAll'),
                value: 'selectAll',
                child: Text('全选'),
              ),
              const PopupMenuItem<String>(
                key: Key('ruleSubMenuInvert'),
                value: 'invert',
                child: Text('反选'),
              ),
              const PopupMenuItem<String>(
                key: Key('ruleSubMenuClear'),
                value: 'clear',
                child: Text('清空勾选'),
              ),
              PopupMenuItem<String>(
                key: const Key('ruleSubMenuResetOrder'),
                value: 'resetOrder',
                enabled: !_busy && !_loading,
                child: const Text('重置排序'),
              ),
              PopupMenuItem<String>(
                key: const Key('ruleSubMenuDeleteSelected'),
                value: 'deleteSelected',
                enabled: !_busy && _selected.isNotEmpty,
                child: const Text('删除选中'),
              ),
            ],
          ),
          IconButton(
            key: const Key('ruleSubAdd'),
            tooltip: '新增',
            icon: const Icon(Icons.add),
            onPressed: _busy ? null : () => unawaited(_openEditor(null)),
          ),
        ],
      ),
      body: _buildBody(context),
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
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<_RuleSubRow> visible = _visible(_items);
    final String readout =
        'phase=$_phase loaded=${_items.length}/$_total '
        'shown=${visible.length} selected=${_selected.length} '
        'next=${_nextCursor ?? '-'} '
        'busy=${_busyLabel.isEmpty ? 'idle' : _busyLabel}';
    return Column(
      children: <Widget>[
        Material(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                readout,
                key: const Key('ruleSubReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_showSearch)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              key: const Key('ruleSubSearchField'),
              controller: _searchController,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search, size: 20),
                hintText: '搜索名称 / URL（仅过滤已加载项）',
                border: OutlineInputBorder(),
              ),
              onChanged: (String value) {
                setState(() {
                  _query = value;
                });
              },
            ),
          ),
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(key: Key('ruleSubBusy')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(_busyLabel, style: theme.textTheme.bodySmall),
            ),
          ),
        ],
        Expanded(child: _buildListBody(context, visible)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            '打开订阅内容与立即更新：不可用 —— 订阅下载/解析链路与三类导入对话框（书源在线导入 / '
            'RssSourceImportDialog / ImportReplaceRuleDialog）未移植；本页只做本地增删改与排序。',
            key: const Key('ruleSubNotice'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildListBody(BuildContext context, List<_RuleSubRow> visible) {
    if (_error != null || _errorText.isNotEmpty) {
      return ErrorView(
        message: _errorText,
        error: _error,
        onRetry: () => unawaited(_reload()),
      );
    }
    if (_loading && _items.isEmpty) {
      return const LoadingView(label: '正在读取订阅…');
    }
    if (_items.isEmpty) {
      return EmptyState(
        key: const Key('ruleSubEmpty'),
        icon: Icons.subscriptions_outlined,
        message: '还没有规则订阅\n点右上「新增」填名称与订阅 URL；类型决定这条订阅导入后落到哪类规则。',
        actionLabel: _busy ? null : '新增订阅',
        onAction: _busy ? null : () => unawaited(_openEditor(null)),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
        children: <Widget>[
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: EmptyState(
                key: const Key('ruleSubSearchEmpty'),
                icon: Icons.search_off,
                message: '没有匹配“$_query”的订阅',
              ),
            )
          else
            for (final _RuleSubRow row in visible) _buildRow(context, row),
          _RuleSubFooter(
            loaded: _items.length,
            total: _total,
            hasMore: _nextCursor != null,
            loadingMore: _moreLoading,
            moreErrorText: _moreErrorText,
            onLoadMore: () => unawaited(_loadPage(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, _RuleSubRow row) {
    final ThemeData theme = Theme.of(context);
    final bool selected = _selected.contains(row.id);
    final String meta =
        '${_ruleSubTypeLabel(row.type)} · ${_formatRuleSubDate(row.update)}'
        '${row.autoUpdate ? ' · 自动更新' : ''}';
    final bool enabled = !_busy;
    return Card(
      key: Key('ruleSubRow-${row.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        isThreeLine: true,
        leading: Checkbox(
          key: Key('ruleSubCheck-${row.id}'),
          value: selected,
          onChanged: enabled
              ? (bool? value) => _toggleSelection(row.id)
              : null,
        ),
        title: Text(
          row.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(row.url, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              meta,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            IconButton(
              key: Key('ruleSubEdit-${row.id}'),
              tooltip: '编辑',
              icon: const Icon(Icons.edit_outlined),
              onPressed: enabled ? () => unawaited(_openEditor(row)) : null,
            ),
            IconButton(
              key: Key('ruleSubDelete-${row.id}'),
              tooltip: '删除',
              icon: const Icon(Icons.delete_outline),
              onPressed: enabled ? () => unawaited(_deleteRule(row)) : null,
            ),
          ],
        ),
        onTap: enabled ? () => _toggleSelection(row.id) : null,
      ),
    );
  }
}
