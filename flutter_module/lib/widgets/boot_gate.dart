// boot_gate.dart —— 引导/断连屏（#527 批⑤ P5）。
//
// bus.phase != ready 时整 app 落在本屏（main.dart 门）；重试 = 重新拉
// app.bootstrap.status（BusHub.ensureConnected 的轮询循环重入）。
// P6 组件批的 BusGate 未合入本树：本实现是最小自带版（自带样式与句柄），
// P6 合入后整体替换并在同一提交删除（替换即删除，PR 正文已注明）。

import 'package:flutter/material.dart';

class BootGateScreen extends StatelessWidget {
  const BootGateScreen({
    super.key,
    required this.phase,
    required this.detail,
    this.onRetry,
  });

  final String phase;
  final String detail;
  final VoidCallback? onRetry;

  String get _title {
    if (phase == 'bus-error') {
      return '连接失败';
    }
    if (phase == 'boot-timeout') {
      return '连接超时';
    }
    return '正在引导…';
  }

  bool get _inFlight => phase == 'idle' || phase == 'booting';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _inFlight
                ? const CircularProgressIndicator()
                : Icon(Icons.cloud_off_outlined,
                    size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text(_title,
                key: const Key('busGateTitle'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('phase=$phase${detail.isEmpty ? '' : ' · $detail'}',
                key: const Key('busGateReadout'),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: _inFlight ? null : onRetry,
              child: const Text('重试'),
            ),
          ],
        ),
      ),
    );
  }
}
