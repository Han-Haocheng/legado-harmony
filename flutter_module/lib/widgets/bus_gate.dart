// bus_gate.dart —— BusGate 统一 boot/错误门（issue #527 P6 前置组件批）。
//
// 包一层：state.phase != ready 时自动渲染 LoadingView / ErrorView / 引导空态，
// ready 才放行 builder 内容（P5 引导页与后续清单页直接复用）。
// 页面接线模式：持有 BusState 并在 BusHub.ensureConnected / bus 调用回调里 setState 更新，
// 再交 BusGate(state: state, onRetry: _boot, builder: ...) 渲染；组件不反向 import pages/。
// 设备点检句柄：keyBusGate（整件）/ keyBusGateReady（ready 内容槽，state.isReady 才渲染）。

import 'package:flutter/material.dart';

import 'bus_state.dart';
import 'empty_state.dart';
import 'error_view.dart';
import 'loading_view.dart';

class BusGate extends StatelessWidget {
  const BusGate({
    super.key,
    required this.state,
    required this.builder,
    this.loadingLabel,
    this.guideMessage,
    this.guideIcon = Icons.hourglass_top,
    this.onRetry,
  });

  final BusState state;
  final WidgetBuilder builder;

  /// phase 在 idle/booting 时的加载态说明；缺省 'bus booting…'。
  final String? loadingLabel;

  /// 非错误且非 boot 的等待态引导文案（如 '等待书源初始化'）；null 时走 LoadingView。
  final String? guideMessage;

  final IconData guideIcon;

  /// 透传给 ErrorView 的重试回调（页面重跑 boot / 重新拉数）。
  final VoidCallback? onRetry;

  /// 设备点检句柄。
  static const Key keyBusGate = Key('keyBusGate');
  static const Key keyBusGateReady = Key('keyBusGateReady');

  @override
  Widget build(BuildContext context) {
    final BusState s = state;
    Widget child;
    if (s.hasError) {
      child = ErrorView(
        message: s.detail.isEmpty ? 'bus 调用失败' : s.detail,
        error: s.error,
        onRetry: onRetry,
      );
    } else if (s.isReady) {
      child = Builder(key: keyBusGateReady, builder: builder);
    } else if (guideMessage != null) {
      child = EmptyState(icon: guideIcon, message: guideMessage!);
    } else {
      child = LoadingView(label: loadingLabel ?? 'bus booting…');
    }
    return KeyedSubtree(key: keyBusGate, child: child);
  }
}
