// cast_capsule_style_page.dart —— 朗读胶囊样式屏（#527 迁移批；消费 capsuleStyle.get /
// capsuleStyle.set，registry 125）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/cast/CastCapsuleStyleScreen.ets（873 行；37 条功能点，
//     清单见同目录 PORTING.md §4 与 docs/facts/cast-capsule-style-screen-inventory.md §2）
//   entry/src/main/ets/feature/reader/core/cast/CastCapsuleStyle.ets（12 字段模型）
//   entry/src/main/ets/ui/book/readaloud/cast/CastCapsuleGeometry.ets（预览几何：比例常量 + 夹取公式）
//   entry/src/main/ets/bridge/methods/ReadAloudMethods.ets（capsuleStyle.get(type?) /
//     capsuleStyle.set(type?, patch) → CastCapsuleStyle；patch 只带被改字段，type 单独传）
// 路由：MainNavKey.ets:80 ROUTE_CAST_CAPSULE_STYLE='book/readaloud/cast/capsule_style'
//   → main.dart 命名路由 /book/readaloud/cast/capsule_style（无路由参数）。
//
// 功能点映射（ArkTS → Flutter）：
//   1-2 顶栏返回/标题：AppBar leading（key capsuleStyleBack，maybePop）+ title（朗读胶囊设置）。
//   3-6 三类签：TabBar + TabBarView（角色 / 未分配 / 配乐），点签与横滑双向同步（TabController）。
//   7 摘要：每页首行「下面的设置改的是「X」胶囊，正文当场跟着变。」（key capsuleStyle-<type>-summary）。
//   8/20-23 五条滑杆：点行展开/收起（同 SliderRow），松手提交（onChangeEnd → capsuleStyle.set）。
//   9-12 浅/深底色行：点击开取色弹层；非 0 时行尾清除 → bgColor/bgColorNight = 0。
//   13-16 底图行：Flutter 无选图/落盘契约，保留信息位并如实提示（不摆死按钮、不伪造保存）。
//   17-19 显示头像/角色名/声音池开关：仅角色页；整行与开关都可切换。
//   24 恢复默认：capsuleStyle.set(type, patch=12 字段默认值)（无二次确认，同 ArkTS resetType）。
//   25-28 取色弹层：8×12 色板 + HEX 输入（6/8 位，非法红框且保存禁用）+ 清除 + 保存；
//       清除只把 HEX 置成 #00000000，保存才写回打开时那类/那槽（不写别的类）。
//   29 关闭弹层不写入：只有「保存」pop 回 HEX 才调 set；遮罩/返回/下拖返回 null。
//   30-33 选图副作用：无契约（见 13-16），不提供入口。
//   34 底部预览条：浅/深两颗胶囊跟随当前签的草稿，几何公式逐字对应 CastCapsuleGeometry。
//   35 预览条吸收点击：GestureDetector opaque + 空 onTap。
//   36 预览不遮挡列表：预览条是 Column 的兄弟节点（不浮层覆盖）。
//   37 即时落盘：每次改动直接 capsuleStyle.set，回包 CastCapsuleStyle 回填草稿（不设保存按钮）。
// 取舍：ArkTS 的底图提示引用「卡 B」内部术语且 Flutter 无对应契约入口，本页改写为如实的
//   「无选图/落盘契约」提示（语义不变：不伪造保存）；其余文案与 ArkTS 真源逐字一致。
//
// 数据形状：capsuleStyle.set(type: role|placeholder|bgm, patch: 只含被改字段的 Map)。
//   type 走单独入参、不放进 patch；bgImage/bgImageNight 只随「恢复默认」置空，其余平改不携带；
//   不发明契约外字段（capsuleStyle 契约只有 get / set 两个方法，也不自造 signature 等只读字段）。

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 三类胶囊的 type 键：顺序是界面标签契约（CastCapsuleStyleStore.TYPES = role/placeholder/bgm）。
const List<String> _kCapsuleTypes = <String>['role', 'placeholder', 'bgm'];

String _typeName(String type) {
  if (type == 'placeholder') {
    return '未分配';
  }
  if (type == 'bgm') {
    return '配乐';
  }
  return '角色';
}

String _percent(int value) => '$value%';

// ---- 文案（与 ArkTS CastCapsuleStyleScreen.ets 常量逐字一致，底图两行改写见文件头） ----
const String _kTitleText = '朗读胶囊设置';
const String _kSummaryHead = '下面的设置改的是「';
const String _kSummaryTail = '」胶囊，正文当场跟着变。';
const String _kCornerTitle = '胶囊圆角';
const String _kCornerDesc = '拉满是胶囊形，拉到底就是矩形';
const String _kColorDayTitle = '背景颜色（浅色正文）';
const String _kColorNightTitle = '背景颜色（深色正文）';
const String _kColorFollow = '跟随正文颜色';
const String _kAvatarSizeTitle = '头像大小';
const String _kAvatarSizeDesc = '拉大到填满胶囊高，拉小只剩一个小圆点';
const String _kAvatarCornerTitle = '头像圆角';
const String _kAvatarCornerDesc = '拉满是圆形，拉到底就是方块';
const String _kAvatarDxTitle = '头像左右位置';
const String _kAvatarDyTitle = '头像上下位置';
const String _kShowAvatarTitle = '显示头像';
const String _kShowAvatarDesc = '关掉后胶囊里只剩文字，头像那一格连宽度一起省掉';
const String _kShowNameTitle = '显示角色名';
const String _kShowNameDesc = '关掉后胶囊里只剩头像';
const String _kShowPoolTitle = '显示声音池';
const String _kShowPoolDesc = '关掉后名字后面那串池名不再占宽度';
const String _kResetTitle = '恢复默认';
const String _kResetDesc = '清掉这一类胶囊的圆角、背景与头像设置';
const String _kImageDayHint =
    '背景图片（浅色正文）：未接 —— Flutter 侧无选图/落盘契约（capsuleStyle 契约只有 get/set）；'
    '本行不伪造保存，也不存临时 URI（授权会过期）。';
