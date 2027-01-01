// highlight_rules_page.dart —— 标签管理屏（高亮标签规则 + 标签分组；#527 迁移批）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/highlightTagRule/HighlightTagRuleScreen.ets（本屏唯一 ArkTS 源文件 + PORTING.md）
//   + data/entities/HighlightTagRule.ets（5 列 id/title/pattern/enabled/order，无颜色列）
//   + data/entities/BookGroup.ets（book_groups；groupId>0 才是自定义标签，0=「全部」、负 id=内置虚拟组）
//   + data/repository/HighlightTagRuleRepositoryImpl.ets:88-97（moveOrder 按列表下标重写 order=0..n-1）
// 契约：entry/src/main/ets/bridge/methods/RuleMethods.ets:
//   highlightRule.list（params limit:int?, cursor:string?；统一分页信封 {items,total,nextCursor}）
//   highlightRule.save（rule:object；id>0 走 findById+update 保留未传字段；新规则补 id=Date.now()/enabled=true/order=all.length）
//   highlightRule.delete（id:int → {removed}）
//   highlightRule.enable（ids:number[], enable:bool → {updated}）
//   highlightRule.moveOrder（ids:number[] 全量新顺序 → {moved}；bridge 下传仓库按 index 写 order）
//   bookGroup.countByGroup（无参 → {items:[{groupId,count}],total,nextCursor}，桥内默认分页 limit=50）
//   bookGroup.save（group:object → BookGroup；groupId>0 走 update，否则 insert 且 order=maxOrder()+1）
//   bookGroup.delete（groupId:int → {removed}）
//   shelf.groups.list（无参 → BookGroup[] 投影 groupId/groupName/order/show/isPrivate）
//   Dart typed client 见 bus_typed.g.dart 的 highlightRuleList / highlightRuleSave / highlightRuleDelete /
//   highlightRuleEnable / highlightRuleMoveOrder / bookGroupCountByGroup / bookGroupSave / bookGroupDelete /
//   shelfGroupsList（生成物只读，禁手改）。
// 路由：MainNavKey.ets:126-127 ROUTE_HIGHLIGHT_TAG_RULE='highlight/tag/rule' → main.dart 命名路由 /highlight/tag/rule。
//
// 功能点映射（ArkTS HighlightTagRuleScreen.ets → Flutter；双分区 Tabs「标签」/「规则」，与真源同序）：
//   规则区：
//   1. 规则列表：highlightRule.list 分页（limit=50，nextCursor 原样回传逐页拉全），按 order 升序；
//      行 = 勾选框 + 标题 + 正则 + 启停开关 + 排序手柄；点行 = 编辑底单。
//   2. 启停开关：highlightRule.enable(ids=[id], enable) 落 enabled，成功后重读列表（同 toggleRule → reloadRules）。
//   3. 新增：底单 title/pattern 两端 trim 非空 → highlightRule.save(rule={title,pattern})；
//      桥补 id=Date.now()、enabled=true、order=全部已有行数（追加末尾）。
//   4. 编辑：同一底单回填 → highlightRule.save(rule={id,title,pattern})；桥按 findById 基线保留原 enabled/order。
//   5. 删除：底单内「删除」（仅编辑态）→ 确认弹窗（影响面 = 该正则的阅读页着色停止）→ highlightRule.delete(id)，
//      回包 removed=0/1 分别提示；成功后从勾选集移除并重读。
//   6. 批量启用/禁用：highlightRule.enable(ids=已勾选 id, enable)；全选/取消全选作用于当前过滤结果
//      （selected 为空时显示「全选」，非空时显示「取消全选」，同 ArkTS selectAll 语义）。
//   6b. 规则过滤：按标题/正则包含（忽略大小写）纯视图过滤；过滤态禁用拖拽排序（同 ArkTS onMove(undefined)）。
//   8. 拖拽排序：ReorderableListView 行尾手柄 → 重排本地列表 → highlightRule.moveOrder(ids=全量新顺序)；
//      失败重读回滚（同 persistRuleOrder 失败提示）。
//   7. 导入/导出：ArkTS 真源本页不可用（不摆按钮）→ 本页同样不迁移、不造按钮。
//   标签区：
//   T1. 标签列表：shelf.groups.list 过滤 groupId>0；书数取 bookGroup.countByGroup 的 items 并成 groupId→count
//       （缺省 0；该契约参数表为空、typed client 无 cursor，桥内默认只回前 50 组，超出时页内如实标注）。
//   T2. 新建标签：bookGroup.save(group={groupName})；空名/同名拒绝（同名判据同 ArkTS saveTag）。
//   T3. 重命名标签：行点击 → 回填 groupName；bookGroup.save(group={groupId,groupName})。
//   T4. 删除标签：确认弹窗含影响面（组内书数）→ bookGroup.delete(groupId)，removed=0/1 分别提示。
//   T5. 书架即时刷新：ArkTS 写后调 MainNavigator.requestShelfRefresh（AppStorage shelfRefreshTick）；
//       Flutter 侧 bridge 的 bookGroup.save/delete 不投 notifyMain，契约亦无上行事件 → 本页写后只重读自身列表，
//       不造第二套广播；改为监听既有事件（notifyMain / sourceChanged）重读标签，对齐 ArkTS @Watch 重读分组一段。
//   T6. 分配标签：ArkTS 本屏无分配入口（书名分配在书架批量面）→ 本页不添加。
//
// 分页取舍：ArkTS reloadRules 走 repository.flowAll() 整表；moveOrder 需全量 ids（bridge 按列表下标重写
//   order=0..n-1，传子集会与未传行的 order 冲突），过滤/批量全选/「共 N 条」也按全表语义 → 本页按 nextCursor
//   逐页拉全（limit=50）；countByGroup 因 typed client 无分页入参只取回包一页并如实标注截断。
//
// 操作反馈：写入一律「回包判结果 → 重读 list」，不本地拼状态；失败 SnackBar/底单内联错误均透传 BusException.arktsCode；
//   加载/空/失败用 P6 LoadingView / EmptyState / ErrorView（retry 重拉）。
//
// 设备点检句柄：highlightRulesReadout / highlightRulesRefresh / highlightRulesBusy /
//   highlightTagAdd / highlightTagsEmpty / highlightTagRow-<groupId> / highlightTagDelete-<groupId> /
//   highlightTagDialog / highlightTagNameField / highlightTagDialogError / highlightTagDialogCancel /
//   highlightTagDialogSave / highlightTagDeleteDialog / highlightTagDeleteCancel / highlightTagDeleteConfirm /
//   highlightRuleAdd / highlightRulesEmpty / highlightRulesSearchEmpty / highlightRuleSearch /
//   highlightRuleReorderList / highlightRuleFilteredList / highlightRuleRow-<id> / highlightRuleCheck-<id> /
//   highlightRuleEdit-<id> / highlightRuleEnable-<id> / highlightRuleSelectAll / highlightRuleBatchEnable /
//   highlightRuleBatchDisable / highlightRuleEditor / highlightRuleTitleField / highlightRulePatternField /
//   highlightRuleEditorError / highlightRuleEditorDelete / highlightRuleEditorCancel / highlightRuleEditorSave /
//   highlightRuleDeleteDialog / highlightRuleDeleteCancel / highlightRuleDeleteConfirm。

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
const int _kHighlightRulePageLimit = 50;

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

