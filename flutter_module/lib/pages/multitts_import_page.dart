// multitts_import_page.dart —— MultiTTS 语音包导入屏（#527 迁移批；消费 multitts.inspect /
// multitts.import，registry 135）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/readaloud/multitts/MultiTtsImportScreen.ets（同目录仅此一文件，无 ViewModel）
//   entry/src/main/ets/help/tts/MultiTtsVoicePackImporter.ets（MultiTtsImportInspection 6 字段 /
//     MultiTtsImportReport 5 字段）
//   entry/src/main/ets/model/tts/MultiTtsModels.ets（MultiTtsEngineReason 两个静态常量）
// 契约：entry/src/main/ets/bridge/methods/ReadAloudMethods.ets
//   multitts.inspect(filePath:string) → {sources,unsupported,fatalCodes,skippedExisting,speakerCount,unmappedVars}
//     （预检不落库；bridge 在 finally release(filePath) 清临时解包目录）
//   multitts.import(filePath:string) → {inserted,skippedExisting,speakerCount,unsupported,unmappedVars}
//     （落库走 HttpTtsRepository.importWithCatalogs 唯一出口；finally release(filePath)）
//   Dart typed client 见 bus_typed.g.dart 的 multittsInspect / multittsImport（生成物只读，禁手改）。
// 路由：MainNavKey.ets:89 ROUTE_MULTITTS_IMPORT='book/readaloud/multitts/import'
//   → main.dart 命名路由 /book/readaloud/multitts/import（无路由参数）。
//
// 功能点映射（ArkTS MultiTtsImportScreen.ets → Flutter）：
//   1. 顶栏：返回 + 标题「语音包导入」（ArkTS Row[返回/标题/占位] → Flutter AppBar）。
//   2. 横幅三条：标题「MultiTTS 语音包 → HTTP TTS 源 + 音色目录」+「导入 ≠ 出声…」+「只接
//      「引擎类型 http 且 url 非空」的引擎…」（同文）。
//   3. ① 选包：ArkTS 用 DocumentViewPicker 选 .zip 或目录（DocumentSelectMode.FOLDER）；Flutter 侧无文件/
//      目录选择器契约（bus 无 picker 方法）→ 改为路径输入框（zip 路径或语音包目录路径，原样作 bridge 的
//      filePath/root）+「预检语音包」按钮，如实标注差异，不伪造 picker。
//   4. ② 预检：multitts.inspect(filePath=...) → 标题行「② 预检：可导入 N 个源 · 音色 N 个 · 已存在同名同
//      url N 个」（sources.length / speakerCount / skippedExisting）；fatalCodes 非空 → 阻断提示「阻断：包内
//      引用的引擎本端无实现 —— <codes>（导入会被拒绝）」；sources 空 →（P6 EmptyState）「没有可转换的
//      http 引擎，无可导入源。」；否则逐条列出 name /「url · 音色 N 个」。
//   5. 未支持引擎卡：标题「未支持引擎（N）」；空 →「包内没有不可转换的引擎。」；否则逐条 engineCode
//      （name 非空拼「（name）」）+ reasonLabel（ENGINE_URL_EMPTY→「http 引擎但 url 为空」、
//      ENGINE_TYPE_NOT_HTTP→「引擎类型不是 http」、其余 reason 原样；type 非 null 拼「 · type=…」；
//      fatalCodes 含该 engineCode 拼「 · 被包内引用，阻断导入」）；unmappedVars 非空 →「模板未映射变量
//      （原样保留，请求侧不生效）：<vars>」。
//   6. ③ 确认导入：仅当 !busy && sources 非空 && fatalCodes 为空可点；multitts.import(filePath=当前已
//      预检 root)，回包 5 字段拼 resultLine 同 ArkTS：「导入完成：新增 N 个源 · 跳过 N 个（同名称+url 已
//      存在）· 音色 N 个 · 未支持引擎 N 个」+（unmappedVars 非空时「 · 模板未映射：<vars>」）；成功后
//      显示「④ 结果」。守卫：busy / root 为空 → 静默返回；sources 空或 fatalCodes 非空 →「当前包不可导入」。
//   7. 操作反馈：成功/失败 SnackBar 文案同 ArkTS（「预检完成：可导入 N 个源」「预检失败：…」「导入完成：
//      新增 N 个 HTTP TTS 源」「导入失败：…」）；错误码透传 BusException.arktsCode（对应 ArkTS
//      MultiTtsPackError.code + message）。
//   8. 空/加载/失败：P6 EmptyState（初始未预检 / 无源）、LoadingView（预检/导入中）、ErrorView
//      （BusException.arktsCode 透传 + retry 重试预检/导入/引导）。ArkTS「处理中…」文案保留；导入/离开页面
//      后的 release 由 bridge 每次调用 finally 完成，Flutter 不另发 release。
//
// 取舍：
//   - ArkTS 选包走 DocumentViewPicker（.zip 过滤 / FOLDER 模式）与 ability 上下文；bridge 只有
//     filePath:string 入参，无 picker 契约 → 改路径输入框，不发明选择器字段；zip 路径或目录路径均可。
//   - 预检/导入 bridge 各自 finally release(filePath)（临时解包目录每次调用即清），故 Flutter 端
//     confirmImport 重新传同一 filePath 重新解包，不保留 ArkTS 屏的 root 状态做延后 release。
//   - MultiTtsPackError 的显式 code 在 Flutter 侧表现为 BusException.arktsCode；SnackBar/ErrorView
//     按失败场景同时展示 arktsCode 与 message，不吞码。
//   - sources/unsupported 行只解析界面要显示的字段（source: engineCode/name/url/speakers.length；
//     unsupported: engineCode/name/type/reason），其余契约字段不落状态、不显示、不回传。
//
// 设备点检句柄：multiTtsImportReadout / multiTtsImportBanner / multiTtsImportPathField /
//   multiTtsImportInspect / multiTtsImportBusy / multiTtsImportPrecheck / multiTtsImportCount /
//   multiTtsImportFatal / multiTtsImportConfirm / multiTtsImportUnsupported / multiTtsImportUnmapped /
//   multiTtsImportResult / multiTtsImportBack。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

