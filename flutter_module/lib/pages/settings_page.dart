// settings_page.dart —— 设置页族（issue #518 B1 页族骨架；#527 B1.5-P1 设置字段面全铺开）。
//
// 功能点（新 UI 自由组织，M3；全部消费 B0 注册表现有 23 点，不新增能力点）：
//   1. 五面板：通用 settings.read/update、主题 settings.theme.get/set、
//      漫画 settings.manga.get/update、朗读 settings.readAloud.get/update、
//      单本 settings.readBookConfig/updateBookConfig；
//   2. 完整键位面：逐键渲染 get 返回 values 的全量键位，键名一律来自总线返回
//      （SettingsMethods.ets 字面量口径，不发明键名）；通用面板实体清单 =
//      SettingsMethods.ets ENTITY_NAMES 17 实体字面量；
//   3. 每键写后回读：写后以返回 values 对账同键，读数行进 settingsReadout 句柄
//      （Key('settingsReadout')），一致/不一致明示；
//   4. 单本面板可写键 = SettingsMethods.applyReadConfigPatch 实际处理的键
//      （kBookConfigWritableKeys）；信封元数据 present 与未被 patch 处理的键只读展示。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../main.dart' show kAppTheme;
import '../theme/app_theme.dart' show kAppThemeIndex;
import '../theme/color_presets.dart' show kPresetNames;

/// SettingsMethods.ets `ENTITY_NAMES` 字面量（只读真源，勿增删）。
const List<String> kSettingEntities = <String>[
  'appShell',
  'theme',
  'cover',
  'bookshelf',
  'read',
  'readAloud',
  'backup',
  'downloadCache',
  'other',
  'manga',
  'importBook',
  'bookExport',
  'changeSource',
  'lab',
  'translation',
  'homepage',
  'privateAccess',
];

/// SettingsMethods.ets `applyReadConfigPatch` 实际处理的单本键（= 可写面）。
const Set<String> kBookConfigWritableKeys = <String>{
  'reverseToc',
  'pageAnim',
  'reSegment',
  'imageStyle',
  'delTag',
  'ttsEngine',
  'splitLongChapter',
  'readSimulating',
  'mangaScrollMode',
  'mangaBackground',
  'fixedType',
  'translationMode',
  'playMode',
  'audioGain',
};

/// 「取消编辑」哨兵：与合法写入 null 区分。
class _NoChange {
  const _NoChange();
}

const _NoChange _kNoChange = _NoChange();

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('设置'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: <Widget>[
              Tab(text: '通用'),
              Tab(text: '主题'),
              Tab(text: '漫画'),
              Tab(text: '朗读'),
              Tab(text: '单本'),
            ],
          ),
        ),
        body: TabBarView(
          children: <Widget>[
            const _GeneralPanel(),
            const _ThemePanel(),
            _BusValuesPanel(
              readLabel: 'settings.manga.get',
              writeLabel: 'settings.manga.update',
              read: () async => _valuesOf(await BusHub.instance.client.settingsMangaGet()),
              write: (Map<String, Object?> patch) async =>
                  _valuesOf(await BusHub.instance.client.settingsMangaUpdate(patch: patch)),
            ),
            _BusValuesPanel(
              readLabel: 'settings.readAloud.get',
              writeLabel: 'settings.readAloud.update',
              read: () async => _valuesOf(await BusHub.instance.client.settingsReadAloudGet()),
              write: (Map<String, Object?> patch) async =>
                  _valuesOf(await BusHub.instance.client.settingsReadAloudUpdate(patch: patch)),
            ),
            const _BookConfigPanel(),
          ],
        ),
      ),
    );
  }
}

/// 面板读数行：设备点检句柄 Key('settingsReadout')（B1 版式原样保留）。
class _SettingsReadout extends StatelessWidget {
  const _SettingsReadout({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(text,
              key: const Key('settingsReadout'),
              style: Theme.of(context).textTheme.bodySmall),
        ),
      ),
    );
  }
}

