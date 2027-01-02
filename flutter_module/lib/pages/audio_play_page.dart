// audio_play_page.dart —— 听书播放屏（#527 迁移批；消费 audio.control + audio.state 事件 +
// audio.playlist.get，registry 138）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/audio/AudioPlayScreen.ets（本屏唯一 ArkTS 源文件）
//   + entry/src/main/ets/feature/audio/AudioPlayContract.ets（AudioPlayIntentType / AudioPlayUiState）
//   + entry/src/main/ets/feature/audio/AudioPlayViewModel.ets / AudioPlayCoordinator.ets
//   + entry/src/main/ets/model/audio/AudioPlay.ets（PlayMode：0 播完停止 / 1 单章循环 / 2 随机 / 3 列表循环）
//   + entry/src/main/ets/service/audio/AudioPlayService.ets（AudioPlayStatus：STOP=0 / PLAY=1 / PAUSE=3）
//   + entry/src/main/ets/bridge/methods/ControlMethods.ets（audio.control：17 个 action 与 params 字段）
//   + entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（audio.playlist.get）
//   + entry/src/main/ets/bridge/BusSubscriptions.ets（AUDIO_STATE_TOPIC='audio.state'）
// 路由：MainNavKey.ets:55 ROUTE_AUDIO_PLAY='book/audio/play' → main.dart 命名路由 '/book/audio/play'；
//   arguments = bookUrl（String；兼容 AudioPlayParam 形状 Map{bookUrl}）。
// 事件：BusHub.events 广播流（bus_hub.dart kBusTopics 已含 'audio.state'），首帧订阅、dispose 取消。
//   audio.state 帧计数 events（_eventsReceived，与 readaloud_page.dart 同口径）：只统计通过
//   topic=='audio.state' + 本书 bookUrl 过滤后进入 _onEvent 的 audio.state 事件（audio.control 回包不计）。
//   桥侧 ControlMethods.ets 的 ControlState.lastAudioState 对连续同值状态签名去重 → 同进程二次进入本屏
//   若签名与上次相同，首帧可能不发布（events 停留 0）；改状态动作触发新帧后递增。
//
// 契约（Dart typed client 见 bus/bus_typed.g.dart；生成物只读，禁手改）：
//   audio.control(action, bookUrl, params?) → {status,position,duration,bookUrl,chapterIndex,chapterTitle,
//     playMode,speed,timerMinutes,isLoading,canPrevious,canNext}
//     action：init / refresh / togglePlay / play / pause / stop / prevChapter（别名 previousChapter）/
//     nextChapter / selectChapter{chapterIndex} / seek{positionMs} / setSpeed{speed} /
//     setPlayMode（别名 changePlayMode）/ setTimer{minutes} / setOpenCredits{seconds} /
//     setCloseCredits{seconds} / setAudioGain{gainMb} / cycleBgMode / setCoverRatio{coverRatio} / sourceEdited
//   audio.state 事件：持续推送 {topic,seq,payload,done:false,error:null}；payload 即上面 12 字段
//   audio.playlist.get(bookUrl) → {chapters:[{index,title,isVolume,tocLevel}],urls:string[]}
//   shelf.getBook(bookUrl) → Book 投影（仅取 name/author/coverUrl 填页头；失败回退不阻塞）
//
// 功能点映射（ArkTS AudioPlayScreen.ets → Flutter）：
//   1. 播放/暂停：togglePlay；按钮文案按 status==1（isPlaying）切「暂停 / 播放」。
//   2. 上一章/下一章：prevChapter / nextChapter；canPrevious / canNext 为 false 时禁用。
//   3. 进度拖动/时间：Slider 0..duration/1000（duration<=0 时 1），拖动显示草稿值，onChangeEnd →
//      seek{positionMs}；两侧 mm:ss 同 ArkTS formatTime（ms<=0 → 0:00）。
//   4. 倍速：底部「<speed>x」→ 倍速面板（0.5/0.75/1/1.25/1.5/2，ArkTS SPEEDS）→ setSpeed{speed}；
//      当前 speed 高亮。
//   5. 定时停止：底部「定时」→ 面板（关闭/15/30/60/90 分钟，ArkTS TIMERS）→ setTimer{minutes}；
//      书信息行显示「<playMode>[ · 定时 N 分钟]」。
//   6. 播放模式：底部模式标签点击 → setPlayMode（CHANGE_PLAY_MODE 四态环）；标签映射同 ArkTS modeLabel。
//   7. 片头/片尾：更多 →「片头片尾」面板，两条 Slider（0..120 step 5）→ setOpenCredits/setCloseCredits{seconds}。
//   8. 增益：更多 →「增益」面板，Slider -20..20 step 1 → setAudioGain{gainMb}。
//   9. 目录/点播：底部「目录」→ audio.playlist.get 全量章节列表（共 N 章），当前章高亮，点击 →
//      selectChapter{chapterIndex} 并收起面板（ArkTS 的 state.chapters 由 coordinator 快照给空列表，
//      本屏用 b 类 audio.playlist.get 取真实目录；isVolume/tocLevel 按契约做卷样式/缩进）。
//  10. 歌词区：audio.state 无 lyric 字段；ArkTS ViewModel.parseLyric 恒返回空（LyricParser 未移植）→
//      只渲染「暂无歌词」，与 ArkTS 可见行为一致。
//  11. 封面/书名/作者/章节标题：章节标题取 audio.state.chapterTitle（为空时回退 audio.playlist.get
//      当前章 title；ArkTS coordinator 的 audioPlay.durChapter 无赋值 → 真源此处也常为空）；
//      书名/作者/封面取既有 shelf.getBook 的 name/author/coverUrl（audio.state 不含这三字段），
//      失败仅置错误文案、不阻塞控制面，标题回退「听书」。
//  12. 封面裁剪比例：更多 →「封面比例」面板，Slider 0..3 step 1 → setCoverRatio{coverRatio}。
//  13. 播放状态显示：信息区状态行展示 status（播放中/已暂停/已停止）+ isLoading。
//  14. 错误提示：BusException 的 arktsCode/message 原样透传（操作失败 SnackBar + 页内错误行；boot 失败
//      ErrorView；目录失败在面板内 ErrorView 可重试）。
//  15. 换源 / 登录 / 日志：ArkTS 真源即「项存在，点了提示未移植」→ Flutter 保持同样提示文案（不调 bus）。
//  16. 复制播放地址 / 编辑书源 / 唤醒锁 / 媒体控制兼容：audio.control 无 effect 出口，也无
//      toggleWakeLock/toggleMediaControl action，audio.state 无 wakeLockEnabled/mediaControlEnabled/
//      sourceOrigin/播放地址字段 → 不造按钮，更多面板底部以文字列明（见「缺口与取舍」）。
//  17. 返回：顶栏返回 = maybePop（ArkTS BACK_PRESSED→FINISH 效果）；无 BACK_PRESSED action。
//
// 缺口与取舍（如实登记、不伪造）：
//   - 当前值不可回读：openCredits/closeCredits/audioGain/coverRatio 不在 audio.state / audio.control 回包里
//     （ArkTS 从 Book 的主存读取）；三个设置面板的滑块是本页草稿值（初始 0 / 0 dB / 0），面板内注明
//     「当前值接口未回传，以本次设置为准」——提交仍走契约 action，不伪造当前值。
//   - 唤醒锁 / 媒体控制兼容：contract 无对应 action/state 字段（ArkTS 走 ViewModel settings 端口）→ 不做开关。
//   - 复制播放地址 / 编辑书源：contract 无 effect 通道（ArkTS 走 AudioPlayEffect），audio.state 无播放地址；
//     编辑书源目标页 ROUTE_BOOK_SOURCE_EDIT 也未迁 Flutter → 不造按钮。
//   - 歌词：契约无 lyric 字段（ArkTS 也恒空）→ 「暂无歌词」。
//   - 换源 / 登录 / 日志：ArkTS 真源即未移植提示，Flutter 保持同样提示文案。
//   - 进度/时长推进依赖 ArkTS 侧播放链路（批 4c 已知缺口：AudioPlay.durPlayUrl 无生产、
//     handleProgress 无监听者 → 起播不出声、position/duration 可能恒 0）；本页照实显示回包/事件值。
//   - 读数行 audioPlayReadout：phase/status/pos/dur/book/chapter/mode/speed/timer/loading/canPrev/canNext/
//     chapters/urls/events/busy/action（设备点检对读面）；可选尾段 bookErr（仅 _bookErrorText 非空时出现）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// ArkTS AudioPlayScreen.ets SPEEDS（顺序不变）。
const List<double> _kSpeeds = <double>[0.5, 0.75, 1, 1.25, 1.5, 2];

