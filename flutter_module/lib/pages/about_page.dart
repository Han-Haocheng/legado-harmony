// about_page.dart —— 关于页（#527 迁移批；消费 app.info 契约，registry 66）。
//
// 真源（只读）：entry/src/main/ets/ui/main/routes/AboutRouteScreen.ets
//   （MainNavKey.ets:108 ROUTE_ABOUT='about'，MainNavGraph.ets:898 标题「关于」；
//   上游 ui/about/AboutScreen.kt；本树 ui/about/ 下仅有 CrashReportScreen.ets）。
// 数据面：app.info（无参 → object(versionName, versionCode)；
//   bridge/methods/AppMethods.ets AppInfoHandler 走 bundleManager.getBundleInfoForSelfSync 实时读）。
//   Flutter 无文件契约，不读文件系统；不发明字段。
// 功能点（新 UI 自由组织，M3）：
//   1. 应用名/项目声明静态头：文案沿用 ArkTS 同屏；
//   2. 版本名 / 版本号：app.info 实时读；加载态 LoadingView、失败态 ErrorView（retry 重拉，
//      BusException 的 arktsCode 由 ErrorView#keyErrorViewCode 原样透传显示）；
//   3. 包名：app.info 仅返回 versionName/versionCode，Flutter 侧无 bundleName 通道 →
//      如实显示「（app.info 未提供）」，不硬编码宿主包名（AppScope/app.json5）；
//   4. 上游项目主页 URL 展示 + 点击复制到剪贴板（Flutter 侧无外链打开契约，不假打开）；
//   5. 崩溃报告入口 → 命名路由 /about/crashReport（arguments=''，同 ArkTS errorText 空串）；
//   6. 开源许可 / 隐私政策 / 免责声明：同 ArkTS 口径说明本端未打包这些资源，点击提示；
//   7. 读数行 aboutReadout：app.info 成功/失败读数，设备点检对读。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 上游项目主页（同 AboutRouteScreen.ets:21 PROJECT_HOME）。
const String kProjectHome = 'https://github.com/HapeLee/legado-with-MD3';

