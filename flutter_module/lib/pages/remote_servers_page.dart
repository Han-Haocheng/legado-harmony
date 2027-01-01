// remote_servers_page.dart —— 远程服务器管理屏（#527 迁移批；消费 remoteServer.list / save / delete +
// settings.read / update(importBook) 当前服务器；registry 129）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/import/RemoteBookScreen.ets（本屏唯一 ArkTS 源文件；import/ 目录仅
//     ImportBookScreen.ets 与 RemoteBookScreen.ets，无 remote/ 子目录、无 ServerConfig/ViewModel 文件）
//   + data/repository/ImportBookSettingsRepository.ets（currentSettings / update(remoteServerId)）
//   + help/config/settings/ImportBookSettings.ets（remoteServerId:number，默认 0）
//   + ui/main/MainNavKey.ets:39 ROUTE_IMPORT_REMOTE='import/remote'（:281-286 RemoteBookParam 无字段）
// 契约：entry/src/main/ets/bridge/methods/BookMethods.ets（批 1c 读 + 批 3c 写）
//   remoteServer.list(limit?, cursor?) → {items:[{id,name,type,config,sortNumber}],total,nextCursor}
//     （BusPage.ets：limit 默认 50、cursor 为不透明串原样回传；行按 servers 表 sortNumber ASC）
//   remoteServer.save(server:object) → Server（name 去空白非空后原样落库；type 缺省/仅 WEBDAV；
//     config 只收 string|null；id 缺省 Date.now()；sortNumber 缺省 0；传既有 id 走 INSERT OR REPLACE）
//   remoteServer.delete(server:object) → {removed}（按主键 id 判存在删除；server 其它字段不参与）
//   行内 config 为 WebDAV 配置 JSON（含凭据）；契约头注「Flutter 侧不得直接显示/回显」
//     （同批 1b cloudTts.list 口径）→ 本页不显示、不落读数行/日志，仅编辑留空时内存原样回传。
//   当前服务器：settings.read(entity='importBook').values['remoteServerId'] /
//     settings.update(entity='importBook', patch:{remoteServerId})（批 3c 说明：remoteServer.select
//     由既有 settings 面覆盖，不另开契约点）。
//   Dart typed client 见 bus_typed.g.dart 的 remoteServerList / remoteServerSave /
//   remoteServerDelete 与 settingsRead / settingsUpdate（生成物只读，禁手改）。
// 路由：MainNavKey.ets:39 ROUTE_IMPORT_REMOTE='import/remote' → main.dart 命名路由 /import/remote
//   （无路由参数；MainNavKey.ets:284-286 RemoteBookParam 无字段）。
//
// 功能点映射（ArkTS RemoteBookScreen.ets → Flutter）：
//   1. 顶栏：返回 + 标题「导入远程书籍」；ArkTS 顶栏右侧「服务器」入口打开服务器 sheet，Flutter 改为
//      服务器管理卡片常驻页面（新 UI 自由组织，功能点不变：列表/新增/编辑/删除/选择都在同一屏）。
//   2. 当前服务器：「当前服务器：<name>」；selectedId 读回 settings.read(importBook).values
//      ['remoteServerId']（默认 0）；找不到对应服务器显示「未选择」（同 ArkTS currentName()）。
//   3. 服务器列表：remoteServer.list 按 nextCursor 逐页拉全（limit=50；同 ArkTS flowServers 整表语义）；
//      行显示 name + meta（type + 选中时 ' · 当前'）+ 凭据态（config 非空→「凭据：已配置（不显示值）」，
//      否则「凭据：未配置」）；凭据原值（config）不显示、不进读数行。
//   4. 选择当前服务器：点行 → selectedId=server.id → settings.update(importBook,{remoteServerId}) →
//      以回包 values.remoteServerId 对账（一致/不一致进读数行 + SnackBar）；同 ArkTS selectServer
//      （settings 写失败只提示，不回滚内存选中态；ArkTS 记 Logger.warn）。
//   5. 新增/编辑表单（底部半模态，对应 ArkTS configSheet）：「新增」/「编辑」→ 名称 + WebDAV 配置
//      文本域（JSON：url / userName / password）；名称 trim 为空提示「服务器名称不能为空」且不关表单；
//      保存构造 server={id,name,type:'WEBDAV',config}：id 编辑沿用原 id、新增 Date.now()
//      （DateTime.now().millisecondsSinceEpoch）；name 发 trim 后值（同 ArkTS saveDraft）；
//      type 固定 WEBDAV；sortNumber 不传（桥缺省 0，同 ArkTS new Server() 默认）；
//      config：新增发输入串（空→''，同 ArkTS draftConfig 默认 ''）；编辑不回显已存 config，输入留空
//      = 保留原 config（仅内存持有并原样回传），填写=替换，另有「清除已存配置」开关（等价 ArkTS
//      清空文本域保存 ''）；保存成功 → 重读 list → 关表单 → 提示
//      「已保存」；失败留在表单内联报错（含 arktsCode），同 ArkTS 编辑面板不关闭。
//   6. 删除：行内「删除」直删（同 ArkTS 无确认弹窗）→ remoteServer.delete(server:{id}) → removed=1
//      「已删除」/ removed=0「未找到该服务器（removed=0），已刷新列表」→ 重读 list；删的是当前服务器
//      时 selectedId=0（同 ArkTS），随后 reload 再读 settings（显示仍为「未选择」）。
//   7. 远程书列表 / 下载 / 导入（ArkTS 功能点 6–10）：ArkTS 真源如实标注不可用（RemoteBookManager /
//      RemoteBookWebDav 未移植）→ Flutter 同卡原样展示标题 + 说明，不造按钮、不调用未注册的
//      book.importRemote。
//   8. 空/加载/失败：P6 LoadingView（「正在读取服务器…」）/ EmptyState（「还没有服务器。点「新增」填
//      名称与 WebDAV 配置（账号/密码/地址）。」）/ ErrorView（「读取服务器失败：<message>」+
//      BusException.arktsCode 展示 + retry 重拉）；boot 失败同其它页（ErrorView 重试 ensureConnected）。
//   9. 读数行 remoteServersReadout：phase / 服务器已加载数与 total / 分页页数 / 当前服务器 id 与
//      name / 凭据判定口径 / 最近一次操作；不含 config。
//
// 设备点检句柄：remoteServersReadout / remoteServersBack / remoteServersList / remoteServersCurrentCard /
//   remoteServersCurrent / remoteServersSettingsWarning / remoteServersServerCard / remoteServersAdd /
//   remoteServersReloading / remoteServersUnavailableCard / remoteServersUnavailable /
//   remoteServersRow-<id> / remoteServersName-<id> / remoteServersMeta-<id> /
//   remoteServersCredential-<id> / remoteServersEdit-<id> / remoteServersDelete-<id>；
//   remoteServerEditor / remoteServerEditorTitle / remoteServerNameField / remoteServerConfigField /
//   remoteServerConfigClear / remoteServerEditorError / remoteServerEditorCancel / remoteServerEditorSave；
//   空/加载/失败复用 P6 自带句柄（keyEmptyState / keyLoadingView / keyErrorView*）。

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
const int _kRemoteServerPageLimit = 50;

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

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

