// cast_roles_page.dart —— 朗读「角色与音色」屏（#527 迁移批；消费 cast.role.list /
// cast.role.bind / readaloud.voice.list，registry 116）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/cast/CastRoleListScreen.ets（本屏唯一 ArkTS 源文件）
//   + entry/src/main/ets/ui/book/readaloud/cast/CastVoicePoolScreen.ets 的 voiceNameOf/voiceChoices 口径
//   + entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（cast.role.list / cast.role.bind /
//     readaloud.voice.list；统一分页信封 {items,total,nextCursor}，limit 默认 50，cursor 原样回传）。
// 契约注意：cast.role.bind 的 roleId 按实体主键走 string（契约批 3b；doc 旧稿写 number，以实体为准）。
// 路由：MainNavKey.ets:66 ROUTE_CAST_ROLES='book/readaloud/cast/roles' → main.dart 命名路由
//   /book/readaloud/cast/roles，arguments=bookUrl（String；同 CastPageParam.bookUrl）。
//
// 功能点映射（ArkTS CastRoleListScreen.ets → Flutter；契约外动作不造按钮）：
//   1. 角色列表：cast.role.list(bookUrl, limit=50, cursor) 分页加载，nextCursor 加载更多；
//      行显示角色名（空则 id）、「音色：<绑定显示>」、poolLabel 非空时的「池：<poolLabel>」。
//   2. 绑定音色：行「绑定音色」→ 音色选择面板（readaloud.voice.list 分页）→ 选中 →
//      cast.role.bind(bookUrl, roleId, voiceId) → 回包 bound=true 后重读角色列表；bound=false
//      提示「角色不存在」。行「解绑」= cast.role.bind(voiceId='')。
//   3. 绑定后的显示：voiceNameOf = voiceId 空→「未绑定」；命中音色→displayName 非空取它否则
//      voice.id；未命中→voiceId 原样（同 ArkTS voiceNameOf）。
//   4. 音色选择面板：name=displayName（空则 id）；副标题 http→「HTTP 源 <engineId>」、
//      system→「系统音色（本 SDK 不可用）」、其余 engineType；excluded 或 !available 追加
//      「 · 不可用」且不可选（点击提示「该音色不可用」，不调用 bind）；判定与 ArkTS voiceChoices
//      一致（selectable = !(excluded || !available)）；选中后 bind 并关面板。
//   5. 边界提示（同 ArkTS banner 语义）：绑定只落库 cast_characters.voiceId；朗读侧多角色音色
//      路由与自动识别未移植，绑定暂不改变实际发音。
//   6. 未迁移 / 无契约（不提供入口，避免假成功）：新建角色、改名、删除角色、上移/下移排序
//      （ArkTS 走 CastCharacterDao 直写，registry 116 无对应方法）；试听（ArkTS 真源也未提供）。
//   7. bookUrl 为空：不调 cast.role.list（契约要求非空 bookUrl），角色区显示「未指定书籍」空态。
//   8. 读数行 castRolesReadout：phase / roles loaded/total / voices loaded/total / busy。
//   9. 空/加载/失败一律用 P6 组件（EmptyState / LoadingView / ErrorView，BusException 透传
//      arktsCode 并由 ErrorView 提供 retry）；写入一律「回包判结果 → 重读 list」，不本地拼状态。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封的默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kCastRolePageLimit = 50;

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

/// cast.role.list 的一行（契约 CastCharacter 行字段中本屏消费的子集）。
class _CastRoleRow {
  const _CastRoleRow({
    required this.id,
    required this.name,
    required this.poolLabel,
    required this.voiceId,
  });

  final String id;
  final String name;
  final String poolLabel;
  final String voiceId;

  String get displayName => name.isEmpty ? id : name;
}

/// readaloud.voice.list 的一行（契约 ReadAloudVoice 行字段中本屏消费的子集）。
class _VoiceRow {
  const _VoiceRow({
    required this.id,
    required this.engineType,
    required this.engineId,
    required this.displayName,
    required this.available,
    required this.excluded,
  });

  final String id;
  final String engineType;
  final String engineId;
  final String displayName;
  final bool available;
  final bool excluded;

  String get displayLabel => displayName.isEmpty ? id : displayName;

