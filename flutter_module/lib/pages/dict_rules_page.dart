// dict_rules_page.dart —— 词典规则屏（#527 迁移批；消费 dictRule.list / dictRule.save / dictRule.delete，registry 99）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/dict/rule/DictRuleScreen.ets（列表 / 搜索 / 启用开关 / 删除 / 新建 / 行内编辑 /
//   校验 / 改名 / 仅写改动字段；同目录无 ViewModel）
//   + 上游 ui/dict/rule/DictRuleViewModel.kt（SaveRule 分派 insert / replacePrimaryKey / update）
//   + 上游 data/entities/DictRule.kt（5 字段与默认值：enabled=true、sortNumber=0）
//   + 上游 data/repository/DictRuleRepository.kt#moveOrder（sortNumber = index + 1）
// 契约：entry/src/main/ets/bridge/methods/RuleMethods.ets（dictRule.list / save / delete）：
//   - list(keyword?, limit?, cursor?) → {items:[DictRule],total,nextCursor}；统一分页信封
//     （BusPage.ets：limit 默认 50、cursor 为不透明串原样回传）；keyword=null → getAll，
//     非 null → flowSearch(keyword)（DAO：name LIKE '%'||key||'%'，order by sortNumber）；
//   - save(rule:object, originalName:string?) → DictRule；主键 name；服务端按 originalName（缺省回落
//     patch.name）回库取基底合并 patch，name 空校验后分派 replacePrimaryKey / update / insert；
//   - delete(name:string) → {removed}（契约批 3a 落上游实体主键 name:string，非 doc 的 id:number）。
//   Dart typed client 见 bus_typed.g.dart 的 dictRuleList / dictRuleSave / dictRuleDelete。
// 路由：MainNavKey.ets:125 ROUTE_DICT_RULE='dict/rule' → main.dart 命名路由 /dict/rule。
//
// 功能点映射（ArkTS DictRuleScreen.ets → Flutter）：
//   1. 列表：dictRule.list 分页加载（limit=50，nextCursor 原样回传「加载更多」）；行展示 name /
//      urlRule / showRule / sortNumber / 启用状态（契约 5 字段，不额外读字段）；
//   2. 搜索：ArkTS Search 实时 reload（keyword.trim() 空→getAll，非空→flowSearch）→ Flutter
//      搜索框 250ms 防抖后带 keyword 重拉第一页；清空即回全量；
//   3. 启用开关：Switch → dictRule.save({name, enabled}) → 回包回读 enabled 后重拉列表；
//   4. 删除：二次确认对话框（上游 AppAlertDialog sure_del 语义）→ dictRule.delete(name) → 回包
//      removed=1/0 分别提示「已删除」/「未找到…」→ 重拉列表；
//   5. 新建：右上「新建」→ 半模态表单（名称 / URL 规则 / 显示规则）→ 名称去空格非空校验 →
//      dictRule.save({name,urlRule,showRule,enabled:true,sortNumber:0})（对齐实体默认值）→ 重拉；
//   6. 编辑：点行 → 同一表单回填；名称去空格为空提示「名称不能为空」（不关表单）；保存只带
//      name + 本次改动过的 urlRule/showRule + originalName=原 name；改名由服务端 replacePrimaryKey
//      落主键（契约的 originalName 参数，非客户端二次写）；未出现在表单的 enabled/sortNumber 由
//      服务端按 originalName 回库取基底保留；
//   7. 排序：ArkTS 头部声明「拖拽不可用，改为上移/下移」但屏内未接线；Flutter 用行菜单「上移 / 下移」
//      补齐等价动作：仅未搜索且已加载全部（nextCursor=null）时可点，交换后按上游 moveOrder 写回
//      sortNumber=index+1（逐条 dictRule.save：{name, sortNumber}, originalName=name）→ 重拉；
//   8. 读数行 dictRulesReadout：phase / 已加载/总数 / nextCursor / keyword / 排序口径 / 最近一次操作；
//   9. 空/加载/失败：EmptyState / LoadingView / ErrorView（BusException.arktsCode 原样透传 + retry）；
//  10. 在线导入：ArkTS 真源明示不可用（assets/dictRules.json 未随包）→ 不造按钮，仅在空态说明。
//
// 取舍（不迁移 / 有意不跟 ArkTS 实现细节）：
//   - 在线导入、上传/导出、多选批量启用/删除、剪贴板复制：ArkTS 屏均未承接（契约亦无 import/export
//     方法）→ 不造；
//   - ArkTS remove() 直接删（与头部「二次确认」注释不一致）；Flutter 按上游 showDeleteRuleDialog 补
//     二次确认，属功能点补齐，不新增契约；
//   - ArkTS 保存成功统一 toast「已新增」（编辑也提示已新增，文案缺陷）→ Flutter 新建「已新增」/
//     编辑「已保存」；
//   - ArkTS openEditor 按 name 回库取当前行（getByNames）；契约无 dictRule.get → 编辑基底取最近一次
//     list 回包行，保存时由服务端按 originalName 回库取基底合并，未改字段不回写；
//   - ArkTS 搜索占位写「搜索名称或 URL 规则」，但 flowSearch 实际只按 name LIKE（DAO 真源）→
//     Flutter 占位写「搜索词典规则名称」，按契约语义走服务端搜索，不做本地 URL 过滤。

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
const int _kDictRulePageLimit = 50;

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

