// readaloud_page.dart —— 朗读主屏（#527 迁移批；消费 readaloud.control / readaloud.state 事件 /
// readaloud.capability / settings.readAloud.get|update / readaloud.voice.list / cast.role.list，registry 138）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/ReadAloudRouteScreen.ets（877 行；朗读主屏）
//   entry/src/main/ets/ui/book/readaloud/ReadAloudViewModel.ets（load/dispatch/效果/设置落盘口径）
//   entry/src/main/ets/ui/book/readaloud/ReadAloudContract.ets（UiState/Intent/Effect）
//   entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets（引擎清单选择口径，只取引擎选择一行）
//   entry/src/main/ets/bridge/methods/ControlMethods.ets（readaloud.control 动作面/返回形状）
//   entry/src/main/ets/bridge/BusStateEvents.ets + BusSubscriptions.ets（readaloud.state 帧载荷）
//   entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（readaloud.capability / readaloud.voice.list 行投影）
//   entry/src/main/ets/bridge/methods/SettingsMethods.ets（settings.readAloud.get/update → {entity,values}）
// 路由：MainNavKey.ets:49 ROUTE_READ_ALOUD='book/readaloud' → main.dart 命名路由 /book/readaloud；
//   arguments = ReadAloudParam 形状 Map{bookUrl, bookTitle, autoPlay}（MainNavKey.ets:190）或 bookUrl String。
//
// 功能点映射（ArkTS 朗读主屏 → Flutter）：
//   1. 顶栏：返回按钮 readAloudBack / 标题「朗读」/ 书名（路由 bookTitle）/ 状态标签（朗读中/已暂停/未开始）。
//   2. 能力横幅：engineType=system 且 readaloud.capability.ready=false → 三行警示（原因取 engines 系统项 reason）。
//   3. 播放卡：章节头（第 N 章 | 未开始）+ 引擎徽标（HTTP TTS/云端 TTS/系统 TTS）、章节标题、当前段落
//      paragraphText（2 行省略）、进度条（chapterPosition/chapterLength）、上一章/上一段/播放|暂停/下一段/下一章、
//      停止（契约 action stop，主屏新增入口）、跟随阅读位置读数（readaloud.state/control 的 followReadAloudPosition）、
//      系统 TTS 不可用提示；foregroundAvailable = engineType!=system || capability.ready。
//   4. 引擎卡（ReadAloudConfigContent 引擎选择行的契约等价物）：当前引擎（capability.engines × settings
//      appTtsEngine）+ 选择引擎弹层；选择写 settings.readAloud.update(patch:{appTtsEngine})，随后
//      readaloud.control(action=load) 刷新 engineType；不可用引擎照列并直出 reason（不隐藏、不冒充可用）。
//   5. 语速卡：Slider 0..80 step 1（跟随系统时禁用）+ 倍速文本 (speechRate+5)/10，松手 setSpeechRate；
//      「跟随系统语速」Switch → setFollowSystemRate；写后 settings.readAloud.get 回读对账（ttsSpeechRate/ttsFollowSys）。
//   6. 定时卡 + 定时弹层：「N 分钟后停 / 再读 N 章后停 / 未设置」；分钟 Slider 0..180 step 10 → setTimerMinutes；
//      章节 Slider 0..50 step 1 → setTimerChapters；「关闭定时」两项清零后关层；「完成」关层；
//      写后 settings.readAloud.get 回读对账（ttsTimer/readAloudTimerChapters）；空闲态 timer* 统一走
//      _applyIdleTimerFallback（按 readAloudTimerMode 从 settings 快照还原分钟/章节值，覆盖会话真源 0/0；
//      应用于 _reload/_send/_onBusEvent 与引擎切换 load 回填，播放中仍以 session 实时倒计时为准）。
//   7. 音色卡 + 音色弹层：readaloud.voice.list 全量分页；行显示 displayName + 引擎副标题（HTTP 源/系统不可用/
//      已排除/不可用/已停用）与「已选」；点选 send selectVoice，effects 逐条 snack；无音色提示不弹层；
//      系统音色记录存在时底部提示不可用。
//   8. 角色绑定卡：cast.role.list 全量分页；空态文案同 ArkTS；行「绑定当前音色」→ readaloud.control
//      action=bindCastVoice(params:{roleId,voiceId})，回包 effects（已绑定/角色不存在）+ 重读角色列表。
//   9. 更多设置：角色列表（需 bookUrl）/音色池/正则角色规则/变声器与背景音乐/胶囊样式/云端引擎 → 既有命名路由；
//      不照 ArkTS 的「数据层未接线」入口判据（Flutter 子页自带空/错态），角色列表无 bookUrl 时置灰并直出原因。
//  10. 读数行 readAloudReadout：phase/status/book/chapter/pos/rate/followSys/timer/engine/voice/voices/casts/
//      events/busy/last/readback，设备点检对读。
//
// 契约与取舍：
//   - 事件：init 订阅 BusHub.instance.events（kBusTopics 已含 readaloud.state），dispose 取消；boot 走
//     ensureConnected → ensureSubscribed；readaloud.state 恒 done=false/error=null，按 9 字段载荷就地更新
//     （chapterIndex<0 / chapterTitle 空值不回退，同 ReadAloudViewModel.applySession）。
//   - 错误：BusException 的 arktsCode 一律透传（ErrorView 展示加载错误码；操作失败 snack 带码）。
//   - 不发明字段：所有字段名取 readaloud.control 返回 / readaloud.state 载荷 / capability 行投影 / voice 行投影。
//   - 不建：ArkTS depsBanner（契约未暴露 depsReady）、听书音频下载卡（readaloud.control 无下载动作与进度）、
//     selectChapter 跳章入口（主屏真源无目录选择 UI，仅契约动作存在）；不伪造以上入口。
// 设备点检句柄：readAloudReadout / readAloudBack / readAloudStatus / readAloudCapabilityBanner /
//   readAloudPlayPause / readAloudStop / readAloudPrevChapter / readAloudPrevParagraph / readAloudNextParagraph /
//   readAloudNextChapter / readAloudFollowPosition / readAloudEnginePick / readAloudEngineDescription /
//   readAloudEngineRow-<id> / readAloudRateSlider / readAloudFollowSysSwitch / readAloudTimerCard /
//   readAloudTimerSheet / readAloudTimerMinutesSlider / readAloudTimerChaptersSlider / readAloudTimerClear /
//   readAloudTimerDone / readAloudVoiceCard / readAloudVoiceSheet / readAloudVoiceRow-<id> /
//   readAloudCastBind-<id> / readAloudCastRetry / readAloudEntry-<roles|voices|regex|effects|capsuleStyle|cloudtts>。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