/// ArkTS AudioPlayScreen.ets TIMERS（分钟，0 = 关闭）。
const List<int> _kTimers = <int>[0, 15, 30, 60, 90];

/// AudioPlayStatus（service/audio/AudioPlayService.ets:23-28）：STOP=0、PLAY=1、PAUSE=3（无 2）。
const int _kStatusPlay = 1;
const int _kStatusPause = 3;

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? fallback;
  }
  return fallback;
}

double _asDouble(Object? value, [double fallback = 0]) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? fallback;
  }
  return fallback;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return '';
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

/// 同 ArkTS formatTime：ms<=0 → 0:00；分钟不补零，秒两位。
String _formatTime(int ms) {
  final int total = ms <= 0 ? 0 : ms ~/ 1000;
  final int minutes = total ~/ 60;
  final int rest = total % 60;
  final String restText = rest < 10 ? '0$rest' : '$rest';
  return '$minutes:$restText';
}

/// 同 ArkTS speed.toString() + 'x'：1.0 → 1x、0.5 → 0.5x、1.25 → 1.25x。
String _formatSpeed(double speed) {
  final String raw = speed == speed.roundToDouble() ? speed.toStringAsFixed(0) : '$speed';
  return '${raw}x';
}

/// 同 ArkTS modeLabel（PlayMode：LIST_END_STOP=0 / SINGLE_LOOP=1 / RANDOM=2 / LIST_LOOP=3）。
String _playModeLabel(int mode) {
  if (mode == 1) {
    return '单章循环';
  }
  if (mode == 2) {
    return '随机';
  }
  if (mode == 3) {
    return '列表循环';
  }
  return '播完停止';
}

