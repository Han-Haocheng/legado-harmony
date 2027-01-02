// replace_rules_page.dart —— 替换规则列表页（#527 迁移批；消费 replaceRule.list / delete / setEnabled，registry 99）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/main/routes/ReplaceRulesRouteScreen.ets（装载/开关/删除/保存回调）
//   entry/src/main/ets/view/ReplaceRuleView.ets（顶栏 + 规则列表 + 半模态编辑表单）
//   entry/src/main/ets/ui/replace/edit/ReplaceEditScreen.ets（完整编辑屏，Flutter 拆为 /replace/edit 页）
//   entry/src/main/ets/data/entities/ReplaceRule.ets（实体 13 字段）
// 契约：entry/src/main/ets/bridge/methods/RuleMethods.ets:1047-1051
//   replaceRule.list(limit?,cursor?) → {items,total,nextCursor}（BusPage.ets：limit 默认 50、cursor 原样回传）
//   replaceRule.setEnabled(id,enabled) → ReplaceRule；replaceRule.delete(ruleId) → {removed}
// 路由：MainNavKey.ets:117 ROUTE_REPLACE_RULES='replace/rules' → main.dart 命名路由 /replace/rules；
//   新增/点行 → /replace/edit（arguments=ruleId，0=新增；MainNavKey.ets:119 ROUTE_REPLACE_EDIT='replace/edit'）。
//
// 功能点映射（ArkTS ReplaceRuleView / ReplaceRulesRouteScreen → Flutter）：
//   1. 顶栏：返回 / 标题「替换净化」/ 新增 → AppBar leading + title + actions「新增」；
//   2. 列表行：名称（name 空→pattern→'未命名规则'）、模式徽标（正则/字面量）、匹配内容 pattern、
//      分组（实体字段 group，非空展示；ArkTS 行未显示，Flutter 补显示但不造字段）；开关启用
//      （replaceRule.setEnabled）；删除（确认框同 ArkTS 文案「确定删除「X」吗？」）；点行进
//      /replace/edit 编辑，长按行也可删除；
//   3. 空态：EmptyState「还没有替换规则，点右上角新增」（带「新增规则」动作）；加载 LoadingView；
//      失败 ErrorView（BusException.arktsCode 原样透传）；
//   4. 排序语义：服务端 list 顺序（ReplaceRuleDaoImpl.ets#getAll：sort_order ASC,id ASC），
//      Flutter 不改排；行内读数显示 order，供点检对账；
//   5. 分页：limit=50 + nextCursor 原样回传「加载更多」，页脚显示已加载/总数，末页显示已加载全部；
//   6. 写后回读/刷新：setEnabled 用返回的 ReplaceRule 行回写该行（回读 isEnabled）；delete 后重拉
//      列表首页（_resetAndLoad）；编辑页保存/删除 pop(true) 后重拉列表首页；
//   7. 读数行 replaceRulesReadout（phase / 已加载/总数 / nextCursor / 排序口径 / 最近一次操作）。
//
// 取舍（不迁移 / 不伪造）：
//   - 导入/导出：ArkTS 两屏均无该入口、replaceRule.* 契约无导入导出方法 → 不造按钮
//     （上游 ReplaceRuleScreen 有 import/export，但本端契约未承接，按任务书「不发明契约外字段」不迁移）；
//   - 搜索 / 分组批量管理 / 拖拽排序 / 多选删除：ArkTS 屏无此交互、契约只有 list/get/save/delete/setEnabled → 不造；
//   - 排序：契约无 move/toTop 方法 → 只展示服务端顺序，不提供改序；
//   - 列表页编辑原为半模态（ReplaceRuleView bindSheet，仅 name/pattern/replacement/isRegex 4 字段）；
//     Flutter 统一走 /replace/edit 编辑页（含 group/scope/scopeTitle/scopeContent/timeoutMillisecond
//     全字段），不保留第二套半模态表单；
//   - 分页 reset：delete/编辑返回后从第 1 页重拉（与 ArkTS 每次写完重拉全量的语义一致）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../models/replace_rule.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kReplaceRulePageLimit = 50;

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

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

