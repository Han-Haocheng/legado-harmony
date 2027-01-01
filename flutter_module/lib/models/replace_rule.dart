// replace_rule.dart —— 替换规则实体（ReplaceRule）Dart 投影（#527 替换规则屏迁移）。
//
// 真源（只读）：entry/src/main/ets/data/entities/ReplaceRule.ets（13 字段 / 默认值 / 类型逐项对齐）；
// 桥接投影：entry/src/main/ets/bridge/methods/RuleMethods.ets#replaceRuleRow（:67-83，
// list/get/save/setEnabled 均返回同一 13 字段行）。字段名、类型与实体一致；不增删字段
// （不发明契约外字段）。
//
// 解码容错：JSON 数字按 num→int 归一；bool/string 缺省回落实体构造默认值（ReplaceRule.ets:57-64）；
// string?（group/scope/excludeScope）仅在为 String 时保留，否则 null。
// 序列化：toJson() 键序与 ArkTS JSON.stringify(new ReplaceRule(...)) 一致（编辑页「复制规则 JSON」用）。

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

/// 替换净化规则（ReplaceRule 13 字段；字段顺序与 ArkTS 实体声明一致）。
class ReplaceRule {
  const ReplaceRule({
    required this.id,
    required this.name,
    required this.group,
    required this.pattern,
    required this.replacement,
    required this.scope,
    required this.scopeTitle,
    required this.scopeContent,
    required this.excludeScope,
    required this.isEnabled,
    required this.isRegex,
    required this.timeoutMillisecond,
    required this.order,
  });

  /// 由桥接行（replaceRuleRow 13 字段）解码；缺省字段取实体默认值。
  factory ReplaceRule.fromMap(Map<String, Object?> map) {
    return ReplaceRule(
      id: _asInt(map['id']),
      name: _asString(map['name']),
      group: _asNullableString(map['group']),
      pattern: _asString(map['pattern']),
      replacement: _asString(map['replacement']),
      scope: _asNullableString(map['scope']),
      scopeTitle: _asBool(map['scopeTitle'], fallback: false),
      scopeContent: _asBool(map['scopeContent'], fallback: true),
      excludeScope: _asNullableString(map['excludeScope']),
      isEnabled: _asBool(map['isEnabled'], fallback: true),
      isRegex: _asBool(map['isRegex'], fallback: true),
      timeoutMillisecond: _asInt(map['timeoutMillisecond'], fallback: 3000),
      order: _asInt(map['order'], fallback: -2147483648),
    );
  }

  final int id;
  final String name;
  final String? group;
  final String pattern;
  final String replacement;
  final String? scope;
  final bool scopeTitle;
  final bool scopeContent;
  final String? excludeScope;
  final bool isEnabled;
  final bool isRegex;
  final int timeoutMillisecond;
  final int order;

  /// 行标题：name 为空时退回 pattern，避免空行（同 ReplaceRuleView.ets#displayName）。
  String get displayName {
    if (name.isNotEmpty) {
      return name;
    }
    if (pattern.isNotEmpty) {
      return pattern;
    }
    return '未命名规则';
  }

  /// 正则 / 字面量标记（同 ReplaceRuleView.ets#modeText）。
  String get modeText => isRegex ? '正则' : '字面量';

  /// 分组展示：null/空串 → 未分组。
  String get groupText {
    final String? value = group;
    if (value == null || value.trim().isEmpty) {
      return '未分组';
    }
    return value;
  }

  /// 与 ArkTS ReplaceRule 字段声明顺序一致的 JSON（同 JSON.stringify(rule)）。
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'group': group,
      'pattern': pattern,
      'replacement': replacement,
      'scope': scope,
      'scopeTitle': scopeTitle,
      'scopeContent': scopeContent,
      'excludeScope': excludeScope,
      'isEnabled': isEnabled,
      'isRegex': isRegex,
      'timeoutMillisecond': timeoutMillisecond,
      'order': order,
    };
  }
}