String _fmt(Object? value) {
  if (value is Map) {
    return value.entries
        .map((MapEntry<Object?, Object?> e) => '${e.key}=${e.value}')
        .join(', ');
  }
  if (value is List) {
    return '[${value.join(', ')}]';
  }
  return value?.toString() ?? 'null';
}

Object? _parseScalar(String raw) {
  if (raw == 'true') {
    return true;
  }
  if (raw == 'false') {
    return false;
  }
  if (raw == 'null' || raw.isEmpty) {
    return null;
  }
  final int? asInt = int.tryParse(raw);
  if (asInt != null) {
    return asInt;
  }
  final double? asDouble = double.tryParse(raw);
  if (asDouble != null) {
    return asDouble;
  }
  return raw;
}

/// settings.*.get/set 信封 → values 平铺表。
Map<String, Object?> _valuesOf(Map<String, Object?> ack) {
  final Object? values = ack['values'];
  return values is Map ? Map<String, Object?>.from(values) : <String, Object?>{};
}

// ── 面板 1：通用设置（settings.read / settings.update，17 实体字面量）──────

class _GeneralPanel extends StatefulWidget {
  const _GeneralPanel();

  @override
  State<_GeneralPanel> createState() => _GeneralPanelState();
}

class _GeneralPanelState extends State<_GeneralPanel> {
  String _entity = 'read';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: <Widget>[
              Text('实体', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButton<String>(
                  value: _entity,
                  isExpanded: true,
                  items: kSettingEntities
                      .map((String entity) => DropdownMenuItem<String>(
                            value: entity,
                            child: Text(entity),
                          ))
                      .toList(),
                  onChanged: (String? entity) {
                    if (entity != null && entity != _entity) {
                      setState(() => _entity = entity);
                    }
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _BusValuesPanel(
            key: ValueKey<String>('general-$_entity'),
            readLabel: 'settings.read($_entity)',
            writeLabel: 'settings.update($_entity)',
            read: () async =>
                _valuesOf(await BusHub.instance.client.settingsRead(entity: _entity)),
            write: (Map<String, Object?> patch) async => _valuesOf(
                await BusHub.instance.client.settingsUpdate(entity: _entity, patch: patch)),
          ),
        ),
      ],
    );
  }
}

// ── 面板 2：主题（#527 批③ P3）─────────────────────────────────────────
// 预设选择与明暗模式切换单一入口 = AppThemeController（theme.set / appShell.update
// 后 notifyListeners 即时切换）；下方泛化键值编辑器保留 P1 原始读写口径。

class _ThemePanel extends StatelessWidget {
  const _ThemePanel();

  Future<void> _pickPreset(String name) async {
    final int index = kAppThemeIndex.indexOf(name);
    if (index < 0) {
      return;
    }
    await kAppTheme.setAppTheme('$index');
  }

  Future<void> _pickMode(String raw) async {
    await kAppTheme.setThemeMode(raw);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: kAppTheme,
      builder: (BuildContext context, _) => Column(
        children: <Widget>[
          _SettingsReadout(text: kAppTheme.readout),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final String name in kPresetNames)
                    ChoiceChip(
                      label: Text(name),
                      selected: (kAppTheme.appThemeIndexName) == name,
                      onSelected: (_) => unawaited(_pickPreset(name)),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final (String raw, String label) in const <(String, String)>[
                    ('0', '跟随系统'),
                    ('1', '亮'),
                    ('2', '暗'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: kAppTheme.themeModeRaw == raw,
                      onSelected: (_) => unawaited(_pickMode(raw)),
                    ),
                ],
              ),
            ),
          ),
          const Divider(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('theme 信封全键（P1 泛化读写）', style: TextStyle(fontSize: 12)),
            ),
          ),
          const Expanded(
            child: _BusValuesPanel(
              readLabel: 'settings.theme.get',
              writeLabel: 'settings.theme.set',
              read: _readThemeValues,
              write: _writeThemeValues,
            ),
          ),
        ],
      ),
    );
  }
}

