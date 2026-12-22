// error_view.dart —— ErrorView 通用错误态（issue #527 P6 前置组件批）。
//
// bus 调用失败态（含 BUS_UNKNOWN_METHOD 等 arktsCode 展示）与 boot 失败态复用；
// M3 风格，颜色走 Theme（无硬编码色）。
// 设备点检句柄：keyErrorView / keyErrorViewCode（error != null 才渲染）/ keyErrorViewRetry。

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';

class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.error,
    this.onRetry,
  });

  /// 错误概述（如 '书架加载失败' / 'boot gate: bus-error · detail'）。
  final String message;

  /// BusException 时把 arktsCode（BUS_UNKNOWN_METHOD 等）单行展示，便于设备点检对读。
  final BusException? error;

  final VoidCallback? onRetry;

  /// 设备点检句柄。
  static const Key keyErrorView = Key('keyErrorView');
  static const Key keyErrorViewCode = Key('keyErrorViewCode');
  static const Key keyErrorViewRetry = Key('keyErrorViewRetry');

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Center(
      key: keyErrorView,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(Icons.error_outline, size: 56, color: scheme.error),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '错误码 ${error!.arktsCode}',
              key: keyErrorViewCode,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
            ),
          ],
          if (onRetry != null) ...<Widget>[
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              key: keyErrorViewRetry,
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ],
      ),
    );
  }
}