  bool get selectable => !(excluded || !available);

  String get subtitle {
    String base;
    if (engineType == 'http') {
      base = 'HTTP 源 $engineId';
    } else if (engineType == 'system') {
      base = '系统音色（本 SDK 不可用）';
    } else {
      base = engineType;
    }
    return selectable ? base : '$base · 不可用';
  }
}

List<_CastRoleRow> _parseCastRoleItems(Object? raw) {
  if (raw is! List) {
    return <_CastRoleRow>[];
  }
  final List<_CastRoleRow> items = <_CastRoleRow>[];
  for (final Object? entry in raw) {
    if (entry is! Map) {
      continue;
    }
    final Map<String, Object?> row = Map<String, Object?>.from(entry);
    items.add(
      _CastRoleRow(
        id: _asString(row['id']),
        name: _asString(row['name']),
        poolLabel: _asString(row['poolLabel']),
        voiceId: _asString(row['voiceId']),
      ),
    );
  }
  return items;
}

List<_VoiceRow> _parseVoiceItems(Object? raw) {
  if (raw is! List) {
    return <_VoiceRow>[];
  }
  final List<_VoiceRow> items = <_VoiceRow>[];
  for (final Object? entry in raw) {
    if (entry is! Map) {
      continue;
    }
    final Map<String, Object?> row = Map<String, Object?>.from(entry);
    items.add(
      _VoiceRow(
        id: _asString(row['id']),
        engineType: _asString(row['engineType']),
        engineId: _asString(row['engineId']),
        displayName: _asString(row['displayName']),
        available: _asBool(row['available']),
        excluded: _asBool(row['excluded']),
      ),
    );
  }
  return items;
}

/// 列表页脚：nextCursor 分页加载（加载更多 / 加载中 / 失败重试 / 已加载全部）。
class _CastPagerFooter extends StatelessWidget {
  const _CastPagerFooter({
    required this.keyPrefix,
    required this.loaded,
    required this.total,
    required this.hasMore,
    required this.loadingMore,
    required this.moreErrorText,
    required this.onLoadMore,
  });

  final String keyPrefix;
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
              key: Key('${keyPrefix}LoadMoreRetry'),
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
            key: Key('${keyPrefix}LoadMore'),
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

class CastRolesPage extends StatefulWidget {
  const CastRolesPage({super.key});

  @override
  State<CastRolesPage> createState() => _CastRolesPageState();
}

class _CastRolesPageState extends State<CastRolesPage> {
  String _bookUrl = '';
  bool _booted = false;
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  List<_CastRoleRow> _roles = <_CastRoleRow>[];
  int _rolesTotal = 0;
  String? _rolesCursor;
  bool _rolesLoading = false;
  bool _rolesMoreLoading = false;
  BusException? _rolesError;
  String _rolesErrorText = '';
  String _rolesMoreErrorText = '';
  int _rolesEpoch = 0;

  List<_VoiceRow> _voices = <_VoiceRow>[];
  int _voicesTotal = 0;
  String? _voicesCursor;
  bool _voicesLoading = false;
  bool _voicesMoreLoading = false;
  BusException? _voicesError;
  String _voicesErrorText = '';
  String _voicesMoreErrorText = '';
  int _voicesEpoch = 0;

