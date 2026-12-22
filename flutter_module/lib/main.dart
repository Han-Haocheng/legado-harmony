// flutter_module/lib/main.dart —— Flutter 前端入口（issue #511 B0；#518 B1 拆出书架/设置页；
// #527 批③ P3 主题接入：ThemeData 挂载 + theme.set 即时切换；
// #527 批⑤ P5：默认入口翻面后 bus.phase != ready 落引导/断连屏（重试=重拉 bootstrap.status），
// 命名路由 /pending 承载迁移中功能清单（书架页暂不放入口，页面直接可达）。
//
// boot 门：先 app.bootstrap.status（BusHub.ensureConnected），ready 之前不调任何其它能力；
// ready 后进书架页（pages/shelf_page.dart）；命名路由 /settings 进设置页族
// （shelf_page.dart AppBar 的 pushNamed('/settings') 依赖本表，缺表落 onUnknownRoute 不可达——#522 复检缺陷修复）。
// 主题：AppThemeController 单例（state 提升，不建 InheritedWidget 第二套），
// light/dark 双 ThemeData 由 app_theme.dart 从 appTheme 序号 + 12 套静态色板映射；
// themeMode（appShell 实体）'1' 亮 / '2' 暗 / 其它跟随系统；controller.load() 后
// notifyListeners 驱动 MaterialApp 重建（theme.set 后即时切换）。
// 桥接调用全部经 bus/ 的 typed client（生成自 ArkTS 注册表，23 点契约冻结）。
import 'dart:async';

import 'package:flutter/material.dart';

import 'bus/bus_hub.dart';
import 'pages/book_page.dart';
import 'pages/pending_page.dart';
import 'pages/settings_page.dart';
import 'pages/shelf_page.dart';
import 'theme/theme_provider.dart';
import 'widgets/boot_gate.dart';

/// 主题控制器唯一实例（LegadoFlutterApp 与设置页主题面板共享）。
final AppThemeController kAppTheme = AppThemeController();

void main() {
  runApp(const LegadoFlutterApp());
}

class LegadoFlutterApp extends StatefulWidget {
  const LegadoFlutterApp({super.key});

  @override
  State<LegadoFlutterApp> createState() => _LegadoFlutterAppState();
}

class _LegadoFlutterAppState extends State<LegadoFlutterApp> {
  String _phase = 'idle';
  String _detail = '';
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    kAppTheme.addListener(_onThemeChanged);
    kAppTheme.load();
    unawaited(_connect());
  }

  /// boot 门：app.bootstrap.status ready 之前整 app 落 BootGateScreen；
  /// 重试按钮重入本方法（ensureConnected 幂等，可同时被 kAppTheme.load 共享）。
  Future<void> _connect() async {
    if (_connecting) {
      return;
    }
    _connecting = true;
    try {
      await BusHub.instance.ensureConnected(onPhase: (String phase, String detail) {
        if (mounted) {
          setState(() {
            _phase = phase;
            _detail = detail;
          });
        }
      });
    } finally {
      _connecting = false;
      if (mounted) {
        setState(() {
          _phase = BusHub.instance.phase;
          _detail = BusHub.instance.detail;
        });
      }
    }
  }

  @override
  void dispose() {
    kAppTheme.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData light = kAppTheme.lightTheme;
    final ThemeData dark = kAppTheme.darkTheme;
    final ThemeMode mode = kAppTheme.mode;
    if (_phase != 'ready') {
      // 引导/断连态（#527 批⑤ P5）：booting/idle 显示进度；bus-error/boot-timeout 出重试。
      return MaterialApp(
        title: 'legado',
        themeMode: mode,
        theme: light,
        darkTheme: dark,
        home: BootGateScreen(phase: _phase, detail: _detail, onRetry: () => unawaited(_connect())),
      );
    }
    return MaterialApp(
      title: 'legado',
      themeMode: kAppTheme.mode,
      theme: kAppTheme.lightTheme,
      darkTheme: kAppTheme.darkTheme,
      routes: <String, WidgetBuilder>{
        '/': (BuildContext context) => const ShelfPage(),
        '/settings': (BuildContext context) => const SettingsPage(),
        // issue #527 批②：/book 新增（书籍详情，arguments=bookUrl），未动既有 '/' 与 '/settings' 两行。
        '/book': (BuildContext context) => const BookPage(),
        // issue #527 批⑤ P5：/pending 迁移中清单页（书架页暂不放入口，页面直接可达）。
        '/pending': (BuildContext context) => const PendingPage(),
      },
    );
  }
}