Future<Map<String, Object?>> _readThemeValues() async =>
    _valuesOf(await BusHub.instance.client.settingsThemeGet());

Future<Map<String, Object?>> _writeThemeValues(Map<String, Object?> patch) async =>
    _valuesOf(await BusHub.instance.client.settingsThemeSet(patch: patch));

// ── 面板 5：单本阅读配置（settings.readBookConfig / settings.updateBookConfig）──
// 信封为平铺字段（present/reverseToc/...）；可写面 = kBookConfigWritableKeys。

class _BookConfigPanel extends StatefulWidget {
  const _BookConfigPanel();

  @override
  State<_BookConfigPanel> createState() => _BookConfigPanelState();
}

class _BookConfigPanelState extends State<_BookConfigPanel> {
  String _bookUrl = '';

  Future<void> _pickBook() async {
    try {
      final List<Map<String, Object?>> books = await BusHub.instance.client.shelfListBooks();
      if (!mounted) {
        return;
      }
      final String? picked = await showModalBottomSheet<String>(
        context: context,
        builder: (BuildContext sheetContext) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: books
                .map((Map<String, Object?> book) => ListTile(
                      title: Text((book['name'] as String?) ?? '(无名)'),
                      subtitle: Text((book['bookUrl'] as String?) ?? ''),
                      onTap: () =>
                          Navigator.of(sheetContext).pop((book['bookUrl'] as String?) ?? ''),
                    ))
                .toList(),
          ),
        ),
      );
      if (picked == null || picked.isEmpty || !mounted) {
        return;
      }
      setState(() => _bookUrl = picked);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('shelf.listBooks 失败：$error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  _bookUrl.isEmpty ? 'bookUrl：未选择（shelf.listBooks）' : 'bookUrl：$_bookUrl',
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: _pickBook,
                child: const Text('选择书籍'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _bookUrl.isEmpty
              ? const Center(child: Text('先选择一本书，再读写其单本阅读配置'))
              : _BusValuesPanel(
                  key: ValueKey<String>('bookConfig-$_bookUrl'),
                  readLabel: 'settings.readBookConfig',
                  writeLabel: 'settings.updateBookConfig',
                  read: () =>
                      BusHub.instance.client.settingsReadBookConfig(bookUrl: _bookUrl),
                  write: (Map<String, Object?> patch) =>
                      BusHub.instance.client.settingsUpdateBookConfig(bookUrl: _bookUrl, patch: patch),
                  writable: (String key) => kBookConfigWritableKeys.contains(key),
                ),
        ),
      ],
    );
  }
}

// ── 键位面通用面板：读 = get 返回 values；写 = 单键 patch；写后回读对账 ─────

class _BusValuesPanel extends StatefulWidget {
  const _BusValuesPanel({
    super.key,
    required this.readLabel,
    required this.writeLabel,
    required this.read,
    required this.write,
    this.writable,
  });

  final String readLabel;
  final String writeLabel;
  final Future<Map<String, Object?>> Function() read;
  final Future<Map<String, Object?>> Function(Map<String, Object?> patch) write;

  /// 返回 false 的键只读展示（null = 全部可写）。
  final bool Function(String key)? writable;

  @override
  State<_BusValuesPanel> createState() => _BusValuesPanelState();
}

class _BusValuesPanelState extends State<_BusValuesPanel> {
  Map<String, Object?> _values = const <String, Object?>{};
  String _readout = '读取中…';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  bool _keyWritable(String key) => widget.writable?.call(key) ?? true;

