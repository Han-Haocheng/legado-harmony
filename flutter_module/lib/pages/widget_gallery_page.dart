// widget_gallery_page.dart —— 组件画廊（零契约屏提前迁批；命名路由 /debug/widget_gallery）。
//
// 对应 ArkTS 侧 entry/src/main/ets/ui/widget/WidgetGalleryScreen.ets 的自检页定位
// （MainNavKey.ets:244-248 注明鸿蒙独有开发调试页、正式版应移除）：每个组件实例化一次 +
// 点检句柄，兼作「按文档传参能编译」的样例与后续接线抄写面。
//
// Flutter 侧覆盖面（零 bus 依赖：不 import bus_hub / bus_client，不触发任何桥接调用）：
//   - P6 前置组件库：EmptyState / LoadingView / ErrorView / BusGate（widgets/** + BusState）；
//     BusGate 以 BusState(phase: 'ready') 的 ready 形态实例化（其 loading/error 分支各由页面 boot 门覆盖）；
//   - P3 主题色板：12 套静态预设（theme/color_presets.dart）逐套映射明/暗 M3 ColorScheme
//     （colorSchemeOfRoles 与 MaterialApp 主题同源，顺带自检 12 套 × 47 角色映射不抛错）。
//
// 设备点检句柄：btnGalleryBack / galleryEmptyState / galleryLoadingView / galleryErrorView /
// galleryBusGate / galleryPalette_<预设名>（12 套）+ 读数行 galleryReadout。

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../theme/app_theme.dart';
import '../theme/color_presets.dart';
import '../widgets/bus_gate.dart';
import '../widgets/bus_state.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

class WidgetGalleryPage extends StatelessWidget {
  const WidgetGalleryPage({super.key});

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('btnGalleryBack'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('组件画廊'),
      ),
      body: Builder(
        builder: (BuildContext bodyContext) => ListView(
          padding: const EdgeInsets.all(12),
          children: <Widget>[
            Text(
              '组件画廊 · P6 四件 + P3 色板 ${kPresetNames.length} 套 · 零 bus 调用',
              key: const Key('galleryReadout'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text('P6 前置组件（每件实例化一次）',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            _GallerySection(
              title: 'EmptyState',
              child: EmptyState(
                key: const Key('galleryEmptyState'),
                icon: Icons.inbox_outlined,
                message: '空态示例：这里还没有内容',
                actionLabel: '空态动作',
                onAction: () => _toast(bodyContext, 'EmptyState 动作回调'),
              ),
            ),
            const _GallerySection(
              title: 'LoadingView',
              child: LoadingView(
                key: Key('galleryLoadingView'),
                label: '加载中示例…',
              ),
            ),
            _GallerySection(
              title: 'ErrorView',
              child: ErrorView(
                key: const Key('galleryErrorView'),
                message: '错误态示例：bus 调用失败',
                error: BusException('GALLERY_DEMO', '组件画廊示例错误'),
                onRetry: () => _toast(bodyContext, 'ErrorView 重试回调'),
              ),
            ),
            _GallerySection(
              title: 'BusGate（ready 形态）',
              child: BusGate(
                key: const Key('galleryBusGate'),
                state: const BusState(phase: 'ready'),
                builder: (BuildContext gateContext) => Center(
                  child: Text(
                    'BusGate ready 内容槽示例',
                    style: Theme.of(gateContext).textTheme.bodyMedium,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text('P3 主题色板预览（12 套静态预设）',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final String name in kPresetNames) _PalettePreview(name: name),
          ],
        ),
      ),
    );
  }
}

class _GallerySection extends StatelessWidget {
  const _GallerySection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(title, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SizedBox(height: 180, child: child),
          ],
        ),
      ),
    );
  }
}

class _PalettePreview extends StatelessWidget {
  const _PalettePreview({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final ({List<Color> light, List<Color> dark})? colors =
        presetColorsByName(name);
    if (colors == null) {
      return Card(
        key: Key('galleryPalette_$name'),
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(title: Text('$name（缺色板数据）')),
      );
    }
    final ColorScheme light =
        colorSchemeOfRoles(colors.light, Brightness.light);
    final ColorScheme dark = colorSchemeOfRoles(colors.dark, Brightness.dark);
    return Card(
      key: Key('galleryPalette_$name'),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(name, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 2),
            Text(
              '亮 primary=${_hex(light.primary)} · 暗 primary=${_hex(dark.primary)}',
              key: Key('galleryPaletteReadout_$name'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            _SchemeSwatchRow(label: '亮', scheme: light),
            const SizedBox(height: 4),
            _SchemeSwatchRow(label: '暗', scheme: dark),
          ],
        ),
      ),
    );
  }
}

class _SchemeSwatchRow extends StatelessWidget {
  const _SchemeSwatchRow({required this.label, required this.scheme});

  final String label;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 20,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: <Widget>[
              _Swatch(role: 'primary', color: scheme.primary, onColor: scheme.onPrimary),
              _Swatch(role: 'secondary', color: scheme.secondary, onColor: scheme.onSecondary),
              _Swatch(role: 'tertiary', color: scheme.tertiary, onColor: scheme.onTertiary),
              _Swatch(role: 'error', color: scheme.error, onColor: scheme.onError),
              _Swatch(role: 'surface', color: scheme.surface, onColor: scheme.onSurface),
              _Swatch(role: 'container', color: scheme.surfaceContainer, onColor: scheme.onSurface),
            ],
          ),
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.role, required this.color, required this.onColor});

  final String role;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '$role ${_hex(color)}',
      child: Container(
        width: 60,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Text(
          role,
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: TextStyle(fontSize: 9, color: onColor),
        ),
      ),
    );
  }
}

String _hex(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