const String _kImageNightHint =
    '背景图片（深色正文）：未接 —— 同上；深色回落到浅色那张图的语义由服务端 resolved 与预览回退承担。';
const String _kColorSheetTitle = '选择背景颜色';
const String _kColorClear = '清除';
const String _kColorSave = '保存';
const String _kColorHexPlaceholder = '#AARRGGBB';
const String _kColorSheetHint =
    'HEX 支持 6 位（不透明）或 8 位（含 alpha）；#00000000 = 跟随正文颜色（清空这一槽）。';
const String _kHexTransparent = '#00000000';
const String _kPreviewNameRole = '苏晚';
const String _kPreviewNameBgm = '♪ 雨夜';
const String _kPreviewPoolRole = '雨夜';

// ---- 数值（上游 CastCapsuleStyle / CastCapsuleGeometry / 屏幕预览常量） ----
const int _kFull = 100;
const int _kShiftFull = 50;
const int _kAvatarScaleMin = 30;
const int _kAvatarScaleMax = 150;
const double _kPreviewH = 40;
const double _kPreviewPad = 8;
const double _kPreviewShadowBlur = 10;
const double _kPreviewShadowOffsetY = 3;
const double _kPreviewMinWidth = 96;
const double _kAvatarRatio = 0.66;
const double _kGapRatio = 0.14;
const double _kPadRatio = 0.24;
const int _kGridRows = 8;
const int _kGridHueColumns = 12;
const double _kGridHueStep = 30;
const double _kGridValueMin = 0.22;
const double _kGridValueStep = 0.11;

// ---- 预览色（模拟正文页面底色与文字反色，非主题令牌） ----
const Color _kPreviewPageDay = Color(0xFFFAFAFA);
const Color _kPreviewPageNight = Color(0xFF17181A);
const Color _kPreviewWashDay = Color.fromRGBO(0, 0, 0, 0.13);
const Color _kPreviewWashNight = Color.fromRGBO(255, 255, 255, 0.13);
const Color _kPreviewInkDark = Color(0xFF000000);
const Color _kPreviewInkLight = Color(0xFFFFFFFF);
const Color _kPreviewAvatarOnInk = Color.fromRGBO(0, 0, 0, 0.35);
const Color _kPreviewAvatarOnLight = Color.fromRGBO(255, 255, 255, 0.35);
const Color _kPreviewShadowColor = Color.fromRGBO(0, 0, 0, 0.07);

final RegExp _kHexPattern = RegExp(r'^[0-9A-Fa-f]+$');

// ---- 颜色换算（ArkTS ColorUtils.parseArgb / toHex 的等价实现） ----

int? _parseArgb(String input) {
  String hex = input.trim();
  if (hex.startsWith('#')) {
    hex = hex.substring(1);
  }
  if (hex.length != 6 && hex.length != 8) {
    return null;
  }
  if (!_kHexPattern.hasMatch(hex)) {
    return null;
  }
  final int value = int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
  // 同 ArkTS Number.parseInt(argb, 16) | 0（32 位有符号）。
  return value.toSigned(32);
}

String _toHex(int argb) {
  final String hex = (argb & 0xFFFFFFFF).toRadixString(16).toUpperCase();
  return '#${hex.padLeft(8, '0')}';
}

int _hsvToArgb(double hue, double saturation, double value) {
  final double c = value * saturation;
  final double hp = hue / 60;
  final double x = c * (1 - ((hp % 2) - 1).abs());
  double r = 0;
  double g = 0;
  double b = 0;
  if (hp < 1) {
    r = c;
    g = x;
  } else if (hp < 2) {
    r = x;
    g = c;
  } else if (hp < 3) {
    g = c;
    b = x;
  } else if (hp < 4) {
    g = x;
    b = c;
  } else if (hp < 5) {
    r = x;
    b = c;
  } else {
    r = c;
    b = x;
  }
  final double m = value - c;
  final int ri = ((r + m) * 255).round();
  final int gi = ((g + m) * 255).round();
  final int bi = ((b + m) * 255).round();
  return (0xFF << 24) | (ri << 16) | (gi << 8) | bi;
}

List<int> _buildPalette() {
  final List<int> list = <int>[];
  for (int row = 0; row < _kGridRows; row++) {
    final double raw = _kGridValueMin + row * _kGridValueStep;
    final double value = raw < 1 ? raw : 1;
    for (int col = 0; col < _kGridHueColumns; col++) {
      list.add(_hsvToArgb(col * _kGridHueStep, 1, value));
    }
  }
  return list;
}