/// remoteServer.list / remoteServer.save 的一行（契约 {id,name,type,config,sortNumber} 中本页消费的字段）。
/// config（WebDAV 配置 JSON，含凭据）不显示、不进读数行/日志，仅编辑留空时原样回传保留。
class _ServerRow {
  const _ServerRow({
    required this.id,
    required this.name,
    required this.type,
    required this.config,
  });

  factory _ServerRow.fromMap(Map<String, Object?> map) {
    return _ServerRow(
      id: _asInt(map['id']),
      name: _asString(map['name']),
      type: _asString(map['type']),
      config: _asString(map['config']),
    );
  }

  final int id;
  final String name;
  final String type;

  /// 仅用于 config 非空判定（凭据态）与编辑留空时原样回传；不渲染、不入读数行。
  final String config;

  String get credentialLabel =>
      config.isNotEmpty ? '凭据：已配置（不显示值）' : '凭据：未配置';
}

/// 编辑表单提交值（名称 + config 输入文本；已存 config 不回显）。
class _ServerDraft {
  const _ServerDraft({
    required this.name,
    required this.configText,
    required this.clearConfig,
  });

  final String name;
  final String configText;

  /// 编辑时显式清除已存 config（等价 ArkTS 清空文本域保存空串；不回显口径下的显式入口）。
  final bool clearConfig;
}

