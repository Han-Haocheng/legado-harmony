// import_local_page.dart —— 本地导入屏（#527 迁移批；消费 book.importLocal（批 4b #667），registry 135）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/import/ImportBookScreen.ets（462 行，功能点清单见 :12-30）
//   entry/src/main/ets/service/ImportService.ets:75-129（importLocalBooks / importGivenFiles 唯一流水线）
//   entry/src/main/ets/help/book/BookExtensions.ets:85-128（importFileSuffixes / importSuffixHint 后缀表）
//   entry/src/main/ets/ui/main/MainNavGraph.ets:620-632（onImported：count>0 → requestShelfRefresh + back）
//   entry/src/main/ets/ui/main/MainNavKey.ets:37 ROUTE_IMPORT_LOCAL='import/local'（:281-283 ImportBookParam 无字段）
// 契约：entry/src/main/ets/bridge/methods/BookMethods.ets:206-241
//   book.importLocal(uris?:string[]) → Book[]（9 字段行投影：bookUrl/name/author/coverUrl/
//     latestChapterTitle/durChapterIndex/durChapterPos/group/type，同 shelf.listBooks）
//   uris 省略/空 → AppModule.importer.importLocalBooks()：宿主 DocumentViewPicker（≤20 选、
//     importSuffixFilters 后缀过滤）→ importGivenFiles；取消/未选返回 []（ok 空数组）；
//     全部失败抛错（err 信封，arktsCode 透传）；部分失败只回成功落库本（失败清单无契约字段）。
//   uris 非空 → importGivenFiles(uris)（同一流水线，不起 picker）。
//   Dart typed client：bus_typed.g.dart 的 bookImportLocal / shelfListBooks（生成物只读，禁手改）。
// 路由：MainNavKey.ets:37 'import/local' → main.dart 命名路由 /import/local（无路由参数）。
//   可选 arguments = List<String> 或 Map{uris: List<String>}（既有 picker URI / 路径）→ 透传
//   book.importLocal(uris)（契约既有可选参数；缺省/空 = ArkTS 同路径走宿主 picker）。
//
// 功能点映射（ArkTS ImportBookScreen.ets 功能点 1-15 → Flutter）：
//   1. 选择文件（系统选择器 ≤20、后缀过滤）：底部主按钮调 book.importLocal() 无参 →
//      宿主 picker；桥面没有「只选文件返回 URI」或 fileIo.stat 契约点，拿不到待导入 URI 清单 →
//      ArkTS 的「选择文件 → 待导入列表 → 勾选 → 加入书架」三段在 Flutter 合成一步「选择文件并导入」。
//   2. 待导入列表（文件名 / 大小 / 后缀）：同上不可得（无 picker URI 与文件 stat 契约）→ 不造假列表，
//      结果区只展示 book.importLocal 回包的 Book[] 9 字段行（coverUrl 不加载渲染）。
//   3. 名称搜索过滤：作用对象是待导入列表 → 同上不可得，不迁移。
//   4. 排序（名称 / 大小 / 时间）并写回 localBookImportSort：同上不可得；不单独改 settings
//      （该设置只服务待导入列表，不写无消费方的设置）。
//   5. 多选 / 全选 / 反选 / 清空：作用对象是待导入列表 → 同上不可得。
//   6. 加入书架（真实导入）：book.importLocal → ImportService 唯一流水线（不复制解析/入库）。
//   7. 删除选中（从待导入列表移除）：同上不可得。
//   8. 返回宿主：AppBar 返回（Navigator.maybePop）。
//   9. 导入完成回调：ArkTS onImported(count>0) → requestShelfRefresh + back()。
//      Flutter：成功且 count>0 时调 shelf.listBooks 回读核对书架总数（读数行 shelf= / 结果卡
//      「书架核对」行，等价刷新后的可断言读数）；不自动 pop（保留结果可读），由用户点返回。
//   10-15. ArkTS 真源标注不可用（目录层级浏览 / 扫描文件夹 / 按漫画导入 / 压缩包条目挑选 /
//      文件名 JS 规则 / 单本加入书架确认弹窗）→ 页脚原样说明，不造按钮。
//   支持格式提示：同 ArkTS importSuffixHint() 快照（txt/epub/umd/pdf/mobi/azw3/azw/zip/cbz/
//      mp4/mkv/avi/webm/m4v/mp3/flac/m4a/wav/ogg）；mobi/azw3/azw 选择器可见但 ImportService
//      #345 闸口整批拒绝（「暂不支持 MOBI/AZW3：…」），错误经 arktsCode/message 原样透传。
//   busy / 取消：无参调用先弹宿主 picker 且与导入同一 RPC，可能长时间等待；busy 态用 P6 LoadingView
//      + 禁用按钮（『导入中…』），文案注明「在系统文件选择器中取消返回 0 本」；空结果展示取消卡
//      「未选择文件（已取消）——导入 0 本」，不当作成功/失败。
//   错误：BusException.arktsCode / message 原样透传（SnackBar + 错误卡错误码行 + 读数行）。
//
// 实现取舍：
//   - 不新建 bus client：全部走 BusHub.instance.client 的既有 typed client；不动 bridge / 生成物。
//   - 依赖路径只读 bus / widgets（P6 组件消费方）：LoadingView / ErrorView / EmptyState。
//   - RPC 无 abort 契约：系统选择器取消由宿主返回空数组表达，本页不发明取消 RPC。
//   - 不重复实现 ArkTS 的导入逻辑（解析/事务/后处理都在 ImportService）。
//
// 设备点检句柄：importLocalReadout / importLocalBack / importLocalPick / importLocalStatus /
//   importLocalBusy / importLocalEmpty / importLocalResult / importLocalResultCount /
//   importLocalRow-<i> / importLocalShelfCheck / importLocalError / importLocalErrorText /
//   importLocalErrorCode / importLocalCancel / importLocalFormats / importLocalUnavailable；
//   空/加载/失败复用 P6 自带句柄（keyEmptyState / keyLoadingView / keyErrorView*）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 导入后缀表快照（同 ArkTS help/book/BookExtensions.ets:85-128 importSuffixHint()；
/// 书籍 + 压缩包 + 视频 + 音频；Dart 无法 import ArkTS 常量，抄录并注明唯一真源）。
const List<String> _kImportSuffixes = <String>[
  'txt',
  'epub',
  'umd',
  'pdf',
  'mobi',
  'azw3',
  'azw',
  'zip',
  'cbz',
  'mp4',
  'mkv',
  'avi',
  'webm',
  'm4v',
  'mp3',
  'flac',
  'm4a',
  'wav',
  'ogg',
];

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

