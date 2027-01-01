// cast_effect_bgm.dart —— 朗读变声器预设 / BGM 场景标记实体（VoiceEffectPreset / BgmSceneMark）Dart 投影。
//
// 真源（只读）：
//   entry/src/main/ets/data/entities/VoiceEffectPreset.ets（10 字段 / 默认值 / 类型逐项对齐）；
//   entry/src/main/ets/data/entities/BgmSceneMark.ets（9 字段）；
//   桥接投影：entry/src/main/ets/bridge/methods/ReadAloudMethods.ets#voiceEffectRow / #bgmSceneRow
//   （voiceEffect.list/save、bgmScene.list/save 均返回同一组字段）。不增删字段
//   （不发明契约外字段）。
//
// 解码容错：JSON 数字按 num→double/int 归一；bool/string 缺省回落实体构造默认值。

int _asInt(Object? value, {int fallback = 0}) {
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

double _asDouble(Object? value, {double fallback = 0}) {
  if (value is double) {
    return value;
  }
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
  return value == null ? '' : '$value';
}

bool _asBool(Object? value, {required bool fallback}) {
  return value is bool ? value : fallback;
}

/// 变声器预设（VoiceEffectPreset 10 字段；字段顺序与 ArkTS 实体声明一致）。
class VoiceEffectPreset {
  const VoiceEffectPreset({
    required this.name,
    required this.pitch,
    required this.speed,
    required this.reverbPreset,
    required this.metal,
    required this.enabled,
    required this.order,
    required this.builtin,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 由桥接行（voiceEffectRow 10 字段）解码；缺省字段取实体默认值。
  factory VoiceEffectPreset.fromMap(Map<String, Object?> map) {
    return VoiceEffectPreset(
      name: _asString(map['name']),
      pitch: _asDouble(map['pitch'], fallback: 1),
      speed: _asDouble(map['speed'], fallback: 1),
      reverbPreset: _asInt(map['reverbPreset']),
      metal: _asBool(map['metal'], fallback: false),
      enabled: _asBool(map['enabled'], fallback: true),
      order: _asInt(map['order']),
      builtin: _asBool(map['builtin'], fallback: false),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String name;
  final double pitch;
  final double speed;
  final int reverbPreset;
  final bool metal;
  final bool enabled;
  final int order;
  final bool builtin;
  final int createdAt;
  final int updatedAt;

  /// 行标题：name 为空时显示「未命名预设」（同 CastEffectBgmScreen.ets#effectCard）。
  String get displayName => name.isNotEmpty ? name : '未命名预设';

  /// 摘要文本（同 CastEffectBgmScreen.ets#effectSummary：音高/语速两位小数 + 混响 + 金属感）。
  String get summary =>
      '音高 ${pitch.toStringAsFixed(2)} · 语速 ${speed.toStringAsFixed(2)}'
      ' · 混响 $reverbPreset · ${metal ? '金属感 开' : '金属感 关'}';

  /// 与 ArkTS VoiceEffectPreset 字段声明顺序一致的 JSON。
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'name': name,
      'pitch': pitch,
      'speed': speed,
      'reverbPreset': reverbPreset,
      'metal': metal,
      'enabled': enabled,
      'order': order,
      'builtin': builtin,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }
}

/// BGM 场景标记（BgmSceneMark 9 字段；字段顺序与 ArkTS 实体声明一致）。
class BgmSceneMark {
  const BgmSceneMark({
    required this.bookUrl,
    required this.chapterIndex,
    required this.paragraphOrdinal,
    required this.poolName,
    required this.trackName,
    required this.enabled,
    required this.volume,
    required this.createdAt,
    required this.updatedAt,
  });

  factory BgmSceneMark.fromMap(Map<String, Object?> map) {
    return BgmSceneMark(
      bookUrl: _asString(map['bookUrl']),
      chapterIndex: _asInt(map['chapterIndex']),
      paragraphOrdinal: _asInt(map['paragraphOrdinal']),
      poolName: _asString(map['poolName']),
      trackName: _asString(map['trackName']),
      enabled: _asBool(map['enabled'], fallback: true),
      volume: _asDouble(map['volume'], fallback: 1),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String bookUrl;
  final int chapterIndex;
  final int paragraphOrdinal;
  final String poolName;
  final String trackName;
  final bool enabled;
  final double volume;
  final int createdAt;
  final int updatedAt;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'bookUrl': bookUrl,
      'chapterIndex': chapterIndex,
      'paragraphOrdinal': paragraphOrdinal,
      'poolName': poolName,
      'trackName': trackName,
      'enabled': enabled,
      'volume': volume,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }
}