final List<int> _kPalette = _buildPalette();

// ---- 预览几何（逐字对应 CastCapsuleGeometry + CastCapsuleStyleGeometry） ----

double _clampDouble(double value, double min, double max) {
  if (value < min) {
    return min;
  }
  return value > max ? max : value;
}

double _cornerPx(_CapsuleStyle style, double height) {
  return height / 2 * (_clampDouble(style.cornerRadius.toDouble(), 0, _kFull.toDouble()) / _kFull);
}

double _avatarCornerPx(_CapsuleStyle style, double diameter) {
  return diameter / 2 * (_clampDouble(style.avatarRadius.toDouble(), 0, _kFull.toDouble()) / _kFull);
}

double _avatarDiameter(_CapsuleStyle style, double height) {
  return height *
      _kAvatarRatio *
      (_clampDouble(style.avatarScale.toDouble(), _kAvatarScaleMin.toDouble(), _kAvatarScaleMax.toDouble()) /
          _kFull);
}

double _avatarLeft(_CapsuleStyle style, double height) {
  final double diameter = _avatarDiameter(style, height);
  final double raw = (height - diameter) / 2 + height * style.avatarDx / _kShiftFull;
  final double maxLeft = height - diameter > 0 ? height - diameter : 0.0;
  return _clampDouble(raw, 0, maxLeft);
}

double _avatarCenterOffset(_CapsuleStyle style, double height) {
  final double diameter = _avatarDiameter(style, height);
  final double room = (height - diameter) / 2;
  final double raw = height * style.avatarDy / _kShiftFull;
  return _clampDouble(raw, -room, room);
}

bool _previewWithAvatar(_CapsuleStyle style, String type) => type != 'bgm' && style.showAvatar;

String _previewName(_CapsuleStyle style, String type) {
  if (type == 'placeholder') {
    return '';
  }
  if (type == 'bgm') {
    return _kPreviewNameBgm;
  }
  return style.showName ? _kPreviewNameRole : '';
}

String _previewPool(_CapsuleStyle style, String type) {
  if (type != 'role' || !style.showPool) {
    return '';
  }
  return _kPreviewPoolRole;
}

bool _previewHasText(_CapsuleStyle style, String type) {
  return _previewName(style, type).isNotEmpty || _previewPool(style, type).isNotEmpty;
}

bool _previewSquare(_CapsuleStyle style, String type) {
  if (type == 'role') {
    return _previewWithAvatar(style, type) && !_previewHasText(style, type);
  }
  return true;
}

double _previewTextLeft(_CapsuleStyle style, String type) {
  final double pad = _kPreviewH * _kPadRatio;
  if (!_previewWithAvatar(style, type)) {
    return pad;
  }
  final double candidate =
      _avatarLeft(style, _kPreviewH) + _avatarDiameter(style, _kPreviewH) + _kPreviewH * _kGapRatio;
  return candidate > pad ? candidate : pad;
}

bool _previewInkIsWhite(_CapsuleStyle style, bool night) {
  final int raw = (night ? style.bgColorNight : style.bgColor) & 0xFFFFFFFF;
  if (raw == 0) {
    return night;
  }
  final double r = ((raw >> 16) & 0xFF) / 255;
  final double g = ((raw >> 8) & 0xFF) / 255;
  final double b = (raw & 0xFF) / 255;
  return 0.299 * r + 0.587 * g + 0.114 * b <= 0.6;
}

Color _previewInk(_CapsuleStyle style, bool night) {
  return _previewInkIsWhite(style, night) ? _kPreviewInkLight : _kPreviewInkDark;
}

Color _previewAvatarBg(_CapsuleStyle style, bool night) {
  return _previewInkIsWhite(style, night) ? _kPreviewAvatarOnLight : _kPreviewAvatarOnInk;
}

Color _previewBackground(_CapsuleStyle style, bool night) {
  final int raw = (night ? style.bgColorNight : style.bgColor) & 0xFFFFFFFF;
  if (raw == 0) {
    return night ? _kPreviewWashNight : _kPreviewWashDay;
  }
  return Color(raw);
}

String _previewImage(_CapsuleStyle style, bool night) {
  if (night) {
    return style.bgImageNight.isNotEmpty ? style.bgImageNight : style.bgImage;
  }
  return style.bgImage.isNotEmpty ? style.bgImage : style.bgImageNight;
}

// ---- 数据解析 ----

int _asIntOr(Object? value, int fallback) {
  if (value is num) {
    return value.round();
  }
  if (value is String) {
    final num? parsed = num.tryParse(value);
    return parsed == null ? fallback : parsed.round();
  }
  return fallback;
}

double _asDoubleOr(Object? value, double fallback) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    final num? parsed = num.tryParse(value);
    return parsed == null ? fallback : parsed.toDouble();
  }
  return fallback;
}

String _asStringOr(Object? value, String fallback) {
  if (value is String) {
    return value;
  }
  return value == null ? fallback : '$value';
}

bool _asBoolOr(Object? value, bool fallback) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    if (value == 'true') {
      return true;
    }
    if (value == 'false') {
      return false;
    }
  }
  return fallback;
}

