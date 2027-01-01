// cloud_tts_engines_page.dart —— 云 TTS 引擎管理屏（#527 迁移批；消费 cloudTts.list / cloudTts.save /
// cloudTts.delete，registry 116）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets（本屏唯一 ArkTS 源文件，242 行；
//     cloudtts/ 目录仅此一文件，无 ViewModel/模型同目录文件）
//   + domain/model/readaloud/CloudTtsModels.ets（CloudTtsEngine 13 字段 + CloudTtsProviderType 7 个 storageValue）
//   + data/repository/CloudTtsEngineRepository.ets（getAll/upsert/delete 与凭据加解密）
//   + ui/main/MainNavGraph.ets:503-508（路由实例化 + onBack）
//   + ui/main/MainNavKey.ets:84 ROUTE_CLOUD_TTS='book/readaloud/cloudtts'
// 契约：entry/src/main/ets/bridge/methods/ReadAloudMethods.ets
//   cloudTts.list(limit?, cursor?) → {items:[CloudTtsEngine],total,nextCursor}（BusPage.ets：limit 默认 50）
//   cloudTts.save(patch:object) → CloudTtsEngine（缺省字段沿用 existing；provider 校验；凭据加密落库；
//     optionsJson 空→"{}"；id/createdAt 保留；updatedAt=now）
//   cloudTts.delete(id:string) → {removed}（先删该引擎全部音色，再删引擎；removed=0 表示引擎不存在）
//   Dart typed client 见 bus_typed.g.dart 的 cloudTtsList / cloudTtsSave / cloudTtsDelete（生成物只读，禁手改）。
// 路由：MainNavKey.ets:84 ROUTE_CLOUD_TTS='book/readaloud/cloudtts' → main.dart 命名路由
//   /book/readaloud/cloudtts（无路由参数）。
//
// 功能点映射（ArkTS CloudTtsEngineScreen.ets → Flutter）：
//   1. 顶栏：返回 + 标题「云端 TTS 引擎」（ArkTS Row[返回/标题/占位] → Flutter AppBar）。
//   2. 顶部横幅：标题「云端 TTS：配置可管，朗读未移植」+ 说明「云端合成器与各厂商 provider
//      （help/readaloud/playback）未移植，启用引擎也不会参与朗读。」（同文；ArkTS warning 红 → Flutter scheme.error）。
//   3. 引擎列表：cloudTts.list 按 nextCursor 逐页拉全（limit=50；同 ArkTS repository.getAll() 整表语义）；
//      计数「引擎（N）」；重读期间保留旧行并显示「加载中…」（同 ArkTS loading 文案）。
//   4. 引擎行（同 ArkTS 三行 + 操作）：
//      - 名称：name 非空取 name，否则回落 id；enabled=false 用 onSurfaceVariant（同 ArkTS text/subText）。
//      - 元信息：provider + (model 非空 ' · '+model) + (region 非空 ' · '+region)。
//      - 凭据行：apiKey/secretKey/appId 任一非空 →「凭据：已配置（不显示值）」，否则「凭据：未配置」，
//        末尾拼「 · 引擎不参与朗读」（同 ArkTS credentialLabel + 文案）。
//      - 启用开关：cloudTts.save(patch={id, enabled}) → 回包 enabled 读数 → 重读 list
//        （同 ArkTS setEnabled：copy(enabled) → upsert → reload）。
//      - 删除：「删除」直删（同 ArkTS 无确认弹窗）→ cloudTts.delete(id) → removed=1「已删除」/
//        removed=0 提示后重读 list（同 ArkTS remove：delete → reload → toast）。
//   5. 空/加载/失败：P6 LoadingView / EmptyState「还没有云端引擎配置。」/ ErrorView（BusException.arktsCode
//      原样展示 + 重试重拉）；ArkTS 的「数据层未接线：AppModule 未初始化」空态在 Flutter 对应 list 调用失败
//      → ErrorView（arktsCode + 重试），不伪造 ready 字段。
//   6. 读数行 cloudTtsReadout：phase / 已加载/总数 / 分页页数 / 凭据判定口径 / 最近一次操作。
//
// 取舍（不迁移 / 不伪造）：
//   - 新增/编辑表单：ArkTS 真源明确未移植上游 CloudTts 编辑表单（文件头注释：缺的是上游编辑表单，
//     不单做半截输入框；凭据区只显示已配置/未配置，不显示、不回显、不修改）；本屏无任何表单入口，
//     契约也无 provider profile 查询 → Flutter 同样不造表单、不造 provider 字段与校验 UI；
//     cloudTts.save 只用于启用开关的最小 patch {id, enabled}（其余字段由桥沿用 existing）。
//   - 凭据回显：ArkTS 不显示、不回显、不修改凭据值；Flutter 解析列表行时只计算「任一非空」布尔即丢弃
//     apiKey/secretKey/appId 原值，不落状态、不显示、不在保存 patch 里回传（桥按 id 读 existing 补齐）。
//   - 音色列表 / 测试朗读：ArkTS 真源无入口（cloudTts.delete 由桥代删该引擎音色）；readaloud.voice.list
//     故不调用，不造按钮。
//   - 排序：直接采用 cloudTts.list 服务端返回顺序（同 ArkTS reload 回填顺序），不本地改排。
//
// 操作反馈：写入一律「回包读数 → 重读 cloudTts.list」；失败 SnackBar 透传 BusException.arktsCode；
//   加载/空/失败用 P6 LoadingView / EmptyState / ErrorView（retry 重拉）。
//
// 设备点检句柄：cloudTtsReadout / cloudTtsBanner / cloudTtsList / cloudTtsCard / cloudTtsCount /
//   cloudTtsReloading / cloudTtsBack / cloudTtsEngine-<id> / cloudTtsEngineName-<id> /
//   cloudTtsEngineMeta-<id> / cloudTtsEngineCredential-<id> / cloudTtsEnable-<id> / cloudTtsDelete-<id>。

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
const int _kCloudTtsPageLimit = 50;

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
  if (value is String) {
    return value == 'true' || value == '1';
  }
  return false;
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

