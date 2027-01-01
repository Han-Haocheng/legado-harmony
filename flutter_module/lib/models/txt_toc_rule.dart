// txt_toc_rule.dart —— TXT 分章规则实体（TxtTocRule）Dart 投影（#527 TXT-TOC 规则屏迁移）。
//
// 真源（只读）：entry/src/main/ets/data/entities/TxtTocRule.ets（7 字段 / 默认值 / 类型逐项对齐）；
// 桥接投影：entry/src/main/ets/bridge/methods/RuleMethods.ets#txtTocRuleRow（:85-95，
// list/save 均返回同一 7 字段行）。字段名、类型与实体一致；不增删字段（不发明契约外字段）。
//
// 解码容错：JSON 数字按 num→int 归一；bool/string 缺省回落实体构造默认值（TxtTocRule.ets:11-18）；
// example 仅在为 String 时保留，否则 null。
// 序列化：toJson() 键序与 ArkTS JSON.stringify(new TxtTocRule(...)) 一致。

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

/// TXT 分章规则（TxtTocRule 7 字段；字段顺序与 ArkTS 实体声明一致）。
class TxtTocRule {
  const TxtTocRule({
    required this.id,
    required this.name,
    required this.chapterRule,
    required this.volumeRule,
    required this.example,
    required this.serialNumber,
    required this.enable,
  });

  /// 由桥接行（txtTocRuleRow 7 字段）解码；缺省字段取实体默认值。
  factory TxtTocRule.fromMap(Map<String, Object?> map) {
    return TxtTocRule(
      id: _asInt(map['id']),
      name: _asString(map['name']),
      chapterRule: _asString(map['chapterRule']),
      volumeRule: _asString(map['volumeRule']),
      example: _asNullableString(map['example']),
      serialNumber: _asInt(map['serialNumber'], fallback: -1),
      enable: _asBool(map['enable'], fallback: true),
    );
  }

  final int id;
  final String name;
  final String chapterRule;
  final String volumeRule;
  final String? example;
  final int serialNumber;
  final bool enable;

  /// 行标题：name 为空时显示「未命名规则」（同 TxtTocRuleView.ets#displayName）。
  String get displayName => name.isNotEmpty ? name : '未命名规则';

  /// 行副标题：example 优先，空则给正则（同 TxtTocRuleView.ets#subtitle）。
  String get subtitle {
    final String ex = example ?? '';
    return ex.isNotEmpty ? ex : chapterRule;
  }

  /// 与 ArkTS TxtTocRule 字段声明顺序一致的 JSON。
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'chapterRule': chapterRule,
      'volumeRule': volumeRule,
      'example': example,
      'serialNumber': serialNumber,
      'enable': enable,
    };
  }

  /// txtTocRule.save 补丁：可编辑字段（name/chapterRule/volumeRule/example）+ 既有规则 id。
  /// serialNumber/enable 不随编辑提交——规则存在时服务端以原行 copyOf 为底保留两字段，
  /// 新规则（无 id）走实体默认值 serialNumber=-1 / enable=true（RuleMethods.ets#txtTocRuleOf）。
  Map<String, Object?> toSavePatch() {
    return <String, Object?>{
      if (id != 0) 'id': id,
      'name': name,
      'chapterRule': chapterRule,
      'volumeRule': volumeRule,
      'example': example,
    };
  }
}