String _statusLabel(int status) {
  if (status == _kStatusPlay) {
    return '播放中';
  }
  if (status == _kStatusPause) {
    return '已暂停';
  }
  return '已停止';
}

/// audio.playlist.get 章节行（契约四字段：index/title/isVolume/tocLevel）。
class _AudioChapter {
  const _AudioChapter({
    required this.index,
    required this.title,
    required this.isVolume,
    required this.tocLevel,
  });

  factory _AudioChapter.fromMap(Map<String, Object?> map) {
    return _AudioChapter(
      index: _asInt(map['index']),
      title: _asString(map['title']),
      isVolume: _asBool(map['isVolume']),
      tocLevel: _asInt(map['tocLevel']),
    );
  }

  final int index;
  final String title;
  final bool isVolume;
  final int tocLevel;
}

class AudioPlayPage extends StatefulWidget {
  const AudioPlayPage({super.key});

  static const Key keyBack = Key('audioPlayBack');
  static const Key keyTitle = Key('audioPlayTitle');
  static const Key keyMore = Key('audioPlayMore');
  static const Key keyAuthor = Key('audioPlayAuthor');
  static const Key keyChapterTitle = Key('audioPlayChapterTitle');
  static const Key keyModeInfo = Key('audioPlayModeInfo');
  static const Key keyStatus = Key('audioPlayStatus');
  static const Key keyLyricsEmpty = Key('audioPlayLyricsEmpty');
  static const Key keyPosition = Key('audioPlayPosition');
  static const Key keyDuration = Key('audioPlayDuration');
  static const Key keyProgressSlider = Key('audioPlayProgressSlider');
  static const Key keyPrev = Key('audioPlayPrev');
  static const Key keyPlayPause = Key('audioPlayPlayPause');
  static const Key keyNext = Key('audioPlayNext');
  static const Key keyChapters = Key('audioPlayChapters');
  static const Key keySpeed = Key('audioPlaySpeed');
  static const Key keyTimer = Key('audioPlayTimer');
  static const Key keyMode = Key('audioPlayMode');
  static const Key keyError = Key('audioPlayError');
  static const Key keyReadout = Key('audioPlayReadout');
  static const Key keyChapterSheet = Key('audioPlayChapterSheet');
  static const Key keyMoreSheet = Key('audioPlayMoreSheet');
  static const Key keySpeedSheet = Key('audioPlaySpeedSheet');
  static const Key keyTimerSheet = Key('audioPlayTimerSheet');
  static const Key keySkipCreditsSheet = Key('audioPlaySkipCreditsSheet');
  static const Key keyGainSheet = Key('audioPlayGainSheet');
  static const Key keyCoverRatioSheet = Key('audioPlayCoverRatioSheet');
  static const Key keyMoreGaps = Key('audioPlayMoreGaps');

  @override
  State<AudioPlayPage> createState() => _AudioPlayPageState();
}

