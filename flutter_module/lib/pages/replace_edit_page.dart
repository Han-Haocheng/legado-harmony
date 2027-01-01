// replace_edit_page.dart —— 替换规则编辑页（#527 迁移批；消费 replaceRule.get / save / delete，registry 99）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/replace/edit/ReplaceEditScreen.ets（load/save/remove/copyRule + 表单字段）
//   entry/src/main/ets/ui/main/routes/ReplaceRulesRouteScreen.ets + view/ReplaceRuleView.ets（列表页半模态新增/编辑）
//   entry/src/main/ets/data/entities/ReplaceRule.ets（13 字段）
// 契约：entry/src/main/ets/bridge/methods/RuleMethods.ets:1047-1051 / :279-371
//   replaceRule.get(ruleId) → ReplaceRule|null；replaceRule.save(rule) → ReplaceRule；
//   replaceRule.delete(ruleId) → {removed}；replaceRule.setEnabled（本页不调用，列表页消费）。
// 路由：MainNavKey.ets:119 ROUTE_REPLACE_EDIT='replace/edit' → main.dart 命名路由 /replace/edit；
//   arguments = ruleId（int，>0 编辑 / 0 新增；同 MainNavKey.ets#ReplaceEditParam.ruleId）。
//
// 功能点映射（ArkTS ReplaceEditScreen → Flutter）：
//   1. 载入既有规则（ruleId>0 → replaceRule.get；null 或失败 → ErrorView + 重试）；ruleId=0 新增；
//   2. 字段：name / pattern / replacement / group（ArkTS 4 个 TextInput）；另补 scope / excludeScope
//      （实体与 replaceRule.save 均含、上游 ReplaceEditScreen 有 specific_scope/exclude_scope 输入；
//      ArkTS 屏未暴露输入，Flutter 以可空字段回填/提交，不发明字段）；
//   3. 开关：isEnabled / isRegex / scopeTitle / scopeContent（ArkTS SwitchRow × 4）→ SwitchListTile；
//   4. 超时：timeoutMillisecond（ArkTS DropdownRow 选项 500/1000/2000/5000，默认 2000）→
//      DropdownButtonFormField；已载入值不在四档内时临时并入选项，避免丢值；
//   5. 保存：校验 name.trim 非空、pattern 非空（同 replaceRule.save 校验及 ArkTS toast 口径）→
//      replaceRule.save(rule patch)；写后回读 replaceRule.get(saved.id) 确认落库 → pop(true)，
//      列表页刷新；失败 SnackBar + 读数行记 arktsCode；
//   6. 删除：仅编辑态（ruleId>0），二次确认（同列表页文案）→ replaceRule.delete → pop(true)；
//   7. 复制规则 JSON：编辑态把已保存规则按实体字段序序列化进剪贴板（同 ReplaceEditScreen#copyRule）；
//      新增未保存 → 提示「先保存再复制」；粘贴规则不迁移（同 ReplaceEditScreen 文件头 8 不可用）；
//   8. 空/加载/失败态：LoadingView / ErrorView（arktsCode 透传）/ 表单；
//   9. 读数行 replaceEditReadout（ruleId / phase / loaded / 最近一次操作与回读字段）。
//
// 取舍：
//   - 新增默认值沿用 ReplaceEditScreen.ets:44-52：isEnabled=true、isRegex=false、scopeTitle=true、
//     scopeContent=true、timeoutMs=2000；group/scope/excludeScope 空 → 提交 null；
//   - 新建规则不传 order，由 replaceRule.save 的 getNextOrder（maxOrder+1）赋值（RuleMethods.ets:326-330）；
//     编辑规则不传 order，save 走 findById 保留原 order 与未提交字段（RuleMethods.ets:311-319）；
//   - 分组为自由文本输入，无分组管理/选择器（ArkTS 屏同；replaceRule.* 契约无分组写方法）；
//   - 不做「粘贴规则」（ArkTS 明示剪贴板读取在本端不可用，不造看似生效的按钮）；
//   - 规则不存在（get → null）走 ErrorView + 重试（ArkTS 为 toast 后留在空表单，Flutter 不展示会保存失败的
//     假表单）；删除在 ArkTS ReplaceEditScreen 无确认，Flutter 统一加二次确认（同列表页）。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../models/replace_rule.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