/// 一颗胶囊的 12 字段样式（CastCapsuleStyle.ets 的 Flutter 侧只读快照）。
class _CapsuleStyle {
  const _CapsuleStyle({
    this.cornerRadius = 100,
    this.bgColor = 0,
    this.bgColorNight = 0,
    this.bgImage = '',
    this.bgImageNight = '',
    this.avatarRadius = 100,
    this.avatarScale = 100,
    this.avatarDx = 0,
    this.avatarDy = 0,
    this.showAvatar = true,
    this.showName = true,
    this.showPool = true,
  });

  factory _CapsuleStyle.fromRow(Map<String, Object?> row) {
    return _CapsuleStyle(
      cornerRadius: _asIntOr(row['cornerRadius'], 100),
      bgColor: _asIntOr(row['bgColor'], 0),
      bgColorNight: _asIntOr(row['bgColorNight'], 0),
      bgImage: _asStringOr(row['bgImage'], ''),
      bgImageNight: _asStringOr(row['bgImageNight'], ''),
      avatarRadius: _asIntOr(row['avatarRadius'], 100),
      avatarScale: _asIntOr(row['avatarScale'], 100),
      avatarDx: _asDoubleOr(row['avatarDx'], 0),
      avatarDy: _asDoubleOr(row['avatarDy'], 0),
      showAvatar: _asBoolOr(row['showAvatar'], true),
      showName: _asBoolOr(row['showName'], true),
      showPool: _asBoolOr(row['showPool'], true),
    );
  }

  final int cornerRadius;
  final int bgColor;
  final int bgColorNight;
  final String bgImage;
  final String bgImageNight;
  final int avatarRadius;
  final int avatarScale;
  final double avatarDx;
  final double avatarDy;
  final bool showAvatar;
  final bool showName;
  final bool showPool;

  _CapsuleStyle copyWith({
    int? cornerRadius,
    int? bgColor,
    int? bgColorNight,
    String? bgImage,
    String? bgImageNight,
    int? avatarRadius,
    int? avatarScale,
    double? avatarDx,
    double? avatarDy,
    bool? showAvatar,
    bool? showName,
    bool? showPool,
  }) {
    return _CapsuleStyle(
      cornerRadius: cornerRadius ?? this.cornerRadius,
      bgColor: bgColor ?? this.bgColor,
      bgColorNight: bgColorNight ?? this.bgColorNight,
      bgImage: bgImage ?? this.bgImage,
      bgImageNight: bgImageNight ?? this.bgImageNight,
      avatarRadius: avatarRadius ?? this.avatarRadius,
      avatarScale: avatarScale ?? this.avatarScale,
      avatarDx: avatarDx ?? this.avatarDx,
      avatarDy: avatarDy ?? this.avatarDy,
      showAvatar: showAvatar ?? this.showAvatar,
      showName: showName ?? this.showName,
      showPool: showPool ?? this.showPool,
    );
  }
}

/// 「恢复默认」一次写回的 12 字段默认值（CastCapsuleStyle 默认构造）。
const Map<String, Object?> _kDefaultPatch = <String, Object?>{
  'cornerRadius': 100,
  'bgColor': 0,
  'bgColorNight': 0,
  'bgImage': '',
  'bgImageNight': '',
  'avatarRadius': 100,
  'avatarScale': 100,
  'avatarDx': 0,
  'avatarDy': 0,
  'showAvatar': true,
  'showName': true,
  'showPool': true,
};

/// 朗读胶囊样式屏（/book/readaloud/cast/capsule_style，无路由参数）。
class CastCapsuleStylePage extends StatefulWidget {
  const CastCapsuleStylePage({super.key});

  @override
  State<CastCapsuleStylePage> createState() => _CastCapsuleStylePageState();
}

