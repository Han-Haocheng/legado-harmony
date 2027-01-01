// cast_regex_rules_page.dart —— 朗读 cast 正则角色规则屏（#527 迁移批；消费 cast.regex.list/save/delete，registry 116）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/cast/RegexCastRuleScreen.ets（列表/启用停用/删除/分组只读/横幅）
//   entry/src/main/ets/data/entities/RegexCastRule.ets（15 字段）+ RegexCastGroup.ets（7 字段）
// 契约：entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（批 3b #625）
//   cast.regex.list(limit?,cursor?) → {items:[RegexCastRule],total,nextCursor,groups:[RegexCastGroup]}
//   cast.regex.save(rule:object) → RegexCastRule（id==0 新增、否则 update；store 侧 voiceEffect trim+截断 24）
//   cast.regex.delete(id:int) → {removed}
// 路由：MainNavKey.ets:70 ROUTE_CAST_REGEX='book/readaloud/cast/regex' → main.dart 命名路由 /book/readaloud/cast/regex。
//
// 功能点映射（ArkTS RegexCastRuleScreen → Flutter）：
//   1. 顶栏返回/标题「正则角色规则」→ AppBar leading + title；新增入口 → actions「新增」（契约有 save 写面）；
//   2. 能力边界横幅（规则可管、朗读切分未移植）→ 页首提示卡，保留原文口径；
//   3. 列表（规则 N / 分组 M）+ 规则行（名称/正则/分组/池类型/启用态）→ 卡片列表 + 徽标；
//      分组只读：分组名由 list 回包 `groups` 反查，空/未知回退「未分组」/groupId（同 ArkTS groupNameOf）；
//   4. 启用/停用开关 → cast.regex.save({id, enabled}) 写后回读返回行并替换该行（服务端以既有行为底合并）；
//   5. 删除（含确认框）→ cast.regex.delete(id) 回包 {removed} 读数 + 重拉列表首页；
//   6. 新增/编辑规则 → 编辑对话框覆盖 save 可写全字段（name/pattern/useRegex/poolKind/poolId/itemId/
//      voiceEffect/groupId/enabled/order/scope/excludeScope）；voiceEffect 按服务端同语义 trim + 截断 24；
//      id==0 新增；保存后以返回行 json 回读并重拉列表首页；
//   7. 分页：limit=50 + nextCursor 原样回传「加载更多」，页脚已加载/总数/重试；
//   8. 空/加载/失败 → P6 EmptyState / LoadingView / ErrorView（arktsCode 透传 + retry）；
//   9. 读数行 castRegexRulesReadout：phase / 已加载-总数 / 分组数 / nextCursor / 最近一次写操作。
//
// 取舍（不迁移 / 不伪造）：
//   - 拖拽排序、分组增删改、规则导入导出：契约无对应方法（仅 list/save/delete），不造按钮；
//   - ArkTS 屏原只做列表/开关/删除（未做新增编辑）；本批契约已落 cast.regex.save（id==0 新增/否则 update），
//     Flutter 按契约补齐新增/编辑全字段表单，字段集不超出 RegexCastRule 15 字段；
//   - voiceEffect 校验：按服务端 RegexCastRuleStore.save 同语义 trim 后截断 24 字符（不另立长度拒绝规则）；
//   - 分组只读展示（契约无分组写方法）；规则名/正则为空时不设服务端未有的拦截，仅按实体回退显示。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../models/cast_regex_rule.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kCastRegexPageLimit = 50;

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

class CastRegexRulesPage extends StatefulWidget {
  const CastRegexRulesPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('castRegexRulesReadout');
  static const Key keyAdd = Key('castRegexRulesAdd');
  static const Key keyBack = Key('castRegexRulesBack');
  static const Key keyBanner = Key('castRegexRulesBanner');
  static const Key keyList = Key('castRegexRulesList');
  static const Key keyFooter = Key('castRegexRulesFooter');
  static const Key keyMore = Key('castRegexRulesMore');
  static const Key keyMoreRetry = Key('castRegexRulesMoreRetry');

