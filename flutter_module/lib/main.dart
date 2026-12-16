// flutter_module/lib/main.dart —— Flutter 前端入口（issue #511 B0；#518 B1 拆出书架/设置页）。
//
// boot 门：先 app.bootstrap.status（BusHub.ensureConnected），ready 之前不调任何其它能力；
// ready 后进书架页（pages/shelf_page.dart）。桥接调用全部经 bus/ 的 typed client（生成自 ArkTS 注册表）。
import 'package:flutter/material.dart';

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
      home: const ShelfPage(),
    );
  }
}