class ReplaceEditPage extends StatefulWidget {
  const ReplaceEditPage({super.key, this.ruleId = 0});

  /// >0 编辑既有规则；0 新增（MainNavKey.ets#ReplaceEditParam.ruleId）。
  final int ruleId;

  /// 设备点检句柄。
  static const Key keyReadout = Key('replaceEditReadout');
  static const Key keyBack = Key('replaceEditBack');
  static const Key keyName = Key('replaceEditName');
  static const Key keyPattern = Key('replaceEditPattern');
  static const Key keyReplacement = Key('replaceEditReplacement');
  static const Key keyGroup = Key('replaceEditGroup');
  static const Key keyScope = Key('replaceEditScope');
  static const Key keyExcludeScope = Key('replaceEditExcludeScope');
  static const Key keyTimeout = Key('replaceEditTimeout');
  static const Key keyEnabled = Key('replaceEditEnabled');
  static const Key keyRegex = Key('replaceEditRegex');
  static const Key keyScopeTitle = Key('replaceEditScopeTitle');
  static const Key keyScopeContent = Key('replaceEditScopeContent');
  static const Key keySave = Key('replaceEditSave');
  static const Key keyCopy = Key('replaceEditCopy');
  static const Key keyDelete = Key('replaceEditDelete');

  @override
  State<ReplaceEditPage> createState() => _ReplaceEditPageState();
}

