// settings_page.dart —— 设置页族（issue #518 B1 第二批）。
//
// 功能点（新 UI 自由组织，M3；全部走 B0 注册表，不新增能力点）：
//   1. settings.read / settings.update：通用设置（entity 自选）键值表读改写；
//   2. settings.theme.get / settings.theme.set：主题设置读写；
//   3. settings.manga.get / settings.manga.update、settings.readAloud.get / settings.readAloud.update；
//   4. settings.readBookConfig / settings.updateBookConfig：单本书阅读配置读改写
//      （信封为平铺字段：present/reverseToc/pageAnim/...，见 SettingsMethods.readConfigPayload）；
//   5. 每个面板写后回读（update 返回值里的目标键 == 写入值），回读结果进面板读数行。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('设置'),
          bottom: const TabBar(
            tabs: <Widget>[
              Tab(text: '通用'),
              Tab(text: '主题/漫画/朗读'),
              Tab(text: '单本配置'),
            ],
          ),
        ),
        body: const TabBarView(
          children: <Widget>[
            _GeneralPanel(),
            _EntityPanels(),
            _BookConfigPanel(),
          ],
        ),
      ),
    );
  }
}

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
          child: Text(text, key: const Key('settingsReadout'),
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

// ── 面板 1：通用设置（settings.read / settings.update）───────────────────────

class _GeneralPanel extends StatefulWidget {
  const _GeneralPanel();

  @override
  State<_GeneralPanel> createState() => _GeneralPanelState();
}

class _GeneralPanelState extends State<_GeneralPanel> {
  final TextEditingController _entityCtl = TextEditingController(text: 'read');
  final TextEditingController _keyCtl = TextEditingController();
  final TextEditingController _valueCtl = TextEditingController();
  String _readout = '尚未读取';
  Map<String, Object?> _values = const <String, Object?>{};
  bool _busy = false;

  @override
  void dispose() {
    _entityCtl.dispose();
    _keyCtl.dispose();
    _valueCtl.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    setState(() => _busy = true);
    try {
      final String entity = _entityCtl.text.trim();
      final Map<String, Object?> ack =
          await BusHub.instance.client.settingsRead(entity: entity);
      final Object? values = ack['values'];
      setState(() {
        _values = values is Map ? Map<String, Object?>.from(values) : <String, Object?>{};
        _readout = 'settings.read ok: entity=$entity keys=${_values.length}';
      });
    } on BusException catch (error) {
      setState(() => _readout = 'settings.read 失败：$error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _update() async {
    final String entity = _entityCtl.text.trim();
    final String key = _keyCtl.text.trim();
    if (key.isEmpty) {
      setState(() => _readout = 'settings.update 需要非空 key');
      return;
    }
    setState(() => _busy = true);
    final Object? parsed = _parseScalar(_valueCtl.text.trim());
    try {
      await BusHub.instance.client.settingsUpdate(
        entity: entity,
        patch: <String, Object?>{key: parsed},
      );
      final Map<String, Object?> readback =
          await BusHub.instance.client.settingsRead(entity: entity);
      final Object? after = (readback['values'] as Map?)?[key];
      final bool same = parsed.toString() == after?.toString();
      setState(() {
        _readout = 'settings.update ok: $key -> ${_fmt(parsed)} | 回读=${_fmt(after)}'
            '${same ? '（一致）' : '（不一致！）'}';
      });
      await _read();
    } on BusException catch (error) {
      setState(() => _readout = 'settings.update 失败：$error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> keys = _values.keys.toList()..sort();
    return Column(
      children: <Widget>[
        _SettingsReadout(text: _readout),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(width: 160, child: TextField(
                controller: _entityCtl,
                decoration: const InputDecoration(
                    labelText: 'entity', border: OutlineInputBorder(), isDense: true),
              )),
              FilledButton(onPressed: _busy ? null : () => unawaited(_read()), child: const Text('读取')),
              SizedBox(width: 160, child: TextField(
                controller: _keyCtl,
                decoration: const InputDecoration(
                    labelText: 'key', border: OutlineInputBorder(), isDense: true),
              )),
              SizedBox(width: 200, child: TextField(
                controller: _valueCtl,
                decoration: const InputDecoration(
                    labelText: 'value（true/false/int/float/串）',
                    border: OutlineInputBorder(), isDense: true),
              )),
              FilledButton.tonal(onPressed: _busy ? null : () => unawaited(_update()), child: const Text('写入并回读')),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: keys
                .map((String key) => ListTile(
                      dense: true,
                      title: Text(key),
                      subtitle: Text(_fmt(_values[key])),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}

// ── 面板 2：theme / manga / readAloud 三段 get + set/update ─────────────────

class _EntityPanels extends StatefulWidget {
  const _EntityPanels();

  @override
  State<_EntityPanels> createState() => _EntityPanelsState();
}

class _EntityPanelsState extends State<_EntityPanels> {
  final Map<String, Map<String, Object?>> _states = <String, Map<String, Object?>>{};
  final Map<String, String> _readouts = <String, String>{};
  final TextEditingController _keyCtl = TextEditingController();
  final TextEditingController _valueCtl = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh('theme'));
    unawaited(_refresh('manga'));
    unawaited(_refresh('readAloud'));
  }

  @override
  void dispose() {
    _keyCtl.dispose();
    _valueCtl.dispose();
    super.dispose();
  }

  Future<void> _refresh(String entity) async {
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> ack;
      if (entity == 'theme') {
        ack = await bus.settingsThemeGet();
      } else if (entity == 'manga') {
        ack = await bus.settingsMangaGet();
      } else {
        ack = await bus.settingsReadAloudGet();
      }
      final Object? values = ack['values'];
      setState(() {
        _states[entity] = values is Map ? Map<String, Object?>.from(values) : <String, Object?>{};
        _readouts[entity] = '$entity get ok: keys=${_states[entity]!.length}';
      });
    } on BusException catch (error) {
      setState(() => _readouts[entity] = '$entity get 失败：$error');
    }
  }

  Future<void> _write(String entity) async {
    final String key = _keyCtl.text.trim();
    if (key.isEmpty) {
      setState(() => _readouts[entity] = '$entity 写入需要非空 key');
      return;
    }
    setState(() => _busy = true);
    final Object? parsed = _parseScalar(_valueCtl.text.trim());
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> ack;
      if (entity == 'theme') {
        ack = await bus.settingsThemeSet(patch: <String, Object?>{key: parsed});
      } else if (entity == 'manga') {
        ack = await bus.settingsMangaUpdate(patch: <String, Object?>{key: parsed});
      } else {
        ack = await bus.settingsReadAloudUpdate(patch: <String, Object?>{key: parsed});
      }
      final Object? after = (ack['values'] as Map?)?[key];
      final bool same = parsed.toString() == after?.toString();
      setState(() {
        _readouts[entity] = '$entity 写 ok: $key -> ${_fmt(parsed)} | 回读=${_fmt(after)}'
            '${same ? '（一致）' : '（不一致！）'}';
      });
      await _refresh(entity);
    } on BusException catch (error) {
      setState(() => _readouts[entity] = '$entity 写失败：$error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _section(String entity) {
    final Map<String, Object?> values = _states[entity] ?? const <String, Object?>{};
    final List<String> keys = values.keys.toList()..sort();
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(_readouts[entity] ?? '$entity：读取中…',
                key: Key('readout-$entity'), style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Row(children: <Widget>[
              TextButton(onPressed: _busy ? null : () => unawaited(_refresh(entity)),
                  child: Text('刷新 $entity')),
            ]),
            ...keys.map((String key) => ListTile(
                  dense: true,
                  title: Text(key),
                  subtitle: Text(_fmt(values[key])),
                )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(width: 160, child: TextField(
                controller: _keyCtl,
                decoration: const InputDecoration(
                    labelText: 'key', border: OutlineInputBorder(), isDense: true),
              )),
              SizedBox(width: 200, child: TextField(
                controller: _valueCtl,
                decoration: const InputDecoration(
                    labelText: 'value', border: OutlineInputBorder(), isDense: true),
              )),
              FilledButton.tonal(onPressed: _busy ? null : () => unawaited(_write('theme')),
                  child: const Text('写入 theme')),
              FilledButton.tonal(onPressed: _busy ? null : () => unawaited(_write('manga')),
                  child: const Text('写入 manga')),
              FilledButton.tonal(onPressed: _busy ? null : () => unawaited(_write('readAloud')),
                  child: const Text('写入 readAloud')),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: <Widget>[
              _section('theme'),
              _section('manga'),
              _section('readAloud'),
            ],
          ),
        ),
      ],
    );
  }
}

// ── 面板 3：单本阅读配置（settings.readBookConfig / settings.updateBookConfig）──
// 信封为平铺字段（present/reverseToc/pageAnim/...），写后按同键回读对账。

class _BookConfigPanel extends StatefulWidget {
  const _BookConfigPanel();

  @override
  State<_BookConfigPanel> createState() => _BookConfigPanelState();
}

class _BookConfigPanelState extends State<_BookConfigPanel> {
  final TextEditingController _urlCtl = TextEditingController();
  final TextEditingController _keyCtl = TextEditingController(text: 'reverseToc');
  final TextEditingController _valueCtl = TextEditingController();
  String _readout = '输入 bookUrl 读取';
  Map<String, Object?> _config = const <String, Object?>{};
  bool _busy = false;

  @override
  void dispose() {
    _urlCtl.dispose();
    _keyCtl.dispose();
    _valueCtl.dispose();
    super.dispose();
  }

  Future<void> _pickBook() async {
    try {
      final List<Map<String, Object?>> books = await BusHub.instance.client.shelfListBooks();
      if (!mounted) {
        return;
      }
      final String? picked = await showModalBottomSheet<String>(
        context: context,
        builder: (BuildContext context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: books
                .map((Map<String, Object?> b) => ListTile(
                      title: Text((b['name'] as String?) ?? ''),
                      subtitle: Text((b['bookUrl'] as String?) ?? ''),
                      onTap: () => Navigator.of(context).pop((b['bookUrl'] as String?) ?? ''),
                    ))
                .toList(),
          ),
        ),
      );
      if (picked != null && picked.isNotEmpty) {
        _urlCtl.text = picked;
        await _read();
      }
    } on BusException catch (error) {
      setState(() => _readout = 'shelf.listBooks 失败：$error');
    }
  }

  Future<void> _read() async {
    final String url = _urlCtl.text.trim();
    if (url.isEmpty) {
      setState(() => _readout = '需要 bookUrl');
      return;
    }
    setState(() => _busy = true);
    try {
      final Map<String, Object?> ack =
          await BusHub.instance.client.settingsReadBookConfig(bookUrl: url);
      setState(() {
        _config = Map<String, Object?>.from(ack);
        _readout = 'readBookConfig ok: keys=${_config.length}';
      });
    } on BusException catch (error) {
      setState(() => _readout = 'readBookConfig 失败：$error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _write() async {
    final String url = _urlCtl.text.trim();
    final String key = _keyCtl.text.trim();
    if (url.isEmpty || key.isEmpty) {
      setState(() => _readout = 'updateBookConfig 需要 bookUrl 与 key');
      return;
    }
    setState(() => _busy = true);
    final Object? parsed = _parseScalar(_valueCtl.text.trim());
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.settingsUpdateBookConfig(
        bookUrl: url,
        patch: <String, Object?>{key: parsed},
      );
      final Object? after = ack[key];
      final bool same = parsed.toString() == after?.toString();
      setState(() {
        _readout = 'updateBookConfig ok: $key -> ${_fmt(parsed)} | 回读=${_fmt(after)}'
            '${same ? '（一致）' : '（不一致！）'}';
      });
      await _read();
    } on BusException catch (error) {
      setState(() => _readout = 'updateBookConfig 失败：$error');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<String> keys = _config.keys.toList()..sort();
    return Column(
      children: <Widget>[
        _SettingsReadout(text: _readout),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(width: 260, child: TextField(
                controller: _urlCtl,
                decoration: const InputDecoration(
                    labelText: 'bookUrl', border: OutlineInputBorder(), isDense: true),
              )),
              OutlinedButton(onPressed: _busy ? null : () => unawaited(_pickBook()),
                  child: const Text('从书架选')),
              FilledButton(onPressed: _busy ? null : () => unawaited(_read()), child: const Text('读取')),
              SizedBox(width: 140, child: TextField(
                controller: _keyCtl,
                decoration: const InputDecoration(
                    labelText: 'key', border: OutlineInputBorder(), isDense: true),
              )),
              SizedBox(width: 180, child: TextField(
                controller: _valueCtl,
                decoration: const InputDecoration(
                    labelText: 'value', border: OutlineInputBorder(), isDense: true),
              )),
              FilledButton.tonal(onPressed: _busy ? null : () => unawaited(_write()),
                  child: const Text('写入并回读')),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            children: keys
                .map((String key) => ListTile(
                      dense: true,
                      title: Text(key),
                      subtitle: Text(_fmt(_config[key])),
                    ))
                .toList(),
          ),
        ),
      ],
    );
  }
}