/// dictRule.list 的一行（契约 5 字段，不额外读字段）。
class _DictRuleRow {
  const _DictRuleRow({
    required this.name,
    required this.urlRule,
    required this.showRule,
    required this.enabled,
    required this.sortNumber,
  });

  factory _DictRuleRow.fromMap(Map<String, Object?> map) {
    return _DictRuleRow(
      name: _asString(map['name']),
      urlRule: _asString(map['urlRule']),
      showRule: _asString(map['showRule']),
      enabled: map['enabled'] == null ? true : _asBool(map['enabled']),
      sortNumber: _asInt(map['sortNumber']),
    );
  }

  final String name;
  final String urlRule;
  final String showRule;
  final bool enabled;
  final int sortNumber;

  String get displayName => name.isEmpty ? '（未命名）' : name;
}

/// 编辑表单提交值（仅 name / urlRule / showRule 三个可改字段，同 ArkTS 编辑面板）。
class _DictRuleDraft {
  const _DictRuleDraft({
    required this.name,
    required this.urlRule,
    required this.showRule,
  });

  final String name;
  final String urlRule;
  final String showRule;
}

/// 词典规则编辑半模态（对应 ArkTS bindSheet editorSheet：名称 / URL 规则 / 显示规则）。
class _DictRuleEditorSheet extends StatefulWidget {
  const _DictRuleEditorSheet({required this.existing, required this.onSubmit});

  /// null = 新建；非 null = 编辑该行（originalName = existing.name）。
  final _DictRuleRow? existing;

  /// 返回 null 表示成功；非 null 为错误文案（由页面拼好 arktsCode）。
  final Future<String?> Function(_DictRuleDraft draft) onSubmit;

  @override
  State<_DictRuleEditorSheet> createState() => _DictRuleEditorSheetState();
}