class _ReplaceEditPageState extends State<ReplaceEditPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _patternController = TextEditingController();
  final TextEditingController _replacementController = TextEditingController();
  final TextEditingController _groupController = TextEditingController();
  final TextEditingController _scopeController = TextEditingController();
  final TextEditingController _excludeScopeController = TextEditingController();

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  bool _loaded = false;
  BusException? _loadError;
  String _loadErrorText = '';

  bool _isEnabled = true;
  bool _isRegex = false;
  bool _scopeTitle = true;
  bool _scopeContent = true;
  int _timeoutMs = 2000;
  bool _saving = false;
  bool _deleting = false;
  ReplaceRule? _loadedRule;
  String _lastAction = '尚未操作';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _patternController.dispose();
    _replacementController.dispose();
    _groupController.dispose();
    _scopeController.dispose();
    _excludeScopeController.dispose();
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
    if (widget.ruleId > 0) {
      await _loadRule();
    } else {
      setState(() {
        _loaded = true;
        _lastAction =
            '新增模式（默认值：isEnabled=true, isRegex=false, scopeTitle=true, '
            'scopeContent=true, timeoutMs=2000；同 ReplaceEditScreen.ets:44-52）';
      });
    }
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _loaded = false;
      _loadError = null;
      _loadErrorText = '';
    });
    await _boot();
  }

  Future<void> _retryLoad() async {
    setState(() {
      _loadError = null;
      _loadErrorText = '';
      _loaded = false;
    });
    if (widget.ruleId > 0) {
      await _loadRule();
    } else {
      setState(() {
        _loaded = true;
      });
    }
  }

  Future<void> _loadRule() async {
    try {
      final Object? raw = await BusHub.instance.client.replaceRuleGet(
        ruleId: widget.ruleId,
      );
      if (!mounted) {
        return;
      }
      if (raw == null) {
        setState(() {
          _loaded = false;
          _loadError = null;
          _loadErrorText = '规则不存在：${widget.ruleId}';
          _lastAction =
              'replaceRule.get(ruleId=${widget.ruleId}) → null（规则不存在）';
        });
        return;
      }
      final ReplaceRule rule = ReplaceRule.fromMap(BusClient.asMap(raw));
      _applyRuleToForm(rule);
      setState(() {
        _loaded = true;
        _loadError = null;
        _loadErrorText = '';
        _loadedRule = rule;
        _lastAction =
            'get ok: id=${rule.id} name=${rule.name}'
            ' group=${rule.group ?? 'null'} order=${rule.order}'
            ' isRegex=${rule.isRegex} isEnabled=${rule.isEnabled}'
            ' scopeTitle=${rule.scopeTitle} scopeContent=${rule.scopeContent}'
            ' timeout=${rule.timeoutMillisecond}'
            ' scope=${rule.scope ?? 'null'} excludeScope=${rule.excludeScope ?? 'null'}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = false;
        _loadError = error;
        _loadErrorText = '读取替换规则失败：${error.message}';
        _lastAction =
            'get 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loaded = false;
        _loadError = null;
        _loadErrorText = '读取替换规则失败：$error';
        _lastAction = 'get 失败 $error';
      });
    }
  }

  void _applyRuleToForm(ReplaceRule rule) {
    _nameController.text = rule.name;
    _patternController.text = rule.pattern;
    _replacementController.text = rule.replacement;
    _groupController.text = rule.group ?? '';
    _scopeController.text = rule.scope ?? '';
    _excludeScopeController.text = rule.excludeScope ?? '';
    _isEnabled = rule.isEnabled;
    _isRegex = rule.isRegex;
    _scopeTitle = rule.scopeTitle;
    _scopeContent = rule.scopeContent;
    _timeoutMs = rule.timeoutMillisecond;
  }

  Future<void> _save() async {
    if (_saving || _deleting) {
      return;
    }
    final bool valid = _formKey.currentState?.validate() ?? false;
    if (!valid) {
      setState(() {
        _lastAction = '校验失败：名称/匹配内容不能为空（未调用 replaceRule.save）';
      });
      return;
    }
    final String name = _nameController.text.trim();
    final String pattern = _patternController.text;
    final String replacement = _replacementController.text;
    final String groupText = _groupController.text.trim();
    final String scopeText = _scopeController.text;
    final String excludeText = _excludeScopeController.text;
    final Map<String, Object?> patch = <String, Object?>{
      'name': name,
      'group': groupText.isEmpty ? null : groupText,
      'pattern': pattern,
      'replacement': replacement,
      'scope': scopeText.isEmpty ? null : scopeText,
      'excludeScope': excludeText.isEmpty ? null : excludeText,
      'isEnabled': _isEnabled,
      'isRegex': _isRegex,
      'scopeTitle': _scopeTitle,
      'scopeContent': _scopeContent,
      'timeoutMillisecond': _timeoutMs,
    };
    if (widget.ruleId > 0) {
      patch['id'] = widget.ruleId;
    }
    setState(() {
      _saving = true;
      _lastAction = 'replaceRule.save 提交中…';
    });
    try {
      final Object? raw = await BusHub.instance.client.replaceRuleSave(
        rule: patch,
      );
      final ReplaceRule saved = ReplaceRule.fromMap(BusClient.asMap(raw));
      if (!mounted) {
        return;
      }
      // 写后回读：replaceRule.get(saved.id) 确认落库；回读失败不误报保存失败（以 save 返回为准）。
      ReplaceRule effective = saved;
      String readBackNote;
      try {
        final Object? check = await BusHub.instance.client.replaceRuleGet(
          ruleId: saved.id,
        );
        if (!mounted) {
          return;
        }
        if (check != null) {
          effective = ReplaceRule.fromMap(BusClient.asMap(check));
          readBackNote = '回读 get ok';
        } else {
          readBackNote = '回读 get → null（以 save 返回为准）';
        }
      } on BusException catch (error) {
        readBackNote = '回读 get 失败 arktsCode=${error.arktsCode}（以 save 返回为准）';
      } catch (error) {
        readBackNote = '回读 get 失败 $error（以 save 返回为准）';
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _loadedRule = effective;
        _lastAction =
            'save ok → $readBackNote'
            ' id=${effective.id} name=${effective.name}'
            ' group=${effective.group ?? 'null'}'
            ' isRegex=${effective.isRegex} isEnabled=${effective.isEnabled}'
            ' scopeTitle=${effective.scopeTitle} scopeContent=${effective.scopeContent}'
            ' timeout=${effective.timeoutMillisecond} order=${effective.order}';
      });
      _showMessage('已保存');
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction =
            'save 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('保存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 $error';
      });
      _showMessage('保存失败：$error');
    }
  }

  Future<void> _copyRule() async {
    final ReplaceRule? rule = _loadedRule;
    if (rule == null) {
      _showMessage('先保存再复制');
      setState(() {
        _lastAction = '复制规则 JSON：当前未保存（同 ReplaceEditScreen copyRule 提示）';
      });
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: jsonEncode(rule.toJson())));
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = '复制规则 JSON ok: id=${rule.id} name=${rule.name}';
      });
      _showMessage('已复制规则 JSON');
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessage('复制失败：$error');
    }
  }

  Future<void> _deleteRule() async {
    if (_deleting || _saving || widget.ruleId <= 0) {
      return;
    }
    setState(() {
      _deleting = true;
      _lastAction = 'replaceRule.delete 提交中…';
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .replaceRuleDelete(ruleId: widget.ruleId);
      if (!mounted) {
        return;
      }
      final Object? removedRaw = result['removed'];
      final int removed = removedRaw is num
          ? removedRaw.toInt()
          : int.tryParse('$removedRaw') ?? 0;
      setState(() {
        _deleting = false;
        _lastAction = 'delete(ruleId=${widget.ruleId}) ok → removed=$removed';
      });
      _showMessage(removed > 0 ? '已删除' : '规则不存在（已刷新列表）');
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction =
            'delete 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'delete 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  Future<void> _confirmDelete() async {
    if (_deleting || _saving || widget.ruleId <= 0) {
      return;
    }
    final ReplaceRule? rule = _loadedRule;
    final String label = rule?.displayName ?? '未命名规则';
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: const Key('replaceEditDeleteDialog'),
          title: const Text('删除替换规则'),
          content: Text('确定删除「$label」吗？'),
          actions: <Widget>[
            TextButton(
              key: const Key('replaceEditDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const Key('replaceEditDeleteConfirm'),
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
      await _deleteRule();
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
    final String mode = widget.ruleId > 0 ? '编辑' : '新增';
    return 'replaceRule.edit · $mode ruleId=${widget.ruleId}'
        ' · phase=$_phase · loaded=$_loaded · $_lastAction';
  }

  List<int> _timeoutOptions() {
    final List<int> options = <int>[500, 1000, 2000, 5000];
    if (!options.contains(_timeoutMs)) {
      options.add(_timeoutMs);
    }
    options.sort();
    return options;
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
                key: ReplaceEditPage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(child: _buildReadyContent(context)),
      ],
    );
  }

  Widget _buildReadyContent(BuildContext context) {
    if (_loadError != null || _loadErrorText.isNotEmpty) {
      return ErrorView(
        message: _loadErrorText,
        error: _loadError,
        onRetry: () => unawaited(_retryLoad()),
      );
    }
    if (!_loaded) {
      return const LoadingView(label: '正在读取替换规则…');
    }
    return _buildForm(context);
  }

  Widget _textField({
    required Key key,
    required TextEditingController controller,
    required String label,
    String? hint,
    String? helper,
    FormFieldValidator<String>? validator,
  }) {
    return TextFormField(
      key: key,
      controller: controller,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 2,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _switchTile({
    required Key key,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      key: key,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: _saving || _deleting ? null : onChanged,
    );
  }

  Widget _buildForm(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<int> timeoutOptions = _timeoutOptions();
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: <Widget>[
          _textField(
            key: ReplaceEditPage.keyName,
            controller: _nameController,
            label: '名称',
            hint: '给规则起个名字',
            validator: (String? value) =>
                (value ?? '').trim().isEmpty ? '名称不能为空' : null,
          ),
          const SizedBox(height: 12),
          _textField(
            key: ReplaceEditPage.keyPattern,
            controller: _patternController,
            label: '匹配内容',
            hint: '要匹配的文字或正则表达式',
            validator: (String? value) =>
                (value ?? '').isEmpty ? '匹配内容不能为空' : null,
          ),
          const SizedBox(height: 12),
          _textField(
            key: ReplaceEditPage.keyReplacement,
            controller: _replacementController,
            label: '替换为',
            hint: '留空表示直接删除匹配内容',
          ),
          const SizedBox(height: 12),
          _textField(
            key: ReplaceEditPage.keyGroup,
            controller: _groupController,
            label: '分组（可空）',
            hint: '留空 = null（未分组）',
            helper: '实体字段 group；留空提交 null',
          ),
          const SizedBox(height: 20),
          Text('开关与作用域', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                _switchTile(
                  key: ReplaceEditPage.keyEnabled,
                  title: '启用',
                  subtitle: '关闭后不参与替换',
                  value: _isEnabled,
                  onChanged: (bool value) => setState(() => _isEnabled = value),
                ),
                const Divider(height: 1),
                _switchTile(
                  key: ReplaceEditPage.keyRegex,
                  title: '正则表达式',
                  subtitle: '按正则解释「匹配内容」',
                  value: _isRegex,
                  onChanged: (bool value) => setState(() => _isRegex = value),
                ),
                const Divider(height: 1),
                _switchTile(
                  key: ReplaceEditPage.keyScopeTitle,
                  title: '作用于标题',
                  subtitle: '章节标题也替换',
                  value: _scopeTitle,
                  onChanged: (bool value) =>
                      setState(() => _scopeTitle = value),
                ),
                const Divider(height: 1),
                _switchTile(
                  key: ReplaceEditPage.keyScopeContent,
                  title: '作用于正文',
                  subtitle: '正文替换',
                  value: _scopeContent,
                  onChanged: (bool value) =>
                      setState(() => _scopeContent = value),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _textField(
            key: ReplaceEditPage.keyScope,
            controller: _scopeController,
            label: '指定作用域（scope，可空）',
            hint: '留空 = null（不限制）',
            helper: '实体/契约字段 scope（上游 specific_scope）：仅对指定范围生效',
          ),
          const SizedBox(height: 12),
          _textField(
            key: ReplaceEditPage.keyExcludeScope,
            controller: _excludeScopeController,
            label: '排除作用域（excludeScope，可空）',
            hint: '留空 = null（不排除）',
            helper: '实体/契约字段 excludeScope（上游 exclude_scope）：排除范围',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: ReplaceEditPage.keyTimeout,
            initialValue: _timeoutMs,
            decoration: const InputDecoration(
              labelText: '超时（毫秒）',
              helperText: '正则匹配超过该时间则跳过本条规则',
              border: OutlineInputBorder(),
            ),
            items: <DropdownMenuItem<int>>[
              for (final int option in timeoutOptions)
                DropdownMenuItem<int>(value: option, child: Text('$option')),
            ],
            onChanged: _saving || _deleting
                ? null
                : (int? value) {
                    if (value != null) {
                      setState(() {
                        _timeoutMs = value;
                      });
                    }
                  },
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: ReplaceEditPage.keySave,
              onPressed: _saving || _deleting ? null : () => unawaited(_save()),
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? '保存中…' : '保存'),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                ListTile(
                  key: ReplaceEditPage.keyCopy,
                  leading: const Icon(Icons.copy_outlined),
                  title: const Text('复制规则 JSON'),
                  subtitle: const Text(
                    '把已保存的规则序列化到剪贴板（粘贴不可用，同 ReplaceEditScreen.ets 文件头 8）',
                  ),
                  onTap: _saving || _deleting
                      ? null
                      : () => unawaited(_copyRule()),
                ),
                if (widget.ruleId > 0) ...<Widget>[
                  const Divider(height: 1),
                  ListTile(
                    key: ReplaceEditPage.keyDelete,
                    leading: Icon(Icons.delete_outline, color: scheme.error),
                    title: Text('删除规则', style: TextStyle(color: scheme.error)),
                    subtitle: const Text('从替换规则表移除（二次确认）'),
                    onTap: _saving || _deleting
                        ? null
                        : () => unawaited(_confirmDelete()),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: ReplaceEditPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(widget.ruleId > 0 ? '编辑替换规则' : '新建替换规则'),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}