String? _asNullableString(Object? value) {
  if (value == null) {
    return null;
  }
  return _asString(value);
}

List<String> _asStringList(Object? value) {
  if (value is List) {
    return value.map(_asString).toList();
  }
  return <String>[];
}

/// multitts.inspect sources 一行（只读界面要显示的字段：engineCode / name / url / speakers.length）。
class _MultiTtsSource {
  const _MultiTtsSource({
    required this.engineCode,
    required this.name,
    required this.url,
    required this.speakerCount,
  });

  factory _MultiTtsSource.fromMap(Map<String, Object?> map) {
    final Object? rawSpeakers = map['speakers'];
    final int speakerCount = rawSpeakers is List ? rawSpeakers.length : 0;
    return _MultiTtsSource(
      engineCode: _asString(map['engineCode']),
      name: _asString(map['name']),
      url: _asString(map['url']),
      speakerCount: speakerCount,
    );
  }

  final String engineCode;
  final String name;
  final String url;
  final int speakerCount;
}

/// 未支持引擎一行（engineCode / name / type / reason），reasonLabel 逐字对应 ArkTS reasonLabel。
class _MultiTtsUnsupported {
  const _MultiTtsUnsupported({
    required this.engineCode,
    required this.name,
    required this.type,
    required this.reason,
  });

  factory _MultiTtsUnsupported.fromMap(Map<String, Object?> map) {
    return _MultiTtsUnsupported(
      engineCode: _asString(map['engineCode']),
      name: _asString(map['name']),
      type: _asNullableString(map['type']),
      reason: _asString(map['reason']),
    );
  }

  final String engineCode;
  final String name;
  final String? type;
  final String reason;

  String get displayName =>
      engineCode + (name.isNotEmpty ? '（$name）' : '');