// 路由参数：List<String> 或 Map{uris: List<String>} → 非空 URI 列表；缺省/其他形状 = 空（走宿主 picker）。
List<String> _parseRouteUris(Object? args) {
  Object? raw;
  if (args is List) {
    raw = args;
  } else if (args is Map) {
    raw = args['uris'];
  }
  if (raw is List) {
    final List<String> uris = <String>[];
    for (final Object? item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        uris.add(item);
      }
    }
    return uris;
  }
  return const <String>[];
}

class ImportLocalPage extends StatefulWidget {
  const ImportLocalPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('importLocalReadout');
  static const Key keyBack = Key('importLocalBack');
  static const Key keyPick = Key('importLocalPick');
  static const Key keyStatus = Key('importLocalStatus');
  static const Key keyBusy = Key('importLocalBusy');
  static const Key keyEmpty = Key('importLocalEmpty');
  static const Key keyList = Key('importLocalList');
  static const Key keyFormats = Key('importLocalFormats');
  static const Key keyUnavailable = Key('importLocalUnavailable');
  static const Key keyResult = Key('importLocalResult');
  static const Key keyResultCount = Key('importLocalResultCount');
  static const Key keyShelfCheck = Key('importLocalShelfCheck');
  static const Key keyError = Key('importLocalError');
  static const Key keyErrorText = Key('importLocalErrorText');
  static const Key keyErrorCode = Key('importLocalErrorCode');
  static const Key keyCancel = Key('importLocalCancel');

  @override
  State<ImportLocalPage> createState() => _ImportLocalPageState();
}

