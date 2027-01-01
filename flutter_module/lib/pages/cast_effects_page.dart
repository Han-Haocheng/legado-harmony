// cast_effects_page.dart —— 朗读变声器预设 + 背景音乐场景屏（#527 迁移批；消费 voiceEffect.list/save + bgmScene.list/save，registry 116）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/cast/CastEffectBgmScreen.ets（变声器预设列表/启用开关 + BGM 场景列表/横幅/焦点标题）
//   entry/src/main/ets/data/entities/VoiceEffectPreset.ets（10 字段）+ BgmSceneMark.ets（9 字段）
//   entry/src/main/ets/ui/main/MainNavKey.ets:182 CastPageParam{bookUrl, chapterIndex, focus}
// 契约：entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（批 3b #625）
//   voiceEffect.list(limit?,cursor?) → {items:[VoiceEffectPreset],total,nextCursor}
//   voiceEffect.save(patch:object) → VoiceEffectPreset（name trim 非空；新 name order=max+1/createdAt=now；
//     同名覆盖保留 builtin/createdAt、updatedAt=now）
//   bgmScene.list(bookUrl?, chapterIndex?, limit?, cursor?) → {items:[BgmSceneMark],total,nextCursor}
//   bgmScene.save(patch:object) → BgmSceneMark（put 语义：bookUrl/chapterIndex/paragraphOrdinal 必填；
//     poolName/trackName trim；volume 缺省/null 保留旧值或 1、clamp 0..1；enabled 缺省 true）
// 路由：MainNavKey.ets:75 ROUTE_CAST_EFFECTS='book/readaloud/cast/effects' → main.dart 命名路由
//   /book/readaloud/cast/effects；arguments = CastPageParam 形状 Map{bookUrl, chapterIndex, focus}。
//
// 功能点映射（ArkTS CastEffectBgmScreen → Flutter）：
//   1. 顶栏返回/标题：focus='bgm' →「背景音乐池」、focus='effect' →「变声器」、空 →「变声器与背景音乐」；
//   2. 能力边界横幅（能管理数据、当前不改变听感）→ 页首提示卡，保留原文两条边界；
//   3. 变声器预设列表（名称/摘要/内置/启用态/不生效）+ 计数 → 卡片列表；
//      启用开关 → voiceEffect.save({name, enabled}) 写后回读返回行并替换该行；
//   4. 变声器预设新增/编辑（name/pitch/speed/reverbPreset/metal/enabled）→ 编辑对话框
//      （name trim 非空校验同服务端；同名覆盖，builtin/createdAt 由服务端保留；order 服务端分配）；
//   5. BGM 场景列表（本章 N 条；需 bookUrl + chapterIndex≥0，否则显示 ArkTS 同款引导文案）→ 卡片列表；
//      启用开关 → bgmScene.save(原字段 + enabled) 写后回读返回行并替换该行（显式带 createdAt 防缺省刷新为 now）；
//   6. BGM 场景新增/编辑（paragraphOrdinal/poolName/trackName/volume/enabled）→ 编辑对话框
//      （bookUrl/chapterIndex 取自路由；paragraphOrdinal 是 put 主键之一，编辑时锁定；volume 校验数字并 clamp 0..1）；
//   7. 分页：两个列表各自 limit=50 + nextCursor 原样回传「加载更多」，各自页脚已加载/总数/重试；
//   8. 空/加载/失败 → P6 EmptyState / LoadingView / ErrorView（arktsCode 透传 + retry，按列表分节）；
//   9. 读数行 castEffectsReadout：phase / focus / bookUrl / chapterIndex / 预设数 / 本章标记数 / 两个 nextCursor / 最近写操作。
//
// 取舍（不迁移 / 不伪造）：
//   - 契约无 voiceEffect.delete、无 BGM「播放/试听」方法：不造删除/试听按钮；「启用」开关即数据面应用；
//   - 变声器预设以 name 为键：编辑时改名 = 服务端按新 name 新建（旧预设保留，契约无 rename）；
//   - BGM 场景 put 以 (bookUrl,chapterIndex,paragraphOrdinal) 为键：编辑时锁定段序号，避免改键变新增；
//   - ArkTS 屏只做列表/开关（未做保存）；本批契约已落 voiceEffect.save/bgmScene.save，Flutter 按契约补齐表单，
//     字段集不超出实体 10/9 字段；本端播放不生效已在横幅声明（同 ArkTS）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../models/cast_effect_bgm.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kCastEffectsPageLimit = 50;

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

