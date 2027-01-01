// cast_voices_page.dart —— 朗读「音色池」屏（#527 迁移批；消费 readaloud.voice.list /
// readaloud.voice.save，registry 116）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/cast/CastVoicePoolScreen.ets（本屏唯一 ArkTS 源文件）
//   + entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（readaloud.voice.list 分页信封；
//     readaloud.voice.save 按 patch 合并既有行、updatedAt 恒刷新、仓库层 HTTP 孤儿守卫）
//   + entry/src/main/ets/data/ReadAloudVoiceDaoImpl.ets（getVoices 排序 available desc, enabled desc,
//     displayName nocase —— 由契约服务端排序，Flutter 原样展示，不本地重排）。
// 路由：MainNavKey.ets:68 ROUTE_CAST_VOICES='book/readaloud/cast/voices' → main.dart 命名路由
//   /book/readaloud/cast/voices（无参数；ArkTS CastPageParam.bookUrl 本屏不使用）。
//
// 功能点映射（ArkTS CastVoicePoolScreen.ets → Flutter；契约外动作不造按钮）：
//   1. 列表：readaloud.voice.list（limit=50，nextCursor 加载更多）；行显示 displayName（空则 id）
//      +「引擎标签 · 三态标签 [· speakerId]」；engineLabel：http→「HTTP 源 <engineId>」、
//      cloud_tts→「云端引擎 <engineId>」、system→「系统音色（本 SDK 不可用）」、其余原样。
//   2. 三态（同 ArkTS stateLabel 判定序）：excluded→「已排除」；!available→「不可用」；
//      !enabled→「已停用」；否则「可用」。行文字在 available && !excluded 时用主色，否则次色。
//   3. 启用开关 → readaloud.voice.save(patch:{id, enabled})；排除开关 → patch:{id, excluded}。
//      保存后以回包行比对请求值：不一致视为未生效（HTTP 音色引擎不存在时仓库层孤儿守卫跳过写库，
//      回读仍是旧行）→ 提示未生效；一致则提示已保存。所有写入后重读 list（不本地拼状态）。
//   4. upsert / HTTP 孤儿守卫：契约 handler 在 save 后回读 getVoice，未落库（回读 null）会抛错 →
//      BusException 的 arktsCode 经 ErrorView / SnackBar 透传；Flutter 侧不复制守卫，只消费契约
//      结果并核验回读字段。
//   5. 未迁移 / 无契约（不造按钮）：删除音色（ArkTS remove() 走 ReadAloudVoiceDao.deleteVoice，
//      registry 116 无 readaloud.voice.delete；ArkTS 真源对 system 行本就不允许删除）；页面顶部的
//      ReadAloudConfigContent 三 tab 面板与「TTS 缓存」入口（ROUTE_TTS_CACHE）未随本屏迁移；
//      试听与「移池」依赖未移植的 help/readaloud/cast，ArkTS 真源同样不提供。
//   6. 空/加载/失败一律用 P6 组件（EmptyState / LoadingView / ErrorView，BusException 透传
//      arktsCode 并由 ErrorView 提供 retry）。
//   7. 读数行 castVoicesReadout：phase / loaded / total / busy。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封的默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kCastVoicePageLimit = 50;