class _ImportLocalPageState extends State<ImportLocalPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;
  List<String> _routeUris = const <String>[];
  bool _importing = false;
  bool _attempted = false;
  List<Map<String, Object?>> _books = const <Map<String, Object?>>[];
  BusException? _importError;
  String _importErrorText = '';
  int _shelfCount = -1;
  String _shelfCheckText = '';
  String _lastAction = '尚未执行导入';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _routeUris = _parseRouteUris(ModalRoute.of(context)?.settings.arguments);
    _booted = true;
    unawaited(_boot());
  }

  /// boot 门（同其它屏）：ensureConnected 幂等；ready 前不调 book.importLocal。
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

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  String _pickLabel() {
    if (_routeUris.isEmpty) {
      return '选择文件并导入';
    }
    return '导入指定文件（${_routeUris.length}）';
  }

  String _busyLabel() {
    if (_routeUris.isNotEmpty) {
      return '正在导入指定的 ${_routeUris.length} 个文件…';
    }
    return '正在等待系统文件选择器并导入…\n'
        '在选择器中取消（或未选中文件）会返回 0 本，本页将提示「未选择文件（已取消）」。';
  }

  String _statusSummary() {
    if (_importing) {
      return _routeUris.isEmpty ? '等待选择器 / 导入中…' : '导入中…';
    }
    if (_importError != null) {
      return '导入失败';
    }
    if (_attempted) {
      return _books.isEmpty ? '已取消（0 本）' : '导入完成 ${_books.length} 本';
    }
    return _routeUris.isEmpty ? '尚未导入' : '待导入指定 ${_routeUris.length} 项';
  }

  String _readout() {
    final String mode = _routeUris.isEmpty
        ? 'picker'
        : 'uris=${_routeUris.length}';
    final String shelf = _shelfCount < 0 ? '-' : '$_shelfCount';
    return 'importLocal · phase=$_phase · mode=$mode · busy=$_importing'
        ' · result=${_books.length} · shelf=$shelf · $_lastAction';
  }

  /// 导入入口：无参 = 宿主 picker + 导入（同一 RPC）；路由带 uris = importGivenFiles（不起 picker）。
  Future<void> _pickAndImport() async {
    if (_importing) {
      return;
    }
    final List<String>? uris = _routeUris.isEmpty ? null : _routeUris;
    setState(() {
      _importing = true;
      _attempted = false;
      _books = const <Map<String, Object?>>[];
      _importError = null;
      _importErrorText = '';
      _shelfCount = -1;
      _shelfCheckText = '';
      _lastAction = uris == null
          ? 'book.importLocal 无参调用中（宿主 picker + 导入）'
          : 'book.importLocal uris=${uris.length} 调用中';
    });
    try {
      final List<Map<String, Object?>> books = await BusHub.instance.client
          .bookImportLocal(uris: uris);
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _attempted = true;
        _books = books;
        _lastAction = books.isEmpty
            ? 'book.importLocal ok：0 本（已取消/未选择）'
            : 'book.importLocal ok：${books.length} 本';
      });
      if (books.isEmpty) {
        _showMessage('未选择文件（已取消）——导入 0 本');
        return;
      }
      _showMessage('导入完成：${books.length} 本');
      await _refreshShelfCheck();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _attempted = true;
        _importError = error;
        _importErrorText = '导入失败：${error.message}';
        _lastAction =
            'book.importLocal 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('导入失败（${error.arktsCode}）：${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importing = false;
        _attempted = true;
        _importErrorText = '导入失败：$error';
        _lastAction = 'book.importLocal 失败 $error';
      });
      _showMessage('导入失败：$error');
    }
  }

  /// 导入完成回调等价物（同 ArkTS onImported → requestShelfRefresh）：回读 shelf.listBooks
  /// 作为刷新后的可断言读数（总数进读数行 / 结果卡）；失败只记读数，不影响已完成的导入结果。
  Future<void> _refreshShelfCheck() async {
    try {
      final List<Map<String, Object?>> shelf = await BusHub.instance.client
          .shelfListBooks();
      if (!mounted) {
        return;
      }
      setState(() {
        _shelfCount = shelf.length;
        _shelfCheckText = '书架核对（shelf.listBooks）：共 ${shelf.length} 本';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _shelfCheckText = '书架核对失败（${error.arktsCode}）：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _shelfCheckText = '书架核对失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: ImportLocalPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('导入书籍'),
      ),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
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
    return _buildContent(context);
  }

  Widget _buildContent(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Material(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: ImportLocalPage.keyReadout,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(child: _buildMain(context)),
        _buildBottomBar(context),
      ],
    );
  }

  Widget _buildMain(BuildContext context) {
    if (_importing) {
      return KeyedSubtree(
        key: ImportLocalPage.keyBusy,
        child: LoadingView(label: _busyLabel()),
      );
    }
    if (!_attempted && _importError == null) {
      return KeyedSubtree(
        key: ImportLocalPage.keyEmpty,
        child: EmptyState(
          icon: Icons.file_upload_outlined,
          message:
              '还没有选择文件\n点下方「${_pickLabel()}」从系统文件管理器挑选；支持 '
              '${_kImportSuffixes.join(' / ')}。',
        ),
      );
    }
    return ListView(
      key: ImportLocalPage.keyList,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: <Widget>[
        if (_importError != null) ...<Widget>[
          _buildErrorCard(context),
          const SizedBox(height: 12),
        ],
        if (_attempted && _importError == null && _books.isEmpty) ...<Widget>[
          _buildCancelCard(context),
          const SizedBox(height: 12),
        ],
        if (_books.isNotEmpty) ...<Widget>[
          _buildResultCard(context),
          const SizedBox(height: 12),
        ],
        _buildFormatsCard(context),
        const SizedBox(height: 12),
        _buildUnavailableCard(context),
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant, width: 1)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              _statusSummary(),
              key: ImportLocalPage.keyStatus,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: ImportLocalPage.keyPick,
            onPressed: _importing ? null : () => unawaited(_pickAndImport()),
            icon: _importing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open),
            label: Text(_importing ? '导入中…' : _pickLabel()),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final BusException? error = _importError;
    return Card(
      key: ImportLocalPage.keyError,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _importErrorText,
              key: ImportLocalPage.keyErrorText,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
            ),
            if (error != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                '错误码 ${error.arktsCode}',
                key: ImportLocalPage.keyErrorCode,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCancelCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      key: ImportLocalPage.keyCancel,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          '未选择文件（已取消）——导入 0 本。系统文件选择器取消或未选中任何文件时返回空结果；'
          '如需导入请重新点「${_pickLabel()}」。',
          style: theme.textTheme.bodyMedium,
        ),
      ),
    );
  }

  Widget _buildResultCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      key: ImportLocalPage.keyResult,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '导入完成：${_books.length} 本',
              key: ImportLocalPage.keyResultCount,
              style: theme.textTheme.titleSmall,
            ),
            if (_shelfCheckText.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                _shelfCheckText,
                key: ImportLocalPage.keyShelfCheck,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            for (int i = 0; i < _books.length; i++) ...<Widget>[
              if (i > 0)
                Divider(
                  height: 16,
                  thickness: 0.5,
                  color: scheme.outlineVariant,
                ),
              _buildBookRow(context, i, _books[i]),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBookRow(
    BuildContext context,
    int index,
    Map<String, Object?> book,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String name = _asString(book['name']);
    final String author = _asString(book['author']);
    final String bookUrl = _asString(book['bookUrl']);
    final String latest = _asString(book['latestChapterTitle']);
    final int durIndex = _asInt(book['durChapterIndex']);
    final int durPos = _asInt(book['durChapterPos']);
    final int group = _asInt(book['group']);
    final int type = _asInt(book['type']);
    return Column(
      key: Key('importLocalRow-$index'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          name.isEmpty ? bookUrl : name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 2),
        Text(
          '作者：${author.isEmpty ? '未知' : author} · group=$group · type=$type',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '进度：第 $durIndex 章 · 位置 $durPos'
          '${latest.isEmpty ? '' : ' · 最新：$latest'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          bookUrl,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
        ),
      ],
    );
  }

  Widget _buildFormatsCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('支持格式', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              _kImportSuffixes.join(' / '),
              key: ImportLocalPage.keyFormats,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'mobi / azw3 / azw 选择器可见但端上未移植解析（ImportService #345 闸口）：选中会整批拒绝，'
              '错误消息经 arktsCode / message 原样透传。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailableCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('未迁移项', style: theme.textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(
              '目录层级浏览 / 扫描文件夹 / 按漫画导入 / 压缩包条目挑选 / 文件名 JS 规则 / '
              '单本加入书架确认弹窗：端上未移植对应能力，暂不可用。\n'
              '待导入列表的文件名/大小/后缀、搜索、排序、多选/全选/反选/清空、删除选中：'
              '桥面只提供 book.importLocal（无参 = 宿主 picker + 导入同一 RPC，传 uris = importGivenFiles），'
              '没有独立的选文件/文件 stat 契约点，暂不可用（不造假列表）。',
              key: ImportLocalPage.keyUnavailable,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