class ReplaceRulesPage extends StatefulWidget {
  const ReplaceRulesPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('replaceRulesReadout');
  static const Key keyAdd = Key('replaceRulesAdd');
  static const Key keyBack = Key('replaceRulesBack');
  static const Key keyList = Key('replaceRulesList');
  static const Key keyFooter = Key('replaceRulesFooter');
  static const Key keyMore = Key('replaceRulesMore');
  static const Key keyMoreRetry = Key('replaceRulesMoreRetry');

  @override
  State<ReplaceRulesPage> createState() => _ReplaceRulesPageState();
}

class _ReplaceRulesPageState extends State<ReplaceRulesPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<ReplaceRule> _rules = <ReplaceRule>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  BusException? _listError;
  String _listErrorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  final Set<int> _toggling = <int>{};
  final Set<int> _deleting = <int>{};
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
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
      _rules = <ReplaceRule>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _loadingMore = false;
      _listError = null;
      _listErrorText = '';
      _moreErrorText = '';
    });
    await _loadList();
  }

  Future<void> _loadList({bool append = false}) async {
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
      final Map<String, Object?> page = await BusHub.instance.client
          .replaceRuleList(limit: _kReplaceRulePageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<ReplaceRule> parsed = rows.map(ReplaceRule.fromMap).toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (append) {
          _rules = <ReplaceRule>[..._rules, ...parsed];
        } else {
          _rules = parsed;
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
          _listErrorText = '替换规则加载失败：${error.message}';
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
          _listError = null;
          _listErrorText = '替换规则加载失败：$error';
        }
      });
    }
  }

  Future<void> _toggleEnabled(ReplaceRule rule, bool enabled) async {
    if (_toggling.contains(rule.id) || _deleting.contains(rule.id)) {
      return;
    }
    setState(() {
      _toggling.add(rule.id);
    });
    try {
      final Object? raw = await BusHub.instance.client.replaceRuleSetEnabled(
        id: rule.id,
        enabled: enabled,
      );
      final ReplaceRule updated = ReplaceRule.fromMap(BusClient.asMap(raw));
      if (!mounted) {
        return;
      }
      setState(() {
        _toggling.remove(rule.id);
        final int index = _rules.indexWhere(
          (ReplaceRule r) => r.id == updated.id,
        );
        if (index >= 0) {
          final List<ReplaceRule> next = List<ReplaceRule>.of(_rules);
          next[index] = updated;
          _rules = next;
        }
        _lastAction =
            'setEnabled(id=${rule.id}, enabled=$enabled) ok → 回读 isEnabled=${updated.isEnabled}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _toggling.remove(rule.id);
        _lastAction =
            'setEnabled(id=${rule.id}, enabled=$enabled) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('启用状态更新失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _toggling.remove(rule.id);
        _lastAction = 'setEnabled(id=${rule.id}, enabled=$enabled) 失败 $error';
      });
      _showMessage('启用状态更新失败：$error');
    }
  }

  Future<void> _deleteRule(ReplaceRule rule) async {
    if (_deleting.contains(rule.id)) {
      return;
    }
    setState(() {
      _deleting.add(rule.id);
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .replaceRuleDelete(ruleId: rule.id);
      final int removed = _asInt(result['removed']);
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting.remove(rule.id);
        _lastAction = 'delete(ruleId=${rule.id}) ok → removed=$removed';
      });
      _showMessage(removed > 0 ? '已删除' : '规则不存在，已刷新列表');
      await _resetAndLoad();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting.remove(rule.id);
        _lastAction =
            'delete(ruleId=${rule.id}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting.remove(rule.id);
        _lastAction = 'delete(ruleId=${rule.id}) 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  Future<void> _confirmDelete(ReplaceRule rule) async {
    if (_deleting.contains(rule.id)) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: Key('replaceRuleDeleteDialog-${rule.id}'),
          title: const Text('删除替换规则'),
          content: Text('确定删除「${rule.displayName}」吗？'),
          actions: <Widget>[
            TextButton(
              key: Key('replaceRuleDeleteCancel-${rule.id}'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: Key('replaceRuleDeleteConfirm-${rule.id}'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed == true && mounted) {
      await _deleteRule(rule);
    }
  }

  Future<void> _openEdit(int ruleId) async {
    // 不能用 pushNamed<bool>：MaterialApp routes 表生成的 MaterialPageRoute<dynamic>
    // 在 Navigator._routeNamed<T> 按 Route<T?> 做 cast，T=bool 时必抛 TypeError；
    // 编辑页仅在保存/删除成功后 pop(true)（删除确认框的 pop(false) 只作用于对话框路由）；
    // 返回键返回 null，由 changed == true 兜住；这里按顶层 Object? 接住再与 true 比较。
    final Object? changed = await Navigator.of(
      context,
    ).pushNamed<Object?>('/replace/edit', arguments: ruleId);
    if (!mounted) {
      return;
    }
    if (changed == true) {
      setState(() {
        _lastAction = '编辑页返回 changed=true → 重拉列表';
      });
      await _resetAndLoad();
    }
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
    return 'replaceRule.list · phase=$_phase'
        ' · 已加载 ${_rules.length}/$_total 条'
        ' · nextCursor=${_nextCursor ?? 'null'}'
        ' · 排序=服务端 sort_order ASC,id ASC'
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
                key: ReplaceRulesPage.keyReadout,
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
    if (_listError != null || _listErrorText.isNotEmpty) {
      return ErrorView(
        message: _listErrorText,
        error: _listError,
        onRetry: () => unawaited(_resetAndLoad()),
      );
    }
    if (_loading && _rules.isEmpty) {
      return const LoadingView(label: '正在读取替换规则…');
    }
    if (_rules.isEmpty) {
      return EmptyState(
        icon: Icons.find_replace,
        message: '还没有替换规则，点右上角新增',
        actionLabel: '新增规则',
        onAction: () => unawaited(_openEdit(0)),
      );
    }
    return RefreshIndicator(
      onRefresh: _resetAndLoad,
      child: ListView(
        key: ReplaceRulesPage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          for (final ReplaceRule rule in _rules) _buildRuleCard(context, rule),
          _buildFooter(context),
        ],
      ),
    );
  }

  Widget _buildRuleCard(BuildContext context, ReplaceRule rule) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy =
        _toggling.contains(rule.id) || _deleting.contains(rule.id);
    return Card(
      key: Key('replaceRuleRow-${rule.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => unawaited(_openEdit(rule.id)),
        onLongPress: busy ? null : () => unawaited(_confirmDelete(rule)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            rule.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: rule.isEnabled
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _ModeBadge(rule: rule),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rule.pattern,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '分组：${rule.groupText} · 排序 order=${rule.order}'
                      ' · 超时 ${rule.timeoutMillisecond}ms',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                key: Key('replaceRuleToggle-${rule.id}'),
                value: rule.isEnabled,
                onChanged: busy
                    ? null
                    : (bool value) => unawaited(_toggleEnabled(rule, value)),
              ),
              IconButton(
                key: Key('replaceRuleDelete-${rule.id}'),
                tooltip: '删除规则',
                icon: const Icon(Icons.delete_outline),
                onPressed: busy ? null : () => unawaited(_confirmDelete(rule)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      key: ReplaceRulesPage.keyFooter,
      children: <Widget>[
        if (_moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: ReplaceRulesPage.keyMoreRetry,
            onPressed: _loadingMore
                ? null
                : () => unawaited(_loadList(append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (_nextCursor != null) ...<Widget>[
          OutlinedButton(
            key: ReplaceRulesPage.keyMore,
            onPressed: _loadingMore
                ? null
                : () => unawaited(_loadList(append: true)),
            child: _loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 ${_rules.length} / 共 $_total 条）'),
          ),
        ] else if (_rules.isNotEmpty)
          Text(
            '已加载全部 ${_rules.length} 条',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: ReplaceRulesPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('替换净化'),
        actions: <Widget>[
          TextButton(
            key: ReplaceRulesPage.keyAdd,
            onPressed: _phase == 'ready' ? () => unawaited(_openEdit(0)) : null,
            child: const Text('新增'),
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

class _ModeBadge extends StatelessWidget {
  const _ModeBadge({required this.rule});

  final ReplaceRule rule;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool regex = rule.isRegex;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: regex ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        rule.modeText,
        style: theme.textTheme.labelSmall?.copyWith(
          color: regex ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