int _asInt(Object? value) {
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value') ?? 0;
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

/// readaloud.voice.list / readaloud.voice.save 的一行（契约 ReadAloudVoice 行字段中本屏消费的子集）。
class _VoiceRow {
  const _VoiceRow({
    required this.id,
    required this.engineType,
    required this.engineId,
    required this.speakerId,
    required this.displayName,
    required this.enabled,
    required this.available,
    required this.excluded,
  });

  final String id;
  final String engineType;
  final String engineId;
  final String speakerId;
  final String displayName;
  final bool enabled;
  final bool available;
  final bool excluded;

  String get displayLabel => displayName.isEmpty ? id : displayName;

  /// ArkTS engineLabel。
  String get engineLabel {
    if (engineType == 'http') {
      return 'HTTP 源 $engineId';
    }
    if (engineType == 'cloud_tts') {
      return '云端引擎 $engineId';
    }
    if (engineType == 'system') {
      return '系统音色（本 SDK 不可用）';
    }
    return engineType;
  }

  /// ArkTS stateLabel：excluded → 已排除；!available → 不可用；!enabled → 已停用；否则可用。
  String get stateLabel {
    if (excluded) {
      return '已排除';
    }
    if (!available) {
      return '不可用';
    }
    if (!enabled) {
      return '已停用';
    }
    return '可用';
  }

  bool get highlighted => available && !excluded;

  String get meta => '$engineLabel · $stateLabel'
      '${speakerId.isEmpty ? '' : ' · $speakerId'}';
}

_VoiceRow? _parseVoiceRow(Object? raw) {
  if (raw is! Map) {
    return null;
  }
  final Map<String, Object?> row = Map<String, Object?>.from(raw);
  final String id = _asString(row['id']);
  if (id.isEmpty) {
    return null;
  }
  return _VoiceRow(
    id: id,
    engineType: _asString(row['engineType']),
    engineId: _asString(row['engineId']),
    speakerId: _asString(row['speakerId']),
    displayName: _asString(row['displayName']),
    enabled: _asBool(row['enabled']),
    available: _asBool(row['available']),
    excluded: _asBool(row['excluded']),
  );
}

List<_VoiceRow> _parseVoiceItems(Object? raw) {
  if (raw is! List) {
    return <_VoiceRow>[];
  }
  final List<_VoiceRow> items = <_VoiceRow>[];
  for (final Object? entry in raw) {
    final _VoiceRow? row = _parseVoiceRow(entry);
    if (row != null) {
      items.add(row);
    }
  }
  return items;
}

/// 列表页脚：nextCursor 分页加载（加载更多 / 加载中 / 失败重试 / 已加载全部）。
class _VoicePagerFooter extends StatelessWidget {
  const _VoicePagerFooter({
    required this.loaded,
    required this.total,
    required this.hasMore,
    required this.loadingMore,
    required this.moreErrorText,
    required this.onLoadMore,
  });

  final int loaded;
  final int total;
  final bool hasMore;
  final bool loadingMore;
  final String moreErrorText;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (moreErrorText.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: <Widget>[
            Text(
              moreErrorText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 4),
            OutlinedButton(
              key: const Key('castVoicesLoadMoreRetry'),
              onPressed: loadingMore ? null : onLoadMore,
              child: const Text('重试加载更多'),
            ),
          ],
        ),
      );
    }
    if (hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: OutlinedButton(
            key: const Key('castVoicesLoadMore'),
            onPressed: loadingMore ? null : onLoadMore,
            child: loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 $loaded / 共 $total 条）'),
          ),
        ),
      );
    }
    if (loaded > 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(
            '已加载全部 $loaded 条',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class CastVoicesPage extends StatefulWidget {
  const CastVoicesPage({super.key});

  @override
  State<CastVoicesPage> createState() => _CastVoicesPageState();
}

class _CastVoicesPageState extends State<CastVoicesPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<_VoiceRow> _voices = <_VoiceRow>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _moreLoading = false;
  BusException? _error;
  String _errorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  bool _busy = false;
  String _busyLabel = '';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  /// boot 门（同 shelf/book/rss 页）：ensureConnected 幂等；ready 后才调 readaloud.voice.list。
  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(
        onPhase: (String phase, String detail) {
          if (!mounted) {
            return;
          }
          setState(() {
            _phase = phase;
            _detail = detail;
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
    });
    await _boot();
  }

  /// 全量重读第一页（保存成功后 / 下拉刷新 / 重试共用）。
  Future<void> _reload() async {
    if (!mounted) {
      return;
    }
    _epoch += 1;
    setState(() {
      _voices = <_VoiceRow>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _moreLoading = false;
      _error = null;
      _errorText = '';
      _moreErrorText = '';
    });
    await _loadPage();
  }

  Future<void> _loadPage({bool append = false}) async {
    if (append) {
      if (_loading || _moreLoading || _nextCursor == null) {
        return;
      }
    } else if (_loading) {
      return;
    }
    final int epoch = _epoch;
    final String? cursor = append ? _nextCursor : null;
    setState(() {
      if (append) {
        _moreLoading = true;
        _moreErrorText = '';
      } else {
        _loading = true;
        _error = null;
        _errorText = '';
        _moreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .readaloudVoiceList(limit: _kCastVoicePageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<_VoiceRow> rows = _parseVoiceItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _voices = append ? <_VoiceRow>[..._voices, ...rows] : rows;
        _total = total;
        _nextCursor = next;
        _loading = false;
        _moreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _moreLoading = false;
          _moreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _loading = false;
          _error = error;
          _errorText = '读取音色失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _moreLoading = false;
          _moreErrorText = '加载更多失败：$error';
        } else {
          _loading = false;
          _error = null;
          _errorText = '读取音色失败：$error';
        }
      });
    }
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

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _toggleEnabled(_VoiceRow voice, bool enabled) async {
    await _saveVoice(voice, enabled: enabled);
  }

  Future<void> _toggleExcluded(_VoiceRow voice, bool excluded) async {
    await _saveVoice(voice, excluded: excluded);
  }

  /// 保存三态开关：patch 只带 id + 被改字段（契约 handler 用既有行合并 patch，updatedAt 由服务端
  /// 刷新）；回读字段与提交值不一致 = 仓库层孤儿守卫跳过写库 → 明示未生效，不假装已保存。
  Future<void> _saveVoice(_VoiceRow voice, {bool? enabled, bool? excluded}) async {
    if (_busy) {
      return;
    }
    _setBusy('保存音色：${voice.displayLabel}…');
    final Map<String, Object?> patch = <String, Object?>{'id': voice.id};
    if (enabled != null) {
      patch['enabled'] = enabled;
    }
    if (excluded != null) {
      patch['excluded'] = excluded;
    }
    String message = '已保存';
    try {
      final Object? raw = await BusHub.instance.client.readaloudVoiceSave(patch: patch);
      final _VoiceRow? saved = _parseVoiceRow(raw);
      if (saved == null) {
        message = '保存失败：回包不是音色对象';
      } else if ((enabled != null && saved.enabled != enabled) ||
          (excluded != null && saved.excluded != excluded)) {
        message = '保存未生效：回读值与提交值不一致（HTTP 音色引擎不存在时仓库层跳过写库）';
      }
    } on BusException catch (error) {
      message = '保存失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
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
    _showMessage(message);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('音色池')),
      body: _buildBody(context),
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
    final String readout = 'phase=$_phase loaded=${_voices.length}/$_total '
        'next=${_nextCursor ?? '-'} '
        'busy=${_busyLabel.isEmpty ? 'idle' : _busyLabel}';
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
                key: const Key('castVoicesReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(key: Key('castVoiceBusy')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(_busyLabel, style: theme.textTheme.bodySmall),
            ),
          ),
        ],
        Expanded(
          child: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: <Widget>[
                _buildBanner(theme),
                const SizedBox(height: 12),
                _buildVoiceCard(context, theme),
                const SizedBox(height: 12),
                Text(
                  '未迁移 / 无契约（本页不提供）：删除音色（registry 116 无 readaloud.voice.delete，'
                  'ArkTS 真源对 system 行本就不可删）；顶部的朗读设置面板（ReadAloudConfigContent）与'
                  '「TTS 缓存」入口（ROUTE_TTS_CACHE）未随本屏迁移；试听与「移池」依赖未移植的 '
                  'help/readaloud/cast，ArkTS 真源同样不提供。',
                  key: const Key('castVoicesNotice'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBanner(ThemeData theme) {
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '音色池：按引擎分组的音色管理',
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            Text(
              '启用 = 进朗读候选；排除 = 用户主动排除（行保留）；不可用 = 源音色模型未就绪。',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              '写入经 readaloud.voice.save（按 id 合并既有行）；HTTP 音色引擎不存在时仓库层跳过写库，',
              style: theme.textTheme.bodySmall,
            ),
            Text(
              '回读不一致会提示未生效。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceCard(BuildContext context, ThemeData theme) {
    final Widget body;
    if (_error != null || _errorText.isNotEmpty) {
      body = ErrorView(
        message: _errorText.isEmpty ? '读取音色失败' : _errorText,
        error: _error,
        onRetry: () => unawaited(_reload()),
      );
    } else if (_loading && _voices.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: LoadingView(label: '正在读取音色…'),
      );
    } else if (_voices.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: EmptyState(
          key: Key('castVoicesEmpty'),
          icon: Icons.record_voice_over_outlined,
          message: '还没有音色。导入 HTTP TTS 源后会带出它的音色目录。',
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final _VoiceRow voice in _voices) _buildVoiceRow(theme, voice),
          _VoicePagerFooter(
            loaded: _voices.length,
            total: _total,
            hasMore: _nextCursor != null,
            loadingMore: _moreLoading,
            moreErrorText: _moreErrorText,
            onLoadMore: () => unawaited(_loadPage(append: true)),
          ),
        ],
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '全部音色（${_voices.length}/$_total）',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (_loading)
                  Text(
                    '加载中…',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            body,
          ],
        ),
      ),
    );
  }

  Widget _buildVoiceRow(ThemeData theme, _VoiceRow voice) {
    final ColorScheme scheme = theme.colorScheme;
    final bool enabled = !_busy && !_loading;
    return Column(
      key: Key('castVoiceRow-${voice.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                voice.displayLabel,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: voice.highlighted ? scheme.onSurface : scheme.outline,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                voice.meta,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  Text('启用', style: theme.textTheme.bodySmall),
                  const SizedBox(width: 4),
                  Switch(
                    key: Key('castVoiceEnabled-${voice.id}'),
                    value: voice.enabled,
                    onChanged: enabled
                        ? (bool value) => unawaited(_toggleEnabled(voice, value))
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Text('排除', style: theme.textTheme.bodySmall),
                  const SizedBox(width: 4),
                  Switch(
                    key: Key('castVoiceExcluded-${voice.id}'),
                    value: voice.excluded,
                    onChanged: enabled
                        ? (bool value) => unawaited(_toggleExcluded(voice, value))
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