  String reasonLabel(List<String> fatalCodes) {
    final String reasonText;
    if (reason == 'ENGINE_URL_EMPTY') {
      reasonText = 'http 引擎但 url 为空';
    } else if (reason == 'ENGINE_TYPE_NOT_HTTP') {
      reasonText = '引擎类型不是 http';
    } else {
      reasonText = reason;
    }
    final String typeText = type == null ? '' : ' · type=$type';
    final bool fatal = fatalCodes.contains(engineCode);
    return reasonText + typeText + (fatal ? ' · 被包内引用，阻断导入' : '');
  }
}

/// multitts.import 回执（inserted / skippedExisting / speakerCount / unsupported / unmappedVars）。
class _MultiTtsImportReport {
  const _MultiTtsImportReport({
    required this.inserted,
    required this.skippedExisting,
    required this.speakerCount,
    required this.unsupportedCount,
    required this.unmappedVars,
  });

  factory _MultiTtsImportReport.fromMap(Map<String, Object?> map) {
    final Object? rawUnsupported = map['unsupported'];
    final int unsupportedCount =
        rawUnsupported is List ? rawUnsupported.length : 0;
    return _MultiTtsImportReport(
      inserted: _asInt(map['inserted']),
      skippedExisting: _asInt(map['skippedExisting']),
      speakerCount: _asInt(map['speakerCount']),
      unsupportedCount: unsupportedCount,
      unmappedVars: _asStringList(map['unmappedVars']),
    );
  }

  final int inserted;
  final int skippedExisting;
  final int speakerCount;
  final int unsupportedCount;
  final List<String> unmappedVars;

  /// 同 ArkTS resultLine（resultCard 文案）。
  String get resultLine {
    final String unmappedTail = unmappedVars.isNotEmpty
        ? ' · 模板未映射：${unmappedVars.join('、')}'
        : '';
    return '导入完成：新增 $inserted 个源 · 跳过 $skippedExisting 个（同名称+url 已存在）'
        ' · 音色 $speakerCount 个 · 未支持引擎 $unsupportedCount 个$unmappedTail';
  }
}

class MultiTtsImportPage extends StatefulWidget {
  const MultiTtsImportPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('multiTtsImportReadout');
  static const Key keyBanner = Key('multiTtsImportBanner');
  static const Key keyPathField = Key('multiTtsImportPathField');
  static const Key keyInspect = Key('multiTtsImportInspect');
  static const Key keyBusy = Key('multiTtsImportBusy');
  static const Key keyPrecheck = Key('multiTtsImportPrecheck');
  static const Key keyCount = Key('multiTtsImportCount');
  static const Key keyFatal = Key('multiTtsImportFatal');
  static const Key keyConfirm = Key('multiTtsImportConfirm');
  static const Key keyUnsupported = Key('multiTtsImportUnsupported');
  static const Key keyUnmapped = Key('multiTtsImportUnmapped');
  static const Key keyResult = Key('multiTtsImportResult');
  static const Key keyBack = Key('multiTtsImportBack');

  @override
  State<MultiTtsImportPage> createState() => _MultiTtsImportPageState();
}

