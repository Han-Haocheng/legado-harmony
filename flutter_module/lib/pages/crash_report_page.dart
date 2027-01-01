// crash_report_page.dart —— 崩溃报告页（零契约屏提前迁批；命名路由 /about/crashReport）。
//
// 真源（只读）：entry/src/main/ets/ui/about/CrashReportScreen.ets（ArkTS 侧同屏）。
//   - 数据面：无 bus / 文件依赖；errorText 由路由参数直传（ArkTS CrashReportParam.errorText，
//     结构见 MainNavKey.ets:292-295）。本仓无 CrashHandler（ArkTS 侧 grep 0 命中），故本页只能经路由
//     参数进入，与 ArkTS 现状一致（非 faultlog 文件读取，无文件读契约需求）。
//   - 功能点：展示崩溃文本（空串显示「没有崩溃信息」）；等宽字体保留原始换行；可长按选中；
//     复制文本到系统剪贴板（空串禁用）；关闭返回；重启入口保留（鸿蒙无自重启公开 API，与 ArkTS
//     同口径只提示不可用，不假重启）。
//   - 设备点检句柄：btnCrashBack / crashErrorText / btnCrashRestart / btnCrashCopy。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CrashReportPage extends StatelessWidget {
  const CrashReportPage({super.key});

  static const Key keyErrorText = Key('crashErrorText');
  static const Key keyRestart = Key('btnCrashRestart');
  static const Key keyCopy = Key('btnCrashCopy');

  String _errorTextOf(BuildContext context) {
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    return args is String ? args : '';
  }

  Future<void> _copyText(BuildContext context, String errorText) async {
    if (errorText.trim().isEmpty) {
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: errorText));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已复制崩溃信息')));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('复制失败：$error')));
    }
  }

  void _restart(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('重启应用不可用：鸿蒙未提供自重启接口，请手动重新打开应用'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String errorText = _errorTextOf(context);
    final bool hasError = errorText.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('btnCrashBack'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('崩溃日志'),
      ),
      body: Builder(
        builder: (BuildContext bodyContext) => SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Icon(
                    Icons.report_problem_outlined,
                    size: 56,
                    color: scheme.error,
                  ),
                ),
              ),
              Text('应用遇到了问题', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                '把下面的信息复制给开发者，能帮助定位问题。',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Container(
                height: 420,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    hasError ? errorText : '没有崩溃信息',
                    key: keyErrorText,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontFamily: 'monospace'),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  OutlinedButton(
                    key: keyRestart,
                    onPressed: () => _restart(bodyContext),
                    child: const Text('重启应用'),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.tonal(
                    key: keyCopy,
                    onPressed: hasError
                        ? () => unawaited(_copyText(bodyContext, errorText))
                        : null,
                    child: const Text('复制文本'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