class _CastCapsuleStylePageState extends State<CastCapsuleStylePage> with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  Map<String, _CapsuleStyle> _styles = <String, _CapsuleStyle>{};
  bool _loading = false;
  bool _loaded = false;
  BusException? _error;
  String _errorText = '';
  int _epoch = 0;

  bool _busy = false;
  String _busyLabel = '';

  /// 拖动中的滑杆值（key 形如 type.field）；松手提交后以回包为准清掉。
  final Map<String, int> _dragValues = <String, int>{};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _kCapsuleTypes.length, vsync: this);
    _tabController.addListener(_onTabChanged);
    unawaited(_boot());
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (!mounted) {
      return;
    }
    setState(() {});
  }

  /// boot 门（同 cast 角色/音色池页）：ensureConnected 幂等；ready 后才调 capsuleStyle.get。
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

  /// 读三类样式（capsuleStyle.get(type) × 3 并行）；失败走 ErrorView + retry。
  Future<void> _reload() async {
    if (!mounted) {
      return;
    }
    _epoch += 1;
    final int epoch = _epoch;
    setState(() {
      _loading = true;
      _loaded = false;
      _error = null;
      _errorText = '';
      _styles = <String, _CapsuleStyle>{};
      _dragValues.clear();
    });
    try {
      final List<Object?> results = await Future.wait(<Future<Object?>>[
        for (final String type in _kCapsuleTypes) BusHub.instance.client.capsuleStyleGet(type: type),
      ]);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final Map<String, _CapsuleStyle> parsed = <String, _CapsuleStyle>{};
      for (int i = 0; i < _kCapsuleTypes.length; i++) {
        parsed[_kCapsuleTypes[i]] = _CapsuleStyle.fromRow(BusClient.asMap(results[i]));
      }
      setState(() {
        _styles = parsed;
        _loading = false;
        _loaded = true;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
        _loaded = false;
        _error = error;
        _errorText = '读取胶囊样式失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        _loading = false;
        _loaded = false;
        _error = null;
        _errorText = '读取胶囊样式失败：$error';
      });
    }
  }

  _CapsuleStyle _effectiveStyle(String type) {
    final _CapsuleStyle base = _styles[type] ?? const _CapsuleStyle();
    return base.copyWith(
      cornerRadius: _dragValues['$type.cornerRadius'],
      avatarScale: _dragValues['$type.avatarScale'],
      avatarRadius: _dragValues['$type.avatarRadius'],
      avatarDx: _dragValues['$type.avatarDx']?.toDouble(),
      avatarDy: _dragValues['$type.avatarDy']?.toDouble(),
    );
  }

  void _showSnack(String text) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  bool _patchMatches(Map<String, Object?> patch, Map<String, Object?> row) {
    for (final MapEntry<String, Object?> entry in patch.entries) {
      final Object? expected = entry.value;
      final Object? actual = row[entry.key];
      if (expected is num && actual is num) {
        if (entry.key == 'bgColor' || entry.key == 'bgColorNight') {
          if ((expected.toInt() & 0xFFFFFFFF) != (actual.toInt() & 0xFFFFFFFF)) {
            return false;
          }
        } else if (expected.toDouble() != actual.toDouble()) {
          return false;
        }
      } else if (expected != actual) {
        return false;
      }
    }
    return true;
  }

  /// 唯一写口：capsuleStyle.set(type, patch) → 以回包 CastCapsuleStyle 回填草稿。
  Future<void> _patch(
    String type,
    Map<String, Object?> patch, {
    String errorPrefix = '保存失败：',
    String mismatchText = '保存未生效：回读值与提交值不一致',
  }) async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _busyLabel = '保存${_typeName(type)}…';
    });
    try {
      final Object? result = await BusHub.instance.client.capsuleStyleSet(type: type, patch: patch);
      final Map<String, Object?> row = BusClient.asMap(result);
      final _CapsuleStyle next = _CapsuleStyle.fromRow(row);
      if (!mounted) {
        return;
      }
      setState(() {
        _styles[type] = next;
        _busy = false;
        _busyLabel = '';
      });
      if (!_patchMatches(patch, row)) {
        _showSnack(mismatchText);
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _busyLabel = '';
      });
      _showSnack('$errorPrefix${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _busyLabel = '';
      });
      _showSnack('$errorPrefix$error');
    }
  }

  void _onSliderDrag(String type, String field, int value) {
    if (_busy) {
      return;
    }
    setState(() {
      _dragValues['$type.$field'] = value;
    });
  }

  Future<void> _commitSlider(String type, String field, int value) async {
    if (_busy) {
      return;
    }
    setState(() {
      _dragValues['$type.$field'] = value;
    });
    await _patch(type, <String, Object?>{field: value});
    if (!mounted) {
      return;
    }
    setState(() {
      _dragValues.remove('$type.$field');
    });
  }

  void _toggleField(String type, String field, bool value) {
    if (_busy) {
      return;
    }
    unawaited(_patch(type, <String, Object?>{field: value}));
  }

  Future<void> _clearColorSlot(String type, bool night) async {
    if (_busy) {
      return;
    }
    await _patch(type, <String, Object?>{night ? 'bgColorNight' : 'bgColor': 0});
  }

  Future<void> _openColorSheet(String type, bool night) async {
    if (_busy) {
      return;
    }
    final _CapsuleStyle style = _styles[type] ?? const _CapsuleStyle();
    final int argb = night ? style.bgColorNight : style.bgColor;
    final String initialHex = (argb & 0xFFFFFFFF) == 0 ? _kHexTransparent : _toHex(argb);
    final String? hex = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        final double available = MediaQuery.sizeOf(sheetContext).height * 0.8;
        return SizedBox(
          height: available < 560 ? available : 560,
          child: _CapsuleColorSheet(initialHex: initialHex),
        );
      },
    );
    if (!mounted || hex == null) {
      return;
    }
    final int? parsed = _parseArgb(hex);
    if (parsed == null) {
      return;
    }
    await _patch(type, <String, Object?>{night ? 'bgColorNight' : 'bgColor': parsed});
  }

  Future<void> _resetType(String type) async {
    if (_busy) {
      return;
    }
    await _patch(
      type,
      Map<String, Object?>.from(_kDefaultPatch),
      errorPrefix: '恢复默认失败：',
      mismatchText: '恢复默认未生效：回读值与提交值不一致',
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _dragValues.remove('$type.cornerRadius');
      _dragValues.remove('$type.avatarScale');
      _dragValues.remove('$type.avatarRadius');
      _dragValues.remove('$type.avatarDx');
      _dragValues.remove('$type.avatarDy');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('capsuleStyleBack'),
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            Navigator.of(context).maybePop();
          },
        ),
        title: const Text(_kTitleText, key: Key('capsuleStyleTitle')),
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
        message: _errorText.isEmpty ? '读取胶囊样式失败' : _errorText,
        error: _error,
        onRetry: () => unawaited(_reload()),
      );
    }
    if (_loading || !_loaded) {
      return const LoadingView(label: '正在读取胶囊样式…');
    }
    if (_styles.isEmpty) {
      return EmptyState(
        key: const Key('capsuleStyleEmpty'),
        icon: Icons.style_outlined,
        message: '没有可读的胶囊样式',
        actionLabel: '重新加载',
        onAction: () => unawaited(_reload()),
      );
    }
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String activeType = _kCapsuleTypes[_tabController.index];
    final String readout =
        'phase=$_phase loaded=${_styles.length}/${_kCapsuleTypes.length} '
        'active=$activeType busy=${_busy ? _busyLabel : 'idle'}';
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
                key: const Key('capsuleStyleReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_busy) ...<Widget>[
          const LinearProgressIndicator(key: Key('capsuleStyleBusy')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(_busyLabel, style: theme.textTheme.bodySmall),
            ),
          ),
        ],
        Material(
          color: theme.colorScheme.surface,
          child: TabBar(
            key: const Key('capsuleStyleTabs'),
            controller: _tabController,
            tabs: <Widget>[
              for (final String type in _kCapsuleTypes)
                Tab(key: Key('capsuleStyleTab-$type'), text: _typeName(type)),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: <Widget>[
              for (final String type in _kCapsuleTypes) _buildEditor(context, type),
            ],
          ),
        ),
        Center(child: _buildPreviewBar(context, activeType)),
      ],
    );
  }

  Widget _buildEditor(BuildContext context, String type) {
    final ThemeData theme = Theme.of(context);
    final _CapsuleStyle style = _effectiveStyle(type);
    final bool busy = _busy;
    return ListView(
      key: PageStorageKey<String>('capsuleStyleEditor-$type'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            '$_kSummaryHead${_typeName(type)}$_kSummaryTail',
            key: Key('capsuleStyle-$type-summary'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              _CapsuleSliderRow(
                key: Key('capsuleStyle-$type-cornerRadiusRow'),
                keyPrefix: 'capsuleStyle-$type-cornerRadius',
                title: _kCornerTitle,
                description: _kCornerDesc,
                value: style.cornerRadius,
                min: 0,
                max: _kFull,
                step: 1,
                enabled: !busy,
                formatValue: _percent,
                onChanged: (int value) => _onSliderDrag(type, 'cornerRadius', value),
                onChangeEnd: (int value) => unawaited(_commitSlider(type, 'cornerRadius', value)),
              ),
              _buildColorRow(context, type, style, night: false),
              _buildColorRow(context, type, style, night: true),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _kImageDayHint,
                      key: Key('capsuleStyle-$type-imageDayHint'),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _kImageNightHint,
                      key: Key('capsuleStyle-$type-imageNightHint'),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (type == 'role') ...<Widget>[
                _buildSwitchRow(type, 'showAvatar', _kShowAvatarTitle, _kShowAvatarDesc, style.showAvatar, busy),
                _buildSwitchRow(type, 'showName', _kShowNameTitle, _kShowNameDesc, style.showName, busy),
                _buildSwitchRow(type, 'showPool', _kShowPoolTitle, _kShowPoolDesc, style.showPool, busy),
              ],
              if (type != 'bgm' && style.showAvatar) ...<Widget>[
                _CapsuleSliderRow(
                  key: Key('capsuleStyle-$type-avatarScaleRow'),
                  keyPrefix: 'capsuleStyle-$type-avatarScale',
                  title: _kAvatarSizeTitle,
                  description: _kAvatarSizeDesc,
                  value: style.avatarScale,
                  min: _kAvatarScaleMin,
                  max: _kAvatarScaleMax,
                  step: 1,
                  enabled: !busy,
                  formatValue: _percent,
                  onChanged: (int value) => _onSliderDrag(type, 'avatarScale', value),
                  onChangeEnd: (int value) => unawaited(_commitSlider(type, 'avatarScale', value)),
                ),
                _CapsuleSliderRow(
                  key: Key('capsuleStyle-$type-avatarRadiusRow'),
                  keyPrefix: 'capsuleStyle-$type-avatarRadius',
                  title: _kAvatarCornerTitle,
                  description: _kAvatarCornerDesc,
                  value: style.avatarRadius,
                  min: 0,
                  max: _kFull,
                  step: 1,
                  enabled: !busy,
                  formatValue: _percent,
                  onChanged: (int value) => _onSliderDrag(type, 'avatarRadius', value),
                  onChangeEnd: (int value) => unawaited(_commitSlider(type, 'avatarRadius', value)),
                ),
                _CapsuleSliderRow(
                  key: Key('capsuleStyle-$type-avatarDxRow'),
                  keyPrefix: 'capsuleStyle-$type-avatarDx',
                  title: _kAvatarDxTitle,
                  value: style.avatarDx.round(),
                  min: -_kShiftFull,
                  max: _kShiftFull,
                  step: 1,
                  enabled: !busy,
                  formatValue: _percent,
                  onChanged: (int value) => _onSliderDrag(type, 'avatarDx', value),
                  onChangeEnd: (int value) => unawaited(_commitSlider(type, 'avatarDx', value)),
                ),
                _CapsuleSliderRow(
                  key: Key('capsuleStyle-$type-avatarDyRow'),
                  keyPrefix: 'capsuleStyle-$type-avatarDy',
                  title: _kAvatarDyTitle,
                  value: style.avatarDy.round(),
                  min: -_kShiftFull,
                  max: _kShiftFull,
                  step: 1,
                  enabled: !busy,
                  formatValue: _percent,
                  onChanged: (int value) => _onSliderDrag(type, 'avatarDy', value),
                  onChangeEnd: (int value) => unawaited(_commitSlider(type, 'avatarDy', value)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            key: Key('capsuleStyle-$type-reset'),
            title: const Text(_kResetTitle),
            subtitle: const Text(_kResetDesc),
            trailing: const Icon(Icons.restart_alt),
            onTap: busy ? null : () => unawaited(_resetType(type)),
          ),
        ),
      ],
    );
  }

  Widget _buildColorRow(BuildContext context, String type, _CapsuleStyle style, {required bool night}) {
    final ThemeData theme = Theme.of(context);
    final String suffix = night ? 'Night' : 'Day';
    final int argb = night ? style.bgColorNight : style.bgColor;
    final bool hasColor = (argb & 0xFFFFFFFF) != 0;
    final String description = hasColor ? _toHex(argb) : _kColorFollow;
    final Color swatch = hasColor ? Color(argb & 0xFFFFFFFF) : Colors.transparent;
    return InkWell(
      key: Key('capsuleStyle-$type-color${suffix}Row'),
      onTap: _busy ? null : () => unawaited(_openColorSheet(type, night)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(night ? _kColorNightTitle : _kColorDayTitle, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    key: Key('capsuleStyle-$type-color${suffix}Description'),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: swatch,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.5),
              ),
            ),
            if (hasColor)
              IconButton(
                key: Key('capsuleStyle-$type-color${suffix}Clear'),
                tooltip: '清除背景颜色',
                icon: Icon(Icons.close, size: 20, color: theme.colorScheme.onSurfaceVariant),
                onPressed: _busy ? null : () => unawaited(_clearColorSlot(type, night)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchRow(
    String type,
    String field,
    String title,
    String description,
    bool value,
    bool busy,
  ) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      key: Key('capsuleStyle-$type-${field}Row'),
      onTap: busy ? null : () => _toggleField(type, field, !value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: theme.textTheme.bodyLarge),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Switch(
              key: Key('capsuleStyle-$type-${field}Switch'),
              value: value,
              onChanged: busy ? null : (bool next) => _toggleField(type, field, next),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 预览条（上游 PreviewCard / PreviewCapsule 的 Flutter 等价物） ----------------

  Widget _buildPreviewBar(BuildContext context, String type) {
    final _CapsuleStyle style = _effectiveStyle(type);
    final double pillRadius = (_kPreviewH + _kPreviewPad * 2) / 2;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: Container(
        key: const Key('capsuleStylePreview'),
        margin: const EdgeInsets.only(top: 8, bottom: _kPreviewPad),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(pillRadius),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: _kPreviewShadowColor,
              blurRadius: _kPreviewShadowBlur,
              offset: Offset(0, _kPreviewShadowOffsetY),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _previewHalf(context, style, type, night: false),
            _previewHalf(context, style, type, night: true),
          ],
        ),
      ),
    );
  }

  Widget _previewHalf(BuildContext context, _CapsuleStyle style, String type, {required bool night}) {
    return Container(
      key: Key(night ? 'capsuleStylePreviewNight' : 'capsuleStylePreviewDay'),
      padding: const EdgeInsets.all(_kPreviewPad),
      color: night ? _kPreviewPageNight : _kPreviewPageDay,
      child: _previewCapsule(context, style, type, night),
    );
  }

  Widget _previewCapsule(BuildContext context, _CapsuleStyle style, String type, bool night) {
    final double avatarSize = _avatarDiameter(style, _kPreviewH);
    final bool withAvatar = _previewWithAvatar(style, type);
    final bool hasText = _previewHasText(style, type);
    final bool square = _previewSquare(style, type);
    final String name = _previewName(style, type);
    final String pool = _previewPool(style, type);
    final Color ink = _previewInk(style, night);
    final String image = _previewImage(style, night);
    final double pad = _kPreviewH * _kPadRatio;
    final double textLeft = _previewTextLeft(style, type);
    final double minWidth = hasText ? _kPreviewMinWidth : avatarSize + pad * 2;
    double contentWidth = textLeft + pad;
    if (name.isNotEmpty) {
      contentWidth += _measureTextWidth(context, name, 13);
    }
    if (pool.isNotEmpty) {
      contentWidth += 4 + _measureTextWidth(context, pool, 10);
    }
    final double width = square
        ? _kPreviewH
        : (contentWidth > minWidth ? contentWidth : minWidth);
    return Container(
      width: width,
      height: _kPreviewH,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _previewBackground(style, night),
        borderRadius: BorderRadius.circular(_cornerPx(style, _kPreviewH)),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          if (image.isNotEmpty) Positioned.fill(child: _previewImageWidget(image)),
          if (hasText)
            Positioned(
              left: textLeft,
              top: 0,
              bottom: 0,
              right: 0,
              child: ClipRect(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  child: SizedBox(
                    height: _kPreviewH,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        if (name.isNotEmpty)
                          Text(
                            name,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(fontSize: 13, color: ink),
                          ),
                        if (pool.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Opacity(
                              opacity: 0.72,
                              child: Text(
                                pool,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(fontSize: 10, color: ink),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (withAvatar)
            Positioned(
              left: _avatarLeft(style, _kPreviewH),
              top: _avatarCenterOffset(style, _kPreviewH),
              width: avatarSize,
              height: avatarSize,
              child: Container(
                decoration: BoxDecoration(
                  color: _previewAvatarBg(style, night),
                  borderRadius: BorderRadius.circular(_avatarCornerPx(style, avatarSize)),
                ),
                alignment: Alignment.center,
                child: name.isNotEmpty
                    ? Text(
                        name.substring(0, 1),
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontSize: 11, color: ink),
                      )
                    : null,
              ),
            ),
        ],
      ),
    );
  }

  double _measureTextWidth(BuildContext context, String text, double fontSize) {
    final TextPainter painter = TextPainter(
      text: TextSpan(text: text, style: TextStyle(fontSize: fontSize)),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  Widget _previewImageWidget(String source) {
    final Widget fallback = const SizedBox.shrink();
    if (source.startsWith('file://')) {
      final Uri? uri = Uri.tryParse(source);
      final String path = uri == null ? source.substring('file://'.length) : uri.toFilePath();
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) => fallback,
      );
    }
    return Image.network(
      source,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) => fallback,
    );
  }
}

// ---------------- 滑杆行（SliderRow：点行展开/收起，松手提交） ----------------

class _CapsuleSliderRow extends StatefulWidget {
  const _CapsuleSliderRow({
    super.key,
    required this.keyPrefix,
    required this.title,
    this.description = '',
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.formatValue,
    required this.onChanged,
    required this.onChangeEnd,
    this.enabled = true,
  });

  final String keyPrefix;
  final String title;
  final String description;
  final int value;
  final int min;
  final int max;
  final int step;
  final String Function(int) formatValue;
  final ValueChanged<int> onChanged;
  final ValueChanged<int> onChangeEnd;
  final bool enabled;

  @override
  State<_CapsuleSliderRow> createState() => _CapsuleSliderRowState();
}

class _CapsuleSliderRowState extends State<_CapsuleSliderRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String valueText = widget.formatValue(widget.value);
    final int divisions = ((widget.max - widget.min) / widget.step).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InkWell(
          onTap: widget.enabled
              ? () {
                  setState(() {
                    _expanded = !_expanded;
                  });
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(widget.title, style: theme.textTheme.bodyLarge),
                      if (widget.description.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          widget.description,
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  valueText,
                  key: Key('${widget.keyPrefix}HeaderValue'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
                ),
                const SizedBox(width: 8),
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Slider(
                    key: Key('${widget.keyPrefix}Slider'),
                    value: widget.value.clamp(widget.min, widget.max).toDouble(),
                    min: widget.min.toDouble(),
                    max: widget.max.toDouble(),
                    divisions: divisions,
                    label: valueText,
                    onChanged: widget.enabled
                        ? (double value) => widget.onChanged(value.round())
                        : null,
                    onChangeEnd: widget.enabled
                        ? (double value) => widget.onChangeEnd(value.round())
                        : null,
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    valueText,
                    key: Key('${widget.keyPrefix}Value'),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
              ],
            ),
          ),
        const Divider(height: 1),
      ],
    );
  }
}

// ---------------- 取色弹层（ColorPickerSheet：8×12 色板 + HEX + 清除 + 保存） ----------------

class _CapsuleColorSheet extends StatefulWidget {
  const _CapsuleColorSheet({required this.initialHex});

  final String initialHex;

  @override
  State<_CapsuleColorSheet> createState() => _CapsuleColorSheetState();
}

class _CapsuleColorSheetState extends State<_CapsuleColorSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialHex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setHex(String hex) {
    _controller.value = TextEditingValue(
      text: hex,
      selection: TextSelection.collapsed(offset: hex.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool valid = _parseArgb(_controller.text) != null;
    return Column(
      key: const Key('capsuleStyleColorSheet'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(_kColorSheetTitle, style: theme.textTheme.titleMedium),
              ),
              TextButton(
                key: const Key('capsuleStyleColorSheetClear'),
                onPressed: () => _setHex(_kHexTransparent),
                child: const Text(_kColorClear),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('capsuleStyleColorSheetSave'),
                onPressed: valid ? () => Navigator.of(context).pop(_controller.text) : null,
                child: const Text(_kColorSave),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            key: const Key('capsuleStyleColorSheetHex'),
            controller: _controller,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: _kColorHexPlaceholder,
              isDense: true,
              filled: true,
              fillColor: theme.colorScheme.surfaceContainerHighest,
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: valid ? theme.colorScheme.outline : theme.colorScheme.error,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: valid ? theme.colorScheme.primary : theme.colorScheme.error,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            key: const Key('capsuleStyleColorPalette'),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _kGridHueColumns,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
              mainAxisExtent: 26,
            ),
            itemCount: _kPalette.length,
            itemBuilder: (BuildContext context, int index) {
              return GestureDetector(
                key: Key('capsuleStyleSwatch-$index'),
                onTap: () => _setHex(_toHex(_kPalette[index])),
                child: Container(
                  decoration: BoxDecoration(
                    color: Color(_kPalette[index] & 0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Text(
            _kColorSheetHint,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