class CastEffectsPage extends StatefulWidget {
  const CastEffectsPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('castEffectsReadout');
  static const Key keyBack = Key('castEffectsBack');
  static const Key keyBanner = Key('castEffectsBanner');
  static const Key keyList = Key('castEffectsList');
  static const Key keyAddEffect = Key('castEffectsAddEffect');
  static const Key keyMoreEffect = Key('castEffectsMoreEffect');
  static const Key keyMoreEffectRetry = Key('castEffectsMoreEffectRetry');
  static const Key keyAddMark = Key('castEffectsAddMark');
  static const Key keyMoreMark = Key('castEffectsMoreMark');
  static const Key keyMoreMarkRetry = Key('castEffectsMoreMarkRetry');

  @override
  State<CastEffectsPage> createState() => _CastEffectsPageState();
}

class _CastEffectsPageState extends State<CastEffectsPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;

  String _bookUrl = '';
  int _chapterIndex = -1;
  String _focus = '';

  List<VoiceEffectPreset> _effects = <VoiceEffectPreset>[];
  int _totalEffects = 0;
  String? _nextEffectsCursor;
  bool _loadingEffects = false;
  bool _loadingMoreEffects = false;
  BusException? _effectsError;
  String _effectsErrorText = '';
  String _moreEffectsErrorText = '';
  int _effectsEpoch = 0;

  List<BgmSceneMark> _marks = <BgmSceneMark>[];
  int _totalMarks = 0;
  String? _nextMarksCursor;
  bool _loadingMarks = false;
  bool _loadingMoreMarks = false;
  BusException? _marksError;
  String _marksErrorText = '';
  String _moreMarksErrorText = '';
  int _marksEpoch = 0;

  final Set<String> _busyEffects = <String>{};
  final Set<int> _busyMarks = <int>{};
  String _lastAction = '尚未执行写操作';

  bool get _hasBgmContext => _bookUrl.isNotEmpty && _chapterIndex >= 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final Object? bookUrl = args['bookUrl'];
      final Object? chapterIndex = args['chapterIndex'];
      final Object? focus = args['focus'];
      _bookUrl = bookUrl is String ? bookUrl : '';
      if (chapterIndex is int) {
        _chapterIndex = chapterIndex;
      } else if (chapterIndex is num) {
        _chapterIndex = chapterIndex.toInt();
      }
      _focus = focus is String ? focus : '';
    }
    unawaited(_boot());
  }

  String _titleOfFocus() {
    if (_focus == 'bgm') {
      return '背景音乐池';
    }
    if (_focus == 'effect') {
      return '变声器';
    }
    return '变声器与背景音乐';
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
    await _resetEffectsAndLoad();
    if (_hasBgmContext) {
      await _resetMarksAndLoad();
    }
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _effectsError = null;
      _effectsErrorText = '';
      _moreEffectsErrorText = '';
      _marksError = null;
      _marksErrorText = '';
      _moreMarksErrorText = '';
    });
    await _boot();
  }

  Future<void> _resetEffectsAndLoad() async {
    _effectsEpoch += 1;
    setState(() {
      _effects = <VoiceEffectPreset>[];
      _totalEffects = 0;
      _nextEffectsCursor = null;
      _loadingEffects = false;
      _loadingMoreEffects = false;
      _effectsError = null;
      _effectsErrorText = '';
      _moreEffectsErrorText = '';
    });
    await _loadEffects();
  }

  Future<void> _loadEffects({bool append = false}) async {
    if (append) {
      if (_loadingEffects || _loadingMoreEffects || _nextEffectsCursor == null) {
        return;
      }
    } else if (_loadingEffects) {
      return;
    }
    final int epoch = _effectsEpoch;
    final String? cursor = append ? _nextEffectsCursor : null;
    setState(() {
      if (append) {
        _loadingMoreEffects = true;
        _moreEffectsErrorText = '';
      } else {
        _loadingEffects = true;
        _effectsError = null;
        _effectsErrorText = '';
        _moreEffectsErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .voiceEffectList(limit: _kCastEffectsPageLimit, cursor: cursor);
      if (!mounted || epoch != _effectsEpoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<VoiceEffectPreset> parsed = rows
          .map(VoiceEffectPreset.fromMap)
          .toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loadingEffects = false;
        _loadingMoreEffects = false;
        if (append) {
          _effects = <VoiceEffectPreset>[..._effects, ...parsed];
        } else {
          _effects = parsed;
        }
        _totalEffects = total;
        _nextEffectsCursor = next;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _effectsEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMoreEffects = false;
          _moreEffectsErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _loadingEffects = false;
          _effectsError = error;
          _effectsErrorText = '变声器预设加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _effectsEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMoreEffects = false;
          _moreEffectsErrorText = '加载更多失败：$error';
        } else {
          _loadingEffects = false;
          _effectsError = null;
          _effectsErrorText = '变声器预设加载失败：$error';
        }
      });
    }
  }

  Future<void> _resetMarksAndLoad() async {
    _marksEpoch += 1;
    setState(() {
      _marks = <BgmSceneMark>[];
      _totalMarks = 0;
      _nextMarksCursor = null;
      _loadingMarks = false;
      _loadingMoreMarks = false;
      _marksError = null;
      _marksErrorText = '';
      _moreMarksErrorText = '';
    });
    if (!_hasBgmContext) {
      return;
    }
    await _loadMarks();
  }

  Future<void> _loadMarks({bool append = false}) async {
    if (!_hasBgmContext) {
      return;
    }
    if (append) {
      if (_loadingMarks || _loadingMoreMarks || _nextMarksCursor == null) {
        return;
      }
    } else if (_loadingMarks) {
      return;
    }
    final int epoch = _marksEpoch;
    final String? cursor = append ? _nextMarksCursor : null;
    setState(() {
      if (append) {
        _loadingMoreMarks = true;
        _moreMarksErrorText = '';
      } else {
        _loadingMarks = true;
        _marksError = null;
        _marksErrorText = '';
        _moreMarksErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .bgmSceneList(
            bookUrl: _bookUrl,
            chapterIndex: _chapterIndex,
            limit: _kCastEffectsPageLimit,
            cursor: cursor,
          );
      if (!mounted || epoch != _marksEpoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<BgmSceneMark> parsed = rows
          .map(BgmSceneMark.fromMap)
          .toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loadingMarks = false;
        _loadingMoreMarks = false;
        if (append) {
          _marks = <BgmSceneMark>[..._marks, ...parsed];
        } else {
          _marks = parsed;
        }
        _totalMarks = total;
        _nextMarksCursor = next;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _marksEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMoreMarks = false;
          _moreMarksErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _loadingMarks = false;
          _marksError = error;
          _marksErrorText = 'BGM 场景标记加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _marksEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMoreMarks = false;
          _moreMarksErrorText = '加载更多失败：$error';
        } else {
          _loadingMarks = false;
          _marksError = null;
          _marksErrorText = 'BGM 场景标记加载失败：$error';
        }
      });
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

  Future<void> _toggleEffect(VoiceEffectPreset preset, bool enabled) async {
    final String name = preset.name;
    if (_busyEffects.contains(name)) {
      return;
    }
    setState(() {
      _busyEffects.add(name);
    });
    try {
      final Object? raw = await BusHub.instance.client.voiceEffectSave(
        patch: <String, Object?>{'name': name, 'enabled': enabled},
      );
      final VoiceEffectPreset updated = VoiceEffectPreset.fromMap(
        BusClient.asMap(raw),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _busyEffects.remove(name);
        final int index = _effects.indexWhere(
          (VoiceEffectPreset p) => p.name == updated.name,
        );
        if (index >= 0) {
          final List<VoiceEffectPreset> next = List<VoiceEffectPreset>.of(_effects);
          next[index] = updated;
          _effects = next;
        }
        _lastAction =
            'voiceEffect.save(name=$name, enabled=$enabled) ok → 回读 enabled=${updated.enabled}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyEffects.remove(name);
        _lastAction =
            'voiceEffect.save(name=$name, enabled=$enabled) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('启用状态更新失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyEffects.remove(name);
        _lastAction = 'voiceEffect.save(name=$name, enabled=$enabled) 失败 $error';
      });
      _showMessage('启用状态更新失败：$error');
    }
  }

  Future<void> _toggleMark(BgmSceneMark mark, bool enabled) async {
    final int ordinal = mark.paragraphOrdinal;
    if (_busyMarks.contains(ordinal)) {
      return;
    }
    setState(() {
      _busyMarks.add(ordinal);
    });
    final Map<String, Object?> patch = <String, Object?>{
      'bookUrl': mark.bookUrl.isEmpty ? _bookUrl : mark.bookUrl,
      'chapterIndex': mark.chapterIndex,
      'paragraphOrdinal': ordinal,
      'poolName': mark.poolName,
      'trackName': mark.trackName,
      'volume': mark.volume,
      'enabled': enabled,
      'createdAt': mark.createdAt,
    };
    try {
      final Object? raw = await BusHub.instance.client.bgmSceneSave(
        patch: patch,
      );
      final BgmSceneMark updated = BgmSceneMark.fromMap(BusClient.asMap(raw));
      if (!mounted) {
        return;
      }
      setState(() {
        _busyMarks.remove(ordinal);
        final int index = _marks.indexWhere(
          (BgmSceneMark m) => m.paragraphOrdinal == updated.paragraphOrdinal,
        );
        if (index >= 0) {
          final List<BgmSceneMark> next = List<BgmSceneMark>.of(_marks);
          next[index] = updated;
          _marks = next;
        }
        _lastAction =
            'bgmScene.save(paragraphOrdinal=$ordinal, enabled=$enabled) ok → 回读 enabled=${updated.enabled}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyMarks.remove(ordinal);
        _lastAction =
            'bgmScene.save(paragraphOrdinal=$ordinal, enabled=$enabled) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('启用状态更新失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busyMarks.remove(ordinal);
        _lastAction =
            'bgmScene.save(paragraphOrdinal=$ordinal, enabled=$enabled) 失败 $error';
      });
      _showMessage('启用状态更新失败：$error');
    }
  }

  Future<void> _openEffectEditor(VoiceEffectPreset? initial) async {
    final VoiceEffectPreset? saved = await showDialog<VoiceEffectPreset>(
      context: context,
      builder: (BuildContext dialogContext) =>
          _VoiceEffectEditDialog(initial: initial),
    );
    if (!mounted) {
      return;
    }
    if (saved != null) {
      setState(() {
        _lastAction =
            'voiceEffect.save(name=${saved.name}) ok → 回读 pitch=${saved.pitch.toStringAsFixed(2)} speed=${saved.speed.toStringAsFixed(2)} order=${saved.order} builtin=${saved.builtin}';
      });
      _showMessage('已保存变声器预设：${saved.displayName}');
      await _resetEffectsAndLoad();
    }
  }

  Future<void> _openMarkEditor(BgmSceneMark? initial) async {
    if (!_hasBgmContext) {
      return;
    }
    final BgmSceneMark? saved = await showDialog<BgmSceneMark>(
      context: context,
      builder: (BuildContext dialogContext) => _BgmSceneMarkEditDialog(
        initial: initial,
        bookUrl: _bookUrl,
        chapterIndex: _chapterIndex,
      ),
    );
    if (!mounted) {
      return;
    }
    if (saved != null) {
      setState(() {
        _lastAction =
            'bgmScene.save(paragraphOrdinal=${saved.paragraphOrdinal}) ok → 回读 volume=${saved.volume.toStringAsFixed(2)} enabled=${saved.enabled}';
      });
      _showMessage('已保存场景标记：第 ${saved.paragraphOrdinal + 1} 段');
      await _resetMarksAndLoad();
    }
  }

  String _readout() {
    final String focusText = _focus.isEmpty ? 'all' : _focus;
    final String bookText = _bookUrl.isEmpty ? '（空）' : _bookUrl;
    return 'voiceEffect.list/bgmScene.list · phase=$_phase'
        ' · focus=$focusText'
        ' · bookUrl=$bookText'
        ' · chapterIndex=$_chapterIndex'
        ' · 预设 ${_effects.length}/$_totalEffects'
        ' · 本章场景 ${_marks.length}/$_totalMarks'
        ' · nextCursor(effect)=${_nextEffectsCursor ?? 'null'}'
        ' · nextCursor(bgm)=${_nextMarksCursor ?? 'null'}'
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
                key: CastEffectsPage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              await _resetEffectsAndLoad();
              if (_hasBgmContext) {
                await _resetMarksAndLoad();
              }
            },
            child: ListView(
              key: CastEffectsPage.keyList,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: <Widget>[
                _buildBanner(context),
                const SizedBox(height: 12),
                _buildEffectsSection(context),
                const SizedBox(height: 16),
                _buildBgmSection(context),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBanner(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      key: CastEffectsPage.keyBanner,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '能管理数据，但当前不改变听感',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.error,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '变声器需要挂在播放器音频会话上的 AudioEffect（help/readaloud/effect 未移植）；本端只能存预设，不生效。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '背景音乐是并行第二音轨（ReadAloudBgmPlayer 未移植）；场景标记可管理，播放不发生。',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEffectsSection(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '变声器预设（${_effects.length}）',
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (_loadingEffects)
              Text(
                '加载中…',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            TextButton.icon(
              key: CastEffectsPage.keyAddEffect,
              onPressed: _phase == 'ready'
                  ? () => unawaited(_openEffectEditor(null))
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('新增预设'),
            ),
          ],
        ),
        if (_effectsError != null || _effectsErrorText.isNotEmpty)
          SizedBox(
            height: 200,
            child: ErrorView(
              message: _effectsErrorText,
              error: _effectsError,
              onRetry: () => unawaited(_resetEffectsAndLoad()),
            ),
          )
        else if (_loadingEffects && _effects.isEmpty)
          const SizedBox(
            height: 160,
            child: LoadingView(label: '正在读取变声器预设…'),
          )
        else if (_effects.isEmpty)
          SizedBox(
            height: 180,
            child: EmptyState(
              icon: Icons.record_voice_over,
              message: '还没有变声器预设。',
              actionLabel: '新增预设',
              onAction: () => unawaited(_openEffectEditor(null)),
            ),
          )
        else ...<Widget>[
          for (final VoiceEffectPreset preset in _effects)
            _buildEffectCard(context, preset),
          _buildEffectsFooter(context),
        ],
      ],
    );
  }

  Widget _buildEffectCard(BuildContext context, VoiceEffectPreset preset) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _busyEffects.contains(preset.name);
    final String builtinSuffix = preset.builtin ? ' · 内置' : '';
    return Card(
      key: Key('castEffectRow-${preset.name}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => unawaited(_openEffectEditor(preset)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      preset.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: preset.enabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${preset.summary}$builtinSuffix · 本端不生效',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'name=${preset.name} · order=${preset.order} · enabled=${preset.enabled} · builtin=${preset.builtin}',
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
                key: Key('castEffectToggle-${preset.name}'),
                value: preset.enabled,
                onChanged: busy
                    ? null
                    : (bool value) => unawaited(_toggleEffect(preset, value)),
              ),
              IconButton(
                key: Key('castEffectEdit-${preset.name}'),
                tooltip: '编辑预设',
                icon: const Icon(Icons.edit_outlined),
                onPressed: busy
                    ? null
                    : () => unawaited(_openEffectEditor(preset)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEffectsFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (_moreEffectsErrorText.isNotEmpty) {
      return Column(
        children: <Widget>[
          Text(
            _moreEffectsErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: CastEffectsPage.keyMoreEffectRetry,
            onPressed: _loadingMoreEffects
                ? null
                : () => unawaited(_loadEffects(append: true)),
            child: const Text('重试加载更多'),
          ),
        ],
      );
    }
    if (_nextEffectsCursor != null) {
      return OutlinedButton(
        key: CastEffectsPage.keyMoreEffect,
        onPressed: _loadingMoreEffects
            ? null
            : () => unawaited(_loadEffects(append: true)),
        child: _loadingMoreEffects
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text('加载更多预设（已加载 ${_effects.length} / 共 $_totalEffects 条）'),
      );
    }
    if (_effects.isNotEmpty) {
      return Text(
        '已加载全部 ${_effects.length} 条预设',
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _buildBgmSection(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                '背景音乐场景（本章 ${_marks.length} 条）',
                style: theme.textTheme.titleSmall,
              ),
            ),
            if (_loadingMarks)
              Text(
                '加载中…',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            if (_hasBgmContext)
              TextButton.icon(
                key: CastEffectsPage.keyAddMark,
                onPressed: _phase == 'ready'
                    ? () => unawaited(_openMarkEditor(null))
                    : null,
                icon: const Icon(Icons.add),
                label: const Text('新增标记'),
              ),
          ],
        ),
        if (!_hasBgmContext)
          const SizedBox(
            height: 180,
            child: EmptyState(
              icon: Icons.music_note,
              message: '需要从阅读页带着书与章号进入，才能看本章的配乐标记。',
            ),
          )
        else if (_marksError != null || _marksErrorText.isNotEmpty)
          SizedBox(
            height: 200,
            child: ErrorView(
              message: _marksErrorText,
              error: _marksError,
              onRetry: () => unawaited(_resetMarksAndLoad()),
            ),
          )
        else if (_loadingMarks && _marks.isEmpty)
          const SizedBox(
            height: 160,
            child: LoadingView(label: '正在读取本章 BGM 场景…'),
          )
        else if (_marks.isEmpty)
          SizedBox(
            height: 180,
            child: EmptyState(
              icon: Icons.music_note,
              message: '本章还没有配乐标记。',
              actionLabel: '新增标记',
              onAction: () => unawaited(_openMarkEditor(null)),
            ),
          )
        else ...<Widget>[
          for (final BgmSceneMark mark in _marks) _buildMarkCard(context, mark),
          _buildMarksFooter(context),
        ],
      ],
    );
  }

  Widget _buildMarkCard(BuildContext context, BgmSceneMark mark) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool busy = _busyMarks.contains(mark.paragraphOrdinal);
    final String stopSuffix = mark.enabled ? '' : ' · 已停用';
    return Card(
      key: Key('castBgmRow-${mark.paragraphOrdinal}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : () => unawaited(_openMarkEditor(mark)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '第 ${mark.paragraphOrdinal + 1} 段 · ${mark.trackName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: mark.enabled
                            ? scheme.onSurface
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '池：${mark.poolName} · 音量 ${mark.volume.toStringAsFixed(2)}$stopSuffix · 不生效',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'paragraphOrdinal=${mark.paragraphOrdinal} · enabled=${mark.enabled} · createdAt=${mark.createdAt}',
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
                key: Key('castBgmToggle-${mark.paragraphOrdinal}'),
                value: mark.enabled,
                onChanged: busy
                    ? null
                    : (bool value) => unawaited(_toggleMark(mark, value)),
              ),
              IconButton(
                key: Key('castBgmEdit-${mark.paragraphOrdinal}'),
                tooltip: '编辑场景标记',
                icon: const Icon(Icons.edit_outlined),
                onPressed: busy
                    ? null
                    : () => unawaited(_openMarkEditor(mark)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMarksFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (_moreMarksErrorText.isNotEmpty) {
      return Column(
        children: <Widget>[
          Text(
            _moreMarksErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: CastEffectsPage.keyMoreMarkRetry,
            onPressed: _loadingMoreMarks
                ? null
                : () => unawaited(_loadMarks(append: true)),
            child: const Text('重试加载更多'),
          ),
        ],
      );
    }
    if (_nextMarksCursor != null) {
      return OutlinedButton(
        key: CastEffectsPage.keyMoreMark,
        onPressed: _loadingMoreMarks
            ? null
            : () => unawaited(_loadMarks(append: true)),
        child: _loadingMoreMarks
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text('加载更多场景（已加载 ${_marks.length} / 共 $_totalMarks 条）'),
      );
    }
    if (_marks.isNotEmpty) {
      return Text(
        '已加载全部 ${_marks.length} 条场景标记',
        style: theme.textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: CastEffectsPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(_titleOfFocus()),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}

class _VoiceEffectEditDialog extends StatefulWidget {
  const _VoiceEffectEditDialog({this.initial});

  final VoiceEffectPreset? initial;

  @override
  State<_VoiceEffectEditDialog> createState() => _VoiceEffectEditDialogState();
}

class _VoiceEffectEditDialogState extends State<_VoiceEffectEditDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _pitchController = TextEditingController(
    text: (widget.initial?.pitch ?? 1).toString(),
  );
  late final TextEditingController _speedController = TextEditingController(
    text: (widget.initial?.speed ?? 1).toString(),
  );
  late final TextEditingController _reverbController = TextEditingController(
    text: (widget.initial?.reverbPreset ?? 0).toString(),
  );
  late bool _metal = widget.initial?.metal ?? false;
  late bool _enabled = widget.initial?.enabled ?? true;
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _nameController.dispose();
    _pitchController.dispose();
    _speedController.dispose();
    _reverbController.dispose();
    super.dispose();
  }

  bool get _isNew => widget.initial == null;

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() {
        _error = '变声器预设名不能为空';
      });
      return;
    }
    final double? pitch = double.tryParse(_pitchController.text.trim());
    if (pitch == null || !pitch.isFinite) {
      setState(() {
        _error = '音高 pitch 需为数字';
      });
      return;
    }
    final double? speed = double.tryParse(_speedController.text.trim());
    if (speed == null || !speed.isFinite) {
      setState(() {
        _error = '语速 speed 需为数字';
      });
      return;
    }
    final int? reverbPreset = int.tryParse(_reverbController.text.trim());
    if (reverbPreset == null) {
      setState(() {
        _error = '混响 reverbPreset 需为整数';
      });
      return;
    }
    final Map<String, Object?> patch = <String, Object?>{
      'name': name,
      'pitch': pitch,
      'speed': speed,
      'reverbPreset': reverbPreset,
      'metal': _metal,
      'enabled': _enabled,
    };
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final Object? raw = await BusHub.instance.client.voiceEffectSave(
        patch: patch,
      );
      final VoiceEffectPreset saved = VoiceEffectPreset.fromMap(
        BusClient.asMap(raw),
      );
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
    String hint = '',
    String helper = '',
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: key,
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint.isEmpty ? null : hint,
          helperText: helper.isEmpty ? null : helper,
          helperMaxLines: 2,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _switchField({
    required Key key,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SwitchListTile(
        key: key,
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return AlertDialog(
      key: const Key('castEffectEditDialog'),
      title: Text(_isNew ? '新增变声器预设' : '编辑变声器预设'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _labeledField(
                key: const Key('castEffectEditName'),
                controller: _nameController,
                label: '预设名称',
                hint: '保存时 trim，不能为空',
                helper: _isNew
                    ? '新建时 order=max+1、createdAt=now（服务端分配）'
                    : '预设以 name 为键：同名覆盖保留 builtin/createdAt；改名按新预设保存（旧预设保留）',
              ),
              _labeledField(
                key: const Key('castEffectEditPitch'),
                controller: _pitchController,
                label: '音高 pitch',
                hint: '默认 1',
              ),
              _labeledField(
                key: const Key('castEffectEditSpeed'),
                controller: _speedController,
                label: '语速 speed',
                hint: '默认 1',
              ),
              _labeledField(
                key: const Key('castEffectEditReverb'),
                controller: _reverbController,
                label: '混响 reverbPreset（整数）',
                hint: '默认 0',
              ),
              _switchField(
                key: const Key('castEffectEditMetal'),
                label: '金属感（metal）',
                value: _metal,
                onChanged: _saving
                    ? null
                    : (bool value) {
                        setState(() {
                          _metal = value;
                        });
                      },
              ),
              _switchField(
                key: const Key('castEffectEditEnabled'),
                label: '启用（enabled）',
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (bool value) {
                        setState(() {
                          _enabled = value;
                        });
                      },
              ),
              Text(
                '内置（builtin）由服务端保留，不在表单中编辑；本端播放不生效。',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error,
                    key: const Key('castEffectEditError'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('castEffectEditCancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('castEffectEditSave'),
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

class _BgmSceneMarkEditDialog extends StatefulWidget {
  const _BgmSceneMarkEditDialog({
    this.initial,
    required this.bookUrl,
    required this.chapterIndex,
  });

  final BgmSceneMark? initial;
  final String bookUrl;
  final int chapterIndex;

  @override
  State<_BgmSceneMarkEditDialog> createState() =>
      _BgmSceneMarkEditDialogState();
}

class _BgmSceneMarkEditDialogState extends State<_BgmSceneMarkEditDialog> {
  late final TextEditingController _ordinalController = TextEditingController(
    text: (widget.initial?.paragraphOrdinal ?? 0).toString(),
  );
  late final TextEditingController _poolNameController = TextEditingController(
    text: widget.initial?.poolName ?? '',
  );
  late final TextEditingController _trackNameController = TextEditingController(
    text: widget.initial?.trackName ?? '',
  );
  late final TextEditingController _volumeController = TextEditingController(
    text: (widget.initial?.volume ?? 1).toString(),
  );
  late bool _enabled = widget.initial?.enabled ?? true;
  bool _saving = false;
  String _error = '';

  @override
  void dispose() {
    _ordinalController.dispose();
    _poolNameController.dispose();
    _trackNameController.dispose();
    _volumeController.dispose();
    super.dispose();
  }

  bool get _isNew => widget.initial == null;

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    final int? ordinal = _isNew
        ? int.tryParse(_ordinalController.text.trim())
        : widget.initial?.paragraphOrdinal;
    if (ordinal == null || ordinal < 0) {
      setState(() {
        _error = '段序号 paragraphOrdinal 需为非负整数';
      });
      return;
    }
    final double? rawVolume = double.tryParse(_volumeController.text.trim());
    if (rawVolume == null || !rawVolume.isFinite) {
      setState(() {
        _error = '音量 volume 需为数字（0..1）';
      });
      return;
    }
    final double volume = rawVolume < 0
        ? 0
        : (rawVolume > 1 ? 1 : rawVolume);
    final Map<String, Object?> patch = <String, Object?>{
      'bookUrl': widget.bookUrl,
      'chapterIndex': widget.chapterIndex,
      'paragraphOrdinal': ordinal,
      'poolName': _poolNameController.text.trim(),
      'trackName': _trackNameController.text.trim(),
      'volume': volume,
      'enabled': _enabled,
      if (!_isNew) 'createdAt': widget.initial!.createdAt,
    };
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final Object? raw = await BusHub.instance.client.bgmSceneSave(
        patch: patch,
      );
      final BgmSceneMark saved = BgmSceneMark.fromMap(BusClient.asMap(raw));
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
    String hint = '',
    String helper = '',
    bool enabled = true,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        key: key,
        controller: controller,
        enabled: enabled,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint.isEmpty ? null : hint,
          helperText: helper.isEmpty ? null : helper,
          helperMaxLines: 3,
          isDense: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _switchField({
    required Key key,
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SwitchListTile(
        key: key,
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
        value: value,
        onChanged: onChanged,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return AlertDialog(
      key: const Key('castBgmEditDialog'),
      title: Text(_isNew ? '新增背景音乐场景标记' : '编辑背景音乐场景标记'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'bookUrl=$_bookUrlText · chapterIndex=${widget.chapterIndex}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
              const SizedBox(height: 8),
              _labeledField(
                key: const Key('castBgmEditOrdinal'),
                controller: _ordinalController,
                label: '段序号 paragraphOrdinal（从 0 起）',
                hint: '第 N 段 = paragraphOrdinal + 1',
                helper: _isNew
                    ? 'put 主键之一：bookUrl + chapterIndex + paragraphOrdinal'
                    : '编辑时锁定：段序号是 put 主键之一，改键会变成新增',
                enabled: _isNew && !_saving,
              ),
              const SizedBox(height: 2),
              _labeledField(
                key: const Key('castBgmEditPoolName'),
                controller: _poolNameController,
                label: '曲池名 poolName',
                hint: '保存时 trim',
              ),
              _labeledField(
                key: const Key('castBgmEditTrackName'),
                controller: _trackNameController,
                label: '曲目名 trackName',
                hint: '保存时 trim',
              ),
              _labeledField(
                key: const Key('castBgmEditVolume'),
                controller: _volumeController,
                label: '音量 volume（0..1）',
                hint: '缺省/null 服务端保留旧值或 1',
                helper: '超出 0..1 会按服务端同语义夹取到边界',
              ),
              _switchField(
                key: const Key('castBgmEditEnabled'),
                label: '启用（enabled）',
                value: _enabled,
                onChanged: _saving
                    ? null
                    : (bool value) {
                        setState(() {
                          _enabled = value;
                        });
                      },
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error,
                    key: const Key('castBgmEditError'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('castBgmEditCancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('castBgmEditSave'),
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

  String get _bookUrlText {
    final String value = widget.initial?.bookUrl ?? widget.bookUrl;
    return value.isEmpty ? '（空）' : value;
  }
}