class _MultiTtsImportPageState extends State<MultiTtsImportPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  final TextEditingController _pathController = TextEditingController();

  bool _inspecting = false;
  bool _importing = false;
  bool _inspected = false;
  bool _imported = false;

  List<_MultiTtsSource> _sources = <_MultiTtsSource>[];
  List<_MultiTtsUnsupported> _unsupported = <_MultiTtsUnsupported>[];
  List<String> _fatalCodes = <String>[];
  int _skippedExisting = 0;
  int _speakerCount = 0;
  List<String> _unmappedVars = <String>[];

  BusException? _inspectError;
  String _inspectErrorText = '';
  String _inspectPath = '';

  BusException? _importError;
  String _importErrorText = '';

  /// 最近一次预检成功的 root（zip 路径或目录路径）；确认导入原样回传。
  String _root = '';
  String _resultLine = '';
  String _lastAction = '尚未预检';

  bool get _busy => _inspecting || _importing;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  /// boot 门（同 shelf/cloudTts 页）：ensureConnected 幂等；ready 后才放行本页。
  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(
        onPhase: (String phase, String detail) {
          if (!mounted) {
            return;
          }
          setState(() {
            if (_phase != 'ready') {
              _phase = phase;
              _detail = detail;
            }
          });
        },
      );
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _phase = 'bus-error';
        _detail = error.toString();
        _bootError = error;
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = hub.phase;
      _detail = hub.detail;
      _bootError = null;
    });
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  void _resetInspection() {
    _inspected = false;
    _imported = false;
    _sources = <_MultiTtsSource>[];
    _unsupported = <_MultiTtsUnsupported>[];
    _fatalCodes = <String>[];
    _skippedExisting = 0;
    _speakerCount = 0;
    _unmappedVars = <String>[];
    _resultLine = '';
  }

  /// ① 选包（Flutter 为路径输入）→ ② 预检：读当前输入框路径。
  Future<void> _inspect() async {
    if (_busy) {
      return;
    }
    final String path = _pathController.text.trim();
    if (path.isEmpty) {
      _showMessage('请先输入语音包路径（.zip 或语音包目录）');
      return;
    }
    await _runInspect(path);
  }

  /// ② 预检：multitts.inspect(filePath) → 投影 6 字段（不落库；bridge 内部 finally release）。
  Future<void> _runInspect(String path) async {
    if (_busy || path.isEmpty) {
      return;
    }
    setState(() {
      _inspecting = true;
      _inspectPath = path;
      _inspectError = null;
      _inspectErrorText = '';
      _importError = null;
      _importErrorText = '';
      _lastAction = 'multitts.inspect 请求中：$path';
    });
    try {
      final Map<String, Object?> raw = await BusHub.instance.client
          .multittsInspect(filePath: path);
      final List<_MultiTtsSource> sources = BusClient.asMapList(
        raw['sources'],
      ).map(_MultiTtsSource.fromMap).toList();
      final List<_MultiTtsUnsupported> unsupported = BusClient.asMapList(
        raw['unsupported'],
      ).map(_MultiTtsUnsupported.fromMap).toList();
      final List<String> fatalCodes = _asStringList(raw['fatalCodes']);
      final int skippedExisting = _asInt(raw['skippedExisting']);
      final int speakerCount = _asInt(raw['speakerCount']);
      final List<String> unmappedVars = _asStringList(raw['unmappedVars']);
      if (!mounted) {
        return;
      }
      setState(() {
        _inspecting = false;
        _inspected = true;
        _imported = false;
        _root = path;
        _sources = sources;
        _unsupported = unsupported;
        _fatalCodes = fatalCodes;
        _skippedExisting = skippedExisting;
        _speakerCount = speakerCount;
        _unmappedVars = unmappedVars;
        _resultLine = '';
        _inspectError = null;
        _inspectErrorText = '';
        _importError = null;
        _importErrorText = '';
        _lastAction = 'multitts.inspect ok: sources=${sources.length}'
            ' unsupported=${unsupported.length} fatal=${fatalCodes.length}'
            ' skippedExisting=$skippedExisting speakerCount=$speakerCount'
            ' unmapped=${unmappedVars.length}';
      });
      _showMessage('预检完成：可导入 ${sources.length} 个源');
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _inspecting = false;
        _resetInspection();
        _root = '';
        _inspectError = error;
        _inspectErrorText = '预检失败：${error.message}';
        _lastAction = 'multitts.inspect 失败：${error.arktsCode} ${error.message}';
      });
      _showMessage('预检失败：${error.arktsCode} ${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _inspecting = false;
        _resetInspection();
        _root = '';
        _inspectError = null;
        _inspectErrorText = '预检失败：$error';
        _lastAction = 'multitts.inspect 失败：$error';
      });
      _showMessage('预检失败：$error');
    }
  }

  /// ③ 确认导入：multitts.import(filePath) → 落库唯一出口（bridge 内部）；回包拼 ④ 结果。
  Future<void> _confirmImport() async {
    if (_busy) {
      return;
    }
    if (_root.isEmpty) {
      return;
    }
    if (_sources.isEmpty || _fatalCodes.isNotEmpty) {
      _showMessage('当前包不可导入');
      return;
    }
    setState(() {
      _importing = true;
      _importError = null;
      _importErrorText = '';
      _lastAction = 'multitts.import 请求中：$_root';
    });
    try {
      final Map<String, Object?> raw = await BusHub.instance.client
          .multittsImport(filePath: _root);
      final _MultiTtsImportReport report = _MultiTtsImportReport.fromMap(
        raw,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _imported = true;
        _resultLine = report.resultLine;
        _lastAction = 'multitts.import ok: inserted=${report.inserted}'
            ' skippedExisting=${report.skippedExisting}'
            ' speakerCount=${report.speakerCount}'
            ' unsupported=${report.unsupportedCount}'
            ' unmapped=${report.unmappedVars.length}';
      });
      _showMessage('导入完成：新增 ${report.inserted} 个 HTTP TTS 源');
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _importError = error;
        _importErrorText = '导入失败：${error.message}';
        _lastAction = 'multitts.import 失败：${error.arktsCode} ${error.message}';
      });
      _showMessage('导入失败：${error.arktsCode} ${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _importError = null;
        _importErrorText = '导入失败：$error';
        _lastAction = 'multitts.import 失败：$error';
      });
      _showMessage('导入失败：$error');
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _readout() {
    return 'multitts.inspect/import · phase=$_phase'
        ' · 已预检=$_inspected · 已导入=$_imported'
        ' · 可导入源 ${_sources.length} · 未支持引擎 ${_unsupported.length}'
        ' · fatalCodes ${_fatalCodes.length} · 已存在 $_skippedExisting'
        ' · 音色 $_speakerCount · 未映射变量 ${_unmappedVars.length}'
        ' · $_lastAction';
  }

  Widget _buildBody(BuildContext context) {
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (hubFailed) {
      return ErrorView(
        message: 'bus 引导失败：${_detail.isEmpty ? _phase : _detail}',
        error: _bootError,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_phase != 'ready') {
      return LoadingView(
        label: 'boot gate: $_phase${_detail.isEmpty ? '' : ' · $_detail'}',
      );
    }
    return Column(
      children: <Widget>[
        Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: MultiTtsImportPage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(child: _buildContent(context)),
      ],
    );
  }

  Widget _buildContent(BuildContext context) {
    final bool inspectFailed =
        _inspectError != null || _inspectErrorText.isNotEmpty;
    final bool importFailed =
        _importError != null || _importErrorText.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: <Widget>[
        _buildBanner(context),
        const SizedBox(height: 8),
        _buildPickerCard(context),
        if (_inspecting) ...<Widget>[
          const SizedBox(height: 8),
          const SizedBox(
            height: 140,
            child: LoadingView(label: '正在预检语音包…'),
          ),
        ],
        if (inspectFailed) ...<Widget>[
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: ErrorView(
              message: _inspectErrorText,
              error: _inspectError,
              onRetry: () => unawaited(_runInspect(_inspectPath)),
            ),
          ),
        ],
        if (_inspected) ...<Widget>[
          const SizedBox(height: 8),
          _buildPrecheckCard(context),
          const SizedBox(height: 8),
          _buildUnsupportedCard(context),
        ],
        if (_importing) ...<Widget>[
          const SizedBox(height: 8),
          const SizedBox(
            height: 140,
            child: LoadingView(label: '正在导入语音包…'),
          ),
        ],
        if (_imported) ...<Widget>[
          const SizedBox(height: 8),
          _buildResultCard(context),
        ],
        if (importFailed) ...<Widget>[
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: ErrorView(
              message: _importErrorText,
              error: _importError,
              onRetry: () => unawaited(_confirmImport()),
            ),
          ),
        ],
        if (!_inspected && !_inspecting && !inspectFailed && !_imported)
          ...<Widget>[
            const SizedBox(height: 8),
            const SizedBox(
              height: 180,
              child: EmptyState(
                icon: Icons.folder_zip_outlined,
                message: '尚未预检：输入 .zip 语音包或语音包目录路径后预检。',
              ),
            ),
          ],
      ],
    );
  }

  Widget _buildBanner(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      key: MultiTtsImportPage.keyBanner,
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'MultiTTS 语音包 → HTTP TTS 源 + 音色目录',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '导入 ≠ 出声：本页只把源与音色目录写进库，合成与播放链路不在本页判据内。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '只接「引擎类型 http 且 url 非空」的引擎；其余引擎逐条列出，不静默丢。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPickerCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('① 选包（路径输入）', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              'zip 形态选 .zip；目录形态选语音包目录（内含 engines.yaml / config.yaml / '
              'voice_pool.yaml / roles.yaml）。Flutter 侧无文件/目录选择器契约，改为输入路径：'
              'zip 路径或语音包目录路径原样作 bridge 的 filePath。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: MultiTtsImportPage.keyPathField,
              controller: _pathController,
              enabled: !_busy,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => unawaited(_inspect()),
              decoration: const InputDecoration(
                labelText: 'zip 路径或语音包目录',
                hintText: '/path/to/voicepack.zip 或 /path/to/voicepack/',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonal(
                key: MultiTtsImportPage.keyInspect,
                onPressed: _busy ? null : () => unawaited(_inspect()),
                child: const Text('预检语音包'),
              ),
            ),
            if (_busy) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                '处理中…',
                key: MultiTtsImportPage.keyBusy,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSourceRow(
    BuildContext context,
    int index,
    _MultiTtsSource source,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Padding(
      key: Key('multiTtsImportSource-$index'),
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(source.name, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 2),
          Text(
            '${source.url} · 音色 ${source.speakerCount} 个',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrecheckCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      key: MultiTtsImportPage.keyPrecheck,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '② 预检：可导入 ${_sources.length} 个源 · 音色 $_speakerCount 个'
              ' · 已存在同名同 url $_skippedExisting 个',
              key: MultiTtsImportPage.keyCount,
              style: theme.textTheme.titleSmall,
            ),
            if (_fatalCodes.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                '阻断：包内引用的引擎本端无实现 —— '
                '${_fatalCodes.join('、')}（导入会被拒绝）',
                key: MultiTtsImportPage.keyFatal,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ],
            const SizedBox(height: 4),
            if (_sources.isEmpty)
              const SizedBox(
                height: 140,
                child: EmptyState(
                  icon: Icons.inbox_outlined,
                  message: '没有可转换的 http 引擎，无可导入源。',
                ),
              )
            else
              for (int i = 0; i < _sources.length; i++) ...<Widget>[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    color: scheme.outlineVariant,
                  ),
                _buildSourceRow(context, i, _sources[i]),
              ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonal(
                key: MultiTtsImportPage.keyConfirm,
                onPressed: (!_busy && _sources.isNotEmpty && _fatalCodes.isEmpty)
                    ? () => unawaited(_confirmImport())
                    : null,
                child: const Text('③ 确认导入'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnsupportedCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '未支持引擎（${_unsupported.length}）',
              key: MultiTtsImportPage.keyUnsupported,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            if (_unsupported.isEmpty)
              Text(
                '包内没有不可转换的引擎。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              )
            else
              for (int i = 0; i < _unsupported.length; i++) ...<Widget>[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    color: scheme.outlineVariant,
                  ),
                Padding(
                  key: Key('multiTtsImportUnsupportedRow-$i'),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _unsupported[i].displayName,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _unsupported[i].reasonLabel(_fatalCodes),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            if (_unmappedVars.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                '模板未映射变量（原样保留，请求侧不生效）：${_unmappedVars.join('、')}',
                key: MultiTtsImportPage.keyUnmapped,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      key: MultiTtsImportPage.keyResult,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('④ 结果', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              _resultLine,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: MultiTtsImportPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('语音包导入'),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}
