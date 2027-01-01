// txt_toc_rule_page.dart —— TXT 分章规则管理页（#527 迁移批；消费 txtTocRule.list/save/delete/enable，registry 99）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/main/routes/TxtTocRuleRouteScreen.ets（装载/开关/删除/保存/选择模式等价动线）
//   entry/src/main/ets/ui/main/view/TxtTocRuleView.ets（顶栏 + 规则列表 + 编辑半模态 + 逐行测试）
//   entry/src/main/ets/data/entities/TxtTocRule.ets（实体 7 字段）
// 契约：entry/src/main/ets/bridge/methods/RuleMethods.ets:1052-1055
//   txtTocRule.list(limit?,cursor?) → {items,total,nextCursor}（BusPage.ets：limit 默认 50、cursor 原样回传）
//   txtTocRule.save(rule:object) → TxtTocRule（名称/章节规则非空 + Java 正则编译校验；id≠0 查旧行→update，否则 insert）
//   txtTocRule.delete(ids:number[]) → {removed}；txtTocRule.enable(ids:number[], enable:bool) → {updated}
// 路由：MainNavKey.ets:121 ROUTE_TXT_TOC_RULE='txt/toc/rule' → main.dart 命名路由 /txt/toc/rule；
//   选择模式（TxtTocRuleParam.pickForBookUrl/initialRule，MainNavKey.ets:238-241）经命名路由 arguments Map 传入；
//   「应用到本书」→ /txt/toc/rule/preview（arguments Map: bookUrl/currentTocRegex，同 TxtTocRulePreviewParam）。
//
// 功能点映射（ArkTS 两件 → Flutter）：
//   1. 列表：txtTocRule.list 统一分页信封（limit=50、nextCursor 原样回传「加载更多」）；行显示
//      displayName / subtitle（example 优先，空则 chapterRule）/ chapterRule / id+serialNumber+enable 读数；
//   2. 按名搜索（TxtTocRuleView#filterData：name contains ignoreCase；只过滤已加载项并注明）；
//   3. 行内启用开关（txtTocRule.enable 单条 ids=[id]；写后重读列表首页）；
//   4. 新增/编辑（名称/章节规则/卷规则/示例；空名/空规则客户端先拦，Java 正则编译校验交服务端
//      txtTocRule.save；编辑保留 serialNumber/enable；「测试」= example 样本逐行命中高亮）；
//   5. 删除：单条（确认框）+ 多选批量（选择模式：全选/清空/启用选中/停用选中/删除选中），
//      全部走 txtTocRule.delete(ids:[...])/enable(ids,[...])，回包 removed/updated 读数 + SnackBar；
//   6. 选择模式（pickForBookUrl 非空）：标题「选择目录规则」、命中 initialRule 高亮描边、
//      行菜单「应用到本书」→ 预览页（TxtTocRuleRouteScreen 的等价动线，见该文件头「平台替身」）；
//   7. 空/加载/失败：LoadingView / EmptyState / ErrorView（BusException.arktsCode 原样透传 + retry）；
//   8. 读数行 txtTocRuleReadout：phase / 已加载/总数 / nextCursor / 搜索 / 选择模式 / 最近一次操作。
//
// 取舍（契约无方法 → 不造按钮，如实标注）：
//   - 导入规则（ImportSource / TSV/JSON 文本解析）：契约无导入方法 → 不迁移；
//   - 恢复默认 27 条（DefaultData.txtTocRules）：契约无内置规则恢复方法 → 不迁移（toc.preview 服务端
//     在规则表空时会落内置默认规则，属数据面既有兜底，不在本页伪造）；
//   - 拖拽排序（saveOrder / serialNumber 重写）：契约无排序方法 → 列表保持服务端 flowAll 的
//     serialNumber 升序，不提供改序；
//   - 常用模板/复制粘贴（本地 DefaultData + 剪贴板）：无契约且 Flutter 侧无 DefaultData 单源 → 不迁移；
//   - 批量导出文件：无契约 → 不迁移。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../models/txt_toc_rule.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kRulePageLimit = 50;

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

/// 逐行测试结果（对应 TxtTocRuleView.ets#TestLine：行文本 + 是否命中）。
class _TestLine {
  const _TestLine(this.line, this.matched);