int _asInt(Object? value, [int fallback = 0]) {
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

String _asString(Object? value, [String fallback = '']) {
  if (value is String) {
    return value;
  }
  if (value == null) {
    return fallback;
  }
  return value.toString();
}

bool _asBool(Object? value, [bool fallback = false]) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    return value == 'true' || value == '1';
  }
  return fallback;
}

int _clampInt(int value, int min, int max) {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

Map<String, Object?> _valuesOf(Map<String, Object?> ack) {
  final Object? values = ack['values'];
  return values is Map ? Map<String, Object?>.from(values) : <String, Object?>{};
}

List<String> _effectsOf(Map<String, Object?> ack) {
  final Object? raw = ack['effects'];
  if (raw is! List) {
    return const <String>[];
  }
  final List<String> out = <String>[];
  for (final Object? item in raw) {
    if (item != null) {
      final String text = item.toString();
      if (text.isNotEmpty) {
        out.add(text);
      }
    }
  }
  return out;
}

bool _settingEquals(Object? actual, Object? expected) {
  if (actual is num && expected is num) {
    return actual.toInt() == expected.toInt();
  }
  return actual == expected;
}

/// 朗读页状态投影（字段名取 readaloud.control 返回 / readaloud.state 载荷，不发明字段）。
class _ReadAloudState {
  const _ReadAloudState({
    this.status = 'idle',
    this.bookUrl = '',
    this.chapterIndex = -1,
    this.chapterPosition = 0,
    this.chapterLength = 0,
    this.chapterTitle = '',
    this.paragraphText = '',
    this.timerMinutes = 0,
    this.timerChapters = 0,
    this.followReadAloudPosition = true,
    this.speechRate = 5,
    this.followSystemRate = true,
    this.engineType = 'system',
    this.selectedVoiceId = '',
  });

  final String status;
  final String bookUrl;
  final int chapterIndex;
  final int chapterPosition;
  final int chapterLength;
  final String chapterTitle;
  final String paragraphText;
  final int timerMinutes;
  final int timerChapters;
  final bool followReadAloudPosition;
  final int speechRate;
  final bool followSystemRate;
  final String engineType;
  final String selectedVoiceId;

  String get statusLabel {
    if (status == 'playing') {
      return '朗读中';
    }
    if (status == 'paused') {
      return '已暂停';
    }
    return '未开始';
  }

  double get progressFraction {
    if (chapterLength <= 0) {
      return 0;
    }
    final double raw = chapterPosition / chapterLength;
    if (raw < 0) {
      return 0;
    }
    if (raw > 1) {
      return 1;
    }
    return raw;
  }

  String get engineBadge {
    if (engineType == 'http') {
      return 'HTTP TTS';
    }
    if (engineType == 'cloud_tts') {
      return '云端 TTS';
    }
    return '系统 TTS';
  }

  _ReadAloudState copyWith({
    int? timerMinutes,
    int? timerChapters,
    int? speechRate,
    bool? followSystemRate,
  }) {
    return _ReadAloudState(
      status: status,
      bookUrl: bookUrl,
      chapterIndex: chapterIndex,
      chapterPosition: chapterPosition,
      chapterLength: chapterLength,
      chapterTitle: chapterTitle,
      paragraphText: paragraphText,
      timerMinutes: timerMinutes ?? this.timerMinutes,
      timerChapters: timerChapters ?? this.timerChapters,
      followReadAloudPosition: followReadAloudPosition,
      speechRate: speechRate ?? this.speechRate,
      followSystemRate: followSystemRate ?? this.followSystemRate,
      engineType: engineType,
      selectedVoiceId: selectedVoiceId,
    );
  }

  /// readaloud.control 回包：全量状态快照。
  _ReadAloudState applyControl(Map<String, Object?> p) {
    return _ReadAloudState(
      status: _asString(p['status'], status),
      bookUrl: _asString(p['bookUrl'], bookUrl),
      chapterIndex: _asInt(p['chapterIndex'], chapterIndex),
      chapterPosition: _asInt(p['chapterPosition'], chapterPosition),
      chapterLength: _asInt(p['chapterLength'], chapterLength),
      chapterTitle: _asString(p['chapterTitle'], chapterTitle),
      paragraphText: _asString(p['paragraphText'], paragraphText),
      timerMinutes: _asInt(p['timerMinutes'], timerMinutes),
      timerChapters: _asInt(p['timerChapters'], timerChapters),
      followReadAloudPosition: _asBool(p['followReadAloudPosition'], followReadAloudPosition),
      speechRate: _asInt(p['speechRate'], speechRate),
      followSystemRate: _asBool(p['followSystemRate'], followSystemRate),
      engineType: _asString(p['engineType'], engineType),
      selectedVoiceId: _asString(p['selectedVoiceId'], selectedVoiceId),
    );
  }

  /// readaloud.state 事件：9 字段载荷；chapterIndex<0 / chapterTitle 空不回退旧值（同 applySession）。
  _ReadAloudState applyEvent(Map<String, Object?> p) {
    final String nextTitle = _asString(p['chapterTitle'], '');
    final int nextIndex = _asInt(p['chapterIndex'], chapterIndex);
    return _ReadAloudState(
      status: _asString(p['status'], status),
      bookUrl: bookUrl,
      chapterIndex: nextIndex >= 0 ? nextIndex : chapterIndex,
      chapterPosition: _asInt(p['chapterPosition'], chapterPosition),
      chapterLength: _asInt(p['chapterLength'], chapterLength),
      chapterTitle: nextTitle.isEmpty ? chapterTitle : nextTitle,
      paragraphText: _asString(p['paragraphText'], paragraphText),
      timerMinutes: _asInt(p['timerMinutes'], timerMinutes),
      timerChapters: _asInt(p['timerChapters'], timerChapters),
      followReadAloudPosition: _asBool(p['followReadAloudPosition'], followReadAloudPosition),
      speechRate: speechRate,
      followSystemRate: followSystemRate,
      engineType: engineType,
      selectedVoiceId: selectedVoiceId,
    );
  }
}

/// readaloud.voice.list 的一行（契约 ReadAloudVoice 行投影中本页消费的子集）。
class _VoiceRow {
  const _VoiceRow({
    required this.id,
    required this.engineType,
    required this.engineId,
    required this.displayName,
    required this.enabled,
    required this.available,
    required this.excluded,
  });

  factory _VoiceRow.fromRow(Map<String, Object?> row) {
    return _VoiceRow(
      id: _asString(row['id']),
      engineType: _asString(row['engineType']),
      engineId: _asString(row['engineId']),
      displayName: _asString(row['displayName']),
      enabled: _asBool(row['enabled'], true),
      available: _asBool(row['available'], true),
      excluded: _asBool(row['excluded'], false),
    );
  }

  final String id;
  final String engineType;
  final String engineId;
  final String displayName;
  final bool enabled;
  final bool available;
  final bool excluded;

  /// ArkTS ReadAloudViewModel.reloadVoices 的 displayName 回落口径：空则取 id。
  String get displayLabel => displayName.isEmpty ? id : displayName;

  /// ArkTS ReadAloudRouteScreen.voiceSubtitle 逐字对应。
  String get subtitle {
    String engine;
    if (engineType == 'http') {
      engine = 'HTTP 源 $engineId';
    } else if (engineType == 'system') {
      engine = '系统音色（本 SDK 不可用）';
    } else {
      engine = engineType;
    }
    if (excluded) {
      return '$engine · 已排除';
    }
    if (!available) {
      return '$engine · 不可用';
    }
    if (!enabled) {
      return '$engine · 已停用';
    }
    return engine;
  }
}

/// cast.role.list 的一行（本页消费 id/name/voiceId）。
class _CastRoleRow {
  const _CastRoleRow({required this.id, required this.name, required this.voiceId});

  factory _CastRoleRow.fromRow(Map<String, Object?> row) {
    return _CastRoleRow(
      id: _asString(row['id']),
      name: _asString(row['name']),
      voiceId: _asString(row['voiceId']),
    );
  }

  final String id;
  final String name;
  final String voiceId;

  String get displayName => name.isEmpty ? id : name;
}

/// readaloud.capability.engines 的一行（ReadAloudEngineEntry 行投影）。
class _EngineRow {
  const _EngineRow({
    required this.id,
    required this.kind,
    required this.engineId,
    required this.displayName,
    required this.providerName,
    required this.available,
    required this.reason,
  });

  factory _EngineRow.fromRow(Map<String, Object?> row) {
    return _EngineRow(
      id: _asString(row['id']),
      kind: _asString(row['kind']),
      engineId: _asString(row['engineId']),
      displayName: _asString(row['displayName']),
      providerName: _asString(row['providerName']),
      available: _asBool(row['available'], true),
      reason: _asString(row['reason']),
    );
  }

  final String id;
  final String kind;
  final String engineId;
  final String displayName;
  final String providerName;
  final bool available;
  final String reason;

  String get label => available ? displayName : '$displayName（不可用）';

  String get subtitle {
    if (!available) {
      return reason.isEmpty ? '不可用' : reason;
    }
    if (kind == 'http') {
      return engineId.isEmpty ? 'HTTP 源' : 'HTTP 源 $engineId';
    }
    if (kind == 'system') {
      return '系统语音合成';
    }
    return kind;
  }

  /// 落 PreferKey.ttsEngine 的偏好值（ReadAloudEngineCatalog.toPreferenceValue 同分支口径）。
  /// http → engineId；system 缺省 → 空串（落 null）；system 指定 id → SelectItem JSON；cloud → null（不可选）。
  String? get preferenceValue {
    if (kind == 'http') {
      return engineId;
    }
    if (kind == 'system') {
      if (engineId.isEmpty) {
        return '';
      }
      return '{"title":${jsonEncode(displayName)},"value":${jsonEncode(engineId)}}';
    }
    return null;
  }
}

/// 朗读主屏（/book/readaloud，arguments = ReadAloudParam Map 或 bookUrl String）。
class ReadAloudPage extends StatefulWidget {
  const ReadAloudPage({super.key});

  static const Key keyReadout = Key('readAloudReadout');

  @override
  State<ReadAloudPage> createState() => _ReadAloudPageState();
}

class _ReadAloudPageState extends State<ReadAloudPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  bool _loaded = false;
  bool _loading = false;
  BusException? _error;
  String _errorText = '';

  String _bookUrlArg = '';
  String _bookTitle = '';
  bool _autoPlay = false;
  bool _booted = false;

  _ReadAloudState _state = const _ReadAloudState();
  final List<_VoiceRow> _voices = <_VoiceRow>[];
  final List<_CastRoleRow> _casts = <_CastRoleRow>[];
  final List<_EngineRow> _engines = <_EngineRow>[];
  Map<String, Object?> _settingsValues = const <String, Object?>{};
  bool _systemTtsAvailable = false;
  String _systemTtsReason = '';

  bool _castsLoading = false;
  String _castsErrorText = '';

  bool _busy = false;
  String _busyLabel = '';
  int? _rateDraft;
  int _eventsReceived = 0;
  String _lastAction = '尚未执行操作';
  String _lastReadback = '';

  StreamSubscription<BusEvent>? _sub;

  String get _effectiveBookUrl => _state.bookUrl.isNotEmpty ? _state.bookUrl : _bookUrlArg;

  bool get _foregroundAvailable => _state.engineType != 'system' || _systemTtsAvailable;

  /// 空闲态定时读数兜底（#733 O-R4-3）：readaloud.control/state 的 timer* 来自会话真源，
  /// 服务未运行时不会被 setTimer 改写（回包 0/0）→ 空闲态按 settings 快照
  /// （readAloudTimerMode / ttsTimer / readAloudTimerChapters）还原；播放中仍走 session 实时倒计时。
  _ReadAloudState _applyIdleTimerFallback(_ReadAloudState next) {
    if (next.status != 'idle') {
      return next;
    }
    final Map<String, Object?> settings = _settingsValues;
    if (settings['readAloudTimerMode'] == 'chapter') {
      return next.copyWith(
        timerMinutes: 0,
        timerChapters: _asInt(settings['readAloudTimerChapters']),
      );
    }
    return next.copyWith(
      timerMinutes: _asInt(settings['ttsTimer']),
      timerChapters: 0,
    );
  }

  String get _selectedEngineValue {
    final Object? raw = _settingsValues['appTtsEngine'];
    return raw is String ? raw : '';
  }

  _EngineRow? get _currentEngineRow {
    final String selected = _selectedEngineValue;
    for (final _EngineRow engine in _engines) {
      final String? value = engine.preferenceValue;
      if (value != null && value == selected) {
        return engine;
      }
    }
    return null;
  }

  String get _engineDescription {
    if (_engines.isEmpty) {
      return '引擎清单为空（readaloud.capability 未返回引擎）';
    }
    final _EngineRow? current = _currentEngineRow;
    if (current != null && !current.available) {
      return current.reason.isEmpty ? '当前引擎不可用' : current.reason;
    }
    return '选择后落 PreferKey.ttsEngine（appTtsEngine）；系统语音合成是否可用由服务端能力项给出';
  }

  String get _selectedVoiceName {
    final String id = _state.selectedVoiceId;
    if (id.isEmpty) {
      return '未绑定';
    }
    for (final _VoiceRow voice in _voices) {
      if (voice.id == id) {
        return voice.displayLabel;
      }
    }
    return id;
  }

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

  String get _readoutText {
    final String book = _effectiveBookUrl.isEmpty ? '-' : _effectiveBookUrl;
    final String voice = _state.selectedVoiceId.isEmpty ? '-' : _state.selectedVoiceId;
    final String readback = _lastReadback.isEmpty ? '' : ' readback=$_lastReadback';
    return 'phase=$_phase status=${_state.status} book=$book chapter=${_state.chapterIndex} '
        'pos=${_state.chapterPosition}/${_state.chapterLength} rate=${_state.speechRate} '
        'followSys=${_state.followSystemRate ? 1 : 0} timer=${_state.timerMinutes}/${_state.timerChapters} '
        'engine=${_state.engineType} voice=$voice voices=${_voices.length} casts=${_casts.length} '
        'events=$_eventsReceived busy=${_busy ? _busyLabel : 'idle'} last=$_lastAction$readback';
  }

  @override
  void initState() {
    super.initState();
    // 事件订阅在 init 挂上（BusHub 单点广播流，不新建 EventChannel），dispose 释放。
    _sub = BusHub.instance.events.listen(_onBusEvent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _bookUrlArg = args;
    } else if (args is Map) {
      final Object? bookUrl = args['bookUrl'];
      final Object? bookTitle = args['bookTitle'];
      final Object? autoPlay = args['autoPlay'];
      _bookUrlArg = bookUrl is String ? bookUrl : '';
      _bookTitle = bookTitle is String ? bookTitle : '';
      _autoPlay = autoPlay is bool ? autoPlay : false;
    }
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }

  void _onBusEvent(BusEvent event) {
    if (event.topic != 'readaloud.state' || !mounted) {
      return;
    }
    setState(() {
      _eventsReceived += 1;
      _state = _applyIdleTimerFallback(_state.applyEvent(event.payload));
    });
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
    try {
      await hub.ensureSubscribed();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _detail = 'subscribe failed: ${error.message}（${error.arktsCode}）';
        _lastAction = 'subscribe 失败（${error.arktsCode}）';
      });
    }
    if (!mounted) {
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

  /// 首次装载：readaloud.control(load) + readaloud.capability + settings.readAloud.get + readaloud.voice.list，
  /// 再读 cast.role.list（可选，失败不挡主屏）；autoPlay 时按 ArkTS 语义在 idle + 前台可用时起播。
  Future<void> _reload() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _loading = true;
      _loaded = false;
      _error = null;
      _errorText = '';
      _rateDraft = null;
    });
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> control = await bus.readaloudControl(
        action: 'load',
        bookUrl: _bookUrlArg.isEmpty ? null : _bookUrlArg,
      );
      final Map<String, Object?> capability = await bus.readaloudCapability();
      final Map<String, Object?> settingsAck = await bus.settingsReadAloudGet();
      final List<_VoiceRow> voices = await _fetchVoices();
      final Map<String, Object?> settingsValues = _valuesOf(settingsAck);
      final List<_EngineRow> engines = _enginesOf(capability);
      final String systemReason = _systemReasonOf(engines);
      if (!mounted) {
        return;
      }
      _ReadAloudState next = _state.applyControl(control);
      // 契约缺字段时的设置兜底（正常 readaloud.control 回包字段齐全，走不到兜底）。
      if (!control.containsKey('speechRate') && settingsValues['ttsSpeechRate'] is num) {
        next = next.copyWith(speechRate: (settingsValues['ttsSpeechRate'] as num).toInt());
      }
      if (!control.containsKey('followSystemRate') && settingsValues['ttsFollowSys'] is bool) {
        next = next.copyWith(followSystemRate: settingsValues['ttsFollowSys'] as bool);
      }
      setState(() {
        // 先换 settings 快照，再套空闲态定时兜底（#733 O-R4-3）。
        _settingsValues = settingsValues;
        _state = _applyIdleTimerFallback(next);
        _voices
          ..clear()
          ..addAll(voices);
        _engines
          ..clear()
          ..addAll(engines);
        _systemTtsAvailable = _asBool(capability['ready']);
        _systemTtsReason = systemReason;
        _loading = false;
        _loaded = true;
        _lastAction = 'load';
      });
      await _reloadCasts();
      if (!mounted) {
        return;
      }
      if (_autoPlay && _state.status == 'idle' && _foregroundAvailable) {
        await _send('togglePlay');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loaded = false;
        _error = error;
        _errorText = '读取朗读状态失败：${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loaded = false;
        _error = null;
        _errorText = '读取朗读状态失败：$error';
      });
    }
  }

  List<_EngineRow> _enginesOf(Map<String, Object?> capability) {
    final Object? raw = capability['engines'];
    if (raw is! List) {
      return <_EngineRow>[];
    }
    final List<_EngineRow> out = <_EngineRow>[];
    for (final Object? item in raw) {
      if (item is Map) {
        out.add(_EngineRow.fromRow(Map<String, Object?>.from(item)));
      }
    }
    return out;
  }

  String _systemReasonOf(List<_EngineRow> engines) {
    for (final _EngineRow engine in engines) {
      if (engine.kind == 'system') {
        return engine.reason;
      }
    }
    return '';
  }

  /// readaloud.voice.list 全量分页（nextCursor 原样回传，limit=200 上限，环上限 50 页）。
  Future<List<_VoiceRow>> _fetchVoices() async {
    final List<_VoiceRow> rows = <_VoiceRow>[];
    String? cursor;
    int guard = 0;
    while (guard < 50) {
      guard += 1;
      final Map<String, Object?> page =
          await BusHub.instance.client.readaloudVoiceList(limit: 200, cursor: cursor);
      final Object? rawItems = page['items'];
      if (rawItems is List) {
        for (final Object? item in rawItems) {
          if (item is Map) {
            rows.add(_VoiceRow.fromRow(Map<String, Object?>.from(item)));
          }
        }
      }
      final Object? next = page['nextCursor'];
      cursor = next is String && next.isNotEmpty ? next : null;
      if (cursor == null) {
        break;
      }
    }
    return rows;
  }

  /// cast.role.list 全量分页（无 bookUrl 不调，同 ArkTS reloadCasts 空串短路）；失败只记卡内错误。
  Future<void> _reloadCasts() async {
    final String bookUrl = _effectiveBookUrl;
    if (!mounted) {
      return;
    }
    if (bookUrl.isEmpty) {
      setState(() {
        _casts.clear();
        _castsLoading = false;
        _castsErrorText = '';
      });
      return;
    }
    setState(() {
      _castsLoading = true;
      _castsErrorText = '';
    });
    try {
      final List<_CastRoleRow> rows = <_CastRoleRow>[];
      String? cursor;
      int guard = 0;
      while (guard < 50) {
        guard += 1;
        final Map<String, Object?> page = await BusHub.instance.client.castRoleList(
          bookUrl: bookUrl,
          limit: 200,
          cursor: cursor,
        );
        final Object? rawItems = page['items'];
        if (rawItems is List) {
          for (final Object? item in rawItems) {
            if (item is Map) {
              rows.add(_CastRoleRow.fromRow(Map<String, Object?>.from(item)));
            }
          }
        }
        final Object? next = page['nextCursor'];
        cursor = next is String && next.isNotEmpty ? next : null;
        if (cursor == null) {
          break;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _casts
          ..clear()
          ..addAll(rows);
        _castsLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _castsLoading = false;
        _castsErrorText = '读取角色失败：${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _castsLoading = false;
        _castsErrorText = '读取角色失败：$error';
      });
    }
  }

  /// 唯一操作出口：readaloud.control 回包全量回填 + effects 展示 + 写后设置回读对账。
  Future<bool> _send(String action, {Map<String, Object?>? params, int? timerValue}) async {
    if (_busy) {
      return false;
    }
    setState(() {
      _busy = true;
      _busyLabel = '执行 $action…';
    });
    bool ok = false;
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.readaloudControl(
        action: action,
        bookUrl: _effectiveBookUrl.isEmpty ? null : _effectiveBookUrl,
        params: params,
      );
      if (!mounted) {
        return false;
      }
      final _ReadAloudState next = _applyIdleTimerFallback(_state.applyControl(ack));
      final List<String> effects = _effectsOf(ack);
      setState(() {
        _state = next;
        _lastAction = action;
      });
      if (effects.isNotEmpty) {
        _showSnack(effects.join('；'));
      }
      if (action == 'bindCastVoice') {
        await _reloadCasts();
      }
      if (action == 'selectVoice') {
        // selectVoice 可能改写 ttsEngine 偏好（http 音色 → 源 id），刷新设置快照保持引擎卡一致。
        await _refreshSettingsValues();
      }
      if (action == 'setSpeechRate' ||
          action == 'setFollowSystemRate' ||
          action == 'setTimerMinutes' ||
          action == 'setTimerChapters') {
        await _verifySetting(action, timerValue);
      }
      ok = true;
    } on BusException catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _lastAction = '$action 失败（${error.arktsCode}）';
      });
      _showSnack('$action 失败（${error.arktsCode}）：${error.message}');
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _lastAction = '$action 失败';
      });
      _showSnack('$action 失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = '';
        });
      }
    }
    return ok;
  }

  Future<void> _refreshSettingsValues() async {
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.settingsReadAloudGet();
      if (!mounted) {
        return;
      }
      final Map<String, Object?> values = _valuesOf(ack);
      setState(() {
        _settingsValues = values;
        _lastReadback = 'appTtsEngine=${values['appTtsEngine'] ?? ''}';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastReadback = 'settings 刷新失败（${error.arktsCode}）';
      });
    }
  }

  /// 写后回读：settings.readAloud.get 对账同键；空闲态 timer* 以持久化值为准（会话真源未被 setTimer 改写）。
  Future<void> _verifySetting(String action, int? timerValue) async {
    final String key;
    final Object expected;
    if (action == 'setSpeechRate') {
      key = 'ttsSpeechRate';
      expected = _state.speechRate;
    } else if (action == 'setFollowSystemRate') {
      key = 'ttsFollowSys';
      expected = _state.followSystemRate;
    } else if (action == 'setTimerMinutes') {
      key = 'ttsTimer';
      expected = timerValue == null ? _state.timerMinutes : _clampInt(timerValue, 0, 180);
    } else {
      key = 'readAloudTimerChapters';
      expected = timerValue == null ? _state.timerChapters : _clampInt(timerValue, 0, 50);
    }
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.settingsReadAloudGet();
      if (!mounted) {
        return;
      }
      final Map<String, Object?> values = _valuesOf(ack);
      final Object? actual = values[key];
      final bool match = _settingEquals(actual, expected);
      setState(() {
        _settingsValues = values;
        _lastReadback = match
            ? '$key=$actual 一致'
            : '$key 回读不一致（期望 $expected，实际 $actual）';
        if (_state.status == 'idle') {
          _ReadAloudState next = _applyIdleTimerFallback(_state);
          if (action == 'setTimerMinutes' && actual is num) {
            next = next.copyWith(timerMinutes: actual.toInt());
          }
          if (action == 'setTimerChapters' && actual is num) {
            next = next.copyWith(timerChapters: actual.toInt());
          }
          _state = next;
        }
      });
      if (!match) {
        _showSnack('设置回读不一致：$key 期望 $expected，实际 $actual');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastReadback = '$key 回读失败（${error.arktsCode}）';
      });
    }
  }

  void _showSnack(String text) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _commitRate(int value) async {
    await _send('setSpeechRate', params: <String, Object?>{'value': _clampInt(value, 0, 80)});
    if (!mounted) {
      return;
    }
    setState(() {
      _rateDraft = null;
    });
  }

  Future<void> _bindCastVoice(_CastRoleRow cast) async {
    final String voiceId = _state.selectedVoiceId;
    if (voiceId.isEmpty) {
      _showSnack('请先选择音色');
      return;
    }
    if (_effectiveBookUrl.isEmpty) {
      _showSnack('需要从阅读页带着书籍进入');
      return;
    }
    await _send(
      'bindCastVoice',
      params: <String, Object?>{'roleId': cast.id, 'voiceId': voiceId},
    );
  }

  Future<void> _openSubPage(String route, {Object? arguments}) async {
    await Navigator.of(context).pushNamed<Object?>(route, arguments: arguments);
    if (!mounted) {
      return;
    }
    await _refreshAuxiliary();
  }

  /// 从子页返回后刷新音色列表并 readaloud.control(load) 重载 VM 音色/设置快照（同 ArkTS vm.load），
  /// 再刷新角色绑定；不打断当前朗读会话（load 不改变会话状态）。
  Future<void> _refreshAuxiliary() async {
    try {
      final List<_VoiceRow> voices = await _fetchVoices();
      if (!mounted) {
        return;
      }
      setState(() {
        _voices
          ..clear()
          ..addAll(voices);
        _lastAction = 'refresh voices';
      });
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _lastAction = 'refresh voices 失败（${error.arktsCode}）';
        });
      }
    }
    if (!mounted) {
      return;
    }
    await _send('load');
    if (!mounted) {
      return;
    }
    await _reloadCasts();
  }

  Future<void> _openTimerSheet() async {
    int draftMinutes = _state.timerMinutes;
    int draftChapters = _state.timerChapters;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(context);
            final String minutesLabel = '$draftMinutes 分钟';
            final String chaptersLabel = draftChapters > 0 ? '再读 $draftChapters 章' : '未设置';
            void syncDrafts() {
              draftMinutes = _state.timerMinutes;
              draftChapters = _state.timerChapters;
            }
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('定时停止', key: const Key('readAloudTimerSheet'), style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        const Expanded(child: Text('分钟')),
                        Text(minutesLabel, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary)),
                      ],
                    ),
                    Slider(
                      key: const Key('readAloudTimerMinutesSlider'),
                      value: draftMinutes.toDouble().clamp(0, 180).toDouble(),
                      min: 0,
                      max: 180,
                      divisions: 18,
                      label: minutesLabel,
                      onChanged: _busy
                          ? null
                          : (double value) {
                              setSheetState(() {
                                draftMinutes = value.round();
                              });
                            },
                      onChangeEnd: (double value) {
                        unawaited(
                          _commitTimer(
                            sheetContext: sheetContext,
                            setSheetState: setSheetState,
                            syncDrafts: syncDrafts,
                            action: 'setTimerMinutes',
                            value: value.round(),
                          ),
                        );
                      },
                    ),
                    Row(
                      children: <Widget>[
                        const Expanded(child: Text('章节')),
                        Text(chaptersLabel, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary)),
                      ],
                    ),
                    Slider(
                      key: const Key('readAloudTimerChaptersSlider'),
                      value: draftChapters.toDouble().clamp(0, 50).toDouble(),
                      min: 0,
                      max: 50,
                      divisions: 50,
                      label: chaptersLabel,
                      onChanged: _busy
                          ? null
                          : (double value) {
                              setSheetState(() {
                                draftChapters = value.round();
                              });
                            },
                      onChangeEnd: (double value) {
                        unawaited(
                          _commitTimer(
                            sheetContext: sheetContext,
                            setSheetState: setSheetState,
                            syncDrafts: syncDrafts,
                            action: 'setTimerChapters',
                            value: value.round(),
                          ),
                        );
                      },
                    ),
                    Row(
                      children: <Widget>[
                        TextButton(
                          key: const Key('readAloudTimerClear'),
                          onPressed: _busy
                              ? null
                              : () {
                                  unawaited(
                                    _clearTimerFromSheet(sheetContext, setSheetState, syncDrafts),
                                  );
                                },
                          child: const Text('关闭定时'),
                        ),
                        const Spacer(),
                        FilledButton(
                          key: const Key('readAloudTimerDone'),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                          },
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _commitTimer({
    required BuildContext sheetContext,
    required StateSetter setSheetState,
    required void Function() syncDrafts,
    required String action,
    required int value,
  }) async {
    final int clamped = action == 'setTimerMinutes' ? _clampInt(value, 0, 180) : _clampInt(value, 0, 50);
    await _send(action, params: <String, Object?>{'value': clamped}, timerValue: clamped);
    if (!sheetContext.mounted) {
      return;
    }
    setSheetState(syncDrafts);
  }

  Future<void> _clearTimerFromSheet(
    BuildContext sheetContext,
    StateSetter setSheetState,
    void Function() syncDrafts,
  ) async {
    final bool minutesOk =
        await _send('setTimerMinutes', params: const <String, Object?>{'value': 0}, timerValue: 0);
    final bool chaptersOk =
        await _send('setTimerChapters', params: const <String, Object?>{'value': 0}, timerValue: 0);
    if (!sheetContext.mounted) {
      return;
    }
    if (minutesOk && chaptersOk) {
      Navigator.of(sheetContext).pop();
      return;
    }
    setSheetState(syncDrafts);
  }

  Future<void> _openVoiceSheet() async {
    if (_voices.isEmpty) {
      _showSnack('没有音色：先导入 HTTP TTS 源或其音色目录');
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(context);
            bool hasSystemVoice = false;
            for (final _VoiceRow item in _voices) {
              if (item.engineType == 'system') {
                hasSystemVoice = true;
                break;
              }
            }
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text('选择音色', key: const Key('readAloudVoiceSheet'), style: theme.textTheme.titleMedium),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 8),
                        children: <Widget>[
                          for (final _VoiceRow item in _voices)
                            ListTile(
                              key: Key('readAloudVoiceRow-${item.id}'),
                              title: Text(
                                item.displayLabel,
                                style: TextStyle(
                                  color: item.available && !item.excluded
                                      ? theme.colorScheme.onSurface
                                      : theme.colorScheme.outline,
                                ),
                              ),
                              subtitle: Text(
                                item.subtitle,
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                              ),
                              trailing: item.id == _state.selectedVoiceId
                                  ? Text(
                                      '已选',
                                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
                                    )
                                  : null,
                              onTap: () {
                                unawaited(_pickVoice(sheetContext, item));
                              },
                            ),
                        ],
                      ),
                    ),
                    if (hasSystemVoice)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Text(
                          '系统音色在本 SDK 不可用（没有系统语音合成 API），只能作为记录存在。',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _pickVoice(BuildContext sheetContext, _VoiceRow item) async {
    await _send('selectVoice', params: <String, Object?>{'voiceId': item.id});
    if (sheetContext.mounted) {
      Navigator.of(sheetContext).pop();
    }
  }

  Future<void> _openEngineSheet() async {
    if (_engines.isEmpty) {
      _showSnack('引擎清单为空（readaloud.capability 未返回引擎）');
      return;
    }
    final String selectedValue = _selectedEngineValue;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(context);
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text('选择朗读引擎', key: const Key('readAloudEngineSheet'), style: theme.textTheme.titleMedium),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 8),
                        children: <Widget>[
                          for (final _EngineRow engine in _engines)
                            ListTile(
                              key: Key('readAloudEngineRow-${engine.id}'),
                              title: Text(
                                engine.label,
                                style: TextStyle(
                                  color: engine.available ? theme.colorScheme.onSurface : theme.colorScheme.outline,
                                ),
                              ),
                              subtitle: Text(
                                engine.subtitle,
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                              ),
                              trailing: engine.preferenceValue == null
                                  ? Text(
                                      '不可选',
                                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
                                    )
                                  : (engine.preferenceValue == selectedValue
                                      ? Text(
                                          '已选',
                                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
                                        )
                                      : null),
                              onTap: () {
                                if (engine.preferenceValue == null) {
                                  _showSnack('该引擎不支持在此选择');
                                  return;
                                }
                                unawaited(_pickEngine(sheetContext, engine));
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _pickEngine(BuildContext sheetContext, _EngineRow engine) async {
    await _selectEngine(engine);
    if (sheetContext.mounted) {
      Navigator.of(sheetContext).pop();
    }
  }

  /// 引擎选择：settings.readAloud.update(appTtsEngine) → readaloud.control(load) 刷新 engineType。
  Future<bool> _selectEngine(_EngineRow engine) async {
    final String? value = engine.preferenceValue;
    if (value == null) {
      _showSnack('该引擎不支持在此选择');
      return false;
    }
    if (_busy) {
      return false;
    }
    setState(() {
      _busy = true;
      _busyLabel = '切换引擎：${engine.displayName}…';
    });
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.settingsReadAloudUpdate(
        patch: <String, Object?>{'appTtsEngine': value.isEmpty ? null : value},
      );
      if (!mounted) {
        return false;
      }
      final Map<String, Object?> values = _valuesOf(ack);
      setState(() {
        _settingsValues = values;
        _lastReadback = 'appTtsEngine=${values['appTtsEngine'] ?? ''}';
      });
      final Map<String, Object?> control = await BusHub.instance.client.readaloudControl(
        action: 'load',
        bookUrl: _effectiveBookUrl.isEmpty ? null : _effectiveBookUrl,
      );
      if (!mounted) {
        return false;
      }
      setState(() {
        _state = _applyIdleTimerFallback(_state.applyControl(control));
        _lastAction = 'selectEngine ${engine.displayName}';
      });
      _showSnack('已选择引擎：${engine.displayName}');
      return true;
    } on BusException catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _lastAction = 'selectEngine 失败（${error.arktsCode}）';
      });
      _showSnack('切换引擎失败（${error.arktsCode}）：${error.message}');
      return false;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      _showSnack('切换引擎失败：$error');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('readAloudBack'),
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('朗读', key: Key('readAloudTitle')),
            if (_bookTitle.isNotEmpty)
              Text(
                _bookTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                _state.statusLabel,
                key: const Key('readAloudStatus'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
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
      return LoadingView(label: 'boot gate: $_phase${_detail.isEmpty ? '' : ' · $_detail'}');
    }
    if (_error != null || _errorText.isNotEmpty) {
      return ErrorView(
        message: _errorText.isEmpty ? '读取朗读状态失败' : _errorText,
        error: _error,
        onRetry: () => unawaited(_reload()),
      );
    }
    if (_loading || !_loaded) {
      return const LoadingView(label: '正在读取朗读状态…');
    }
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool showCapabilityBanner = _state.engineType == 'system' && !_systemTtsAvailable;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: <Widget>[
        Text(_readoutText, key: ReadAloudPage.keyReadout, style: theme.textTheme.bodySmall),
        if (_busy) ...<Widget>[
          const SizedBox(height: 4),
          const LinearProgressIndicator(key: Key('readAloudBusy')),
          if (_busyLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_busyLabel, style: theme.textTheme.bodySmall),
            ),
        ],
        const SizedBox(height: 8),
        if (showCapabilityBanner) ...<Widget>[
          _capabilityBanner(theme),
          const SizedBox(height: 8),
        ],
        _playerCard(theme),
        const SizedBox(height: 8),
        _engineCard(theme),
        const SizedBox(height: 8),
        _rateCard(theme),
        const SizedBox(height: 8),
        _timerCard(theme),
        const SizedBox(height: 8),
        _voiceCard(theme),
        const SizedBox(height: 8),
        _castCard(theme),
        const SizedBox(height: 8),
        _entriesCard(theme),
      ],
    );
  }

  Widget _card(Widget child) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );
  }

  Widget _cardHeader(ThemeData theme, String title, {String trailing = ''}) {
    return Row(
      children: <Widget>[
        Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
        if (trailing.isNotEmpty)
          Text(trailing, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary)),
      ],
    );
  }

  Widget _capabilityBanner(ThemeData theme) {
    final String reason = _systemTtsReason.isNotEmpty ? _systemTtsReason : '当前构建 SDK 不提供语音合成 API';
    final Color warning = theme.colorScheme.tertiary;
    return Card(
      key: const Key('readAloudCapabilityBanner'),
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('系统语音合成在本设备不可用', style: theme.textTheme.titleSmall?.copyWith(color: warning)),
            const SizedBox(height: 4),
            Text(reason, style: theme.textTheme.bodySmall?.copyWith(color: warning)),
            const SizedBox(height: 4),
            Text(
              '可用路径：选择 HTTP TTS 源与音色后，朗读走源合成 + 本地播放。',
              style: theme.textTheme.bodySmall?.copyWith(color: warning),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controlButton(String label, String keyName, VoidCallback? onPressed) {
    return TextButton(
      key: Key(keyName),
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 38),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        visualDensity: VisualDensity.compact,
      ),
      child: Text(label),
    );
  }

  Widget _playerCard(ThemeData theme) {
    final String headerTitle = _state.chapterIndex >= 0 ? '第 ${_state.chapterIndex + 1} 章' : '未开始';
    final bool playing = _state.status == 'playing';
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _cardHeader(theme, headerTitle, trailing: _state.engineBadge),
          if (_state.chapterTitle.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              _state.chapterTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ],
          if (_state.paragraphText.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              _state.paragraphText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 8),
          LinearProgressIndicator(
            key: const Key('readAloudProgress'),
            value: _state.progressFraction,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              _controlButton(
                '上一章',
                'readAloudPrevChapter',
                _busy
                    ? null
                    : () {
                        unawaited(_send('prevChapter'));
                      },
              ),
              _controlButton(
                '上一段',
                'readAloudPrevParagraph',
                _busy
                    ? null
                    : () {
                        unawaited(_send('prevParagraph'));
                      },
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilledButton(
                    key: const Key('readAloudPlayPause'),
                    onPressed: !_busy && _foregroundAvailable
                        ? () {
                            unawaited(_send('togglePlay'));
                          }
                        : null,
                    child: Text(playing ? '暂停' : '播放'),
                  ),
                ),
              ),
              _controlButton(
                '下一段',
                'readAloudNextParagraph',
                _busy
                    ? null
                    : () {
                        unawaited(_send('nextParagraph'));
                      },
              ),
              _controlButton(
                '下一章',
                'readAloudNextChapter',
                _busy
                    ? null
                    : () {
                        unawaited(_send('nextChapter'));
                      },
              ),
            ],
          ),
          Row(
            children: <Widget>[
              TextButton(
                key: const Key('readAloudStop'),
                onPressed: !_busy && _state.status != 'idle'
                    ? () {
                        unawaited(_send('stop'));
                      }
                    : null,
                child: const Text('停止'),
              ),
              const Spacer(),
              Text(
                '跟随阅读位置：${_state.followReadAloudPosition ? '开' : '关'}',
                key: const Key('readAloudFollowPosition'),
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
          if (!_foregroundAvailable)
            Text(
              '系统 TTS 不可用：请先选择 HTTP TTS 源与音色',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  Widget _engineCard(ThemeData theme) {
    final _EngineRow? current = _currentEngineRow;
    final String currentLabel = current != null ? current.label : _state.engineBadge;
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _cardHeader(theme, '朗读引擎', trailing: _engines.isEmpty ? '无可用引擎' : currentLabel),
          const SizedBox(height: 4),
          Text(
            _engineDescription,
            key: const Key('readAloudEngineDescription'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('readAloudEnginePick'),
              onPressed: _busy
                  ? null
                  : () {
                      unawaited(_openEngineSheet());
                    },
              child: const Text('选择引擎'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rateCard(ThemeData theme) {
    final bool following = _state.followSystemRate;
    final int shown = _rateDraft ?? _state.speechRate;
    final String rateText = '${((shown + 5) / 10).toStringAsFixed(1)}x';
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _cardHeader(theme, '语速', trailing: following ? '跟随系统' : rateText),
          Row(
            children: <Widget>[
              Expanded(
                child: Slider(
                  key: const Key('readAloudRateSlider'),
                  value: shown.toDouble().clamp(0, 80).toDouble(),
                  min: 0,
                  max: 80,
                  divisions: 80,
                  label: rateText,
                  onChanged: following || _busy
                      ? null
                      : (double value) {
                          setState(() {
                            _rateDraft = value.round();
                          });
                        },
                  onChangeEnd: following || _busy
                      ? null
                      : (double value) {
                          unawaited(_commitRate(value.round()));
                        },
                ),
              ),
              SizedBox(
                width: 56,
                child: Text(
                  rateText,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
                ),
              ),
            ],
          ),
          Row(
            children: <Widget>[
              const Expanded(child: Text('跟随系统语速')),
              Switch(
                key: const Key('readAloudFollowSysSwitch'),
                value: following,
                onChanged: _busy
                    ? null
                    : (bool value) {
                        unawaited(
                          _send('setFollowSystemRate', params: <String, Object?>{'flag': value}),
                        );
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _timerCard(ThemeData theme) {
    final String subtitle = _state.timerMinutes > 0
        ? '${_state.timerMinutes} 分钟后停'
        : (_state.timerChapters > 0 ? '再读 ${_state.timerChapters} 章后停' : '未设置');
    return Card(
      key: const Key('readAloudTimerCard'),
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: _busy
            ? null
            : () {
                unawaited(_openTimerSheet());
              },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('定时', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                '设置',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _voiceCard(ThemeData theme) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        key: const Key('readAloudVoiceCard'),
        onTap: () {
          if (_voices.isEmpty) {
            _showSnack('没有音色：先导入 HTTP TTS 源或其音色目录');
            return;
          }
          unawaited(_openVoiceSheet());
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text('音色', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(
                      _selectedVoiceName,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                _voices.isNotEmpty ? '选择' : '无可用音色',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _voices.isNotEmpty ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _castCard(ThemeData theme) {
    final List<Widget> children = <Widget>[
      _cardHeader(theme, '角色绑定', trailing: '${_casts.length} 个角色'),
    ];
    final bool canBind = !_busy && _effectiveBookUrl.isNotEmpty && _state.selectedVoiceId.isNotEmpty;
    if (_castsErrorText.isNotEmpty) {
      children.add(const SizedBox(height: 4));
      children.add(
        Text(
          _castsErrorText,
          key: const Key('readAloudCastError'),
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
        ),
      );
      children.add(
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('readAloudCastRetry'),
            onPressed: _castsLoading
                ? null
                : () {
                    unawaited(_reloadCasts());
                  },
            child: const Text('重试'),
          ),
        ),
      );
    } else if (_casts.isEmpty) {
      children.add(const SizedBox(height: 4));
      children.add(
        Text(
          '这本书还没有角色记录。上游由多角色识别或手动分配产生；本端多角色识别未移植。',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    } else {
      for (final _CastRoleRow cast in _casts) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(cast.displayName, style: theme.textTheme.bodyMedium),
                      Text(
                        '音色：${_voiceNameOf(cast.voiceId)}',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: Key('readAloudCastBind-${cast.id}'),
                  onPressed: canBind
                      ? () {
                          unawaited(_bindCastVoice(cast));
                        }
                      : null,
                  child: const Text('绑定当前音色'),
                ),
              ],
            ),
          ),
        );
      }
      if (_state.selectedVoiceId.isEmpty) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '未选择音色：先在「音色」里选择，才能绑定到角色。',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        );
      }
    }
    return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: children));
  }

  Widget _entriesCard(ThemeData theme) {
    final String bookUrl = _effectiveBookUrl;
    final bool rolesEnabled = bookUrl.isNotEmpty;
    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('更多设置', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text('角色与音色', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          _entryRow(
            theme,
            keyName: 'readAloudEntry-roles',
            title: '角色列表',
            subtitle: '谁用什么音色（多角色朗读的数据）',
            enabled: rolesEnabled,
            reason: rolesEnabled ? '' : '需要从阅读页带着书籍进入',
            onTap: () {
              unawaited(_openSubPage('/book/readaloud/cast/roles', arguments: bookUrl));
            },
          ),
          _entryRow(
            theme,
            keyName: 'readAloudEntry-voices',
            title: '音色池',
            subtitle: '按引擎分组的音色，启用/排除/删除',
            enabled: true,
            reason: '',
            onTap: () {
              unawaited(_openSubPage('/book/readaloud/cast/voices'));
            },
          ),
          _entryRow(
            theme,
            keyName: 'readAloudEntry-regex',
            title: '正则角色规则',
            subtitle: '按正文正则命中角色；切分器未移植，只落库',
            enabled: true,
            reason: '',
            onTap: () {
              unawaited(_openSubPage('/book/readaloud/cast/regex'));
            },
          ),
          Text('效果', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          _entryRow(
            theme,
            keyName: 'readAloudEntry-effects',
            title: '变声器与背景音乐',
            subtitle: '可管理；AudioEffect 与 BGM 播放器未移植，不生效',
            enabled: true,
            reason: '',
            onTap: () {
              unawaited(
                _openSubPage(
                  '/book/readaloud/cast/effects',
                  arguments: <String, Object?>{
                    'bookUrl': bookUrl,
                    'chapterIndex': _state.chapterIndex,
                    'focus': '',
                  },
                ),
              );
            },
          ),
          _entryRow(
            theme,
            keyName: 'readAloudEntry-capsuleStyle',
            title: '胶囊样式',
            subtitle: '朗读胶囊外观（圆角/底色/头像/显示项）',
            enabled: true,
            reason: '',
            onTap: () {
              unawaited(_openSubPage('/book/readaloud/cast/capsule_style'));
            },
          ),
          Text('云端 TTS', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          _entryRow(
            theme,
            keyName: 'readAloudEntry-cloudtts',
            title: '云端引擎',
            subtitle: '可管理；云端合成器未移植，不参与朗读',
            enabled: true,
            reason: '',
            onTap: () {
              unawaited(_openSubPage('/book/readaloud/cloudtts'));
            },
          ),
          const SizedBox(height: 8),
          Text(
            '听书音频下载：ArkTS 真源主屏有下载卡，但桥接契约 readaloud.control 未暴露下载动作与进度，本页不提供入口。',
            key: const Key('readAloudDownloadNote'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
          ),
        ],
      ),
    );
  }

  Widget _entryRow(
    ThemeData theme, {
    required String keyName,
    required String title,
    required String subtitle,
    required bool enabled,
    required String reason,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: Key(keyName),
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: enabled ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Text(
                  enabled ? '›' : '不可用',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: enabled ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (!enabled && reason.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  reason,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
