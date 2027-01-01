// bus_hub.dart —— Flutter 侧总线的单点接线（issue #518 B1）。
//
// 为什么要有 hub：EventChannel('legado/bus/events') 的 receiveBroadcastStream() 每次调用
// 都会覆盖底层同名 handler，多页各自监听会互相顶掉。这里全局只 receive 一次并转 broadcast，
// 各页面 listen broadcast 流；订阅仍走 RPC（bus.subscribe），topic 集取全部已知事件。
//
// boot 门沿用 B0 main.dart 的口径：app.bootstrap.status ready 之前不调任何其它能力。

import 'dart:async';

import 'bus_client.dart';
import 'bus_exception.dart';
import 'bus_typed.g.dart';

/// ArkTS 侧 knownTopics 共 20 类：14 类 AppEvent（entry/src/main/ets/constant/AppEvent.ets 逐字对齐）
/// + 6 个 bridge 原生 topic：'reader.progress'（issue #537）、'debug.event' / 'search.progress'
/// （issue #571 批 4a，entry/src/main/ets/bridge/BusSubscriptions.ets 的 DEBUG_EVENT_TOPIC /
/// SEARCH_PROGRESS_TOPIC）、'readaloud.state' / 'audio.state'（issue #571 批 4c，
/// READALOUD_STATE_TOPIC / AUDIO_STATE_TOPIC）、'ai.stream'（issue #571 批 4d，
/// AI_STREAM_TOPIC；ai.chat.send 的生成增量/终帧，多 run 用 payload.runId 区分）。事件统一复用本 hub 的 events 流，不另建监听。
const List<String> kBusTopics = <String>[
  'sourceChanged',
  'aloud_state',
  'ttsStart',
  'audioDs',
  'readAloudDs',
  'batteryChanged',
  'timeChanged',
  'audioSubTitle',
  'audioState',
  'audioProgress',
  'audioBufferProgress',
  'audioSize',
  'audioSpeed',
  'notifyMain',
  'reader.progress',
  'debug.event',
  'search.progress',
  'readaloud.state',
  'audio.state',
  'ai.stream',
];

class BusHub {
  BusHub._();

  static final BusHub instance = BusHub._();

  final BusClient _bus = BusClient();
  final StreamController<BusEvent> _events = StreamController<BusEvent>.broadcast();

  String phase = 'idle';
  String detail = '';
  int capabilities = -1;
  List<String> drift = const <String>[];
  List<String> subscribed = const <String>[];
  List<String> known = const <String>[];
  int received = 0;
  bool _connected = false;
  bool _listening = false;

  BusClient get client => _bus;

  /// 事件广播流（只在 ensureConnected 之后才有数据）。
  Stream<BusEvent> get events => _events.stream;

  /// boot 门 + 一次性订阅接线；幂等，多页可安全重复调用。
  Future<void> ensureConnected({void Function(String phase, String detail)? onPhase}) async {
    if (_connected) {
      return;
    }
    for (int attempt = 0; attempt < 120; attempt++) {
      try {
        final Map<String, Object?> status = await _bus.appBootstrapStatus();
        final bool ready = (status['ready'] as bool?) ?? false;
        if (ready) {
          await _afterReady();
          _connected = true;
          return;
        }
        phase = (status['phase'] as String?) ?? 'booting';
        detail = (status['detail'] as String?) ?? '';
        if (onPhase != null && (attempt == 0 || attempt % 20 == 0)) {
          onPhase(phase, detail);
        }
      } on BusException catch (error) {
        if (attempt == 0) {
          phase = 'bus-error';
          detail = error.toString();
          if (onPhase != null) {
            onPhase(phase, detail);
          }
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    phase = 'boot-timeout';
    detail = 'waiting for app.bootstrap.status ready';
    if (onPhase != null) {
      onPhase(phase, detail);
    }
  }

  Future<void> _afterReady() async {
    final List<Map<String, Object?>> caps = await _bus.capabilities();
    final List<String> d = await _bus.registryDrift();
    phase = 'ready';
    detail = d.isEmpty ? 'registry ok' : 'registry drift: ${d.join(', ')}';
    capabilities = caps.length;
    drift = d;
  }

  /// RPC 订阅全部已知 topic，并把 EventChannel 流接入 broadcast；幂等。
  Future<void> ensureSubscribed() async {
    if (_listening) {
      return;
    }
    final Map<String, Object?> ack = await _bus
        .call('bus.subscribe', <String, Object?>{'topics': kBusTopics})
        .then((Object? value) => BusClient.asMap(value));
    subscribed = ((ack['subscribed'] as List?) ?? const <Object?>[]).map((item) => item.toString()).toList();
    known = ((ack['known'] as List?) ?? const <Object?>[]).map((item) => item.toString()).toList();
    _listening = true;
    // 单点 receive：BusClient.subscribe 每次调用都会新建 EventChannel 监听，这里只用一次。
    final Stream<BusEvent> stream = await _bus.subscribe(kBusTopics);
    stream.listen((BusEvent event) {
      received += 1;
      if (!_events.isClosed) {
        _events.add(event);
      }
    }, onError: (Object error) {
      detail = 'event-stream error: $error';
    });
  }
}
