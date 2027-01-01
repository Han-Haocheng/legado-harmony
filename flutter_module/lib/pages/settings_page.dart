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
//
// 路由入口（#527 settings 子路由深链）：/settings = 五面板总览（section=all，行为不变）；
// /settings/read、/settings/theme、/settings/other = SettingsPage(section: …) 单 section 页，
// 复用本文件既有面板（_GeneralPanel 固定实体 / _ThemePanel），只追加「当前端未开放」缺项提示，
// 不复制第二套设置 UI。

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

/// 设置命名路由 section（#527 settings 子路由深链）。
/// all = /settings 五面板总入口（默认，行为不变）；
/// read/theme/other = /settings/read、/settings/theme、/settings/other 三个深链页。
enum SettingsSection { all, read, theme, other }

/// 深链页缺项（只列 ArkTS 真源页面存在、但 Flutter 端无对应实体/专用能力的项，如实标注不硬造）。
const List<String> _kReadUnavailableItems = <String>[
  '护眼模式设置（护眼计划/时段，专用弹层）',
  '点击区域设置（九宫格点击动作分配，专用子页）',
  '自定义翻页按键（专用按键录入子页）',
];
const String _kReadUnavailableNote =
    'ArkTS 端这三项同样只是未移植占位（AppToast）；其余 ReadSettings 键位由上方 read 实体泛化面板完整读写（写后回读）。';

const List<String> _kThemeUnavailableItems = <String>[
  '自定义主题颜色（12 个颜色槽位专用编辑页）',
  '主题管理（主题设置快照导出/导入）',
];
const String _kThemeUnavailableNote =
    'appShell 其余外观键（导航动画、预见性返回手势、阅读界面共享元素动画、字体大小、显示状态栏、'
    '启用滑动时动画、导航布局、多栏布局、沉浸光感导航栏顶栏）本页无专用控件；'
    'Flutter 侧已有 appShell 实体读写，可在 /settings「通用」面板选 appShell 泛化编辑。';

const List<String> _kOtherUnavailableItems = <String>[
  '语言（界面多语言切换，无对应设置实体）',
  '规则订阅（独立规则订阅页）',
  '书籍保存位置（目录选择器）',
  '后台保活与电池优化（电池优化引导）',
  '直链上传规则（底部弹层）',
  '清除 WebView 数据（内置浏览器数据清除）',
];
const String _kOtherUnavailableNote =
    '全程响应耳机按键 / 耳机按键启动朗读 / 忽略音频焦点 属 readAloud 实体，对应 /settings「朗读」面板；'
    'defaultBookTreeUri 键可在上方 other 实体泛化面板直接读值，但无目录选择器。';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, this.section = SettingsSection.all});

  /// 深链 section；默认 all 保持 /settings 五面板行为不变。
  final SettingsSection section;

  @override
  Widget build(BuildContext context) {
    switch (section) {
      case SettingsSection.all:
        return _buildTabs();
      case SettingsSection.read:
        return _SectionPage(
          title: '阅读界面',
          unavailableItems: _kReadUnavailableItems,
          unavailableNote: _kReadUnavailableNote,
          child: const _GeneralPanel(initialEntity: 'read', lockEntity: true),
        );
      case SettingsSection.theme:
        return _SectionPage(
          title: '外观',
          unavailableItems: _kThemeUnavailableItems,
          unavailableNote: _kThemeUnavailableNote,
          child: const _ThemePanel(),
        );
      case SettingsSection.other:
        return _SectionPage(
          title: '高级',
          unavailableItems: _kOtherUnavailableItems,
          unavailableNote: _kOtherUnavailableNote,
          child: const _GeneralPanel(initialEntity: 'other', lockEntity: true),
        );
    }
  }

  Widget _buildTabs() {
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

/// 深链 section 页壳：标题 + 缺项提示（如有）+ 既有面板（复用，不另造设置 UI）。
/// 返回钮显式 leading BackButton（句柄 Key('btnSettingsSectionBack')，与画廊/崩溃报告页同口径）。
class _SectionPage extends StatelessWidget {
  const _SectionPage({
    required this.title,
    required this.child,
    required this.unavailableItems,
    required this.unavailableNote,
  });

  final String title;
  final Widget child;
  final List<String> unavailableItems;
  final String unavailableNote;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('btnSettingsSectionBack'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(title),
      ),
      body: Column(
        children: <Widget>[
          if (unavailableItems.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: _SettingsUnavailableNotice(
                items: unavailableItems,
                note: unavailableNote,
              ),
            ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// 深链页缺项提示：如实标注「当前端未开放」并列出缺项，不硬造、不假装。
class _SettingsUnavailableNotice extends StatelessWidget {
  const _SettingsUnavailableNotice({required this.items, required this.note});

  final List<String> items;
  final String note;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SingleChildScrollView(
      child: Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '当前端未开放（${items.length} 项）',
                key: const Key('settingsUnavailable'),
                style: theme.textTheme.labelLarge,
              ),
              const SizedBox(height: 4),
              for (final String item in items)
                Text('· $item', style: theme.textTheme.bodySmall),
              if (note.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(note, style: theme.textTheme.bodySmall),
              ],
            ],
          ),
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
  const _GeneralPanel({this.initialEntity = 'read', this.lockEntity = false});

  /// 初始实体：/settings 通用面板默认 'read'；深链 read/other section 固定到对应实体。
  final String initialEntity;

  /// true 时隐藏实体下拉（section 页只读写该实体）；false 保持 /settings 通用面板切换行为。
  final bool lockEntity;

  @override
  State<_GeneralPanel> createState() => _GeneralPanelState();
}

class _GeneralPanelState extends State<_GeneralPanel> {
  late String _entity;

  @override
  void initState() {
    super.initState();
    _entity = widget.initialEntity;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        if (!widget.lockEntity)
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
