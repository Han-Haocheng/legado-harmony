// bus_client.dart —— 桥接总线 Dart 端（issue #511 B0）。
//
// 单 MethodChannel('legado/bus')，method='call'，argument = call 信封；
// 回包 = ok/err 信封（都走 success，业务错误不落 PlatformException）；
// 单 EventChannel('legado/bus/events')，帧 = { topic, seq, payload, done?, error? }
// （issue #571 批 4a：bridge 原生 topic 恒带 done/error；旧帧缺省按 done=false / error=null 解析）。

import 'dart:async';

import 'package:flutter/services.dart';

import 'bus_exception.dart';
import 'bus_registry.g.dart';

const String kBusChannelName = 'legado/bus';
const String kBusEventChannelName = 'legado/bus/events';

class BusEvent {
  BusEvent(this.topic, this.seq, this.payload, {this.done = false, this.error});

  final String topic;
  final int seq;
  final Map<String, Object?> payload;

  /// 帧级终态：整 run 结束为 true（多 run 用 payload 内 runId/sessionId 区分）。
  final bool done;

  /// 帧级失败原因（done=true 时的可读串；不替代 RPC err 信封）；null 表示无失败。
  final String? error;

  @override
  String toString() => 'BusEvent(' +
      topic +
      ' #' +
      seq.toString() +
      (done ? ' done' : '') +
      (error == null ? '' : ' error=' + error!) +
      ')';
}

class BusClient {
  BusClient({MethodChannel? channel, EventChannel? eventChannel})
      : _channel = channel ?? const MethodChannel(kBusChannelName),
        _eventChannel = eventChannel ?? const EventChannel(kBusEventChannelName);

  final MethodChannel _channel;
  final EventChannel _eventChannel;
  int _nextId = 0;

  static Map<String, Object?> asMap(Object? value) {
    if (value is Map) {
      return Map<String, Object?>.from(value);
    }
    throw BusException('BUS_BAD_PAYLOAD', '期望 Map 载荷，实际 ' + value.runtimeType.toString());
  }

  static List<Map<String, Object?>> asMapList(Object? value) {
    if (value is List) {
      return value.map((item) => asMap(item)).toList();
    }
    throw BusException('BUS_BAD_PAYLOAD', '期望 List 载荷，实际 ' + value.runtimeType.toString());
  }

  Future<Object?> call(String method, [Map<String, Object?>? params]) async {
    _nextId += 1;
    final int id = _nextId;
    final Map<String, Object?> envelope = <String, Object?>{
      'kind': 'call',
      'id': id,
      'method': method,
      'params': params ?? const <String, Object?>{},
    };
    Object? reply;
    try {
      reply = await _channel.invokeMethod<Object?>('call', envelope);
    } on PlatformException catch (error) {
      throw BusException(error.code, error.message ?? 'PlatformException', error.details);
    }
    final Map<String, Object?> map = asMap(reply);
    final String kind = (map['kind'] as String?) ?? '';
    if (kind == 'err') {
      throw BusException(
        (map['arktsCode'] as String?) ?? 'ARKTS_ERROR',
        (map['message'] as String?) ?? '未知 ArkTS 错误',
        map['details'],
      );
    }
    if (kind != 'ok') {
      throw BusException('BUS_BAD_ENVELOPE', '回包 kind=' + kind);
    }
    return map['payload'];
  }

  Future<List<Map<String, Object?>>> capabilities() async => asMapList(await call('bus.capabilities'));

  Future<Map<String, Object?>> ping() async => asMap(await call('bus.ping'));

  Future<Stream<BusEvent>> subscribe(List<String> topics) async {
    final Map<String, Object?> ack = asMap(await call('bus.subscribe', <String, Object?>{'topics': topics}));
    final List<String> accepted =
        ((ack['subscribed'] as List?) ?? const <Object?>[]).map((item) => item.toString()).toList();
    final Set<String> wanted = accepted.toSet();
    return _events().where((event) => wanted.contains(event.topic));
  }

  Future<List<String>> unsubscribe(List<String> topics) async {
    final Map<String, Object?> ack = asMap(await call('bus.unsubscribe', <String, Object?>{'topics': topics}));
    return ((ack['removed'] as List?) ?? const <Object?>[]).map((item) => item.toString()).toList();
  }

  Stream<BusEvent> _events() => _eventChannel.receiveBroadcastStream().map((event) {
        final Map<String, Object?> frame = asMap(event);
        return BusEvent(
          (frame['topic'] as String?) ?? '',
          (frame['seq'] as num?)?.toInt() ?? 0,
          asMap(frame['payload']),
          done: (frame['done'] as bool?) ?? false,
          error: frame['error'] as String?,
        );
      });

  /// 生成的注册表清单与设备端自省逐项比对（返回差异清单，空 = 一致）
  Future<List<String>> registryDrift() async {
    final List<Map<String, Object?>> live = await capabilities();
    final Set<String> liveNames = live.map((row) => (row['name'] as String?) ?? '').toSet();
    final Set<String> declared = kBusRegistry.map((s) => s.name).toSet();
    final List<String> drift = <String>[];
    for (final name in declared) {
      if (!liveNames.contains(name)) drift.add('missing-on-device:' + name);
    }
    for (final name in liveNames) {
      if (!declared.contains(name)) drift.add('not-in-registry:' + name);
    }
    return drift;
  }
}