/// highlightRule.list 的一行（契约 5 字段，不额外读字段；颜色不属于该实体）。
class _HighlightRule {
  const _HighlightRule({
    required this.id,
    required this.title,
    required this.pattern,
    required this.enabled,
    required this.order,
  });

  final int id;
  final String title;
  final String pattern;
  final bool enabled;
  final int order;
}

/// shelf.groups.list 的一行（只取标签区用到的 groupId/groupName/order；只保留 groupId>0 的自定义标签）。
class _BookGroupTag {
  const _BookGroupTag({
    required this.groupId,
    required this.groupName,
    required this.order,
  });

  final int groupId;
  final String groupName;
  final int order;
}

List<_HighlightRule> _parseHighlightRules(Object? raw) {
  if (raw is! List) {
    return <_HighlightRule>[];
  }
  final List<_HighlightRule> items = <_HighlightRule>[];
  for (final Object? entry in raw) {
    if (entry is! Map) {
      continue;
    }
    final Map<String, Object?> row = Map<String, Object?>.from(entry);
    items.add(
      _HighlightRule(
        id: _asInt(row['id']),
        title: _asString(row['title']),
        pattern: _asString(row['pattern']),
        enabled: _asBool(row['enabled']),
        order: _asInt(row['order']),
      ),
    );
  }
  return items;
}

List<_BookGroupTag> _parseTags(List<Map<String, Object?>> rows) {
  final List<_BookGroupTag> tags = <_BookGroupTag>[];
  for (final Map<String, Object?> row in rows) {
    final int groupId = _asInt(row['groupId']);
    if (groupId <= 0) {
      continue;
    }
    tags.add(
      _BookGroupTag(
        groupId: groupId,
        groupName: _asString(row['groupName']),
        order: _asInt(row['order']),
      ),
    );
  }
  return tags;
}