  Future<void> _refresh() async {
    try {
      final Map<String, Object?> values = await widget.read();
      if (!mounted) {
        return;
      }
      setState(() {
        _values = values;
        _readout = '${widget.readLabel} ok: keys=${values.length}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _readout = '${widget.readLabel} 失败：$error');
    }
  }

  Future<void> _writeKey(String key, Object? value) async {
    setState(() => _busy = true);
    try {
      final Map<String, Object?> fresh =
          await widget.write(<String, Object?>{key: value});
      if (!mounted) {
        return;
      }
      final Object? after = fresh[key];
      final bool same = _fmt(value) == _fmt(after);
      setState(() {
        _values = fresh;
        _readout = '${widget.writeLabel} ok: $key -> ${_fmt(value)} | 回读=${_fmt(after)}'
            '${same ? '（一致）' : '（不一致！）'}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _readout = '${widget.writeLabel} 失败：$error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _editAndWrite(String key) async {
    final Object? result = await _editValue(context, key, _values[key]);
    if (!mounted || identical(result, _kNoChange)) {
      return;
    }
    await _writeKey(key, result);
  }

  @override
  Widget build(BuildContext context) {
    final List<String> keys = _values.keys.toList()..sort();
    return Column(
      children: <Widget>[
        _SettingsReadout(text: _readout),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: <Widget>[
              TextButton(
                onPressed: _busy ? null : () => unawaited(_refresh()),
                child: Text('刷新（${widget.readLabel}）'),
              ),
            ],
          ),
        ),
        Expanded(
          child: keys.isEmpty
              ? const Center(child: Text('无键位（get 返回为空）'))
              : ListView.builder(
                  itemCount: keys.length,
                  itemBuilder: (BuildContext context, int index) {
                    final String key = keys[index];
                    final bool writable = _keyWritable(key);
                    return ListTile(
                      dense: true,
                      enabled: !_busy,
                      title: Text(key),
                      subtitle: Text(_fmt(_values[key])),
                      trailing: Icon(
                          writable ? Icons.edit_outlined : Icons.lock_outline,
                          size: 18),
                      onTap: (!_busy && writable)
                          ? () => unawaited(_editAndWrite(key))
                          : null,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ── 键值编辑对话框：bool→开关；int/double/string/null→文本；List→逗号分隔 ──

Future<Object?> _editValue(BuildContext context, String key, Object? current) {
  return showDialog<Object?>(
    context: context,
    builder: (BuildContext dialogContext) =>
        _ValueEditorDialog(keyName: key, current: current),
  );
}

class _ValueEditorDialog extends StatefulWidget {
  const _ValueEditorDialog({required this.keyName, required this.current});

  final String keyName;
  final Object? current;

  @override
  State<_ValueEditorDialog> createState() => _ValueEditorDialogState();
}

class _ValueEditorDialogState extends State<_ValueEditorDialog> {
  late final TextEditingController _controller;
  late bool _boolValue;

  @override
  void initState() {
    super.initState();
    final Object? current = widget.current;
    _boolValue = current is bool ? current : false;
    _controller = TextEditingController(
      text: current is List
          ? current.join(',')
          : (current?.toString() ?? ''),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Object? _parsedValue() {
    final String raw = _controller.text.trim();
    if (widget.current is List) {
      return raw
          .split(',')
          .map((String part) => part.trim())
          .where((String part) => part.isNotEmpty)
          .toList();
    }
    return _parseScalar(raw);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.current is bool) {
      return AlertDialog(
        title: Text(widget.keyName),
        content: SwitchListTile(
          title: Text('bool 值：$_boolValue'),
          value: _boolValue,
          onChanged: (bool value) => setState(() => _boolValue = value),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(_kNoChange),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_boolValue),
            child: const Text('写入'),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(widget.keyName),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: '新值',
          hintText: widget.current is List
              ? '逗号分隔 string[]'
              : 'int / double / string；写 null 输入 null',
          border: const OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(_kNoChange),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_parsedValue()),
          child: const Text('写入'),
        ),
      ],
    );
  }
}
