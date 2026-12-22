// flutter_module/lib/main.dart —— Flutter 前端入口（issue #511 B0；#518 B1 拆出书架/设置页）。
//
// boot 门：先 app.bootstrap.status（BusHub.ensureConnected），ready 之前不调任何其它能力；
// ready 后进书架页（pages/shelf_page.dart）；命名路由 /settings 进设置页族
// （shelf_page.dart AppBar 的 pushNamed('/settings') 依赖本表，缺表落 onUnknownRoute 不可达——#522 复检缺陷修复）。
// 桥接调用全部经 bus/ 的 typed client（生成自 ArkTS 注册表）。
import 'package:flutter/material.dart';

import 'pages/book_page.dart';
import 'pages/settings_page.dart';
import 'pages/shelf_page.dart';

void main() {
  runApp(const LegadoFlutterApp());
}

class LegadoFlutterApp extends StatelessWidget {
  const LegadoFlutterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'legado',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF4D6BFE)),
      routes: <String, WidgetBuilder>{
        '/': (BuildContext context) => const ShelfPage(),
        '/settings': (BuildContext context) => const SettingsPage(),
        // issue #527 批②：/book 新增（书籍详情，arguments=bookUrl），未动既有 '/' 与 '/settings' 两行。
        '/book': (BuildContext context) => const BookPage(),
      },
    );
  }
}