/// cloudTts.list 一行（契约 13 字段的读取面）。
/// 凭据原值（apiKey/secretKey/appId）只在 fromMap 内判空后即丢弃：不落字段、不显示、不回传。
class _CloudTtsEngine {
  const _CloudTtsEngine({
    required this.id,
    required this.name,
    required this.provider,
    required this.model,
    required this.region,
    required this.enabled,
    required this.hasCredential,
  });

  factory _CloudTtsEngine.fromMap(Map<String, Object?> map) {
    final String apiKey = _asString(map['apiKey']);
    final String secretKey = _asString(map['secretKey']);
    final String appId = _asString(map['appId']);
    return _CloudTtsEngine(
      id: _asString(map['id']),
      name: _asString(map['name']),
      provider: _asString(map['provider']),
      model: _asString(map['model']),
      region: _asString(map['region']),
      enabled: _asBool(map['enabled']),
      hasCredential:
          apiKey.isNotEmpty || secretKey.isNotEmpty || appId.isNotEmpty,
    );
  }

  final String id;
  final String name;
  final String provider;
  final String model;
  final String region;
  final bool enabled;

  /// 同 ArkTS credentialLabel：apiKey/secretKey/appId 任一非空即「已配置」。
  final bool hasCredential;

  String get displayName => name.isNotEmpty ? name : id;

  String get metaLine {
    final String modelPart = model.isNotEmpty ? ' · $model' : '';
    final String regionPart = region.isNotEmpty ? ' · $region' : '';
    return '$provider$modelPart$regionPart';
  }

  String get credentialLabel => hasCredential ? '凭据：已配置（不显示值）' : '凭据：未配置';
}