  final String line;
  final bool matched;
}

/// 新建/编辑 TXT 分章规则对话框（规则屏与预览屏共用唯一实现）。
/// 保存走 txtTocRule.save；成功回写入后的 TxtTocRule，取消/失败回 null。
Future<TxtTocRule?> showTxtTocRuleEditDialog(
  BuildContext context, {
  TxtTocRule? initial,
}) {
  return showDialog<TxtTocRule>(
    context: context,
    builder: (BuildContext dialogContext) =>
        _TxtTocRuleEditDialog(initial: initial),
  );
}

class _TxtTocRuleEditDialog extends StatefulWidget {
  const _TxtTocRuleEditDialog({this.initial});

  final TxtTocRule? initial;

  @override
  State<_TxtTocRuleEditDialog> createState() => _TxtTocRuleEditDialogState();
}

class _TxtTocRuleEditDialogState extends State<_TxtTocRuleEditDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _chapterRuleController = TextEditingController(
    text: widget.initial?.chapterRule ?? '',
  );
  late final TextEditingController _volumeRuleController = TextEditingController(
    text: widget.initial?.volumeRule ?? '',
  );
  late final TextEditingController _exampleController = TextEditingController(
    text: widget.initial?.example ?? '',
  );

  bool _saving = false;
  String _error = '';
  String _testError = '';
  List<_TestLine> _testLines = const <_TestLine>[];

  @override
  void dispose() {
    _nameController.dispose();
    _chapterRuleController.dispose();
    _volumeRuleController.dispose();
    _exampleController.dispose();
    super.dispose();
  }

  bool get _isNew => widget.initial == null;

  /// 逐行测试（对应 TxtTocRuleView.ets#runTest）：样本 = 示例文本，命中行高亮。
  /// 本地用 Dart RegExp（ECMAScript 方言）快速检查；保存仍交服务端 Java 正则编译校验。
  void _runTest() {
    final String raw = _exampleController.text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n');
    final String patternText = _chapterRuleController.text.trim();
    if (patternText.isEmpty) {
      setState(() {
        _testLines = const <_TestLine>[];
        _testError = '请先填写章节规则';
      });
      return;
    }
    final RegExp pattern;
    try {
      pattern = RegExp(patternText, multiLine: true);
    } on FormatException catch (error) {
      setState(() {
        _testLines = const <_TestLine>[];
        _testError = '本地测试无法编译（Dart RegExp 方言）：${error.message}';
      });
      return;
    }
    final String fullText = '\n$raw';
    final List<List<int>> spans = <List<int>>[];
    try {
      for (final RegExpMatch match in pattern.allMatches(fullText)) {
        spans.add(<int>[match.start, match.end]);
        if (spans.length > 5000) {
          break;
        }
      }
    } catch (error) {
      setState(() {
        _testLines = const <_TestLine>[];
        _testError = '本地测试匹配失败：$error';
      });
      return;
    }
    final List<_TestLine> lines = <_TestLine>[];
    int offset = 1;
    for (final String line in raw.split('\n')) {
      final int lineStart = offset;
      final int lineEnd = offset + line.length;
      bool hit = false;
      for (final List<int> span in spans) {
        final int start = span[0];
        final int end = span[1];
        if (start == end
            ? (start >= lineStart && start <= lineEnd)
            : (start < lineEnd && end > lineStart)) {
          hit = true;
          break;
        }
      }
      lines.add(_TestLine(line, hit));
      offset = lineEnd + 1;
    }
    setState(() {
      _testLines = lines;
      _testError = '';
    });
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final String name = _nameController.text.trim();
    final String chapterRule = _chapterRuleController.text.trim();
    if (name.isEmpty || chapterRule.isEmpty) {
      setState(() {
        _error = '名称与章节规则不能为空';
      });
      return;
    }
    final String exampleRaw = _exampleController.text.trim();
    final TxtTocRule draft = TxtTocRule(
      id: widget.initial?.id ?? 0,
      name: name,
      chapterRule: chapterRule,
      volumeRule: _volumeRuleController.text.trim(),
      example: exampleRaw.isEmpty ? null : exampleRaw,
      serialNumber: widget.initial?.serialNumber ?? -1,
      enable: widget.initial?.enable ?? true,
    );
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final Object? raw = await BusHub.instance.client
          .txtTocRuleSave(rule: draft.toSavePatch());
      final TxtTocRule saved = TxtTocRule.fromMap(BusClient.asMap(raw));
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
    required String hint,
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
          hintText: hint,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int matchedLines =
        _testLines.where((_TestLine line) => line.matched).length;
    return AlertDialog(
      key: const Key('txtTocRuleEditDialog'),
      title: Text(_isNew ? '新建分章规则' : '编辑分章规则'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _labeledField(
                key: const Key('txtTocRuleEditName'),
                controller: _nameController,
                label: '规则名称',
                hint: '例如：第X章',
              ),
              _labeledField(
                key: const Key('txtTocRuleEditChapterRule'),
                controller: _chapterRuleController,
                label: '章节规则（正则，Java 方言）',
                hint: '^第[0-9]+章.*',
              ),
              _labeledField(
                key: const Key('txtTocRuleEditVolumeRule'),
                controller: _volumeRuleController,
                label: '卷规则（可选）',
                hint: '卷名正则，本端预览不参与试算',
              ),
              _labeledField(
                key: const Key('txtTocRuleEditExample'),
                controller: _exampleController,
                label: '示例文本（可作测试样本）',
                hint: '第一章 标题…',
                maxLines: 3,
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    _error,
                    key: const Key('txtTocRuleEditError'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              Row(
                children: <Widget>[
                  TextButton(
                    key: const Key('txtTocRuleEditTest'),
                    onPressed: _saving ? null : _runTest,
                    child: const Text('测试'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '本地测试用 Dart RegExp 方言，仅供快速检查；保存以服务端 Java 正则编译校验为准。',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ),
                ],
              ),
              if (_testError.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _testError,
                    key: const Key('txtTocRuleEditTestError'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
              if (_testLines.isNotEmpty) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Text(
                    '逐行命中 $matchedLines / ${_testLines.length} 行',
                    key: const Key('txtTocRuleEditTestResult'),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Container(
                  constraints: const BoxConstraints(maxHeight: 140),
                  decoration: BoxDecoration(
                    border: Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        for (int i = 0; i < _testLines.length; i++)
                          Container(
                            key: Key('txtTocRuleTestLine-$i'),
                            color: _testLines[i].matched
                                ? scheme.primaryContainer
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(vertical: 1),
                            child: Text(
                              _testLines[i].line,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: _testLines[i].matched
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('txtTocRuleEditCancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('txtTocRuleEditSave'),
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

class TxtTocRulePage extends StatefulWidget {
  const TxtTocRulePage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('txtTocRuleReadout');
  static const Key keyAdd = Key('txtTocRuleAdd');
  static const Key keyBack = Key('txtTocRuleBack');
  static const Key keyList = Key('txtTocRuleList');
  static const Key keyFooter = Key('txtTocRuleFooter');
  static const Key keyMore = Key('txtTocRuleMore');
  static const Key keyMoreRetry = Key('txtTocRuleMoreRetry');
  static const Key keySearch = Key('txtTocRuleSearch');
  static const Key keySearchField = Key('txtTocRuleSearchField');
  static const Key keySearchClear = Key('txtTocRuleSearchClear');
  static const Key keySelectMode = Key('txtTocRuleSelectMode');
  static const Key keySelectAll = Key('txtTocRuleSelectAll');
  static const Key keySelectedCount = Key('txtTocRuleSelectedCount');
  static const Key keyEnableSelected = Key('txtTocRuleEnableSelected');
  static const Key keyDisableSelected = Key('txtTocRuleDisableSelected');
  static const Key keyDeleteSelected = Key('txtTocRuleDeleteSelected');

  @override
  State<TxtTocRulePage> createState() => _TxtTocRulePageState();
}

class _TxtTocRulePageState extends State<TxtTocRulePage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<TxtTocRule> _rules = <TxtTocRule>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  BusException? _listError;
  String _listErrorText = '';
  String _moreErrorText = '';
  int _epoch = 0;
  bool _booted = false;

  String _pickBookUrl = '';
  String _highlightRule = '';
  bool _searchOn = false;
  String _searchKey = '';
  final TextEditingController _searchController = TextEditingController();
  bool _selectMode = false;
  final Set<int> _selected = <int>{};
  final Set<int> _busy = <int>{};
  bool _batchBusy = false;
  String _lastAction = '尚未执行写操作';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final Object? pick = args['pickForBookUrl'];
      final Object? initial = args['initialRule'];
      _pickBookUrl = pick is String ? pick : '';
      _highlightRule = initial is String ? initial : '';
    }
    unawaited(_boot());
  }

  @override
  void dispose() {
    _searchController.dispose();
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
      _rules = <TxtTocRule>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _loadingMore = false;
      _listError = null;
      _listErrorText = '';
      _moreErrorText = '';
      _selected.clear();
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
          .txtTocRuleList(limit: _kRulePageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<TxtTocRule> parsed =
          rows.map(TxtTocRule.fromMap).toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (append) {
          _rules = <TxtTocRule>[..._rules, ...parsed];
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
          _listErrorText = 'TXT 分章规则加载失败：${error.message}';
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
          _listErrorText = 'TXT 分章规则加载失败：$error';
        }
      });
    }
  }

  List<TxtTocRule> get _filteredRules {
    final String key = _searchKey.trim().toLowerCase();
    if (key.isEmpty) {
      return _rules;
    }
    return _rules
        .where((TxtTocRule rule) => rule.name.toLowerCase().contains(key))
        .toList();
  }

  int get _enabledCount =>
      _rules.where((TxtTocRule rule) => rule.enable).length;

  bool get _allFilteredSelected {
    final List<TxtTocRule> visible = _filteredRules;
    return visible.isNotEmpty &&
        visible.every((TxtTocRule rule) => _selected.contains(rule.id));
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _readout() {
    final String mode =
        _pickBookUrl.isEmpty ? '管理' : '选择(pickForBookUrl=$_pickBookUrl)';
    final String search =
        _searchKey.trim().isEmpty ? '无' : _searchKey.trim();
    final String multi =
        _selectMode ? '已选 ${_selected.length}' : '关';
    return 'txtTocRule.list · phase=$_phase · 已加载 ${_rules.length}/$_total 条'
        '（启用 $_enabledCount）· nextCursor=${_nextCursor ?? 'null'}'
        ' · 模式=$mode · 搜索=$search · 多选=$multi · $_lastAction';
  }

  Future<void> _toggleEnabled(TxtTocRule rule, bool enabled) async {
    if (_busy.contains(rule.id) || _batchBusy) {
      return;
    }
    setState(() {
      _busy.add(rule.id);
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .txtTocRuleEnable(ids: <int>[rule.id], enable: enabled);
      final int updated = _asInt(result['updated']);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction = 'txtTocRule.enable(ids=[${rule.id}], enable=$enabled)'
            ' ok → updated=$updated';
      });
      _showMessage('已${enabled ? '启用' : '停用'}「${rule.displayName}」（updated=$updated）');
      await _resetAndLoad();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction = 'txtTocRule.enable(ids=[${rule.id}], enable=$enabled)'
            ' 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('启用状态更新失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy.remove(rule.id);
        _lastAction = 'txtTocRule.enable(ids=[${rule.id}], enable=$enabled) 失败 $error';
      });
      _showMessage('启用状态更新失败：$error');
    }
  }

  Future<void> _setSelectedEnabled(bool enabled) async {
    if (_selected.isEmpty || _batchBusy) {
      return;
    }
    final List<int> ids = _selected.toList();
    setState(() {
      _batchBusy = true;
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .txtTocRuleEnable(ids: ids, enable: enabled);
      final int updated = _asInt(result['updated']);
      if (!mounted) {
        return;
      }
      setState(() {
        _batchBusy = false;
        _lastAction = 'txtTocRule.enable(ids=${ids.length} 条, enable=$enabled)'
            ' ok → updated=$updated';
      });
      _showMessage('已${enabled ? '启用' : '停用'} ${ids.length} 条（updated=$updated）');
      await _resetAndLoad();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _batchBusy = false;
        _lastAction = 'txtTocRule.enable(ids=${ids.length} 条, enable=$enabled)'
            ' 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('批量更新失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _batchBusy = false;
        _lastAction = 'txtTocRule.enable(ids=${ids.length} 条, enable=$enabled) 失败 $error';
      });
      _showMessage('批量更新失败：$error');
    }
  }

  Future<bool> _confirm(
    String title,
    String message, {
    Key? dialogKey,
    Key? confirmKey,
    Key? cancelKey,
    String confirmLabel = '删除',
  }) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        key: dialogKey,
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            key: cancelKey,
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            key: confirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _deleteByIds(
    List<int> ids, {
    required bool batch,
    String label = '',
  }) async {
    if (ids.isEmpty || _batchBusy) {
      return;
    }
    setState(() {
      _batchBusy = true;
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .txtTocRuleDelete(ids: ids);
      final int removed = _asInt(result['removed']);
      if (!mounted) {
        return;
      }
      setState(() {
        _batchBusy = false;
        _lastAction =
            'txtTocRule.delete(ids=[${ids.join(',')}]) ok → removed=$removed';
      });
      _showMessage(
        batch
            ? '已删除选中 $removed 条（removed=$removed）'
            : '已删除${label.isEmpty ? '' : '「$label」'}（removed=$removed）',
      );
      await _resetAndLoad();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _batchBusy = false;
        _lastAction = 'txtTocRule.delete(ids=[${ids.join(',')}])'
            ' 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _batchBusy = false;
        _lastAction = 'txtTocRule.delete(ids=[${ids.join(',')}]) 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  Future<void> _confirmDelete(TxtTocRule rule) async {
    if (_busy.contains(rule.id) || _batchBusy) {
      return;
    }
    final bool ok = await _confirm(
      '删除分章规则',
      '确定删除「${rule.displayName}」吗？删除后无法恢复。',
      dialogKey: Key('txtTocRuleDeleteDialog-${rule.id}'),
      confirmKey: Key('txtTocRuleDeleteConfirm-${rule.id}'),
      cancelKey: Key('txtTocRuleDeleteCancel-${rule.id}'),
    );
    if (!ok || !mounted) {
      return;
    }
    await _deleteByIds(<int>[rule.id], batch: false, label: rule.displayName);
  }

  Future<void> _confirmDeleteSelected() async {
    if (_selected.isEmpty || _batchBusy) {
      return;
    }
    final int count = _selected.length;
    final bool ok = await _confirm(
      '删除分章规则',
      '确定删除选中的 $count 条规则吗？删除后无法恢复。',
      dialogKey: const Key('txtTocRuleBatchDeleteDialog'),
      confirmKey: const Key('txtTocRuleBatchDeleteConfirm'),
      cancelKey: const Key('txtTocRuleBatchDeleteCancel'),
    );
    if (!ok || !mounted) {
      return;
    }
    await _deleteByIds(_selected.toList(), batch: true);
  }

  Future<void> _openEdit(TxtTocRule? rule) async {
    if (_batchBusy || (rule != null && _busy.contains(rule.id))) {
      return;
    }
    final bool isNew = rule == null;
    final TxtTocRule? saved = await showTxtTocRuleEditDialog(
      context,
      initial: rule,
    );
    if (!mounted || saved == null) {
      return;
    }
    setState(() {
      _lastAction =
          'txtTocRule.save(id=${saved.id}, name=${saved.name}) ok → ${isNew ? '新建' : '更新'}';
    });
    _showMessage(isNew ? '已新建：${saved.displayName}' : '已保存：${saved.displayName}');
    await _resetAndLoad();
  }

  Future<void> _openPreview(TxtTocRule rule) async {
    await Navigator.of(context).pushNamed(
      '/txt/toc/rule/preview',
      arguments: <String, Object?>{
        'bookUrl': _pickBookUrl,
        'currentTocRegex': rule.chapterRule,
      },
    );
    if (!mounted) {
      return;
    }
    await _resetAndLoad();
  }

  void _toggleSearch() {
    setState(() {
      _searchOn = !_searchOn;
      if (!_searchOn) {
        _searchKey = '';
        _searchController.clear();
      }
    });
  }

  void _toggleSelectMode() {
    if (_batchBusy) {
      return;
    }
    setState(() {
      _selectMode = !_selectMode;
      _selected.clear();
    });
  }

  void _toggleSelected(int id) {
    setState(() {
      if (_selected.contains(id)) {
        _selected.remove(id);
      } else {
        _selected.add(id);
      }
    });
  }

  void _toggleSelectAll() {
    final List<TxtTocRule> visible = _filteredRules;
    setState(() {
      if (_allFilteredSelected) {
        _selected.removeAll(visible.map((TxtTocRule rule) => rule.id));
      } else {
        _selected.addAll(visible.map((TxtTocRule rule) => rule.id));
      }
    });
  }

  Widget _buildSelectionBar(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int count = _selected.length;
    final bool busy = _batchBusy;
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: <Widget>[
            TextButton.icon(
              key: TxtTocRulePage.keySelectAll,
              onPressed: busy ? null : _toggleSelectAll,
              icon: Icon(
                _allFilteredSelected
                    ? Icons.check_box
                    : Icons.check_box_outline_blank,
              ),
              label: Text(_allFilteredSelected ? '清空' : '全选'),
            ),
            Text(
              '已选 $count 条',
              key: TxtTocRulePage.keySelectedCount,
              style: theme.textTheme.labelMedium,
            ),
            TextButton(
              key: TxtTocRulePage.keyEnableSelected,
              onPressed: busy || count == 0
                  ? null
                  : () => unawaited(_setSelectedEnabled(true)),
              child: const Text('启用选中'),
            ),
            TextButton(
              key: TxtTocRulePage.keyDisableSelected,
              onPressed: busy || count == 0
                  ? null
                  : () => unawaited(_setSelectedEnabled(false)),
              child: const Text('停用选中'),
            ),
            TextButton(
              key: TxtTocRulePage.keyDeleteSelected,
              onPressed: busy || count == 0
                  ? null
                  : () => unawaited(_confirmDeleteSelected()),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              child: Text('删除选中（$count）'),
            ),
          ],
        ),
      ),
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
                key: TxtTocRulePage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_searchOn)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              key: TxtTocRulePage.keySearchField,
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索规则名称',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchKey.isNotEmpty
                    ? IconButton(
                        key: TxtTocRulePage.keySearchClear,
                        tooltip: '清空搜索',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchKey = '';
                          });
                        },
                      )
                    : null,
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              onChanged: (String value) {
                setState(() {
                  _searchKey = value;
                });
              },
            ),
          ),
        if (_selectMode) _buildSelectionBar(context),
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
      return const LoadingView(label: '正在读取 TXT 分章规则…');
    }
    if (_rules.isEmpty) {
      return EmptyState(
        icon: Icons.format_list_numbered,
        message: _pickBookUrl.isNotEmpty
            ? '还没有分章规则，可点右上角「＋」新建后应用到本书'
            : '还没有分章规则，点右上角「＋」新建',
        actionLabel: '新建规则',
        onAction: () => unawaited(_openEdit(null)),
      );
    }
    final List<TxtTocRule> visible = _filteredRules;
    if (visible.isEmpty) {
      return const EmptyState(
        icon: Icons.search_off,
        message: '没有匹配的规则',
      );
    }
    return RefreshIndicator(
      onRefresh: _resetAndLoad,
      child: ListView.builder(
        key: TxtTocRulePage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        itemCount: visible.length + 1,
        itemBuilder: (BuildContext context, int index) {
          if (index == visible.length) {
            return _buildFooter(context);
          }
          return _buildRuleCard(context, visible[index]);
        },
      ),
    );
  }

  Widget _buildRuleCard(BuildContext context, TxtTocRule rule) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _busy.contains(rule.id) || _batchBusy;
    final bool highlighted = _pickBookUrl.isNotEmpty &&
        _highlightRule.isNotEmpty &&
        rule.chapterRule == _highlightRule;
    final bool selected = _selected.contains(rule.id);
    final String example = rule.example ?? '';
    return Card(
      key: Key('txtTocRuleRow-${rule.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: highlighted ? scheme.primary : scheme.outlineVariant,
          width: highlighted ? 1.5 : 0.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (_selectMode) {
            _toggleSelected(rule.id);
          } else {
            unawaited(_openEdit(rule));
          }
        },
        onLongPress: () {
          if (!_selectMode) {
            setState(() {
              _selectMode = true;
              _selected.add(rule.id);
            });
          }
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: <Widget>[
              if (_selectMode)
                Checkbox(
                  key: Key('txtTocRuleCheckbox-${rule.id}'),
                  value: selected,
                  onChanged: busy ? null : (bool? value) => _toggleSelected(rule.id),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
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
                                color: rule.enable
                                    ? scheme.onSurface
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          if (highlighted) ...<Widget>[
                            const SizedBox(width: 6),
                            _RuleBadge(
                              text: '当前规则',
                              background: scheme.primaryContainer,
                              foreground: scheme.onPrimaryContainer,
                            ),
                          ],
                          if (!rule.enable) ...<Widget>[
                            const SizedBox(width: 6),
                            _RuleBadge(
                              text: '已停用',
                              background: scheme.surfaceContainerHighest,
                              foreground: scheme.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        rule.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (example.isNotEmpty && rule.chapterRule != example) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          rule.chapterRule,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.outline,
                          ),
                        ),
                      ],
                      const SizedBox(height: 2),
                      Text(
                        'id=${rule.id} · serialNumber=${rule.serialNumber}'
                        ' · enable=${rule.enable}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_selectMode)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(
                    selected ? '已选' : '',
                    style: theme.textTheme.labelSmall,
                  ),
                )
              else ...<Widget>[
                Switch(
                  key: Key('txtTocRuleToggle-${rule.id}'),
                  value: rule.enable,
                  onChanged: busy
                      ? null
                      : (bool value) => unawaited(_toggleEnabled(rule, value)),
                ),
                PopupMenuButton<String>(
                  key: Key('txtTocRuleMenu-${rule.id}'),
                  tooltip: '规则菜单',
                  enabled: !busy,
                  onSelected: (String value) {
                    if (value == 'apply') {
                      unawaited(_openPreview(rule));
                    } else if (value == 'edit') {
                      unawaited(_openEdit(rule));
                    } else if (value == 'delete') {
                      unawaited(_confirmDelete(rule));
                    }
                  },
                  itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
                    if (_pickBookUrl.isNotEmpty)
                      const PopupMenuItem<String>(
                        value: 'apply',
                        child: Text('应用到本书'),
                      ),
                    const PopupMenuItem<String>(value: 'edit', child: Text('编辑')),
                    const PopupMenuItem<String>(value: 'delete', child: Text('删除')),
                  ],
                ),
              ],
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
      key: TxtTocRulePage.keyFooter,
      children: <Widget>[
        if (_moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: TxtTocRulePage.keyMoreRetry,
            onPressed: _loadingMore
                ? null
                : () => unawaited(_loadList(append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (_nextCursor != null) ...<Widget>[
          OutlinedButton(
            key: TxtTocRulePage.keyMore,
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
          key: TxtTocRulePage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(_pickBookUrl.isNotEmpty ? '选择目录规则' : 'TXT 分章规则'),
        actions: <Widget>[
          IconButton(
            key: TxtTocRulePage.keySearch,
            tooltip: '搜索规则',
            icon: Icon(_searchOn ? Icons.search_off : Icons.search),
            onPressed: _phase == 'ready' ? _toggleSearch : null,
          ),
          IconButton(
            key: TxtTocRulePage.keySelectMode,
            tooltip: _selectMode ? '退出多选' : '多选',
            icon: Icon(_selectMode ? Icons.done_all : Icons.checklist),
            onPressed: _phase == 'ready' && _rules.isNotEmpty && !_batchBusy
                ? _toggleSelectMode
                : null,
          ),
          IconButton(
            key: TxtTocRulePage.keyAdd,
            tooltip: '新建规则',
            icon: const Icon(Icons.add),
            onPressed: _phase == 'ready'
                ? () => unawaited(_openEdit(null))
                : null,
          ),
        ],
      ),
      body: SafeArea(child: _buildBody(context)),
    );
  }
}

class _RuleBadge extends StatelessWidget {
  const _RuleBadge({
    required this.text,
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
        ),
      ),
    );
  }
}
