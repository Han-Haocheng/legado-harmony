// flutter_module/lib/main.dart —— Flutter 前端入口（issue #511 B0；#518 B1 拆出书架/设置页；
// #527 批③ P3 主题接入：ThemeData 挂载 + theme.set 即时切换）。
//
// boot 门：先 app.bootstrap.status（BusHub.ensureConnected），ready 之前不调任何其它能力；
// ready 后进书架页（pages/shelf_page.dart）；命名路由 /settings 进设置页族
// （shelf_page.dart AppBar 的 pushNamed('/settings') 依赖本表，缺表落 onUnknownRoute 不可达——#522 复检缺陷修复）。
// 主题：AppThemeController 单例（state 提升，不建 InheritedWidget 第二套），
// light/dark 双 ThemeData 由 app_theme.dart 从 appTheme 序号 + 12 套静态色板映射；
// themeMode（appShell 实体）'1' 亮 / '2' 暗 / 其它跟随系统；controller.load() 后
// notifyListeners 驱动 MaterialApp 重建（theme.set 后即时切换）。
// 桥接调用全部经 bus/ 的 typed client（生成自 ArkTS 注册表，23 点契约冻结）。
import 'package:flutter/material.dart';

import 'pages/book_page.dart';
import 'pages/settings_page.dart';
import 'pages/shelf_page.dart';
import 'theme/theme_provider.dart';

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
  @override
  void initState() {
    super.initState();
    kAppTheme.addListener(_onThemeChanged);
    kAppTheme.load();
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
      },
    );
  }
}