  @override
  State<CastRegexRulesPage> createState() => _CastRegexRulesPageState();
}

class _CastRegexRulesPageState extends State<CastRegexRulesPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<RegexCastRule> _rules = <RegexCastRule>[];
  List<RegexCastGroup> _groups = <RegexCastGroup>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  BusException? _listError;
  String _listErrorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  final Set<int> _busy = <int>{};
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
      _moreErrorText = '';
    });
    await _boot();
  }

  Future<void> _resetAndLoad() async {
    _epoch += 1;
    setState(() {
      _rules = <RegexCastRule>[];
      _groups = <RegexCastGroup>[];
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
          .castRegexList(limit: _kCastRegexPageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<RegexCastRule> parsed = rows
          .map(RegexCastRule.fromMap)
          .toList();
      final List<RegexCastGroup> groups =
          (page['groups'] is List)
          ? BusClient.asMapList(page['groups'])
              .map(RegexCastGroup.fromMap)
              .toList()
          : const <RegexCastGroup>[];
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (append) {
          _rules = <RegexCastRule>[..._rules, ...parsed];
        } else {
          _rules = parsed;
        }
        _groups = groups;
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
          _listErrorText = '正则角色规则加载失败：${error.message}';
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
          _listErrorText = '正则角色规则加载失败：$error';
        }
      });
    }
  }

  String _groupNameOf(String groupId) {
    if (groupId.isEmpty) {
      return '未分组';
    }
    for (final RegexCastGroup group in _groups) {
      if (group.id == groupId) {
        return group.name;
      }
    }
    return groupId;
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleEnabled(RegexCastRule rule, bool enabled) async {
    if (_busy.contains(rule.id)) {
      return;
    }
    setState(() {
      _busy.add(rule.id);
    });
    try {
      final Object? raw = await BusHub.instance.client.castRegexSave(
        rule: <String, Object?>{'id': rule.id, 'enabled': enabled},
      );
      final RegexCastRule updated = RegexCastRule.fromMap(
        BusClient.asMap(raw),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        final int index = _rules.indexWhere(
          (RegexCastRule r) => r.id == updated.id,
        );
        if (index >= 0) {
          final List<RegexCastRule> next = List<RegexCastRule>.of(_rules);
          next[index] = updated;
          _rules = next;
        }
        _lastAction =
            'save(id=${rule.id}, enabled=$enabled) ok → 回读 enabled=${updated.enabled}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction =
            'save(id=${rule.id}, enabled=$enabled) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('启用状态更新失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction = 'save(id=${rule.id}, enabled=$enabled) 失败 $error';
      });
      _showMessage('启用状态更新失败：$error');
    }
  }

  Future<void> _deleteRule(RegexCastRule rule) async {
    if (_busy.contains(rule.id)) {
      return;
    }
    setState(() {
      _busy.add(rule.id);
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .castRegexDelete(id: rule.id);
      final int removed = _asInt(result['removed']);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction = 'delete(id=${rule.id}) ok → removed=$removed';
      });
      _showMessage(removed > 0 ? '已删除' : '规则不存在，已刷新列表');
      await _resetAndLoad();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction =
            'delete(id=${rule.id}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction = 'delete(id=${rule.id}) 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  Future<void> _confirmDelete(RegexCastRule rule) async {
    if (_busy.contains(rule.id)) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: Key('castRegexRuleDeleteDialog-${rule.id}'),
          title: const Text('删除正则角色规则'),
          content: Text('确定删除「${rule.displayName}」吗？'),
          actions: <Widget>[
            TextButton(
              key: Key('castRegexRuleDeleteCancel-${rule.id}'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: Key('castRegexRuleDeleteConfirm-${rule.id}'),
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

  Future<void> _openEditor(RegexCastRule? initial) async {
    final RegexCastRule? saved = await showDialog<RegexCastRule>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _CastRegexRuleEditDialog(initial: initial, groups: _groups),
    );
    if (!mounted) {
      return;
    }
    if (saved != null) {
      setState(() {
        _lastAction =
            'save(id=${saved.id}) ok → 回读 name=${saved.name} voiceEffect=${saved.voiceEffect} enabled=${saved.enabled}';
      });
      _showMessage('已保存');
      await _resetAndLoad();
    }
  }

  String _readout() {
    final int enabledCount = _rules.where((RegexCastRule r) => r.enabled).length;
    return 'cast.regex.list · phase=$_phase'
        ' · 已加载 ${_rules.length}/$_total 条（启用 $enabledCount）'
        ' · 分组 ${_groups.length} 个'
        ' · nextCursor=${_nextCursor ?? 'null'}'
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
        label: 'boot gate: $_phase${_detail.isEmpty ? '' : ' · $_detail'}'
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
                key: CastRegexRulesPage.keyReadout,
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
    return RefreshIndicator(
      onRefresh: _resetAndLoad,
      child: ListView(
        key: CastRegexRulesPage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          _buildBanner(context),
          const SizedBox(height: 8),
          _buildHeader(context),
          if (_loading && _rules.isEmpty)
            const SizedBox(
              height: 180,
              child: LoadingView(label: '正在读取正则角色规则…'),
            )
          else if (_rules.isEmpty)
            SizedBox(
              height: 220,
              child: EmptyState(
                icon: Icons.rule,
                message: '还没有正则角色规则。',
                actionLabel: '新增规则',
                onAction: () => unawaited(_openEditor(null)),
              ),
            )
          else
            for (final RegexCastRule rule in _rules)
              _buildRuleCard(context, rule),
          _buildFooter(context),
        ],
      ),
    );
  }

  Widget _buildBanner(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      key: CastRegexRulesPage.keyBanner,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '正则角色：规则可管理，朗读侧切分未移植',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '规则的启用状态与增删改会写入数据库；当前朗读还没有正则角色切分（上游 RegexCastSplitter 未移植），暂不影响朗读。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '新增/编辑覆盖 RegexCastRule 15 字段；voiceEffect 保存时按服务端语义 trim 并截断到 24 字符。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '规则（${_rules.length}）· 分组（${_groups.length}）',
              style: theme.textTheme.titleSmall,
            ),
          ),
          if (_loading)
            Text(
              '加载中…',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRuleCard(BuildContext context, RegexCastRule rule) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _busy.contains(rule.id);
    final String poolSuffix = rule.poolKind.isNotEmpty
        ? ' · 池类型：${rule.poolKind}'
        : '';
    final String voiceText = rule.voiceEffect.isEmpty
        ? '（空）'
        : rule.voiceEffect;
    return Card(
      key: Key('castRegexRuleRow-${rule.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => unawaited(_openEditor(rule)),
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
                              color: rule.enabled
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _RegexModeBadge(useRegex: rule.useRegex),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      rule.pattern.isEmpty ? '（空正则）' : rule.pattern,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '分组：${_groupNameOf(rule.groupId)}$poolSuffix',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'voiceEffect=$voiceText · order=${rule.order} · id=${rule.id}',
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
                key: Key('castRegexRuleToggle-${rule.id}'),
                value: rule.enabled,
                onChanged: busy
                    ? null
                    : (bool value) => unawaited(_toggleEnabled(rule, value)),
              ),
              IconButton(
                key: Key('castRegexRuleDelete-${rule.id}'),
                tooltip: '删除规则',
                icon: const Icon(Icons.delete_outline),
                onPressed: busy
                    ? null
                    : () => unawaited(_confirmDelete(rule)),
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
      key: CastRegexRulesPage.keyFooter,
      children: <Widget>[
        if (_moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: CastRegexRulesPage.keyMoreRetry,
            onPressed: _loadingMore
                ? null
                : () => unawaited(_loadList(append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (_nextCursor != null) ...<Widget>[
          OutlinedButton(
            key: CastRegexRulesPage.keyMore,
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
          key: CastRegexRulesPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('正则角色规则'),
        actions: <Widget>[
          TextButton(
            key: CastRegexRulesPage.keyAdd,
            onPressed: _phase == 'ready'
                ? () => unawaited(_openEditor(null))
                : null,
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

class _RegexModeBadge extends StatelessWidget {
  const _RegexModeBadge({required this.useRegex});

  final bool useRegex;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: useRegex ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        useRegex ? '正则' : '字面量',
        style: theme.textTheme.labelSmall?.copyWith(
          color: useRegex ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _CastRegexRuleEditDialog extends StatefulWidget {
  const _CastRegexRuleEditDialog({this.initial, required this.groups});

  final RegexCastRule? initial;
  final List<RegexCastGroup> groups;

  @override
  State<_CastRegexRuleEditDialog> createState() =>
      _CastRegexRuleEditDialogState();
}

class _CastRegexRuleEditDialogState
    extends State<_CastRegexRuleEditDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _patternController = TextEditingController(
    text: widget.initial?.pattern ?? '',
  );
  late final TextEditingController _poolKindController =
      TextEditingController(text: widget.initial?.poolKind ?? 'role');
  late final TextEditingController _poolIdController = TextEditingController(
    text: widget.initial?.poolId ?? '',
  );
  late final TextEditingController _itemIdController = TextEditingController(
    text: widget.initial?.itemId ?? '',
  );
  late final TextEditingController _voiceEffectController =
      TextEditingController(text: widget.initial?.voiceEffect ?? '');
  late final TextEditingController _orderController = TextEditingController(
    text: (widget.initial?.order ?? 0).toString(),
  );
  late final TextEditingController _scopeController = TextEditingController(
    text: widget.initial?.scope ?? '',
  );
  late final TextEditingController _excludeScopeController =
      TextEditingController(text: widget.initial?.excludeScope ?? '');

  late String _groupId = widget.initial?.groupId ?? '';
  late bool _useRegex = widget.initial?.useRegex ?? true;
  late bool _enabled = widget.initial?.enabled ?? true;
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _nameController.dispose();
    _patternController.dispose();
    _poolKindController.dispose();
    _poolIdController.dispose();
    _itemIdController.dispose();
    _voiceEffectController.dispose();
    _orderController.dispose();
    _scopeController.dispose();
    _excludeScopeController.dispose();
    super.dispose();
  }

  bool get _isNew => widget.initial == null;

  List<DropdownMenuItem<String>> _groupItems() {
    final List<DropdownMenuItem<String>> items = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(value: '', child: Text('未分组')),
    ];
    final Set<String> seen = <String>{''};
    for (final RegexCastGroup group in widget.groups) {
      if (seen.add(group.id)) {
        items.add(
          DropdownMenuItem<String>(
            value: group.id,
            child: Text(
              group.name.isEmpty ? group.id : '${group.name}（${group.id}）',
            ),
          ),
        );
      }
    }
    if (seen.add(_groupId)) {
      items.add(
        DropdownMenuItem<String>(
          value: _groupId,
          child: Text('未知分组：$_groupId'),
        ),
      );
    }
    return items;
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final int? order = int.tryParse(_orderController.text.trim());
    if (order == null) {
      setState(() {
        _error = '排序 order 需为整数';
      });
      return;
    }
    final String rawVoiceEffect = _voiceEffectController.text;
    String voiceEffect = rawVoiceEffect.trim();
    if (voiceEffect.length > 24) {
      voiceEffect = voiceEffect.substring(0, 24);
    }
    final String scopeText = _scopeController.text.trim();
    final String excludeScopeText = _excludeScopeController.text.trim();
    final Map<String, Object?> patch = <String, Object?>{
      'id': widget.initial?.id ?? 0,
      'name': _nameController.text,
      'pattern': _patternController.text,
      'useRegex': _useRegex,
      'poolKind': _poolKindController.text,
      'poolId': _poolIdController.text,
      'itemId': _itemIdController.text,
      'voiceEffect': voiceEffect,
      'groupId': _groupId,
      'enabled': _enabled,
      'order': order,
      'scope': scopeText.isEmpty ? null : scopeText,
      'excludeScope': excludeScopeText.isEmpty ? null : excludeScopeText,
    };
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final Object? raw = await BusHub.instance.client.castRegexSave(
        rule: patch,
      );
      final RegexCastRule saved = RegexCastRule.fromMap(BusClient.asMap(raw));
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(saved);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = '${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _error = '保存失败：$error';
      });
    }
  }

  Widget _labeledField({
    required Key key,
    required TextEditingController controller,
    required String label,
    String hint = '',
    String helper = '',
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: key,
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint.isEmpty ? null : hint,
          helperText: helper.isEmpty ? null : helper,
          helperMaxLines: 2,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _switchField({
    required Key key,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SwitchListTile(
        key: key,
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return AlertDialog(
      key: const Key('castRegexRuleEditDialog'),
      title: Text(_isNew ? '新增正则角色规则' : '编辑正则角色规则'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _labeledField(
                key: const Key('castRegexRuleEditName'),
                controller: _nameController,
                label: '名称',
                hint: '留空时列表显示「规则 #id」',
              ),
              _labeledField(
                key: const Key('castRegexRuleEditPattern'),
                controller: _patternController,
                label: '正则 / 匹配内容',
                hint: '按正文匹配角色或音色池的规则',
                maxLines: 3,
              ),
              _switchField(
                key: const Key('castRegexRuleEditUseRegex'),
                label: '按正则解析（useRegex）',
                value: _useRegex,
                onChanged: _saving
                    ? null
                    : (bool value) {
                        setState(() {
                          _useRegex = value;
                        });
                      },
              ),
              _labeledField(
                key: const Key('castRegexRuleEditPoolKind'),
                controller: _poolKindController,
                label: '池类型 poolKind',
                hint: '默认 role',
              ),
              _labeledField(
                key: const Key('castRegexRuleEditPoolId'),
                controller: _poolIdController,
                label: '池 ID poolId',
              ),
              _labeledField(
                key: const Key('castRegexRuleEditItemId'),
                controller: _itemIdController,
                label: '项 ID itemId',
              ),
              _labeledField(
                key: const Key('castRegexRuleEditVoiceEffect'),
                controller: _voiceEffectController,
                label: '变声器预设名 voiceEffect',
                hint: '对应变声器预设名',
                helper: '保存时 trim 并截断到 24 字符（与服务端同语义）',
              ),
              DropdownButtonFormField<String>(
                key: const Key('castRegexRuleEditGroup'),
                initialValue: _groupId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: '分组 groupId',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: _groupItems(),
                onChanged: _saving
                    ? null
                    : (String? value) {
                        setState(() {
                          _groupId = value ?? '';
                        });
                      },
              ),
              const SizedBox(height: 10),
              _switchField(
                key: const Key('castRegexRuleEditEnabled'),
                label: '启用（enabled）',
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (bool value) {
                        setState(() {
                          _enabled = value;
                        });
                      },
              ),
              _labeledField(
                key: const Key('castRegexRuleEditOrder'),
                controller: _orderController,
                label: '排序 order',
                hint: '整数，列表按 order ASC, id ASC',
              ),
              _labeledField(
                key: const Key('castRegexRuleEditScope'),
                controller: _scopeController,
                label: '生效范围 scope（可选）',
                hint: '留空保存为 null',
              ),
              _labeledField(
                key: const Key('castRegexRuleEditExcludeScope'),
                controller: _excludeScopeController,
                label: '排除范围 excludeScope（可选）',
                hint: '留空保存为 null',
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    _error,
                    key: const Key('castRegexRuleEditError'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('castRegexRuleEditCancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('castRegexRuleEditSave'),
          onPressed: _saving ? null : () => unawaited(_save()),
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