/// 规则按 order 升序稳定排序（同 ArkTS reloadRules 的 list.sort((a,b)=>a.order-b.order)；同值保持回包序）。
List<_HighlightRule> _sortedByOrder(List<_HighlightRule> rules) {
  final List<MapEntry<int, _HighlightRule>> indexed =
      rules.asMap().entries.toList();
  indexed.sort((MapEntry<int, _HighlightRule> a, MapEntry<int, _HighlightRule> b) {
    final int byOrder = a.value.order.compareTo(b.value.order);
    return byOrder != 0 ? byOrder : a.key.compareTo(b.key);
  });
  return indexed
      .map((MapEntry<int, _HighlightRule> entry) => entry.value)
      .toList();
}

/// 规则编辑器底单（ArkTS bindSheet editorSheet 的对应物；编辑态含「删除」入口）。
class _RuleEditorSheet extends StatefulWidget {
  const _RuleEditorSheet({required this.existing, required this.onSubmit});

  /// null = 新增；非 null = 编辑该行。
  final _HighlightRule? existing;

  /// 返回 null 表示保存成功；非 null 为错误文案（含 arktsCode，由页面拼好）。
  final Future<String?> Function(String title, String pattern) onSubmit;

  @override
  State<_RuleEditorSheet> createState() => _RuleEditorSheetState();
}

class _RuleEditorSheetState extends State<_RuleEditorSheet> {
  late final TextEditingController _titleController = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _patternController = TextEditingController(
    text: widget.existing?.pattern ?? '',
  );
  bool _saving = false;
  String _errorText = '';