class CloudTtsEnginesPage extends StatefulWidget {
  const CloudTtsEnginesPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('cloudTtsReadout');
  static const Key keyBanner = Key('cloudTtsBanner');
  static const Key keyList = Key('cloudTtsList');
  static const Key keyCard = Key('cloudTtsCard');
  static const Key keyCount = Key('cloudTtsCount');
  static const Key keyReloading = Key('cloudTtsReloading');
  static const Key keyBack = Key('cloudTtsBack');

  @override
  State<CloudTtsEnginesPage> createState() => _CloudTtsEnginesPageState();
}

class _CloudTtsEnginesPageState extends State<CloudTtsEnginesPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<_CloudTtsEngine> _engines = <_CloudTtsEngine>[];
  int _total = 0;
  int _pages = 0;
  bool _loading = false;
  BusException? _listError;
  String _listErrorText = '';
  int _epoch = 0;

  final Set<String> _toggling = <String>{};
  final Set<String> _deleting = <String>{};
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

  /// 整表重读：cloudTts.list 按 nextCursor 逐页拉全（limit=50），同 ArkTS reload。
  Future<void> _reload() async {
    _epoch += 1;
    final int epoch = _epoch;
    setState(() {
      _loading = true;
      _listError = null;
      _listErrorText = '';
    });
    try {
      final List<_CloudTtsEngine> all = <_CloudTtsEngine>[];
      String? cursor;
      int total = 0;
      int pages = 0;
      while (true) {
        final Map<String, Object?> page = await BusHub.instance.client
            .cloudTtsList(limit: _kCloudTtsPageLimit, cursor: cursor);
        final List<_CloudTtsEngine> parsed = BusClient.asMapList(page['items'])
            .map((Map<String, Object?> row) => _CloudTtsEngine.fromMap(row))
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
      setState(() {
        _engines = all;
        _total = total;
        _pages = pages;
        _loading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
        _listError = error;
        _listErrorText = '云 TTS 引擎加载失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
        _listError = null;
        _listErrorText = '云 TTS 引擎加载失败：$error';
      });
    }
  }

  /// 启用开关：patch 只传 {id, enabled}，缺省字段由桥沿用 existing；写后重读 list。
  Future<void> _toggleEnabled(_CloudTtsEngine engine, bool enabled) async {
    if (_toggling.contains(engine.id) || _deleting.contains(engine.id)) {
      return;
    }
    setState(() {
      _toggling.add(engine.id);
    });
    String failure = '';
    try {
      final Object? raw = await BusHub.instance.client.cloudTtsSave(
        patch: <String, Object?>{'id': engine.id, 'enabled': enabled},
      );
      final _CloudTtsEngine saved = _CloudTtsEngine.fromMap(
        BusClient.asMap(raw),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction =
            'save(id=${engine.id}, enabled=$enabled) ok → 回包 enabled=${saved.enabled} · 重读 list';
      });
      await _reload();
    } on BusException catch (error) {
      failure = '保存失败：${error.message}（${error.arktsCode}）';
      if (mounted) {
        setState(() {
          _lastAction =
              'save(id=${engine.id}, enabled=$enabled) 失败 arktsCode=${error.arktsCode} message=${error.message}';
        });
      }
    } catch (error) {
      failure = '保存失败：$error';
      if (mounted) {
        setState(() {
          _lastAction = 'save(id=${engine.id}, enabled=$enabled) 失败 $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _toggling.remove(engine.id);
        });
      }
    }
    if (failure.isNotEmpty) {
      _showMessage(failure);
    }
  }

  /// 删除：cloudTts.delete(id) → removed=1 已删除 / removed=0 未找到；成功回包后重读 list。
  Future<void> _deleteEngine(_CloudTtsEngine engine) async {
    if (_deleting.contains(engine.id) || _toggling.contains(engine.id)) {
      return;
    }
    setState(() {
      _deleting.add(engine.id);
    });
    String message = '已删除';
    bool refresh = false;
    try {
      final Map<String, Object?> ack = await BusHub.instance.client
          .cloudTtsDelete(id: engine.id);
      final int removed = _asInt(ack['removed']);
      refresh = true;
      message = removed > 0 ? '已删除' : '未找到该引擎（removed=0），已刷新列表';
      if (mounted) {
        setState(() {
          _lastAction =
              'delete(id=${engine.id}) ok → removed=$removed · 重读 list';
        });
      }
    } on BusException catch (error) {
      message = '删除失败：${error.message}（${error.arktsCode}）';
      if (mounted) {
        setState(() {
          _lastAction =
              'delete(id=${engine.id}) 失败 arktsCode=${error.arktsCode} message=${error.message}';
        });
      }
    } catch (error) {
      message = '删除失败：$error';
      if (mounted) {
        setState(() {
          _lastAction = 'delete(id=${engine.id}) 失败 $error';
        });
      }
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
      _deleting.remove(engine.id);
    });
    _showMessage(message);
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
    return 'cloudTts.list · phase=$_phase'
        ' · 引擎 ${_engines.length}/$_total 条'
        ' · 分页 limit=$_kCloudTtsPageLimit × $_pages 页（nextCursor 逐页拉全）'
        ' · 凭据判定=apiKey/secretKey/appId 任一非空（不回显）'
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
                key: CloudTtsEnginesPage.keyReadout,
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
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: _buildBanner(context),
        ),
        Expanded(child: _buildEngineArea(context)),
      ],
    );
  }

  /// 同 ArkTS banner：云端 TTS：配置可管，朗读未移植（warning 红 → scheme.error）。
  Widget _buildBanner(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      key: CloudTtsEnginesPage.keyBanner,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '云端 TTS：配置可管，朗读未移植',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '云端合成器与各厂商 provider（help/readaloud/playback）未移植，启用引擎也不会参与朗读。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
        ],
      ),
    );
  }

  Widget _buildEngineArea(BuildContext context) {
    if (_listError != null || _listErrorText.isNotEmpty) {
      return ErrorView(
        message: _listErrorText,
        error: _listError,
        onRetry: () => unawaited(_reload()),
      );
    }
    if (_loading && _engines.isEmpty) {
      return const LoadingView(label: '正在读取云 TTS 引擎…');
    }
    if (_engines.isEmpty) {
      return const EmptyState(
        icon: Icons.cloud_off_outlined,
        message: '还没有云端引擎配置。',
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        key: CloudTtsEnginesPage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          Card(
            key: CloudTtsEnginesPage.keyCard,
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: _buildEngineCard(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEngineCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '引擎（${_engines.length}）',
                key: CloudTtsEnginesPage.keyCount,
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (_loading)
              Text(
                '加载中…',
                key: CloudTtsEnginesPage.keyReloading,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (int i = 0; i < _engines.length; i++) ...<Widget>[
          _buildEngineRow(context, _engines[i]),
          if (i != _engines.length - 1)
            Divider(height: 1, thickness: 0.5, color: scheme.outlineVariant),
        ],
      ],
    );
  }

  Widget _buildEngineRow(BuildContext context, _CloudTtsEngine engine) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy =
        _toggling.contains(engine.id) || _deleting.contains(engine.id);
    return Padding(
      key: Key('cloudTtsEngine-${engine.id}'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      engine.displayName,
                      key: Key('cloudTtsEngineName-${engine.id}'),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: engine.enabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      engine.metaLine,
                      key: Key('cloudTtsEngineMeta-${engine.id}'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${engine.credentialLabel} · 引擎不参与朗读',
                      key: Key('cloudTtsEngineCredential-${engine.id}'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: Key('cloudTtsDelete-${engine.id}'),
                onPressed: busy ? null : () => unawaited(_deleteEngine(engine)),
                style: TextButton.styleFrom(foregroundColor: scheme.error),
                child: const Text('删除'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text(
                '启用',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                key: Key('cloudTtsEnable-${engine.id}'),
                value: engine.enabled,
                onChanged: busy
                    ? null
                    : (bool value) => unawaited(_toggleEnabled(engine, value)),
              ),
            ],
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
          key: CloudTtsEnginesPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('云端 TTS 引擎'),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}