class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  /// 设备点检句柄。
  static const Key keyVersionName = Key('aboutVersionName');
  static const Key keyVersionCode = Key('aboutVersionCode');
  static const Key keyBundleName = Key('aboutBundleName');
  static const Key keyHomepage = Key('aboutHomepage');
  static const Key keyCrashReport = Key('aboutCrashReport');
  static const Key keyLicense = Key('aboutLicense');
  static const Key keyReadout = Key('aboutReadout');

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _error;
  String _errorText = '';
  bool _loaded = false;
  String _versionName = '';
  int _versionCode = 0;
  String _readout = 'app.info 尚未读取';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  /// boot 门（同 shelf/book/reader 页）：ensureConnected 幂等；ready 后才调 app.info。
  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(
        onPhase: (String phase, String detail) {
          if (mounted) {
            setState(() {
              _phase = phase;
              _detail = detail;
            });
          }
        },
      );
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _detail = error.toString();
        _error = error;
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = hub.phase;
      _detail = hub.detail;
    });
    if (hub.phase != 'ready') {
      return;
    }
    await _loadInfo();
  }

  /// 调 app.info → 版本名/版本号；BusException 原样保留供 ErrorView 显示 arktsCode。
  Future<void> _loadInfo() async {
    setState(() {
      _error = null;
      _errorText = '';
      _loaded = false;
    });
    try {
      final Map<String, Object?> info = await BusHub.instance.client.appInfo();
      if (!mounted) {
        return;
      }
      final Object? rawName = info['versionName'];
      final Object? rawCode = info['versionCode'];
      final int code = rawCode is num
          ? rawCode.toInt()
          : int.tryParse('$rawCode') ?? 0;
      final String name = rawName?.toString() ?? '';
      setState(() {
        _versionName = name;
        _versionCode = code;
        _loaded = true;
        _readout =
            'app.info ok: versionName=${name.isEmpty ? '（空）' : name}'
            ' · versionCode=$code'
            ' · bundleName=未提供（app.info 返回面仅 versionName/versionCode）';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _errorText = '应用信息读取失败：${error.message}';
        _readout = 'app.info 失败：$error';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = null;
        _errorText = '应用信息读取失败：$error';
        _readout = 'app.info 失败：$error';
      });
    }
  }

  Future<void> _retry() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _error = null;
      _errorText = '';
      _loaded = false;
    });
    await _boot();
  }

  Future<void> _copyHomepage(BuildContext context) async {
    try {
      await Clipboard.setData(const ClipboardData(text: kProjectHome));
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已复制项目主页链接')));
    } catch (error) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('复制失败：$error')));
    }
  }

  void _openCrashReport(BuildContext context) {
    unawaited(
      Navigator.of(context).pushNamed('/about/crashReport', arguments: ''),
    );
  }

  void _showLicenseNotice(BuildContext context) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('本端未打包许可文档资源')));
  }

  Widget _buildBody(BuildContext context) {
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (hubFailed) {
      return ErrorView(
        message: 'bus 引导失败：${_detail.isEmpty ? _phase : _detail}',
        error: _error,
        onRetry: () => unawaited(_retry()),
      );
    }
    if (_error != null || _errorText.isNotEmpty) {
      return ErrorView(
        message: _errorText,
        error: _error,
        onRetry: () => unawaited(_retry()),
      );
    }
    if (!_loaded || _phase != 'ready') {
      return LoadingView(
        label: _phase == 'ready'
            ? '正在读取应用信息…'
            : 'boot gate: $_phase${_detail.isEmpty ? '' : ' · $_detail'}',
      );
    }
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
          child: Column(
            children: <Widget>[
              Text(
                'legado-with-MD3 · 鸿蒙（ArkTS）移植',
                key: const Key('aboutTitle'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '上游为 Kotlin/Compose 实现；本端逻辑侧 1:1、视图侧用 ArkUI 重设计',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              _InfoRow(
                title: '版本名',
                value: _versionName.isEmpty ? '（读不到）' : _versionName,
                valueKey: AboutPage.keyVersionName,
              ),
              const Divider(height: 1),
              _InfoRow(
                title: '版本号',
                value: _versionCode > 0 ? '$_versionCode' : '（读不到）',
                valueKey: AboutPage.keyVersionCode,
              ),
              const Divider(height: 1),
              const _InfoRow(
                title: '包名',
                value: '（app.info 未提供）',
                valueKey: AboutPage.keyBundleName,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: <Widget>[
              ListTile(
                key: AboutPage.keyHomepage,
                leading: const Icon(Icons.link),
                title: const Text('上游项目主页'),
                subtitle: const Text(kProjectHome),
                trailing: const Icon(Icons.copy, size: 20),
                onTap: () => unawaited(_copyHomepage(context)),
              ),
              const Divider(height: 1),
              ListTile(
                key: AboutPage.keyCrashReport,
                leading: const Icon(Icons.report_problem_outlined),
                title: const Text('崩溃报告'),
                subtitle: const Text('本端无崩溃捕获器，通常为空；上游由 CrashHandler 在崩溃时自动拉起'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openCrashReport(context),
              ),
              const Divider(height: 1),
              ListTile(
                key: AboutPage.keyLicense,
                leading: const Icon(Icons.description_outlined),
                title: const Text('开源许可 / 隐私政策 / 免责声明'),
                subtitle: const Text(
                  '上游读 APK assets 里的 LICENSE.md、privacyPolicy.md、disclaimer.md；本端 HAP 未打包这些资源，故不展示正文',
                ),
                onTap: () => _showLicenseNotice(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            _readout,
            key: AboutPage.keyReadout,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('关于')),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.title,
    required this.value,
    required this.valueKey,
  });

  final String title;
  final String value;
  final Key valueKey;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ListTile(
      title: Text(title),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Text(
          value,
          key: valueKey,
          textAlign: TextAlign.end,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
