// bus_state.dart —— BusGate 的载荷状态模型（issue #527 P6 前置组件批）。
//
// 页面自持 BusState 并在 BusHub.ensureConnected / bus 调用回调里更新，再交 BusGate 渲染；
// 组件库只消费 BusState，不反向 import pages/（写域约定，pages 接入由 P5 后各页自取）。
// phase 语义沿用 bus/bus_hub.dart#BusHub.phase：ready 出内容；
// booting/idle 出加载或引导；bus-error / boot-timeout 及携带 error 出错误态。

import '../bus/bus_exception.dart';

/// bus 生命周期统一状态载荷：BusGate 按它分流 LoadingView / ErrorView / 引导 / ready 内容。
class BusState {
  const BusState({
    this.phase = 'idle',
    this.detail = '',
    this.error,
  });

  /// boot 门未过（BusHub.ensureConnected 未到 ready）。
  const BusState.booting({String detail = ''})
      : this(phase: 'booting', detail: detail);

  /// bus 调用失败（BusException，含 BUS_UNKNOWN_METHOD 等错误码）。
  const BusState.failed(BusException error, {String detail = ''})
      : this(phase: 'bus-error', detail: detail, error: error);

  /// BusHub.phase 原样值（'idle' / 'booting' / 'ready' / 'bus-error' / 'boot-timeout'）。
  final String phase;

  /// 阶段说明或错误细节（registry drift、事件流错误等）。
  final String detail;

  /// 非 null 时按错误态渲染；ErrorView 会展示 error.arktsCode + error.message。
  final BusException? error;

  bool get isReady => phase == 'ready' && error == null;

  bool get hasError => error != null || phase == 'bus-error' || phase == 'boot-timeout';
}