  bool _busy = false;
  String _busyLabel = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    // 命名路由参数：Navigator.pushNamed('/book/readaloud/cast/roles', arguments: bookUrl)。
    // 兼容 CastPageParam 形态（Map{bookUrl}）。
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _bookUrl = args;
    } else if (args is Map) {
      final Object? raw = args['bookUrl'];
      _bookUrl = raw is String ? raw : '';
    }
    _booted = true;
    unawaited(_boot());
  }

  /// boot 门（同 shelf/book/rss 页）：ensureConnected 幂等；ready 后才调 cast.role.list /
  /// readaloud.voice.list。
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
    await Future.wait(<Future<void>>[_reloadRoles(), _reloadVoices()]);
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  /// 全量重读角色第一页（绑定成功后 / 下拉刷新 / 重试共用）。
  Future<void> _reloadRoles() async {
    if (!mounted) {
      return;
    }
    _rolesEpoch += 1;
    setState(() {
      _roles = <_CastRoleRow>[];
      _rolesTotal = 0;
      _rolesCursor = null;
      _rolesLoading = false;
      _rolesMoreLoading = false;
      _rolesError = null;
      _rolesErrorText = '';
      _rolesMoreErrorText = '';
    });
    if (_bookUrl.isEmpty) {
      return;
    }
    await _loadRolePage();
  }

  Future<void> _loadRolePage({bool append = false}) async {
    if (_bookUrl.isEmpty) {
      return;
    }
    if (append) {
      if (_rolesLoading || _rolesMoreLoading || _rolesCursor == null) {
        return;
      }
    } else if (_rolesLoading) {
      return;
    }
    final int epoch = _rolesEpoch;
    final String? cursor = append ? _rolesCursor : null;
    setState(() {
      if (append) {
        _rolesMoreLoading = true;
        _rolesMoreErrorText = '';
      } else {
        _rolesLoading = true;
        _rolesError = null;
        _rolesErrorText = '';
        _rolesMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .castRoleList(bookUrl: _bookUrl, limit: _kCastRolePageLimit, cursor: cursor);
      if (!mounted || epoch != _rolesEpoch) {
        return;
      }
      final List<_CastRoleRow> rows = _parseCastRoleItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _roles = append ? <_CastRoleRow>[..._roles, ...rows] : rows;
        _rolesTotal = total;
        _rolesCursor = next;
        _rolesLoading = false;
        _rolesMoreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _rolesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _rolesMoreLoading = false;
          _rolesMoreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _rolesLoading = false;
          _rolesError = error;
          _rolesErrorText = '读取角色失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _rolesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _rolesMoreLoading = false;
          _rolesMoreErrorText = '加载更多失败：$error';
        } else {
          _rolesLoading = false;
          _rolesError = null;
          _rolesErrorText = '读取角色失败：$error';
        }
      });
    }
  }

  /// 全量重读音色第一页（角色行音色名 / 音色选择面板共用）。
  Future<void> _reloadVoices() async {
    if (!mounted) {
      return;
    }
    _voicesEpoch += 1;
    setState(() {
      _voices = <_VoiceRow>[];
      _voicesTotal = 0;
      _voicesCursor = null;
      _voicesLoading = false;
      _voicesMoreLoading = false;
      _voicesError = null;
      _voicesErrorText = '';
      _voicesMoreErrorText = '';
    });
    await _loadVoicePage();
  }

  Future<void> _loadVoicePage({bool append = false}) async {
    if (append) {
      if (_voicesLoading || _voicesMoreLoading || _voicesCursor == null) {
        return;
      }
    } else if (_voicesLoading) {
      return;
    }
    final int epoch = _voicesEpoch;
    final String? cursor = append ? _voicesCursor : null;
    setState(() {
      if (append) {
        _voicesMoreLoading = true;
        _voicesMoreErrorText = '';
      } else {
        _voicesLoading = true;
        _voicesError = null;
        _voicesErrorText = '';
        _voicesMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .readaloudVoiceList(limit: _kCastRolePageLimit, cursor: cursor);
      if (!mounted || epoch != _voicesEpoch) {
        return;
      }
      final List<_VoiceRow> rows = _parseVoiceItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _voices = append ? <_VoiceRow>[..._voices, ...rows] : rows;
        _voicesTotal = total;
        _voicesCursor = next;
        _voicesLoading = false;
        _voicesMoreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _voicesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _voicesMoreLoading = false;
          _voicesMoreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _voicesLoading = false;
          _voicesError = error;
          _voicesErrorText = '读取音色失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _voicesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _voicesMoreLoading = false;
          _voicesMoreErrorText = '加载更多失败：$error';
        } else {
          _voicesLoading = false;
          _voicesError = null;
          _voicesErrorText = '读取音色失败：$error';
        }
      });
    }
  }

  /// ArkTS voiceNameOf：空→未绑定；命中音色→displayName 非空取它否则 id；未命中→原样 voiceId。
  String _voiceNameOf(String voiceId) {
    if (voiceId.isEmpty) {
      return '未绑定';
    }
    for (final _VoiceRow voice in _voices) {
      if (voice.id == voiceId) {
        return voice.displayLabel;
      }
    }
    return voiceId;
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

  /// 绑定 / 解绑：cast.role.bind(bookUrl, roleId, voiceId)；voiceId='' 即解绑。
  /// 回包 bound=false → 角色不存在（ArkTS bindVoice 的 not found 语义）。
  Future<void> _bindVoice(_CastRoleRow role, String voiceId) async {
    if (_busy) {
      return;
    }
    _setBusy(voiceId.isEmpty ? '解除绑定：${role.displayName}…' : '绑定音色：${role.displayName}…');
    String message = voiceId.isEmpty ? '已解绑' : '已绑定';
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.castRoleBind(
        bookUrl: _bookUrl,
        roleId: role.id,
        voiceId: voiceId,
      );
      if (!_asBool(ack['bound'])) {
        message = '角色不存在（bound=false），可能已被删除';
      }
    } on BusException catch (error) {
      message = '绑定失败（${error.arktsCode}）：${error.message}';
    } catch (error) {
      message = '绑定失败：$error';
    }
    if (!mounted) {
      return;
    }
    await _reloadRoles();
    if (!mounted) {
      return;
    }
    _clearBusy();
    _showMessage(message);
  }

  Future<void> _openVoicePicker(_CastRoleRow role) async {
    if (_busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            return _buildVoicePickerSheet(sheetContext, role, setSheetState);
          },
        );
      },
    );
  }

  Widget _buildVoicePickerSheet(
    BuildContext sheetContext,
    _CastRoleRow role,
    StateSetter setSheetState,
  ) {
    final ThemeData theme = Theme.of(sheetContext);
    final ColorScheme scheme = theme.colorScheme;
    Widget body;
    if (_voicesError != null || _voicesErrorText.isNotEmpty) {
      body = ErrorView(
        message: _voicesErrorText.isEmpty ? '读取音色失败' : _voicesErrorText,
        error: _voicesError,
        onRetry: () async {
          await _reloadVoices();
          if (sheetContext.mounted) {
            setSheetState(() {});
          }
        },
      );
    } else if (_voicesLoading && _voices.isEmpty) {
      body = const LoadingView(label: '正在读取音色…');
    } else if (_voices.isEmpty) {
      body = const EmptyState(
        icon: Icons.record_voice_over_outlined,
        message: '还没有可用音色：音色在导入 HTTP TTS 源后生成。',
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        children: <Widget>[
          for (final _VoiceRow voice in _voices)
            _buildVoiceOption(sheetContext, theme, role, voice, setSheetState),
          _CastPagerFooter(
            keyPrefix: 'castRoleVoiceSheet',
            loaded: _voices.length,
            total: _voicesTotal,
            hasMore: _voicesCursor != null,
            loadingMore: _voicesMoreLoading,
            moreErrorText: _voicesMoreErrorText,
            onLoadMore: () => unawaited(_loadVoicePageFromSheet(sheetContext, setSheetState)),
          ),
        ],
      );
    }
    return SafeArea(
      child: SizedBox(
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                '为「${role.displayName}」选择音色',
                key: const Key('castRoleVoicePicker'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                '系统音色在本 SDK 不可用（没有系统语音合成 API），只能选 HTTP TTS 音色。',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  Future<void> _loadVoicePageFromSheet(
    BuildContext sheetContext,
    StateSetter setSheetState,
  ) async {
    await _loadVoicePage(append: true);
    if (sheetContext.mounted) {
      setSheetState(() {});
    }
  }

  Widget _buildVoiceOption(
    BuildContext sheetContext,
    ThemeData theme,
    _CastRoleRow role,
    _VoiceRow voice,
    StateSetter setSheetState,
  ) {
    final bool selectable = voice.selectable;
    return ListTile(
      key: Key('castRoleVoiceOption-${voice.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      title: Text(
        voice.displayLabel,
        style: TextStyle(
          color: selectable ? theme.colorScheme.onSurface : theme.colorScheme.outline,
        ),
      ),
      subtitle: Text(
        voice.subtitle,
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
      ),
      trailing: selectable
          ? null
          : Text(
              '不可选',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
            ),
      onTap: () {
        if (!selectable) {
          _showMessage('该音色不可用');
          return;
        }
        Navigator.of(sheetContext).pop();
        unawaited(_bindVoice(role, voice.id));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('角色与音色')),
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
    final String readout =
        'phase=$_phase roles=${_roles.length}/$_rolesTotal '
        'voices=${_voices.length}/$_voicesTotal '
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
                key: const Key('castRolesReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(key: Key('castRoleBusy')),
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
            onRefresh: () => Future.wait(<Future<void>>[_reloadRoles(), _reloadVoices()]),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: <Widget>[
                _buildBoundaryBanner(theme),
                const SizedBox(height: 12),
                _buildRoleCard(context, theme),
                const SizedBox(height: 12),
                Text(
                  '未迁移 / 无契约（本页不提供）：新建角色、改名、删除角色、上移/下移排序（ArkTS 走 '
                  'CastCharacterDao 直写，registry 116 无对应方法）；试听（ArkTS 真源同样未提供）。',
                  key: const Key('castRolesNotice'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBoundaryBanner(ThemeData theme) {
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '多角色朗读：数据可编辑，朗读侧路由未移植',
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            Text(
              '角色的音色绑定会写入数据库（cast.role.bind → cast_characters.voiceId）；当前朗读服务'
              '还没有多角色音色路由（上游 help/readaloud/cast 未移植），绑定暂不改变实际发音。',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(
              '多角色自动识别（规则/AI 分配）也未移植；本页支持查看角色与手动绑定/解绑音色。',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRoleCard(BuildContext context, ThemeData theme) {
    final Widget body;
    if (_bookUrl.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: EmptyState(
          key: Key('castRoleNoBook'),
          icon: Icons.menu_book_outlined,
          message: '未指定书籍：从阅读页进入本页（arguments=bookUrl）才能查看与绑定角色。',
        ),
      );
    } else if (_rolesError != null || _rolesErrorText.isNotEmpty) {
      body = ErrorView(
        message: _rolesErrorText.isEmpty ? '读取角色失败' : _rolesErrorText,
        error: _rolesError,
        onRetry: () => unawaited(_reloadRoles()),
      );
    } else if (_rolesLoading && _roles.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: LoadingView(label: '正在读取角色…'),
      );
    } else if (_roles.isEmpty) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: EmptyState(
          key: Key('castRolesEmpty'),
          icon: Icons.people_outline,
          message: '这本书还没有角色。',
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final _CastRoleRow role in _roles) _buildRoleRow(theme, role),
          _CastPagerFooter(
            keyPrefix: 'castRoles',
            loaded: _roles.length,
            total: _rolesTotal,
            hasMore: _rolesCursor != null,
            loadingMore: _rolesMoreLoading,
            moreErrorText: _rolesMoreErrorText,
            onLoadMore: () => unawaited(_loadRolePage(append: true)),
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
                    '角色（${_roles.length}/$_rolesTotal）',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (_rolesLoading)
                  Text(
                    '加载中…',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                  ),
              ],
            ),
            if (_voicesErrorText.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        '音色读取失败：$_voicesErrorText',
                        key: const Key('castRolesVoiceError'),
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                      ),
                    ),
                    TextButton(
                      key: const Key('castRolesVoiceRetry'),
                      onPressed: () => unawaited(_reloadVoices()),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            body,
          ],
        ),
      ),
    );
  }

  Widget _buildRoleRow(ThemeData theme, _CastRoleRow role) {
    final String voiceName = _voiceNameOf(role.voiceId);
    final String meta = '音色：$voiceName'
        '${role.poolLabel.isEmpty ? '' : '   池：${role.poolLabel}'}';
    final bool enabled = !_busy && !_rolesLoading;
    return Column(
      key: Key('castRoleRow-${role.id}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(role.displayName, style: theme.textTheme.bodyLarge),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                key: Key('castRoleBind-${role.id}'),
                onPressed: enabled ? () => unawaited(_openVoicePicker(role)) : null,
                child: const Text('绑定音色'),
              ),
              if (role.voiceId.isNotEmpty)
                TextButton(
                  key: Key('castRoleUnbind-${role.id}'),
                  onPressed: enabled ? () => unawaited(_bindVoice(role, '')) : null,
                  child: const Text('解绑'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}
