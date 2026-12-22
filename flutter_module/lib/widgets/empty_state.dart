// empty_state.dart —— EmptyState 通用空态（issue #527 P6 前置组件批）。
//
// 书架空态与 RSS/AI 等迁移中清单页复用；M3 风格，颜色/字体全部走 Theme（无硬编码色）。
// 设备点检句柄：keyEmptyState（整件）/ keyEmptyStateAction（动作按钮，
// actionLabel 与 onAction 任一为空时不渲染按钮）。

import 'package:flutter/material.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// 设备点检句柄。
  static const Key keyEmptyState = Key('keyEmptyState');
  static const Key keyEmptyStateAction = Key('keyEmptyStateAction');

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool hasAction = actionLabel != null && onAction != null;
    return Center(
      key: keyEmptyState,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 56, color: scheme.outline),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (hasAction) ...<Widget>[
            const SizedBox(height: 20),
            FilledButton.tonal(
              key: keyEmptyStateAction,
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