  @override
  void dispose() {
    _titleController.dispose();
    _patternController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    final String title = _titleController.text.trim();
    final String pattern = _patternController.text.trim();
    if (title.isEmpty || pattern.isEmpty) {
      setState(() {
        _errorText = '标题与正则都不能为空';
      });
      return;
    }
    setState(() {
      _saving = true;
      _errorText = '';
    });
    final String? error = await widget.onSubmit(title, pattern);
    if (!mounted) {
      return;
    }
    if (error == null) {
      Navigator.of(context).pop('saved');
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
    return Column(
      key: const Key('highlightRuleEditor'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          widget.existing == null ? '新建标签规则' : '编辑标签规则',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('highlightRuleTitleField'),
          controller: _titleController,
          enabled: !_saving,
          decoration: const InputDecoration(
            isDense: true,
            labelText: '标题（阅读页标签名）',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('highlightRulePatternField'),
          controller: _patternController,
          enabled: !_saving,
          decoration: const InputDecoration(
            isDense: true,
            labelText: '正则（命中书名后按该标签着色）',
            border: OutlineInputBorder(),
          ),
        ),
        if (_errorText.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            _errorText,
            key: const Key('highlightRuleEditorError'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            if (widget.existing != null)
              TextButton(
                key: const Key('highlightRuleEditorDelete'),
                onPressed: _saving
                    ? null
                    : () => Navigator.of(context).pop('delete'),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                child: const Text('删除'),
              ),
            const Spacer(),
            TextButton(
              key: const Key('highlightRuleEditorCancel'),
              onPressed: _saving
                  ? null
                  : () => Navigator.of(context).pop('cancel'),
              child: const Text('取消'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('highlightRuleEditorSave'),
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
        ),
      ],
    );
  }
}

/// 标签命名弹窗（ArkTS tagOverlay 新建/重命名两种模式；同一弹窗承载）。
class _TagNameDialog extends StatefulWidget {
  const _TagNameDialog({required this.existing, required this.onSubmit});

  /// null = 新建；非 null = 重命名该标签。
  final _BookGroupTag? existing;

  /// 返回 null 表示保存成功；非 null 为错误文案。
  final Future<String?> Function(String name) onSubmit;

  @override
  State<_TagNameDialog> createState() => _TagNameDialogState();
}

class _TagNameDialogState extends State<_TagNameDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.groupName ?? '',
  );
  bool _saving = false;
  String _errorText = '';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    setState(() {
      _saving = true;
      _errorText = '';
    });
    final String? error = await widget.onSubmit(_nameController.text);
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
      key: const Key('highlightTagDialog'),
      title: Text(widget.existing == null ? '新建标签' : '重命名标签'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            key: const Key('highlightTagNameField'),
            controller: _nameController,
            enabled: !_saving,
            autofocus: true,
            decoration: const InputDecoration(
              isDense: true,
              labelText: '标签名称',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => unawaited(_submit()),
          ),
          if (_errorText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              _errorText,
              key: const Key('highlightTagDialogError'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('highlightTagDialogCancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('highlightTagDialogSave'),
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

class HighlightRulesPage extends StatefulWidget {
  const HighlightRulesPage({super.key});

  @override
  State<HighlightRulesPage> createState() => _HighlightRulesPageState();
}

class _HighlightRulesPageState extends State<HighlightRulesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 2,
    vsync: this,
  );
  final TextEditingController _ruleSearchController = TextEditingController();
  StreamSubscription<BusEvent>? _sub;

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  // ---- 标签区状态 ----
  List<_BookGroupTag> _tags = <_BookGroupTag>[];
  Map<int, int> _tagCounts = <int, int>{};
  int _tagCountTotal = 0;
  bool _tagCountsTruncated = false;
  bool _tagsLoading = false;
  BusException? _tagsError;
  String _tagsErrorText = '';
  int _tagsEpoch = 0;

  // ---- 规则区状态 ----
  List<_HighlightRule> _rules = <_HighlightRule>[];
  int _rulesTotal = 0;
  String _query = '';
  final Set<int> _selected = <int>{};
  bool _rulesLoading = false;
  BusException? _rulesError;
  String _rulesErrorText = '';
  int _rulesEpoch = 0;

  // ---- 写入中（非弹窗内操作） ----
  bool _busy = false;
  String _busyLabel = '';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _tabController.dispose();
    _ruleSearchController.dispose();
    super.dispose();
  }

  /// boot 门（同 shelf/book/rss 页）：ensureConnected 幂等；ready 后才调本页契约。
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
      if (!mounted) {
        return;
      }
      if (event.topic == 'notifyMain' || event.topic == 'sourceChanged') {
        unawaited(_reloadTags());
      }
    });
    await _reloadAll();
  }

  /// 失败态重试：重置门状态后重跑 boot（ensureConnected 幂等，事件监听先取消防重复）。
  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  Future<void> _reloadAll() async {
    await Future.wait<void>(<Future<void>>[_reloadTags(), _reloadRules()]);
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

  // ------------------------------------------------------------ 标签区装载与动作

  Future<void> _reloadTags() async {
    if (!mounted) {
      return;
    }
    _tagsEpoch += 1;
    final int epoch = _tagsEpoch;
    setState(() {
      _tagsLoading = true;
      _tagsError = null;
      _tagsErrorText = '';
    });
    try {
      final List<Map<String, Object?>> rawGroups =
          await BusHub.instance.client.shelfGroupsList();
      final List<_BookGroupTag> tags = _parseTags(rawGroups);
      final Map<String, Object?> countPage =
          await BusHub.instance.client.bookGroupCountByGroup();
      final Map<int, int> counts = <int, int>{};
      final Object? rawItems = countPage['items'];
      if (rawItems is List) {
        for (final Object? entry in rawItems) {
          if (entry is! Map) {
            continue;
          }
          final Map<String, Object?> row = Map<String, Object?>.from(entry);
          counts[_asInt(row['groupId'])] = _asInt(row['count']);
        }
      }
      final int countTotal = _asInt(countPage['total']);
      if (!mounted || epoch != _tagsEpoch) {
        return;
      }
      setState(() {
        _tags = tags;
        _tagCounts = counts;
        _tagCountTotal = countTotal;
        _tagCountsTruncated = countTotal > counts.length;
        _tagsLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _tagsEpoch) {
        return;
      }
      setState(() {
        _tagsLoading = false;
        _tagsError = error;
        _tagsErrorText = '读取标签失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _tagsEpoch) {
        return;
      }
      setState(() {
        _tagsLoading = false;
        _tagsError = null;
        _tagsErrorText = '读取标签失败：$error';
      });
    }
  }

  Future<String?> _submitTag(_BookGroupTag? existing, String rawName) async {
    final String name = rawName.trim();
    if (name.isEmpty) {
      return '标签名不能为空';
    }
    for (final _BookGroupTag tag in _tags) {
      if (existing != null && tag.groupId == existing.groupId) {
        continue;
      }
      if (tag.groupName == name) {
        return '已有同名标签';
      }
    }
    final Map<String, Object?> group = existing == null
        ? <String, Object?>{'groupName': name}
        : <String, Object?>{'groupId': existing.groupId, 'groupName': name};
    try {
      await BusHub.instance.client.bookGroupSave(group: group);
    } on BusException catch (error) {
      return '保存标签失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      return '保存标签失败：$error';
    }
    if (!mounted) {
      return null;
    }
    await _reloadTags();
    return null;
  }

  Future<void> _openTagDialog({_BookGroupTag? existing}) async {
    if (_busy) {
      return;
    }
    final bool? saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => _TagNameDialog(
        existing: existing,
        onSubmit: (String name) => _submitTag(existing, name),
      ),
    );
    if (saved == true && mounted) {
      _showMessage(existing == null ? '已新建标签' : '已重命名');
    }
  }

  Future<void> _confirmDeleteTag(_BookGroupTag tag) async {
    if (_busy) {
      return;
    }
    final int affected = _tagCounts[tag.groupId] ?? 0;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        return AlertDialog(
          key: const Key('highlightTagDeleteDialog'),
          title: const Text('删除标签'),
          content: Text(
            '确定删除标签「${tag.groupName}」吗？组内 $affected 本书的该标签位会被移除'
            '（书本身不受影响，回到「全部」）。同名标签分组规则不受本页管理。',
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('highlightTagDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('highlightTagDeleteConfirm'),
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
    await _deleteTag(tag);
  }

  Future<void> _deleteTag(_BookGroupTag tag) async {
    if (_busy) {
      return;
    }
    _setBusy('删除标签：${tag.groupName}');
    String message = '已删除标签';
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .bookGroupDelete(groupId: tag.groupId);
      final int removed = _asInt(ack['removed']);
      message = removed > 0 ? '已删除标签' : '未找到该标签（removed=0，可能已被删除）';
    } on BusException catch (error) {
      message = '删除标签失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '删除标签失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reloadTags();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(message);
  }

  // ------------------------------------------------------------ 规则区装载与动作

  Future<void> _reloadRules() async {
    if (!mounted) {
      return;
    }
    _rulesEpoch += 1;
    final int epoch = _rulesEpoch;
    setState(() {
      _rulesLoading = true;
      _rulesError = null;
      _rulesErrorText = '';
    });
    try {
      final List<_HighlightRule> all = <_HighlightRule>[];
      String? cursor;
      int total = 0;
      while (true) {
        final Map<String, Object?> page = await BusHub.instance.client
            .highlightRuleList(limit: _kHighlightRulePageLimit, cursor: cursor);
        all.addAll(_parseHighlightRules(page['items']));
        total = _asInt(page['total']);
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null) {
          break;
        }
      }
      final List<_HighlightRule> sorted = _sortedByOrder(all);
      if (!mounted || epoch != _rulesEpoch) {
        return;
      }
      setState(() {
        _rules = sorted;
        _rulesTotal = total;
        _rulesLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _rulesEpoch) {
        return;
      }
      setState(() {
        _rulesLoading = false;
        _rulesError = error;
        _rulesErrorText = '读取规则失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _rulesEpoch) {
        return;
      }
      setState(() {
        _rulesLoading = false;
        _rulesError = null;
        _rulesErrorText = '读取规则失败：$error';
      });
    }
  }

  /// 规则按查询词过滤（标题/正则包含，忽略大小写；纯视图过滤，不改库）。
  List<_HighlightRule> _visibleRules() {
    final String key = _query.trim().toLowerCase();
    if (key.isEmpty) {
      return _rules;
    }
    return _rules
        .where(
          (_HighlightRule rule) =>
              rule.title.toLowerCase().contains(key) ||
              rule.pattern.toLowerCase().contains(key),
        )
        .toList();
  }

  void _toggleRuleSelected(int id, bool checked) {
    setState(() {
      if (checked) {
        _selected.add(id);
      } else {
        _selected.remove(id);
      }
    });
  }

  /// 全选只作用于当前过滤结果；取消全选清空（同 ArkTS selectAll）。
  void _selectAll(bool visible) {
    final List<_HighlightRule> rules = _visibleRules();
    setState(() {
      if (visible) {
        _selected
          ..clear()
          ..addAll(rules.map((_HighlightRule rule) => rule.id));
      } else {
        _selected.clear();
      }
    });
  }

  Future<void> _toggleRule(_HighlightRule rule, bool enabled) async {
    if (_busy) {
      return;
    }
    _setBusy('保存规则：${rule.title}');
    String? errorText;
    try {
      await BusHub.instance.client.highlightRuleEnable(
        ids: <int>[rule.id],
        enable: enabled,
      );
    } on BusException catch (error) {
      errorText = '保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      errorText = '保存失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reloadRules();
    if (!mounted) {
      return;
    }
    _clearBusy();
    if (errorText != null) {
      _showMessage(errorText);
    }
  }

  Future<void> _batchEnable(bool enable) async {
    if (_busy) {
      return;
    }
    if (_selected.isEmpty) {
      _showMessage('先勾选规则');
      return;
    }
    final int count = _selected.length;
    final List<int> ids = _selected.toList();
    _setBusy(enable ? '启用所选规则…' : '禁用所选规则…');
    String? errorText;
    try {
      await BusHub.instance.client.highlightRuleEnable(
        ids: ids,
        enable: enable,
      );
    } on BusException catch (error) {
      errorText = '批量操作失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      errorText = '批量操作失败：$error';
    }
    if (!mounted) {
      return;
    }
    if (errorText == null) {
      setState(() {
        _selected.clear();
      });
    }
    await _reloadRules();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(errorText ?? '${enable ? '已启用' : '已禁用'} $count 条规则');
  }

  Future<void> _openRuleEditor(_HighlightRule? existing) async {
    if (_busy) {
      return;
    }
    final String? result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: _RuleEditorSheet(
                existing: existing,
                onSubmit: (String title, String pattern) =>
                    _submitRuleEdit(existing, title, pattern),
              ),
            ),
          ),
        );
      },
    );
    if (!mounted) {
      return;
    }
    if (result == 'saved') {
      _showMessage('已保存');
    } else if (result == 'delete' && existing != null) {
      await _confirmDeleteRule(existing);
    }
  }

  /// 新增/编辑共用：新增只传 title/pattern（桥补 id/enabled/order）；编辑带 id（桥保留 enabled/order）。
  Future<String?> _submitRuleEdit(
    _HighlightRule? existing,
    String title,
    String pattern,
  ) async {
    final Map<String, Object?> rule = <String, Object?>{
      'title': title,
      'pattern': pattern,
    };
    if (existing != null) {
      rule['id'] = existing.id;
    }
    try {
      await BusHub.instance.client.highlightRuleSave(rule: rule);
    } on BusException catch (error) {
      return '保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      return '保存失败：$error';
    }
    if (!mounted) {
      return null;
    }
    await _reloadRules();
    return null;
  }

  Future<void> _confirmDeleteRule(_HighlightRule rule) async {
    if (_busy) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        return AlertDialog(
          key: const Key('highlightRuleDeleteDialog'),
          title: const Text('删除标签规则'),
          content: Text(
            '确定删除规则「${rule.title}」（${rule.pattern}）吗？'
            '删除后阅读页不再按该正则着色，不影响书籍与标签数据。',
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('highlightRuleDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: const Key('highlightRuleDeleteConfirm'),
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
    await _deleteRule(rule);
  }

  Future<void> _deleteRule(_HighlightRule rule) async {
    if (_busy) {
      return;
    }
    _setBusy('删除规则：${rule.title}');
    String message = '已删除';
    int removed = 0;
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .highlightRuleDelete(id: rule.id);
      removed = _asInt(ack['removed']);
      message = removed > 0 ? '已删除' : '未找到该规则（removed=0，可能已被删除）';
    } on BusException catch (error) {
      message = '删除失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '删除失败：$error';
    }
    if (!mounted) {
      return;
    }
    if (removed > 0) {
      setState(() {
        _selected.remove(rule.id);
      });
    }
    await _reloadRules();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(message);
  }

  /// 拖拽完成：本地重排 → highlightRule.moveOrder(ids=全量新顺序) → 重读回包对账。
  /// onReorderItem 的 newIndex 已按「移除 oldIndex 后」调整过（Flutter 3.41+ 替代 onReorder，无需再减 1）。
  Future<void> _onReorder(int oldIndex, int newIndex) async {
    if (_busy || _query.trim().isNotEmpty) {
      return;
    }
    final int target = newIndex;
    if (oldIndex < 0 ||
        target < 0 ||
        oldIndex >= _rules.length ||
        target >= _rules.length ||
        oldIndex == target) {
      return;
    }
    final List<_HighlightRule> next = List<_HighlightRule>.of(_rules);
    final _HighlightRule moved = next.removeAt(oldIndex);
    next.insert(target, moved);
    setState(() {
      _rules = next;
    });
    _setBusy('保存排序…');
    String? errorText;
    try {
      final Map<String, Object?> ack =
          await BusHub.instance.client.highlightRuleMoveOrder(
        ids: next.map((_HighlightRule rule) => rule.id).toList(),
      );
      final int movedCount = _asInt(ack['moved']);
      if (movedCount != next.length) {
        errorText = '排序保存不完整：moved=$movedCount，期望 ${next.length}';
      }
    } on BusException catch (error) {
      errorText = '排序保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      errorText = '排序保存失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reloadRules();
    if (!mounted) {
      return;
    }
    _clearBusy();
    if (errorText != null) {
      _showMessage(errorText);
    }
  }

  // ------------------------------------------------------------ 视图

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('标签管理'),
        actions: <Widget>[
          IconButton(
            key: const Key('highlightRulesRefresh'),
            tooltip: '刷新',
            icon: const Icon(Icons.refresh),
            onPressed: (_busy || _phase != 'ready')
                ? null
                : () => unawaited(_reloadAll()),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const <Widget>[
            Tab(key: Key('highlightTabTags'), text: '标签'),
            Tab(key: Key('highlightTabRules'), text: '规则'),
          ],
        ),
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
    final String readout =
        'phase=$_phase tags=${_tags.length} counts=${_tagCounts.length}/$_tagCountTotal '
        'rules=${_rules.length}/$_rulesTotal selected=${_selected.length} '
        'query=${_query.trim().isEmpty ? '-' : _query.trim()} '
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
                key: const Key('highlightRulesReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(key: Key('highlightRulesBusy')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(_busyLabel, style: theme.textTheme.bodySmall),
            ),
          ),
        ],
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: <Widget>[
              _buildTagsTab(context),
              _buildRulesTab(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTagsTab(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String truncNote = _tagCountsTruncated
        ? '\n注意：分组数 $_tagCountTotal 超过 50，书数仅覆盖前 ${_tagCounts.length} 个分组（bookGroup.countByGroup 契约无分页入参）。'
        : '';
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: <Widget>[
              FilledButton.tonalIcon(
                key: const Key('highlightTagAdd'),
                onPressed: _busy ? null : () => unawaited(_openTagDialog()),
                icon: const Icon(Icons.add),
                label: const Text('新建标签'),
              ),
              const Spacer(),
              Text(
                '共 ${_tags.length} 个标签',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildTagsListBody(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '标签与书架标签条同源（book_groups）。「全部」与内置分组不在此列。$truncNote',
              key: const Key('highlightTagNotice'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTagsListBody(BuildContext context) {
    if (_tagsError != null || _tagsErrorText.isNotEmpty) {
      return ErrorView(
        message: _tagsErrorText,
        error: _tagsError,
        onRetry: () => unawaited(_reloadTags()),
      );
    }
    if (_tagsLoading && _tags.isEmpty) {
      return const LoadingView(label: '正在读取标签…');
    }
    if (_tags.isEmpty) {
      return EmptyState(
        key: const Key('highlightTagsEmpty'),
        icon: Icons.label_outline,
        message: '还没有自定义标签\n点「新建标签」建一个，再到书架选中书籍用「标签处理」批量归类。',
        actionLabel: _busy ? null : '新建标签',
        onAction: _busy ? null : () => unawaited(_openTagDialog()),
      );
    }
    final ThemeData theme = Theme.of(context);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
      itemCount: _tags.length,
      itemBuilder: (BuildContext context, int index) {
        final _BookGroupTag tag = _tags[index];
        final int count = _tagCounts[tag.groupId] ?? 0;
        return Card(
          key: Key('highlightTagRow-${tag.groupId}'),
          margin: const EdgeInsets.symmetric(vertical: 4),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : () => unawaited(_openTagDialog(existing: tag)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          tag.groupName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$count 本书',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: Key('highlightTagDelete-${tag.groupId}'),
                    onPressed: _busy
                        ? null
                        : () => unawaited(_confirmDeleteTag(tag)),
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    child: const Text('删除'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRulesTab(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<_HighlightRule> visible = _visibleRules();
    final bool filtering = _query.trim().isNotEmpty;
    final ButtonStyle compactButton = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      minimumSize: const Size(0, 36),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: <Widget>[
              FilledButton.tonalIcon(
                key: const Key('highlightRuleAdd'),
                onPressed: _busy ? null : () => unawaited(_openRuleEditor(null)),
                icon: const Icon(Icons.add),
                label: const Text('新建规则'),
              ),
              const Spacer(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: TextField(
            key: const Key('highlightRuleSearch'),
            controller: _ruleSearchController,
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 20),
              hintText: '按标题或正则过滤',
              border: OutlineInputBorder(),
            ),
            onChanged: (String value) {
              setState(() {
                _query = value;
              });
            },
          ),
        ),
        if (visible.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Row(
              children: <Widget>[
                TextButton(
                  key: const Key('highlightRuleSelectAll'),
                  style: compactButton,
                  onPressed: () => _selectAll(_selected.isEmpty),
                  child: Text(_selected.isNotEmpty ? '取消全选' : '全选'),
                ),
                TextButton(
                  key: const Key('highlightRuleBatchEnable'),
                  style: compactButton,
                  onPressed: _busy ? null : () => unawaited(_batchEnable(true)),
                  child: const Text('启用所选'),
                ),
                TextButton(
                  key: const Key('highlightRuleBatchDisable'),
                  style: compactButton,
                  onPressed: _busy ? null : () => unawaited(_batchEnable(false)),
                  child: const Text('禁用所选'),
                ),
                const Spacer(),
                Text(
                  '共 ${_rules.length} 条',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        Expanded(child: _buildRulesListBody(context, visible, filtering)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '拖拽行尾手柄可排序（moveOrder 落库 order${filtering ? '；过滤态已禁用排序' : ''}）。'
              '导入/导出本端不可用（不摆假按钮）。',
              key: const Key('highlightRuleNotice'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRulesListBody(BuildContext context, List<_HighlightRule> visible, bool filtering) {
    if (_rulesError != null || _rulesErrorText.isNotEmpty) {
      return ErrorView(
        message: _rulesErrorText,
        error: _rulesError,
        onRetry: () => unawaited(_reloadRules()),
      );
    }
    if (_rulesLoading && _rules.isEmpty) {
      return const LoadingView(label: '正在读取标签规则…');
    }
    if (_rules.isEmpty) {
      return EmptyState(
        key: const Key('highlightRulesEmpty'),
        icon: Icons.highlight_outlined,
        message: '还没有标签规则\n点「新建规则」加一条：标题 + 正则，阅读页按正则给书名着色。'
            '导入/导出本端不可用（不摆假按钮）。',
        actionLabel: _busy ? null : '新建规则',
        onAction: _busy ? null : () => unawaited(_openRuleEditor(null)),
      );
    }
    if (visible.isEmpty) {
      return EmptyState(
        key: const Key('highlightRulesSearchEmpty'),
        icon: Icons.search_off,
        message: '没有匹配「${_query.trim()}」的规则',
      );
    }
    if (filtering) {
      return ListView.builder(
        key: const Key('highlightRuleFilteredList'),
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
        itemCount: visible.length,
        itemBuilder: (BuildContext context, int index) =>
            _buildRuleRow(context, visible[index], index, false),
      );
    }
    return ReorderableListView.builder(
      key: const Key('highlightRuleReorderList'),
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 24),
      itemCount: _rules.length,
      onReorderItem: (int oldIndex, int newIndex) =>
          unawaited(_onReorder(oldIndex, newIndex)),
      itemBuilder: (BuildContext context, int index) =>
          _buildRuleRow(context, _rules[index], index, true),
    );
  }

  Widget _buildRuleRow(
    BuildContext context,
    _HighlightRule rule,
    int index,
    bool draggable,
  ) {
    final ThemeData theme = Theme.of(context);
    final bool selected = _selected.contains(rule.id);
    return Card(
      key: Key('highlightRuleRow-${rule.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          children: <Widget>[
            Checkbox(
              key: Key('highlightRuleCheck-${rule.id}'),
              value: selected,
              onChanged: _busy
                  ? null
                  : (bool? value) => _toggleRuleSelected(rule.id, value ?? false),
            ),
            Expanded(
              child: InkWell(
                key: Key('highlightRuleEdit-${rule.id}'),
                onTap: _busy ? null : () => unawaited(_openRuleEditor(rule)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        rule.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        rule.pattern,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Switch(
              key: Key('highlightRuleEnable-${rule.id}'),
              value: rule.enabled,
              onChanged: _busy
                  ? null
                  : (bool value) => unawaited(_toggleRule(rule, value)),
            ),
            if (draggable)
              ReorderableDragStartListener(
                index: index,
                enabled: !_busy,
                child: Padding(
                  padding: const EdgeInsets.only(left: 2, right: 8),
                  child: Icon(
                    Icons.drag_handle,
                    color: theme.colorScheme.outline,
                  ),
                ),
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