class _AudioPlayPageState extends State<AudioPlayPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  String _bootErrorText = '';
  bool _booted = false;
  StreamSubscription<BusEvent>? _sub;
  String _bookUrl = '';

  // 页头书籍信息（shelf.getBook，非阻塞）
  String _bookName = '';
  String _author = '';
  String _coverUrl = '';
  String _bookErrorText = '';

  // 播放状态（audio.control 回包 / audio.state 事件，12 字段）
  int _status = 0;
  int _position = 0;
  int _duration = 0;
  String _stateBookUrl = '';
  int _chapterIndex = 0;
  String _chapterTitle = '';
  int _playMode = 0;
  double _speed = 1;
  int _timerMinutes = 0;
  bool _isLoading = false;
  bool _canPrevious = false;
  bool _canNext = false;

  // audio.state 帧计数（与 readaloud_page.dart 同口径）：只计通过 topic+本书 bookUrl 过滤的 audio.state 帧
  // （audio.control 回包不计）；桥侧对连续同值状态签名去重，同进程二次进入签名相同可能首帧不出，
  // 改状态动作触发新帧后才递增。
  int _eventsReceived = 0;

  // 目录（audio.playlist.get）
  List<_AudioChapter> _chapters = <_AudioChapter>[];
  List<String> _urls = <String>[];
  bool _playlistLoading = false;
  BusException? _playlistError;
  String _playlistErrorText = '';

  // 交互状态
  bool _busy = false;
  String _lastAction = '';
  String _lastError = '';
  double? _seekDraftSeconds;

  // 片头/片尾/增益/封面比例：契约不回传当前值 → 本页草稿（初始同 ArkTS UiState 默认 0）
  int _openCreditsDraft = 0;
  int _closeCreditsDraft = 0;
  int _gainDraft = 0;
  int _coverRatioDraft = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _bookUrl = args.trim();
    } else if (args is Map) {
      _bookUrl = _asString(args['bookUrl']).trim();
    }
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(onPhase: (String phase, String detail) {
        if (!mounted || _phase == 'ready') {
          return;
        }
        setState(() {
          _phase = phase;
          _detail = detail;
        });
      });
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _phase = 'bus-error';
          _detail = error.toString();
          _bootError = error;
          _bootErrorText = '总线连接失败：${error.message}（${error.arktsCode}）';
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    if (hub.phase != 'ready') {
      setState(() {
        _phase = hub.phase;
        _detail = hub.detail;
      });
      return;
    }
    if (_bookUrl.isEmpty) {
      setState(() {
        _phase = 'bus-error';
        _detail = '缺少 bookUrl 参数（arguments = String 或 Map{bookUrl}）';
        _bootError = null;
        _bootErrorText = '';
      });
      return;
    }
    try {
      await hub.ensureSubscribed();
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _detail = 'subscribe failed: ${error.message}（${error.arktsCode}）';
        });
      }
    }
    if (!mounted) {
      return;
    }
    await _sub?.cancel();
    _sub = hub.events.listen(_onEvent);
    await _loadBook();
    if (!mounted) {
      return;
    }
    await _loadPlaylist();
    if (!mounted) {
      return;
    }
    try {
      final Map<String, Object?> state =
          await hub.client.audioControl(action: 'init', bookUrl: _bookUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _applyState(state);
        _phase = 'ready';
        _detail = hub.detail;
        _bootError = null;
        _bootErrorText = '';
        _lastError = '';
        _lastAction = 'init ok';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _bootError = error;
        _bootErrorText = '初始化播放失败：${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _bootError = null;
        _bootErrorText = '初始化播放失败：$error';
      });
    }
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _bootErrorText = '';
      _lastError = '';
    });
    await _boot();
  }

  void _onEvent(BusEvent event) {
    if (event.topic != 'audio.state' || !mounted) {
      return;
    }
    final Map<String, Object?> payload = event.payload;
    final String eventBookUrl = _asString(payload['bookUrl']);
    if (eventBookUrl.isNotEmpty && _bookUrl.isNotEmpty && eventBookUrl != _bookUrl) {
      return;
    }
    final String? eventError = event.error;
    setState(() {
      _eventsReceived += 1;
      _applyState(payload);
      if (eventError != null && eventError.isNotEmpty) {
        _lastError = 'audio.state 事件错误：$eventError';
      }
    });
  }

  void _applyState(Map<String, Object?> payload) {
    if (payload.containsKey('status')) {
      _status = _asInt(payload['status'], _status);
    }
    if (payload.containsKey('position')) {
      _position = _asInt(payload['position'], _position);
    }
    if (payload.containsKey('duration')) {
      _duration = _asInt(payload['duration'], _duration);
    }
    if (payload.containsKey('bookUrl')) {
      _stateBookUrl = _asString(payload['bookUrl']);
    }
    if (payload.containsKey('chapterIndex')) {
      _chapterIndex = _asInt(payload['chapterIndex'], _chapterIndex);
    }
    if (payload.containsKey('chapterTitle')) {
      _chapterTitle = _asString(payload['chapterTitle']);
    }
    if (payload.containsKey('playMode')) {
      _playMode = _asInt(payload['playMode'], _playMode);
    }
    if (payload.containsKey('speed')) {
      _speed = _asDouble(payload['speed'], _speed);
    }
    if (payload.containsKey('timerMinutes')) {
      _timerMinutes = _asInt(payload['timerMinutes'], _timerMinutes);
    }
    if (payload.containsKey('isLoading')) {
      _isLoading = _asBool(payload['isLoading']);
    }
    if (payload.containsKey('canPrevious')) {
      _canPrevious = _asBool(payload['canPrevious']);
    }
    if (payload.containsKey('canNext')) {
      _canNext = _asBool(payload['canNext']);
    }
  }

  void _showMessage(String text) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// 单点控制：audio.control(action, bookUrl, params?) → 回包覆盖 12 字段状态。
  /// 失败把 BusException 的 arktsCode/message 原样透传（页内错误行 + SnackBar）。
  Future<bool> _control(String action, {Map<String, Object?>? params, String? label}) async {
    if (_busy || _bookUrl.isEmpty) {
      return false;
    }
    setState(() {
      _busy = true;
      _lastAction = label ?? action;
    });
    try {
      final Map<String, Object?> state = await BusHub.instance.client.audioControl(
        action: action,
        bookUrl: _bookUrl,
        params: params,
      );
      if (!mounted) {
        return false;
      }
      setState(() {
        _applyState(state);
        _lastError = '';
        _lastAction = '${label ?? action} → ok(status=$_status)';
      });
      return true;
    } on BusException catch (error) {
      if (!mounted) {
        return false;
      }
      final String text = '${error.message}（${error.arktsCode}）';
      setState(() {
        _lastError = '$action 失败：$text';
        _lastAction = '$action → fail ${error.arktsCode}';
      });
      _showMessage('$action 失败：$text');
      return false;
    } catch (error) {
      if (!mounted) {
        return false;
      }
      setState(() {
        _lastError = '$action 失败：$error';
        _lastAction = '$action → fail';
      });
      _showMessage('$action 失败：$error');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _loadBook() async {
    if (_bookUrl.isEmpty) {
      return;
    }
    try {
      final Map<String, Object?> book = await BusHub.instance.client.shelfGetBook(bookUrl: _bookUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _bookName = _asString(book['name']);
        _author = _asString(book['author']);
        _coverUrl = _asString(book['coverUrl']);
        _bookErrorText = '';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _bookErrorText = 'shelf.getBook 失败：${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _bookErrorText = 'shelf.getBook 失败：$error';
      });
    }
  }

  Future<void> _loadPlaylist() async {
    if (_bookUrl.isEmpty) {
      return;
    }
    setState(() {
      _playlistLoading = true;
      _playlistError = null;
      _playlistErrorText = '';
    });
    try {
      final Map<String, Object?> page =
          await BusHub.instance.client.audioPlaylistGet(bookUrl: _bookUrl);
      final List<Map<String, Object?>> rows = BusClient.asMapList(page['chapters']);
      final List<_AudioChapter> chapters = rows.map(_AudioChapter.fromMap).toList();
      final List<String> urls = <String>[];
      final Object? rawUrls = page['urls'];
      if (rawUrls is List) {
        for (final Object? entry in rawUrls) {
          urls.add(entry is String ? entry : '$entry');
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _chapters = chapters;
        _urls = urls;
        _playlistLoading = false;
        _playlistError = null;
        _playlistErrorText = '';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _playlistLoading = false;
        _playlistError = error;
        _playlistErrorText = '读取目录失败：${error.message}（${error.arktsCode}）';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _playlistLoading = false;
        _playlistError = null;
        _playlistErrorText = '读取目录失败：$error';
      });
    }
  }

  String _currentChapterTitle() {
    if (_chapterTitle.isNotEmpty) {
      return _chapterTitle;
    }
    for (final _AudioChapter chapter in _chapters) {
      if (chapter.index == _chapterIndex) {
        return chapter.title;
      }
    }
    return '';
  }

  String _readoutText() {
    return 'phase=$_phase status=$_status pos=$_position dur=$_duration '
        'book=$_stateBookUrl chapter=$_chapterIndex/${_chapters.length} mode=$_playMode speed=$_speed '
        'timer=$_timerMinutes loading=$_isLoading canPrev=$_canPrevious canNext=$_canNext '
        'chapters=${_chapters.length} urls=${_urls.length} events=$_eventsReceived busy=$_busy '
        'action=$_lastAction'
        '${_bookErrorText.isEmpty ? '' : ' bookErr=$_bookErrorText'}';
  }

  // ------------------------------------------------------------ 面板

  Future<void> _openSpeedSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  '倍速',
                  key: AudioPlayPage.keySpeedSheet,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              for (final double speed in _kSpeeds)
                ListTile(
                  key: Key('audioPlaySpeedOption-$speed'),
                  title: Text(_formatSpeed(speed)),
                  selected: (speed - _speed).abs() < 0.0001,
                  selectedColor: scheme.primary,
                  trailing: (speed - _speed).abs() < 0.0001
                      ? Icon(Icons.check, color: scheme.primary)
                      : null,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_control(
                      'setSpeed',
                      params: <String, Object?>{'speed': speed},
                      label: 'setSpeed ${_formatSpeed(speed)}',
                    ));
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openTimerSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  '定时停止（分钟，0 = 关闭）',
                  key: AudioPlayPage.keyTimerSheet,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              for (final int minutes in _kTimers)
                ListTile(
                  key: Key('audioPlayTimerOption-$minutes'),
                  title: Text(minutes == 0 ? '关闭' : '$minutes 分钟'),
                  selected: minutes == _timerMinutes,
                  selectedColor: scheme.primary,
                  trailing: minutes == _timerMinutes
                      ? Icon(Icons.check, color: scheme.primary)
                      : null,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    unawaited(_control(
                      'setTimer',
                      params: <String, Object?>{'minutes': minutes},
                      label: 'setTimer $minutes',
                    ));
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openChaptersSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await _loadPlaylist();
    if (!mounted) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext sheetBodyContext, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(sheetBodyContext);
            final ColorScheme scheme = theme.colorScheme;
            final Widget body;
            if (_playlistLoading && _chapters.isEmpty) {
              body = const LoadingView(label: '正在读取目录…');
            } else if (_playlistErrorText.isNotEmpty && _chapters.isEmpty) {
              body = ErrorView(
                message: _playlistErrorText,
                error: _playlistError,
                onRetry: () async {
                  await _loadPlaylist();
                  if (sheetContext.mounted) {
                    setSheetState(() {});
                  }
                },
              );
            } else if (_chapters.isEmpty) {
              body = const EmptyState(
                icon: Icons.menu_book_outlined,
                message: '暂无目录（audio.playlist.get 返回空章节）',
              );
            } else {
              body = ListView.builder(
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: _chapters.length,
                itemBuilder: (BuildContext listContext, int position) {
                  final _AudioChapter chapter = _chapters[position];
                  final bool current = chapter.index == _chapterIndex;
                  return ListTile(
                    key: Key('audioPlayChapter-${chapter.index}'),
                    dense: true,
                    contentPadding: EdgeInsets.only(
                      left: 16.0 + chapter.tocLevel.clamp(0, 3) * 12.0,
                      right: 16,
                    ),
                    title: Text(
                      chapter.title.isEmpty ? '第 ${chapter.index + 1} 章' : chapter.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: current ? scheme.primary : scheme.onSurface,
                        fontWeight: chapter.isVolume ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                    trailing: current
                        ? Icon(Icons.play_arrow, size: 18, color: scheme.primary)
                        : null,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_control(
                        'selectChapter',
                        params: <String, Object?>{'chapterIndex': chapter.index},
                        label: 'selectChapter ${chapter.index}',
                      ));
                    },
                  );
                },
              );
            }
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(sheetBodyContext).height * 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Text(
                        '目录（共 ${_chapters.length} 章）',
                        key: AudioPlayPage.keyChapterSheet,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Expanded(child: body),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openSkipCreditsSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext bodyContext, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(bodyContext);
            final ColorScheme scheme = theme.colorScheme;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '片头片尾',
                      key: AudioPlayPage.keySkipCreditsSheet,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '当前值接口未回传（audio.state 无 openCredits/closeCredits）；以下滑块为本页设置值。',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                    ),
                    const SizedBox(height: 8),
                    Text('片头跳转：$_openCreditsDraft s', style: theme.textTheme.bodyMedium),
                    Slider(
                      key: const Key('audioPlayOpenCreditsSlider'),
                      value: _openCreditsDraft.toDouble().clamp(0.0, 120.0).toDouble(),
                      min: 0,
                      max: 120,
                      divisions: 24,
                      label: '$_openCreditsDraft s',
                      onChanged: (double value) {
                        setSheetState(() {
                          _openCreditsDraft = value.round();
                        });
                      },
                      onChangeEnd: (double value) {
                        final int seconds = value.round();
                        setState(() {
                          _openCreditsDraft = seconds;
                        });
                        unawaited(_control(
                          'setOpenCredits',
                          params: <String, Object?>{'seconds': seconds},
                          label: 'setOpenCredits $seconds',
                        ));
                      },
                    ),
                    Text('片尾跳转：$_closeCreditsDraft s', style: theme.textTheme.bodyMedium),
                    Slider(
                      key: const Key('audioPlayCloseCreditsSlider'),
                      value: _closeCreditsDraft.toDouble().clamp(0.0, 120.0).toDouble(),
                      min: 0,
                      max: 120,
                      divisions: 24,
                      label: '$_closeCreditsDraft s',
                      onChanged: (double value) {
                        setSheetState(() {
                          _closeCreditsDraft = value.round();
                        });
                      },
                      onChangeEnd: (double value) {
                        final int seconds = value.round();
                        setState(() {
                          _closeCreditsDraft = seconds;
                        });
                        unawaited(_control(
                          'setCloseCredits',
                          params: <String, Object?>{'seconds': seconds},
                          label: 'setCloseCredits $seconds',
                        ));
                      },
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

  Future<void> _openGainSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext bodyContext, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(bodyContext);
            final ColorScheme scheme = theme.colorScheme;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '增益',
                      key: AudioPlayPage.keyGainSheet,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '当前值接口未回传（audio.state 无 audioGain）；以下滑块为本页设置值。',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                    ),
                    const SizedBox(height: 8),
                    Text('增益：$_gainDraft dB', style: theme.textTheme.bodyMedium),
                    Slider(
                      key: const Key('audioPlayGainSlider'),
                      value: _gainDraft.toDouble().clamp(-20.0, 20.0).toDouble(),
                      min: -20,
                      max: 20,
                      divisions: 40,
                      label: '$_gainDraft dB',
                      onChanged: (double value) {
                        setSheetState(() {
                          _gainDraft = value.round();
                        });
                      },
                      onChangeEnd: (double value) {
                        final int gainMb = value.round();
                        setState(() {
                          _gainDraft = gainMb;
                        });
                        unawaited(_control(
                          'setAudioGain',
                          params: <String, Object?>{'gainMb': gainMb},
                          label: 'setAudioGain $gainMb',
                        ));
                      },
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

  Future<void> _openCoverRatioSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext bodyContext, StateSetter setSheetState) {
            final ThemeData theme = Theme.of(bodyContext);
            final ColorScheme scheme = theme.colorScheme;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '封面比例',
                      key: AudioPlayPage.keyCoverRatioSheet,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '当前值接口未回传（audio.state 无 coverRatio）；以下滑块为本页设置值。',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                    ),
                    const SizedBox(height: 8),
                    Text('封面比例：$_coverRatioDraft', style: theme.textTheme.bodyMedium),
                    Slider(
                      key: const Key('audioPlayCoverRatioSlider'),
                      value: _coverRatioDraft.toDouble().clamp(0.0, 3.0).toDouble(),
                      min: 0,
                      max: 3,
                      divisions: 3,
                      label: '$_coverRatioDraft',
                      onChanged: (double value) {
                        setSheetState(() {
                          _coverRatioDraft = value.round();
                        });
                      },
                      onChangeEnd: (double value) {
                        final int coverRatio = value.round();
                        setState(() {
                          _coverRatioDraft = coverRatio;
                        });
                        unawaited(_control(
                          'setCoverRatio',
                          params: <String, Object?>{'coverRatio': coverRatio},
                          label: 'setCoverRatio $coverRatio',
                        ));
                      },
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

  Future<void> _openMoreSheet() async {
    if (!mounted || _busy) {
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;
        return SafeArea(
          child: SizedBox(
            height: 520,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    '更多',
                    key: AudioPlayPage.keyMoreSheet,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 12),
                    children: <Widget>[
                      ListTile(
                        key: const Key('audioPlayMoreSkipCredits'),
                        title: const Text('片头片尾'),
                        subtitle: Text(
                          '跳过片头 $_openCreditsDraft s / 片尾 $_closeCreditsDraft s（本页设置值）',
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          unawaited(_openSkipCreditsSheet());
                        },
                      ),
                      ListTile(
                        key: const Key('audioPlayMoreGain'),
                        title: const Text('增益'),
                        subtitle: Text('$_gainDraft dB（本页设置值）'),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          unawaited(_openGainSheet());
                        },
                      ),
                      ListTile(
                        key: const Key('audioPlayMoreCoverRatio'),
                        title: const Text('封面比例'),
                        subtitle: Text('$_coverRatioDraft（本页设置值）'),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          unawaited(_openCoverRatioSheet());
                        },
                      ),
                      ListTile(
                        key: const Key('audioPlayMoreChangeSource'),
                        title: const Text('换源'),
                        subtitle: const Text('换源页未移植'),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _showMessage('换源页未移植（上游 ui/book/changeSource/ChangeSourceScreen.kt）');
                        },
                      ),
                      ListTile(
                        key: const Key('audioPlayMoreLogin'),
                        title: const Text('登录'),
                        subtitle: const Text('书源登录页未移植'),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _showMessage('书源登录页未移植（上游 ROUTE_SOURCE_LOGIN 仍为占位）');
                        },
                      ),
                      ListTile(
                        key: const Key('audioPlayMoreLog'),
                        title: const Text('日志'),
                        subtitle: const Text('日志面板未移植'),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _showMessage('日志面板未移植（上游 AudioPlayScreen.kt:274-300 AppLogSheet）：本端无日志缓冲出口。');
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Text(
                          '契约缺口（本页不提供按钮）：唤醒锁 / 媒体控制兼容（audio.control 无 '
                          'toggleWakeLock/toggleMediaControl action，audio.state 无对应字段）；复制播放地址'
                          '（audio.control 无 effect 出口，audio.state 无播放地址）；编辑书源（audio.control '
                          '无 effect 出口，且书源编辑页未迁移 Flutter）。',
                          key: AudioPlayPage.keyMoreGaps,
                          style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                        ),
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
  }

  // ------------------------------------------------------------ 渲染

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: AudioPlayPage.keyBack,
          icon: const Icon(Icons.arrow_back),
          tooltip: '返回',
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: Text(
          _bookName.isEmpty ? '听书' : _bookName,
          key: AudioPlayPage.keyTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          TextButton(
            key: AudioPlayPage.keyMore,
            onPressed: _phase == 'ready' && !_busy ? () => unawaited(_openMoreSheet()) : null,
            child: const Text('更多'),
          ),
        ],
      ),
      body: _buildBody(context, theme, scheme),
    );
  }

  Widget _buildBody(BuildContext context, ThemeData theme, ColorScheme scheme) {
    if (_phase != 'ready') {
      final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
      if (hubFailed || _bootErrorText.isNotEmpty) {
        return ErrorView(
          message: _bootErrorText.isNotEmpty
              ? _bootErrorText
              : (_detail.isNotEmpty ? _detail : '听书页加载失败'),
          error: _bootError,
          onRetry: () => unawaited(_retryBoot()),
        );
      }
      return LoadingView(
        label: _detail.isEmpty ? 'boot gate: $_phase' : 'boot gate: $_phase · $_detail',
      );
    }
    final double coverSize = MediaQuery.sizeOf(context).width * 0.26;
    final double maxSeconds = _duration > 0 ? _duration / 1000.0 : 1.0;
    final double sliderValue =
        (_seekDraftSeconds ?? (_position / 1000.0)).clamp(0.0, maxSeconds).toDouble();
    final String displayChapterTitle = _currentChapterTitle();
    final String initial = _bookName.isEmpty ? '听' : _bookName.substring(0, 1);
    final bool playing = _status == _kStatusPlay;
    return SafeArea(
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (_coverUrl.isNotEmpty) ...<Widget>[
                  ClipRRect(
                    key: const Key('audioPlayCover'),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: coverSize,
                      height: coverSize,
                      child: Stack(
                        fit: StackFit.expand,
                        children: <Widget>[
                          ColoredBox(
                            color: scheme.surfaceContainerHighest,
                            child: Center(
                              child: Text(
                                initial,
                                style: theme.textTheme.titleLarge
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                          if (_coverUrl.startsWith('http'))
                            Image.network(
                              _coverUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (
                                BuildContext context,
                                Object error,
                                StackTrace? stackTrace,
                              ) =>
                                  const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        displayChapterTitle,
                        key: AudioPlayPage.keyChapterTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      if (_author.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 4),
                        Text(
                          _author,
                          key: AudioPlayPage.keyAuthor,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        _timerMinutes > 0
                            ? '${_playModeLabel(_playMode)} · 定时 $_timerMinutes 分钟'
                            : _playModeLabel(_playMode),
                        key: AudioPlayPage.keyModeInfo,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isLoading ? '${_statusLabel(_status)} · 加载中…' : _statusLabel(_status),
                        key: AudioPlayPage.keyStatus,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.primary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                '暂无歌词',
                key: AudioPlayPage.keyLyricsEmpty,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          if (_lastError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '错误：$_lastError',
                  key: AudioPlayPage.keyError,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: <Widget>[
                Text(
                  _formatTime(_position),
                  key: AudioPlayPage.keyPosition,
                  style: theme.textTheme.bodySmall,
                ),
                Expanded(
                  child: Slider(
                    key: AudioPlayPage.keyProgressSlider,
                    value: sliderValue,
                    min: 0,
                    max: maxSeconds,
                    onChanged: _busy
                        ? null
                        : (double value) {
                            setState(() {
                              _seekDraftSeconds = value;
                            });
                          },
                    onChangeEnd: _busy
                        ? null
                        : (double value) {
                            final int ms = (value * 1000).round();
                            setState(() {
                              _seekDraftSeconds = null;
                            });
                            unawaited(_control(
                              'seek',
                              params: <String, Object?>{'positionMs': ms},
                              label: 'seek $ms',
                            ));
                          },
                  ),
                ),
                Text(
                  _formatTime(_duration),
                  key: AudioPlayPage.keyDuration,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                TextButton(
                  key: AudioPlayPage.keyPrev,
                  onPressed: !_busy && _canPrevious
                      ? () => unawaited(_control('prevChapter', label: 'prevChapter'))
                      : null,
                  child: const Text('上一章'),
                ),
                FilledButton(
                  key: AudioPlayPage.keyPlayPause,
                  onPressed: !_busy
                      ? () => unawaited(_control('togglePlay', label: 'togglePlay'))
                      : null,
                  child: Text(playing ? '暂停' : '播放'),
                ),
                TextButton(
                  key: AudioPlayPage.keyNext,
                  onPressed: !_busy && _canNext
                      ? () => unawaited(_control('nextChapter', label: 'nextChapter'))
                      : null,
                  child: const Text('下一章'),
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  TextButton(
                    key: AudioPlayPage.keyChapters,
                    onPressed: _busy ? null : () => unawaited(_openChaptersSheet()),
                    child: const Text('目录'),
                  ),
                  TextButton(
                    key: AudioPlayPage.keySpeed,
                    onPressed: _busy ? null : () => unawaited(_openSpeedSheet()),
                    child: Text(_formatSpeed(_speed)),
                  ),
                  TextButton(
                    key: AudioPlayPage.keyTimer,
                    onPressed: _busy ? null : () => unawaited(_openTimerSheet()),
                    child: const Text('定时'),
                  ),
                  TextButton(
                    key: AudioPlayPage.keyMode,
                    onPressed: _busy
                        ? null
                        : () => unawaited(_control('setPlayMode', label: 'setPlayMode')),
                    child: Text(_playModeLabel(_playMode)),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Text(
              _readoutText(),
              key: AudioPlayPage.keyReadout,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
            ),
          ),
        ],
      ),
    );
  }
}
