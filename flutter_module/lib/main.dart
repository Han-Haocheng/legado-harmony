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
import 'widgets/bus_gate.dart';
import 'widgets/bus_state.dart';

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
  BusState _state = const BusState();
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
            _state = BusState(phase: phase, detail: detail);
          });
        }
      });
    } finally {
      _connecting = false;
      if (mounted) {
        final BusHub hub = BusHub.instance;
        setState(() {
          _state = BusState(phase: hub.phase, detail: hub.detail);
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
    if (_state.phase != 'ready') {
      // 引导/断连态（#527 P5→P6 替换批）：整体切换到 P6 BusGate（boot_gate.dart 同提交删除，
      // 替换即删除）。phase 分流由 BusGate/BusState 承载：booting/idle→LoadingView（loadingLabel），
      // bus-error / boot-timeout→ErrorView（onRetry = ensureConnected 重拉 bootstrap.status）。
      // P5 点检句柄 busGateTitle / busGateReadout 保留；BusGate 的 loadingLabel / guideIcon
      // 参数值一并写进读数行（device 对读口径）。
      const String loadingLabel = '正在引导…';
      const String gateIconName = 'hourglass_top';
      final String gateTitle = _state.hasError
          ? (_state.phase == 'boot-timeout' ? '连接超时' : '连接失败')
          : '正在引导…';
      return MaterialApp(
        title: 'legado',
        themeMode: mode,
        theme: light,
        darkTheme: dark,
        home: Scaffold(
          body: SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(gateTitle,
                        key: const Key('busGateTitle'),
                        style: Theme.of(context).textTheme.titleSmall),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                        'phase=${_state.phase}'
                        ' · ${_state.detail.isEmpty ? "-" : _state.detail}'
                        ' · loadingLabel=$loadingLabel'
                        ' · guideIcon=$gateIconName'
                        ' · retry=ensureConnected',
                        key: const Key('busGateReadout'),
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
                ),
                Expanded(
                  child: BusGate(
                    state: _state,
                    loadingLabel: loadingLabel,
                    guideIcon: Icons.hourglass_top,
                    onRetry: () => unawaited(_connect()),
                    // ready 分支不会在本页出现（phase != 'ready' 才进此门），builder 仅占位。
                    builder: (BuildContext context) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        ),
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
