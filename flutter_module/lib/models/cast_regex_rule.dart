// cast_regex_rule.dart —— 朗读 cast 正则角色规则/分组实体（RegexCastRule / RegexCastGroup）Dart 投影。
//
// 真源（只读）：
//   entry/src/main/ets/data/entities/RegexCastRule.ets（15 字段 / 默认值 / 类型逐项对齐）；
//   entry/src/main/ets/data/entities/RegexCastGroup.ets（7 字段）；
//   桥接投影：entry/src/main/ets/bridge/methods/ReadAloudMethods.ets#regexRuleRow / #regexGroupRow
//   （cast.regex.list 的 items/groups、cast.regex.save 返回行均为同一组字段）。不增删字段
//   （不发明契约外字段）。
//
// 解码容错：JSON 数字按 num→int 归一；bool/string 缺省回落实体构造默认值；
// scope/excludeScope 仅在为 String 时保留，否则 null。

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

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

String? _asNullableString(Object? value) {
  return value is String ? value : null;
}

bool _asBool(Object? value, {required bool fallback}) {
  return value is bool ? value : fallback;
}

/// 正则角色规则（RegexCastRule 15 字段；字段顺序与 ArkTS 实体声明一致）。
class RegexCastRule {
  const RegexCastRule({
    required this.id,
    required this.name,
    required this.pattern,
    required this.useRegex,
    required this.poolKind,
    required this.poolId,
    required this.itemId,
    required this.voiceEffect,
    required this.groupId,
    required this.enabled,
    required this.order,
    required this.scope,
    required this.excludeScope,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 由桥接行（regexRuleRow 15 字段）解码；缺省字段取实体默认值。
  factory RegexCastRule.fromMap(Map<String, Object?> map) {
    return RegexCastRule(
      id: _asInt(map['id']),
      name: _asString(map['name']),
      pattern: _asString(map['pattern']),
      useRegex: _asBool(map['useRegex'], fallback: true),
      poolKind: map['poolKind'] == null ? 'role' : _asString(map['poolKind']),
      poolId: _asString(map['poolId']),
      itemId: _asString(map['itemId']),
      voiceEffect: _asString(map['voiceEffect']),
      groupId: _asString(map['groupId']),
      enabled: _asBool(map['enabled'], fallback: true),
      order: _asInt(map['order']),
      scope: _asNullableString(map['scope']),
      excludeScope: _asNullableString(map['excludeScope']),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final int id;
  final String name;
  final String pattern;
  final bool useRegex;
  final String poolKind;
  final String poolId;
  final String itemId;
  final String voiceEffect;
  final String groupId;
  final bool enabled;
  final int order;
  final String? scope;
  final String? excludeScope;
  final int createdAt;
  final int updatedAt;

  /// 行标题：name 为空时显示「规则 #id」（同 RegexCastRuleScreen.ets#ruleCard）。
  String get displayName => name.isNotEmpty ? name : '规则 #$id';

  /// 与 ArkTS RegexCastRule 字段声明顺序一致的 JSON。
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'pattern': pattern,
      'useRegex': useRegex,
      'poolKind': poolKind,
      'poolId': poolId,
      'itemId': itemId,
      'voiceEffect': voiceEffect,
      'groupId': groupId,
      'enabled': enabled,
      'order': order,
      'scope': scope,
      'excludeScope': excludeScope,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }
}

/// 正则角色规则分组（RegexCastGroup 7 字段；cast.regex.list 的 `groups` 只读投影）。
class RegexCastGroup {
  const RegexCastGroup({
    required this.id,
    required this.name,
    required this.parentId,
    required this.order,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });

  factory RegexCastGroup.fromMap(Map<String, Object?> map) {
    return RegexCastGroup(
      id: _asString(map['id']),
      name: _asString(map['name']),
      parentId: _asString(map['parentId']),
      order: _asInt(map['order']),
      enabled: _asBool(map['enabled'], fallback: true),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String id;
  final String name;
  final String parentId;
  final int order;
  final bool enabled;
  final int createdAt;
  final int updatedAt;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'parentId': parentId,
      'order': order,
      'enabled': enabled,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
    };
  }
}