/// 服务器新增/编辑半模态（对应 ArkTS configSheet：名称 + WebDAV 配置文本域）。
class _RemoteServerEditorSheet extends StatefulWidget {
  const _RemoteServerEditorSheet({
    required this.existing,
    required this.onSubmit,
  });

  /// null = 新增；非 null = 编辑该行（id 沿用原 id）。
  final _ServerRow? existing;

  /// 返回 null 表示成功；非 null 为错误文案（由页面拼好 arktsCode）。
  final Future<String?> Function(_ServerDraft draft) onSubmit;

  @override
  State<_RemoteServerEditorSheet> createState() =>
      _RemoteServerEditorSheetState();
}

class _RemoteServerEditorSheetState extends State<_RemoteServerEditorSheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );

  /// 已存 config 不回显（契约头注：Flutter 侧不得直接显示/回显配置串）；编辑时留空=保留原配置。
  final TextEditingController _configController = TextEditingController();

  bool _clearConfig = false;
  bool _saving = false;
  String _errorText = '';

  @override
  void dispose() {
    _nameController.dispose();
    _configController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    // ArkTS saveDraft：名称 trim 后为空提示「服务器名称不能为空」且不关面板。
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _errorText = '服务器名称不能为空';
      });
      return;
    }
    setState(() {
      _saving = true;
      _errorText = '';
    });
    final String? error = await widget.onSubmit(
      _ServerDraft(
        name: name,
        configText: _configController.text,
        clearConfig: _clearConfig,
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
          key: const Key('remoteServerEditor'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              isEdit ? '编辑服务器' : '新增服务器',
              key: const Key('remoteServerEditorTitle'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('remoteServerNameField'),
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
              key: const Key('remoteServerConfigField'),
              controller: _configController,
              enabled: !_saving,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                isDense: true,
                labelText: 'WebDAV 配置（JSON：url / userName / password）',
                alignLabelWithHint: true,
                helperText: isEdit
                    ? (_clearConfig
                        ? '已标记清除：保存后 config 置空（填写配置则改用输入串）'
                        : '留空保留原配置（不回显已存凭据）；填写则替换')
                    : 'WebDAV 配置 JSON 串（可留空）',
                border: const OutlineInputBorder(),
              ),
            ),
            if (isEdit && widget.existing!.config.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('remoteServerConfigClear'),
                  onPressed: _saving
                      ? null
                      : () {
                          setState(() {
                            _clearConfig = !_clearConfig;
                          });
                        },
                  child: Text(_clearConfig ? '取消清除（保留原配置）' : '清除已存配置'),
                ),
              ),
            if (_errorText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _errorText,
                key: const Key('remoteServerEditorError'),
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
                  key: const Key('remoteServerEditorCancel'),
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('remoteServerEditorSave'),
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

class RemoteServersPage extends StatefulWidget {
  const RemoteServersPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('remoteServersReadout');
  static const Key keyBack = Key('remoteServersBack');
  static const Key keyList = Key('remoteServersList');
  static const Key keyCurrentCard = Key('remoteServersCurrentCard');
  static const Key keyCurrent = Key('remoteServersCurrent');
  static const Key keySettingsWarning = Key('remoteServersSettingsWarning');
  static const Key keyServerCard = Key('remoteServersServerCard');
  static const Key keyAdd = Key('remoteServersAdd');
  static const Key keyReloading = Key('remoteServersReloading');
  static const Key keyUnavailableCard = Key('remoteServersUnavailableCard');
  static const Key keyUnavailable = Key('remoteServersUnavailable');

  @override
  State<RemoteServersPage> createState() => _RemoteServersPageState();
}

class _RemoteServersPageState extends State<RemoteServersPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<_ServerRow> _servers = <_ServerRow>[];
  int _total = 0;
  int _pages = 0;
  int _selectedId = 0;
  bool _loading = false;
  BusException? _listError;
  String _listErrorText = '';
  String _settingsWarning = '';
  int _epoch = 0;
  final Set<int> _deleting = <int>{};
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  /// boot 门（同 shelf/book/rss 页）：ensureConnected 幂等；ready 后才调 remoteServer.list。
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
      _loading = false;
    });
    await _boot();
  }

  /// 整表重读：remoteServer.list 按 nextCursor 逐页拉全（limit=50），同 ArkTS load()/flowServers；
  /// 读服务器后读 settings.read(importBook).values['remoteServerId']（失败仅记警示、保持原 selectedId，
  /// 同 ArkTS load() 内层 try/catch + Logger.warn）。
  Future<void> _reload() async {
    _epoch += 1;
    final int epoch = _epoch;
    setState(() {
      _loading = true;
      _listError = null;
      _listErrorText = '';
    });
    try {
      final List<_ServerRow> all = <_ServerRow>[];
      String? cursor;
      int total = 0;
      int pages = 0;
      while (true) {
        final Map<String, Object?> page = await BusHub.instance.client
            .remoteServerList(limit: _kRemoteServerPageLimit, cursor: cursor);
        final List<_ServerRow> parsed = BusClient.asMapList(page['items'])
            .map(_ServerRow.fromMap)
            .toList();
        all.addAll(parsed);
        total = _asInt(page['total']);
        pages += 1;
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null) {
          break;
        }
      }
      if (!mounted || epoch != _epoch) {
        return;
      }
      int selectedId = _selectedId;
      String settingsWarning = '';
      try {
        final Map<String, Object?> resp = await BusHub.instance.client
            .settingsRead(entity: 'importBook');
        final Map<String, Object?> values = BusClient.asMap(
          resp['values'],
        );
        selectedId = _asInt(values['remoteServerId']);
      } on BusException catch (error) {
        settingsWarning =
            'settings.read(importBook) 失败（${error.arktsCode}）：${error.message}';
      } catch (error) {
        settingsWarning = 'settings.read(importBook) 失败：$error';
      }
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _servers = all;
        _total = total;
        _pages = pages;
        _selectedId = selectedId;
        _settingsWarning = settingsWarning;
        _loading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
        _listError = error;
        _listErrorText = '读取服务器失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
        _listError = null;
        _listErrorText = '读取服务器失败：$error';
      });
    }
  }

  /// ArkTS currentName()：按 selectedId 在已加载服务器里找 name，找不到返回「未选择」。
  String _currentName() {
    for (final _ServerRow server in _servers) {
      if (server.id == _selectedId) {
        return server.name;
      }
    }
    return '未选择';
  }

  /// 选择当前服务器（同 ArkTS selectServer）：selectedId 先改；落库走 settings.update(importBook)
  /// 的 remoteServerId 键，回包 values 对账；失败只提示，不回滚内存选中态。
  Future<void> _selectServer(_ServerRow server) async {
    setState(() {
      _selectedId = server.id;
      _lastAction = '选择服务器 id=${server.id} name=${server.name}';
    });
    try {
      final Map<String, Object?> resp = await BusHub.instance.client
          .settingsUpdate(
            entity: 'importBook',
            patch: <String, Object?>{'remoteServerId': server.id},
          );
      final Map<String, Object?> values = BusClient.asMap(resp['values']);
      final int saved = _asInt(values['remoteServerId']);
      if (!mounted) {
        return;
      }
      setState(() {
        _settingsWarning = '';
        _lastAction = saved == server.id
            ? 'selectServer(id=${server.id}) → settings.update(importBook) remoteServerId=$saved 一致'
            : 'selectServer(id=${server.id}) → settings.update(importBook) 回读 remoteServerId=$saved 不一致';
      });
      if (saved != server.id) {
        _showMessage('当前服务器写回不一致：请求 ${server.id}，回读 $saved');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction =
            'selectServer(id=${server.id}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('保存当前服务器失败（${error.arktsCode}）：${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'selectServer(id=${server.id}) 失败 $error';
      });
      _showMessage('保存当前服务器失败：$error');
    }
  }

  /// 删除（同 ArkTS removeServer，无确认弹窗）：remoteServer.delete(server:{id}) → removed=1/0；
  /// 成功回包后重读 list；删的是当前服务器则 selectedId=0（随后 reload 再读 settings，显示仍为未选择）。
  Future<void> _deleteServer(_ServerRow server) async {
    if (_deleting.contains(server.id)) {
      return;
    }
    setState(() {
      _deleting.add(server.id);
    });
    String message = '已删除';
    bool refresh = false;
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .remoteServerDelete(server: <String, Object?>{'id': server.id});
      final int removed = _asInt(ack['removed']);
      refresh = true;
      message = removed > 0 ? '已删除' : '未找到该服务器（removed=0），已刷新列表';
      if (mounted) {
        setState(() {
          if (_selectedId == server.id) {
            _selectedId = 0;
          }
          _lastAction =
              'delete(server.id=${server.id}) ok → removed=$removed · 重读 list';
        });
      }
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _lastAction =
              'delete(server.id=${server.id}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
        });
      }
      message = '删除失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      if (mounted) {
        setState(() {
          _lastAction = 'delete(server.id=${server.id}) 失败 $error';
        });
      }
      message = '删除失败：$error';
    }
    if (!mounted) {
      return;
    }
    if (refresh) {
      await _reload();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _deleting.remove(server.id);
    });
    _showMessage(message);
  }

  Future<void> _openEditor(_ServerRow? existing) async {
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => _RemoteServerEditorSheet(
        existing: existing,
        onSubmit: (_ServerDraft draft) => _submitDraft(existing, draft),
      ),
    );
    if (saved == true && mounted) {
      _showMessage('已保存');
    }
  }

  /// 保存草稿（同 ArkTS saveDraft）：id 编辑沿用原 id / 新增取当前毫秒（Date.now() 等价）；
  /// name 发 trim 后值；type 固定 WEBDAV；sortNumber 不传（桥缺省 0，同 ArkTS new Server() 默认）；
  /// config：编辑留空=原 config 原样回传（不回显），否则用输入串；新增用输入串（空→''）。
  Future<String?> _submitDraft(_ServerRow? existing, _ServerDraft draft) async {
    final String name = draft.name.trim();
    final String config;
    if (draft.configText.isNotEmpty) {
      config = draft.configText;
    } else if (existing != null && !draft.clearConfig) {
      config = existing.config;
    } else {
      config = '';
    }
    final int id = existing?.id ?? DateTime.now().millisecondsSinceEpoch;
    final Map<String, Object?> server = <String, Object?>{
      'id': id,
      'name': name,
      'type': 'WEBDAV',
      'config': config,
    };
    try {
      final Object? raw = await BusHub.instance.client.remoteServerSave(
        server: server,
      );
      final _ServerRow saved = _ServerRow.fromMap(BusClient.asMap(raw));
      if (saved.id != id ||
          saved.name != name ||
          saved.type != 'WEBDAV' ||
          saved.config != config) {
        if (mounted) {
          setState(() {
            _lastAction =
                'save(id=$id) 回读不一致（id=${saved.id} name=${saved.name} type=${saved.type}）';
          });
        }
        return '保存结果与提交不一致（回读 id=${saved.id} name=${saved.name} type=${saved.type}）';
      }
      _lastAction = existing == null
          ? 'save(new, id=$id) ok → 回读 name=${saved.name} type=${saved.type} · 重读 list'
          : 'save(edit, id=$id) ok → 回读 name=${saved.name} type=${saved.type} · 重读 list';
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _lastAction =
              'save(id=$id) 失败 arktsCode=${error.arktsCode} message=${error.message}';
        });
      }
      return '保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      if (mounted) {
        setState(() {
          _lastAction = 'save(id=$id) 失败 $error';
        });
      }
      return '保存失败：$error';
    }
    if (!mounted) {
      return null;
    }
    await _reload();
    return null;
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
    final String currentId = _selectedId == 0 ? '-' : _selectedId.toString();
    return 'remoteServer.list · phase=$_phase'
        ' · 服务器 ${_servers.length}/$_total 条'
        ' · 分页 limit=$_kRemoteServerPageLimit × $_pages 页（nextCursor 逐页拉全）'
        ' · 当前服务器 id=$currentId name=${_currentName()}'
        ' · 凭据判定=config 非空（不回显）'
        ' · $_lastAction';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: RemoteServersPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('导入远程书籍'),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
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
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        Material(
          color: scheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: RemoteServersPage.keyReadout,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              key: RemoteServersPage.keyList,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: <Widget>[
                _buildCurrentCard(context),
                const SizedBox(height: 12),
                _buildServerCard(context),
                const SizedBox(height: 12),
                _buildUnavailableCard(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      key: RemoteServersPage.keyCurrentCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '当前服务器：${_currentName()}',
              key: RemoteServersPage.keyCurrent,
              style: theme.textTheme.bodyLarge,
            ),
            if (_settingsWarning.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                _settingsWarning,
                key: RemoteServersPage.keySettingsWarning,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildServerCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < _servers.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(height: 1, thickness: 0.5, color: scheme.outlineVariant),
        );
      }
      rows.add(_buildServerRow(context, _servers[i]));
    }
    final Widget body;
    if (_listError != null || _listErrorText.isNotEmpty) {
      body = SizedBox(
        height: 250,
        child: ErrorView(
          message: _listErrorText.isEmpty ? '读取服务器失败' : _listErrorText,
          error: _listError,
          onRetry: () => unawaited(_reload()),
        ),
      );
    } else if (_loading && _servers.isEmpty) {
      body = const SizedBox(
        height: 140,
        child: LoadingView(label: '正在读取服务器…'),
      );
    } else if (_servers.isEmpty) {
      body = const SizedBox(
        height: 200,
        child: EmptyState(
          icon: Icons.dns_outlined,
          message: '还没有服务器。点「新增」填名称与 WebDAV 配置（账号/密码/地址）。',
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: rows,
      );
    }
    return Card(
      key: RemoteServersPage.keyServerCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'WebDAV 服务器',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (_loading && _servers.isNotEmpty)
                  Text(
                    '加载中…',
                    key: RemoteServersPage.keyReloading,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                TextButton(
                  key: RemoteServersPage.keyAdd,
                  onPressed: () => unawaited(_openEditor(null)),
                  child: const Text('新增'),
                ),
              ],
            ),
            body,
          ],
        ),
      ),
    );
  }

  Widget _buildServerRow(BuildContext context, _ServerRow server) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool selected = server.id == _selectedId;
    final bool deleting = _deleting.contains(server.id);
    return InkWell(
      key: Key('remoteServersRow-${server.id}'),
      onTap: deleting ? null : () => unawaited(_selectServer(server)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    server.name,
                    key: Key('remoteServersName-${server.id}'),
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${server.type}${selected ? ' · 当前' : ''}',
                    key: Key('remoteServersMeta-${server.id}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    server.credentialLabel,
                    key: Key('remoteServersCredential-${server.id}'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: Key('remoteServersEdit-${server.id}'),
              onPressed: deleting ? null : () => unawaited(_openEditor(server)),
              child: const Text('编辑'),
            ),
            TextButton(
              key: Key('remoteServersDelete-${server.id}'),
              onPressed: deleting
                  ? null
                  : () => unawaited(_deleteServer(server)),
              style: TextButton.styleFrom(foregroundColor: scheme.error),
              child: const Text('删除'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailableCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      key: RemoteServersPage.keyUnavailableCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('远程书浏览 / 下载 / 导入', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              '不可用：上游 book/import/remote 的远程书模型（RemoteBookManager / RemoteBookWebDav）未移植，'
              '端上只能读写 servers 表里的服务器配置，无法列 WebDAV 目录、下载或导入远程书。',
              key: RemoteServersPage.keyUnavailable,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