class _DictRuleEditorSheetState extends State<_DictRuleEditorSheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _urlController = TextEditingController(
    text: widget.existing?.urlRule ?? '',
  );
  late final TextEditingController _showController = TextEditingController(
    text: widget.existing?.showRule ?? '',
  );
  bool _saving = false;
  String _errorText = '';

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _showController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    // ArkTS saveEditor：名称 trim 后为空直接提示「名称不能为空」且不关面板。
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _errorText = '名称不能为空';
      });
      return;
    }
    setState(() {
      _saving = true;
      _errorText = '';
    });
    final String? error = await widget.onSubmit(
      _DictRuleDraft(
        name: name,
        urlRule: _urlController.text.trim(),
        showRule: _showController.text.trim(),
      ),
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
    final bool isEdit = widget.existing != null;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          key: const Key('dictRuleEditor'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              isEdit ? '编辑词典规则' : '新建词典规则',
              key: const Key('dictRuleEditorTitle'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('dictRuleNameField'),
              controller: _nameController,
              enabled: !_saving,
              decoration: const InputDecoration(
                isDense: true,
                labelText: '名称',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('dictRuleUrlField'),
              controller: _urlController,
              enabled: !_saving,
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'URL 规则（含 {{key}} 占位）',
                border: OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('dictRuleShowField'),
              controller: _showController,
              enabled: !_saving,
              decoration: const InputDecoration(
                isDense: true,
                labelText: '显示规则（XPath/JSONPath）',
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => unawaited(_submit()),
            ),
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _errorText,
                key: const Key('dictRuleEditorError'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                TextButton(
                  key: const Key('dictRuleCancel'),
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('dictRuleSave'),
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
        ),
      ),
    );
  }
}

class DictRulesPage extends StatefulWidget {
  const DictRulesPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('dictRulesReadout');
  static const Key keySearch = Key('dictRulesSearch');
  static const Key keySearchClear = Key('dictRulesSearchClear');
  static const Key keyAdd = Key('dictRulesAdd');
  static const Key keyBack = Key('dictRulesBack');
  static const Key keyList = Key('dictRulesList');
  static const Key keyFooter = Key('dictRulesFooter');
  static const Key keyMore = Key('dictRulesMore');
  static const Key keyMoreRetry = Key('dictRulesMoreRetry');
  static const Key keyEmpty = Key('dictRulesEmpty');
  static const Key keyNotice = Key('dictRulesNotice');
  static const Key keyBusy = Key('dictRulesBusy');

  @override
  State<DictRulesPage> createState() => _DictRulesPageState();
}

class _DictRulesPageState extends State<DictRulesPage> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchTimer;

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  String _keyword = '';
  List<_DictRuleRow> _rules = <_DictRuleRow>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  BusException? _listError;
  String _listErrorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  bool _busy = false;
  String _busyLabel = '';
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// boot 门（同 shelf/book/reader 页）：ensureConnected 幂等；ready 后才调 dictRule.list。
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
    await _reload();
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

  /// 全量重读第一页（写入成功后 / 下拉刷新 / 搜索变更 / 重试共用）。
  Future<void> _reload() async {
    _epoch += 1;
    setState(() {
      _rules = <_DictRuleRow>[];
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
    final String keyword = _keyword.trim();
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
          .dictRuleList(
            keyword: keyword.isEmpty ? null : keyword,
            limit: _kDictRulePageLimit,
            cursor: cursor,
          );
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<_DictRuleRow> parsed = rows.map(_DictRuleRow.fromMap).toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (append) {
          _rules = <_DictRuleRow>[..._rules, ...parsed];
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
          _moreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _loading = false;
          _listError = error;
          _listErrorText = '词典规则加载失败：${error.message}';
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
          _listErrorText = '词典规则加载失败：$error';
        }
      });
    }
  }

  void _onSearchChanged(String value) {
    setState(() {
      _keyword = value;
    });
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) {
        return;
      }
      unawaited(_reload());
    });
  }

  void _onSearchSubmitted(String value) {
    _searchTimer?.cancel();
    setState(() {
      _keyword = value;
    });
    unawaited(_reload());
  }

  void _clearSearch() {
    if (_busy) {
      return;
    }
    _searchTimer?.cancel();
    _searchController.clear();
    setState(() {
      _keyword = '';
    });
    unawaited(_reload());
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

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  bool get _canReorder =>
      !_busy &&
      !_loading &&
      !_loadingMore &&
      _keyword.trim().isEmpty &&
      _nextCursor == null;

  int _indexOfRow(_DictRuleRow row) {
    return _rules.indexWhere((_DictRuleRow r) => r.name == row.name);
  }

  Future<void> _toggleEnabled(_DictRuleRow row, bool enabled) async {
    if (_busy) {
      return;
    }
    _setBusy('保存启用状态：${row.displayName} → ${enabled ? '启用' : '停用'}');
    String message = '';
    try {
      final Object? raw = await BusHub.instance.client.dictRuleSave(
        rule: <String, Object?>{'name': row.name, 'enabled': enabled},
      );
      final _DictRuleRow saved = _DictRuleRow.fromMap(BusClient.asMap(raw));
      _lastAction =
          'save(name=${row.name}, enabled=$enabled) ok → 回读 enabled=${saved.enabled}';
      if (saved.enabled != enabled) {
        message = '启用状态回读不一致（请求 $enabled，回读 ${saved.enabled}）';
      }
    } on BusException catch (error) {
      _lastAction =
          'save(name=${row.name}, enabled=$enabled) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      message = '保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      _lastAction = 'save(name=${row.name}, enabled=$enabled) 失败 $error';
      message = '保存失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reload();
    if (!mounted) {
      return;
    }
    _clearBusy();
    if (message.isNotEmpty) {
      _showMessage(message);
    }
  }

  Future<void> _confirmDelete(_DictRuleRow row) async {
    if (_busy) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: Key('dictRuleDeleteDialog-${row.name}'),
          title: const Text('删除词典规则'),
          content: Text('确定删除「${row.displayName}」吗？'),
          actions: <Widget>[
            TextButton(
              key: Key('dictRuleDeleteCancel-${row.name}'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: Key('dictRuleDeleteConfirm-${row.name}'),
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
      await _deleteRule(row);
    }
  }

  Future<void> _deleteRule(_DictRuleRow row) async {
    if (_busy) {
      return;
    }
    _setBusy('删除词典规则：${row.displayName}');
    String message = '已删除';
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .dictRuleDelete(name: row.name);
      final int removed = _asInt(ack['removed']);
      message = removed > 0 ? '已删除' : '未找到该词典规则（removed=0，可能已被删除）';
      _lastAction = 'delete(name=${row.name}) ok → removed=$removed';
    } on BusException catch (error) {
      _lastAction =
          'delete(name=${row.name}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      message = '删除失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      _lastAction = 'delete(name=${row.name}) 失败 $error';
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

  Future<void> _openEditor(_DictRuleRow? existing) async {
    if (_busy) {
      return;
    }
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => _DictRuleEditorSheet(
        existing: existing,
        onSubmit: (_DictRuleDraft draft) => _submitEditor(existing, draft),
      ),
    );
    if (saved == true && mounted) {
      _showMessage(existing == null ? '已新增' : '已保存');
    }
  }

  /// 保存：新建带全字段 + 实体默认值（enabled=true, sortNumber=0）；编辑只带 name 与本次改动的
  /// urlRule/showRule，originalName=原 name 让服务端 replacePrimaryKey/update，其余字段由服务端
  /// 回库取基底保留（ArkTS「只写用户真正改过的字段」+ 基底取 DB 行的等价实现）。
  Future<String?> _submitEditor(
    _DictRuleRow? existing,
    _DictRuleDraft draft,
  ) async {
    final Map<String, Object?> rule = <String, Object?>{'name': draft.name};
    final String? originalName;
    if (existing == null) {
      originalName = null;
      rule['urlRule'] = draft.urlRule;
      rule['showRule'] = draft.showRule;
      rule['enabled'] = true;
      rule['sortNumber'] = 0;
    } else {
      originalName = existing.name;
      if (draft.urlRule != existing.urlRule) {
        rule['urlRule'] = draft.urlRule;
      }
      if (draft.showRule != existing.showRule) {
        rule['showRule'] = draft.showRule;
      }
    }
    try {
      final Object? raw = await BusHub.instance.client.dictRuleSave(
        rule: rule,
        originalName: originalName,
      );
      final _DictRuleRow saved = _DictRuleRow.fromMap(BusClient.asMap(raw));
      _lastAction = existing == null
          ? 'save(new, name=${draft.name}) ok → 回读 enabled=${saved.enabled} sortNumber=${saved.sortNumber}'
          : 'save(edit, originalName=$originalName → name=${saved.name}) ok → 回读 enabled=${saved.enabled} sortNumber=${saved.sortNumber}';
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

  /// 上移/下移：按上游 moveOrder 重写全量 sortNumber = index + 1（1 起）。
  Future<void> _moveRow(_DictRuleRow row, int delta) async {
    if (!_canReorder) {
      _showMessage('需未搜索且已加载全部词典规则才能调整排序');
      return;
    }
    final int index = _indexOfRow(row);
    final int target = index + delta;
    if (index < 0 || target < 0 || target >= _rules.length) {
      return;
    }
    final List<_DictRuleRow> next = List<_DictRuleRow>.of(_rules);
    final _DictRuleRow moved = next.removeAt(index);
    next.insert(target, moved);
    _setBusy('保存排序：${row.displayName} ${delta < 0 ? '上移' : '下移'}');
    String message = '已保存排序';
    try {
      for (int i = 0; i < next.length; i++) {
        await BusHub.instance.client.dictRuleSave(
          rule: <String, Object?>{'name': next[i].name, 'sortNumber': i + 1},
          originalName: next[i].name,
        );
      }
      _lastAction =
          'moveOrder(name=${row.name}, ${delta < 0 ? '上移' : '下移'}) ok → sortNumber 1..${next.length} 重写';
    } on BusException catch (error) {
      _lastAction =
          'moveOrder(name=${row.name}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      message = '排序保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      _lastAction = 'moveOrder(name=${row.name}) 失败 $error';
      message = '排序保存失败：$error';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: DictRulesPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('词典规则'),
        actions: <Widget>[
          TextButton(
            key: DictRulesPage.keyAdd,
            onPressed: _phase == 'ready' && !_busy
                ? () => unawaited(_openEditor(null))
                : null,
            child: const Text('新建'),
          ),
        ],
      ),
      body: SafeArea(child: _buildBody(context)),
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
        'dictRule.list · phase=$_phase'
        ' · 已加载 ${_rules.length}/$_total 条'
        ' · nextCursor=${_nextCursor ?? 'null'}'
        ' · keyword=${_keyword.trim().isEmpty ? '-' : _keyword.trim()}'
        ' · 排序=服务端 sortNumber ASC'
        ' · $_lastAction';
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
                key: DictRulesPage.keyReadout,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            key: DictRulesPage.keySearch,
            controller: _searchController,
            enabled: !_busy,
            decoration: InputDecoration(
              isDense: true,
              prefixIcon: const Icon(Icons.search, size: 20),
              hintText: '搜索词典规则名称',
              border: const OutlineInputBorder(),
              suffixIcon: _keyword.isEmpty
                  ? null
                  : IconButton(
                      key: DictRulesPage.keySearchClear,
                      tooltip: '清除搜索',
                      icon: const Icon(Icons.clear, size: 20),
                      onPressed: _busy ? null : _clearSearch,
                    ),
            ),
            onChanged: _onSearchChanged,
            onSubmitted: _onSearchSubmitted,
          ),
        ),
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(key: DictRulesPage.keyBusy),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(_busyLabel, style: theme.textTheme.bodySmall),
            ),
          ),
        ],
        Expanded(child: _buildListBody(context)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            '在线导入不可用（assets/dictRules.json 未随包）；排序拖拽不可用，改为行菜单「上移 / 下移」'
            '（需未搜索且已加载全部）。',
            key: DictRulesPage.keyNotice,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildListBody(BuildContext context) {
    if (_listError != null || _listErrorText.isNotEmpty) {
      return ErrorView(
        message: _listErrorText,
        error: _listError,
        onRetry: () => unawaited(_reload()),
      );
    }
    if (_loading && _rules.isEmpty) {
      return const LoadingView(label: '正在读取词典规则…');
    }
    if (_rules.isEmpty) {
      final String keyword = _keyword.trim();
      if (keyword.isNotEmpty) {
        return EmptyState(
          key: DictRulesPage.keyEmpty,
          icon: Icons.search_off,
          message: '没有匹配“$keyword”的词典规则',
          actionLabel: _busy ? null : '清除搜索',
          onAction: _busy ? null : _clearSearch,
        );
      }
      return EmptyState(
        key: DictRulesPage.keyEmpty,
        icon: Icons.menu_book_outlined,
        message:
            '还没有词典规则\n在线导入不可用（assets/dictRules.json 未随包）；'
            '可用右上「新建」手动加一条。',
        actionLabel: _busy ? null : '新建规则',
        onAction: _busy ? null : () => unawaited(_openEditor(null)),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        key: DictRulesPage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          for (final _DictRuleRow row in _rules) _buildRow(context, row),
          _buildFooter(context),
        ],
      ),
    );
  }

  Widget _buildRow(BuildContext context, _DictRuleRow row) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int index = _indexOfRow(row);
    final bool canReorder = _canReorder;
    final bool canEdit = !_busy;
    return Card(
      key: Key('dictRuleRow-${row.name}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: canEdit ? () => unawaited(_openEditor(row)) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      row.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: row.enabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      row.urlRule.isEmpty ? '（URL 规则为空）' : row.urlRule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      row.showRule.isEmpty ? '（显示规则为空）' : row.showRule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'sortNumber=${row.sortNumber} · ${row.enabled ? '启用' : '停用'}',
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
                key: Key('dictRuleToggle-${row.name}'),
                value: row.enabled,
                onChanged: canEdit
                    ? (bool value) => unawaited(_toggleEnabled(row, value))
                    : null,
              ),
              PopupMenuButton<String>(
                key: Key('dictRuleMenu-${row.name}'),
                tooltip: '更多',
                enabled: canEdit,
                onSelected: (String value) {
                  if (value == 'up') {
                    unawaited(_moveRow(row, -1));
                  } else if (value == 'down') {
                    unawaited(_moveRow(row, 1));
                  }
                },
                itemBuilder: (BuildContext menuContext) =>
                    <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        key: Key('dictRuleMoveUp-${row.name}'),
                        value: 'up',
                        enabled: canReorder && index > 0,
                        child: const Text('上移'),
                      ),
                      PopupMenuItem<String>(
                        key: Key('dictRuleMoveDown-${row.name}'),
                        value: 'down',
                        enabled: canReorder && index < _rules.length - 1,
                        child: const Text('下移'),
                      ),
                    ],
              ),
              IconButton(
                key: Key('dictRuleDelete-${row.name}'),
                tooltip: '删除词典规则',
                icon: const Icon(Icons.delete_outline),
                onPressed: canEdit
                    ? () => unawaited(_confirmDelete(row))
                    : null,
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
      key: DictRulesPage.keyFooter,
      children: <Widget>[
        if (_moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: DictRulesPage.keyMoreRetry,
            onPressed: _loadingMore || _busy
                ? null
                : () => unawaited(_loadList(append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (_nextCursor != null) ...<Widget>[
          OutlinedButton(
            key: DictRulesPage.keyMore,
            onPressed: _loadingMore || _busy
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
}
