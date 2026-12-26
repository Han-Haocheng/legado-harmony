// loading_view.dart —— LoadingView 统一加载态（issue #527 P6 前置组件批）。
//
// bus 请求期间各页统一加载态；M3 风格，颜色走 Theme（无硬编码色）。
// 设备点检句柄：keyLoadingView。

import 'package:flutter/material.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label});

  /// 加载说明（如 '加载书架…' / 'boot gate: booting'）；null 或空串时只有指示器。
  final String? label;

  /// 设备点检句柄。
  static const Key keyLoadingView = Key('keyLoadingView');

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? text = (label == null || label!.isEmpty) ? null : label;
    return Center(
      key: keyLoadingView,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          const CircularProgressIndicator(),
          if (text != null) ...<Widget>[
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
