// theme_provider.dart —— 主题状态唯一持有者（#527 批③ P3）。
//
// 选型：state 提升（LegadoFlutterApp 持有单例 controller，ListenableBuilder 驱动
// MaterialApp），不建 InheritedWidget 第二套。读走 settings.theme.get +
// settings.read(appShell)，写走 settings.theme.set / settings.update(appShell)，
// 全部消费 B0 注册表现有 23 点；写后以返回 values 对账（与 P1 设置面板同一回读口径）。

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import 'app_theme.dart';

class AppThemeController extends ChangeNotifier {
  String _appTheme = '0';
  String _themeModeRaw = '0';
  String _readout = '尚未读取（等待 bus ready）';
  bool _busy = false;

  String get appTheme => _appTheme;

  /// 当前 appTheme 序号对应的色板名（非法序号原样返回）。
  String get appThemeIndexName => appThemeNameOf(_appTheme) ?? _appTheme;
  String get themeModeRaw => _themeModeRaw;
  String get readout => _readout;
  bool get busy => _busy;

  /// MaterialApp.themeMode：'1' 亮 / '2' 暗 / 其它跟随系统。
  ThemeMode get mode => themeModeOf(_themeModeRaw);

  ThemeData get lightTheme => _themeDataOf(Brightness.light);
  ThemeData get darkTheme => _themeDataOf(Brightness.dark);

  ThemeData _themeDataOf(Brightness brightness) {
    final MappedTheme? mapped = mappedThemeOfIndex(_appTheme);
    if (mapped == null) {
      return fallbackThemeData(brightness);
    }
    return ThemeData(
      useMaterial3: true,
      colorScheme: brightness == Brightness.light ? mapped.light : mapped.dark,
    );
  }

  Map<String, Object?> _valuesOf(Map<String, Object?> ack) {
    final Object? values = ack['values'];
    return values is Map ? Map<String, Object?>.from(values) : <String, Object?>{};
  }

  bool _same(String written, Object? readback) =>
      (readback?.toString() ?? '') == written;

  /// boot 后全量读一次（ensureConnected 幂等，可与各页共享同一 boot 门）。
  Future<void> load() async {
    _busy = true;
    notifyListeners();
    try {
      final BusHub hub = BusHub.instance;
      await hub.ensureConnected();
      final Map<String, Object?> themeValues =
          _valuesOf(await hub.client.settingsThemeGet());
      final Map<String, Object?> shellValues =
          _valuesOf(await hub.client.settingsRead(entity: 'appShell'));
      _appTheme = (themeValues['app_theme'] as String?) ?? '0';
      _themeModeRaw = (shellValues['themeMode'] as String?) ?? '0';
      final String name = appThemeNameOf(_appTheme) ?? '未知序号';
      _readout = 'theme.get ok: app_theme=$_appTheme($name)'
          ' · appShell.themeMode=$_themeModeRaw';
    } on BusException catch (error) {
      _readout = '主题读取失败：$error';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// settings.theme.set 写 app_theme，写后回读同键并即时切换（notifyListeners）。
  Future<void> setAppTheme(String index) async {
    _busy = true;
    notifyListeners();
    try {
      final Map<String, Object?> fresh = _valuesOf(
          await BusHub.instance.client
              .settingsThemeSet(patch: <String, Object?>{'app_theme': index}));
      final Object? after = fresh['app_theme'];
      _appTheme = (after as String?) ?? index;
      final MappedTheme? mapped = mappedThemeOfIndex(_appTheme);
      _readout = 'settings.theme.set ok: app_theme=$index'
          ' | 回读=${after?.toString() ?? 'null'}'
          '${mapped == null ? ' | 无静态色板，回退默认' : ' | light.primary=${mapped.light.primary}'}'
          '${_same(index, after) ? '' : '（回读不一致！）'}';
    } on BusException catch (error) {
      _readout = 'settings.theme.set 失败：$error';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// settings.update(appShell) 写 themeMode，写后回读同键并即时切换。
  Future<void> setThemeMode(String raw) async {
    _busy = true;
    notifyListeners();
    try {
      final Map<String, Object?> fresh = _valuesOf(await BusHub.instance.client
          .settingsUpdate(entity: 'appShell', patch: <String, Object?>{'themeMode': raw}));
      final Object? after = fresh['themeMode'];
      _themeModeRaw = (after as String?) ?? raw;
      _readout = 'settings.update(appShell) ok: themeMode=$raw'
          ' | 回读=${after?.toString() ?? 'null'}'
          ' | mode=${themeModeOf(_themeModeRaw).name}'
          '${_same(raw, after) ? '' : '（回读不一致！）'}';
    } on BusException catch (error) {
      _readout = 'settings.update(appShell) 失败：$error';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
