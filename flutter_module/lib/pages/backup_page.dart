// backup_page.dart —— 备份与恢复屏（#527 迁移；消费 backup.export / backup.import / backup.restore /
// bookmark.list，registry 142）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/main/routes/BackupRouteScreen.ets（本屏唯一 ArkTS 源文件）
//   + service/BackupService.ets（exportZipBackup 全量 ZIP；pickBackupFile 统一 .json/.zip picker；
//     readAndroidZip / importFromFile 解析）
//   + help/storage/Backup.ets（BackupExporter.collect 全量读取；writtenFiles/skippedEmptyFiles/
//     unsupportedFiles 来源）
//   + ui/main/MainNavKey.ets:35 ROUTE_SETTINGS_BACKUP='settings/backup'
// 契约：entry/src/main/ets/bridge/methods/BackupMethods.ets（批 4b，issue #571）
//   bookmark.list(limit?, cursor?) → {items:[Bookmark{}], total, nextCursor}
//     （BusPage.ets 统一分页信封：limit 默认 50/上限 200、cursor 原样回传；本页只读 total 展示书签数）
//   backup.export() → {cancelled, uri, fileName, bytes, writtenFiles, skippedEmptyFiles, unsupportedFiles}
//     （全量备份，无三开关；保存框取消 cancelled=true 且空路径/零计数；写盘失败走 err 信封）
//   backup.import() → {cancelled, format, files, skipped, unsupportedFiles, counts, version, exportedAt,
//     restorePayload}
//     （统一 picker：.json=本应用旧版单文件备份 / .zip=Android Legado 备份；format 取消时为空串；
//      counts 九项整数键：books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/
//      txtTocRules/readConfig(0/1)；json 的 files/skipped/unsupportedFiles 为 []；#804 增补
//      restorePayload：RestorePayload 形状（books/bookmarks/markings/groups/bookSources/rssSources/
//      replaceRules/txtTocRules/readConfig + presentFiles:string[]），取消时 null，可直接作 backup.restore 的 payload）
//   backup.restore(payload) → {files, skipped, unsupported, books, bookmarks, markings, groups,
//     bookSources, rssSources, replaceRules, txtTocRules, readConfigApplied, bookSourceResult}
//     （BackupMethods.ets:393 入参归一 / :465 runBackupRestore / :475 handler / :492 注册；本页把
//      backup.import 回传的 restorePayload 原样传给 backup.restore，选完即解析+落库）。
// 路由：MainNavKey.ets:35 ROUTE_SETTINGS_BACKUP='settings/backup' → main.dart '/settings/backup'
//   （无路由参数）。
//
// 功能点映射（ArkTS BackupRouteScreen.ets → Flutter）：
//   1. 顶栏返回 + 标题「备份与恢复」→ AppBar 返回键（backupBack）+ 同名标题。
//   2. 导出备份（全量）：ArkTS doExport 读 bookmarks/replaceRules/readConfig 交给
//      BackupService.exportToFile（实际写 ZIP）→ 桥 backup.export 冻结全量；本页「导出」→
//      backup.export()，显示 fileName/uri/bytes/writtenFiles/skippedEmptyFiles/unsupportedFiles
//      （字段与契约一致，不发明）；完成提示「备份已导出」。
//   3. 取消态：ArkTS saved===null →「已取消」；桥取消返回 cancelled=true → 本页 toast「已取消」+
//      结果卡显示「已取消」。
//   4. 从本应用备份恢复（JSON）与从 Android 备份恢复（ZIP）：ArkTS doImport/doImportAndroid 两个入口；
//      桥 backup.import 已把两者合并成统一 picker（.json/.zip 按扩展名分派）→ 本页只有「从备份文件恢复」
//      一个入口，提示同时写明 .json / .zip 两种格式（等价覆盖两个 ArkTS 入口，不重复两套调用）。
//   5. 导入前确认：本页用 AlertDialog 说明「将打开系统选择器，解析后立即写入恢复」，
//      确认后才调 backup.import（picker 取消 → cancelled=true →「已取消」）。
//   6. 统计展示：counts 九项计数全量逐键展示（键名取契约字面量，标签仅作中文注释）；json 显示
//      format/version/exportedAt；zip 显示 files/skipped/unsupportedFiles（fileName+reason）。
//      全零计数按 ArkTS 语义提示「备份里没有可用数据」。
//   7. 书签数展示：bookmark.list(limit=1) 取 total 展示「当前书签 N 条」，导出/导入后自动刷新，
//      也可点刷新或下拉刷新（写后刷新相关显示）。
//   8. 说明文案：每个动作的行内说明等价 ArkTS backupRow title/hint；导出提示按桥实际口径写
//      「全量 ZIP」而非旧 ArkTS 文案里的 JSON。
//   9. 错误提示：ArkTS 导出失败「导出失败」/ 恢复失败「恢复失败：<message>」；本页错误走 P6 ErrorView
//      （message + arktsCode + retry）并同步 SnackBar；boot 失败/书签数读取失败同样 ErrorView + retry。
//  10. 进程态：ArkTS loading 遮罩「处理中…」→ 本页 busy 遮罩（colored overlay + CircularProgressIndicator
//      +「处理中…」），期间禁点导出/导入/刷新（桥无进度事件，仅忙态，不造百分比）。
//  11. 落库恢复（#803 接线）：ArkTS doImport/doImportAndroid 选完即解析+落库（BackupRouteScreen.ets:71-113
//      /:122-155）→ 本页 backup.import 解析后取回 restorePayload（#804），原样调用 backup.restore；
//      空数据不恢复、restorePayload 缺失 fail-closed、恢复失败走「恢复失败：…」；成功后刷新书签数、
//      保留导入统计卡并显示恢复结果卡。
//
// 设备点检句柄：backupReadout / backupBack / backupList / backupBookmarkCard / backupBookmarkCount /
//   backupBookmarkRefresh / backupActionsCard / backupExportButton / backupImportButton /
//   backupExportResultCard / backupExportSummary / backupImportResultCard / backupImportSummary /
//   backupImportConfirmDialog / backupImportConfirmCancel / backupImportConfirmOk /
//   backupBusyOverlay / backupBusyText / backupRestoreResultCard / backupRestoreSummary /
//   backupRestoreFiles / backupRestoreSkipped / backupRestoreUnsupported / backupRestoreCounts /
//   backupRestoreBookSource / backupRestoreReadConfig；
//   空/加载/失败复用 P6 自带句柄（keyEmptyState / keyLoadingView / keyErrorView*）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// backup.import().counts 的九项契约键（BackupMethods.ets:157-171；键名逐字，不增删）。
const Map<String, String> _kImportCountLabels = <String, String>{
  'books': '书籍',
  'bookmarks': '书签',
  'markings': '划线笔记',
  'groups': '分组',
  'bookSources': '书源',
  'rssSources': 'RSS 源',
  'replaceRules': '净化规则',
  'txtTocRules': '分章规则',
  'readConfig': '阅读排版',
};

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

bool _asBool(Object? value) => value == true;

List<String> _asStringList(Object? value) {
  if (value is! List) {
    return const <String>[];
  }
  return value
      .map((Object? item) => item == null ? '' : '$item')
      .toList(growable: false);
}

/// unsupportedFiles 的一行：{fileName, reason}（BackupMethods.ets:86-90）。
class _UnsupportedFile {
  const _UnsupportedFile({required this.fileName, required this.reason});

  factory _UnsupportedFile.fromMap(Map<String, Object?> map) {
    return _UnsupportedFile(
      fileName: _asString(map['fileName']),
      reason: _asString(map['reason']),
    );
  }

  final String fileName;
  final String reason;
}

List<_UnsupportedFile> _asUnsupportedList(Object? value) {
  if (value is! List) {
    return const <_UnsupportedFile>[];
  }
  final List<_UnsupportedFile> out = <_UnsupportedFile>[];
  for (final Object? item in value) {
    if (item is Map) {
      out.add(_UnsupportedFile.fromMap(Map<String, Object?>.from(item)));
    }
  }
  return out;
}

/// backup.export() 的投影（契约字段逐项消费，不增字段）。
class _ExportResult {
  const _ExportResult({
    required this.cancelled,
    required this.uri,
    required this.fileName,
    required this.bytes,
    required this.writtenFiles,
    required this.skippedEmptyFiles,
    required this.unsupportedFiles,
  });

  factory _ExportResult.fromMap(Map<String, Object?> map) {
    return _ExportResult(
      cancelled: _asBool(map['cancelled']),
      uri: _asString(map['uri']),
      fileName: _asString(map['fileName']),
      bytes: _asInt(map['bytes']),
      writtenFiles: _asStringList(map['writtenFiles']),
      skippedEmptyFiles: _asStringList(map['skippedEmptyFiles']),
      unsupportedFiles: _asUnsupportedList(map['unsupportedFiles']),
    );
  }

  final bool cancelled;
  final String uri;
  final String fileName;
  final int bytes;
  final List<String> writtenFiles;
  final List<String> skippedEmptyFiles;
  final List<_UnsupportedFile> unsupportedFiles;
}

/// backup.import() 的投影（契约字段逐项消费，不增字段）。
class _ImportResult {
  const _ImportResult({
    required this.cancelled,
    required this.format,
    required this.files,
    required this.skipped,
    required this.unsupportedFiles,
    required this.counts,
    required this.version,
    required this.exportedAt,
    required this.restorePayload,
  });

  factory _ImportResult.fromMap(Map<String, Object?> map) {
    final Object? rawCountsValue = map['counts'];
    final Map<String, Object?> rawCounts = rawCountsValue is Map
        ? Map<String, Object?>.from(rawCountsValue)
        : <String, Object?>{};
    final Map<String, int> counts = <String, int>{};
    for (final String key in _kImportCountLabels.keys) {
      counts[key] = _asInt(rawCounts[key]);
    }
    final Object? rawRestorePayload = map['restorePayload'];
    final Map<String, Object?>? restorePayload = rawRestorePayload is Map
        ? Map<String, Object?>.from(rawRestorePayload)
        : null;
    return _ImportResult(
      cancelled: _asBool(map['cancelled']),
      format: _asString(map['format']),
      files: _asStringList(map['files']),
      skipped: _asStringList(map['skipped']),
      unsupportedFiles: _asUnsupportedList(map['unsupportedFiles']),
      counts: counts,
      version: _asInt(map['version']),
      exportedAt: _asInt(map['exportedAt']),
      restorePayload: restorePayload,
    );
  }

  final bool cancelled;
  final String format;
  final List<String> files;
  final List<String> skipped;
  final List<_UnsupportedFile> unsupportedFiles;
  final Map<String, int> counts;
  final int version;
  final int exportedAt;

  /// #804 新增：backup.restore 的 payload（RestorePayload 形状；取消/缺字段为 null）。
  final Map<String, Object?>? restorePayload;

  int get countTotal =>
      counts.values.fold(0, (int sum, int value) => sum + value);

  bool get isEmpty => counts.values.every((int value) => value == 0);
}

/// backup.restore() 的投影（RestoreResult 形状，字段逐项消费，不增字段）。
class _RestoreResult {
  const _RestoreResult({
    required this.files,
    required this.skipped,
    required this.unsupported,
    required this.books,
    required this.bookmarks,
    required this.markings,
    required this.groups,
    required this.bookSources,
    required this.rssSources,
    required this.replaceRules,
    required this.txtTocRules,
    required this.readConfigApplied,
    required this.bookSourceResult,
  });

  factory _RestoreResult.fromMap(Map<String, Object?> map) {
    final Object? rawBookSource = map['bookSourceResult'];
    final Map<String, Object?>? bookSourceResult = rawBookSource is Map
        ? Map<String, Object?>.from(rawBookSource)
        : null;
    return _RestoreResult(
      files: _asStringList(map['files']),
      skipped: _asStringList(map['skipped']),
      unsupported: _asUnsupportedList(map['unsupported']),
      books: _asInt(map['books']),
      bookmarks: _asInt(map['bookmarks']),
      markings: _asInt(map['markings']),
      groups: _asInt(map['groups']),
      bookSources: _asInt(map['bookSources']),
      rssSources: _asInt(map['rssSources']),
      replaceRules: _asInt(map['replaceRules']),
      txtTocRules: _asInt(map['txtTocRules']),
      readConfigApplied: _asBool(map['readConfigApplied']),
      bookSourceResult: bookSourceResult,
    );
  }

  final List<String> files;
  final List<String> skipped;
  final List<_UnsupportedFile> unsupported;
  final int books;
  final int bookmarks;
  final int markings;
  final int groups;
  final int bookSources;
  final int rssSources;
  final int replaceRules;
  final int txtTocRules;
  final bool readConfigApplied;
  final Map<String, Object?>? bookSourceResult;

  /// 八类落库计数（readConfig 单独由 readConfigApplied 表达）。
  Map<String, int> get counts => <String, int>{
        'books': books,
        'bookmarks': bookmarks,
        'markings': markings,
        'groups': groups,
        'bookSources': bookSources,
        'rssSources': rssSources,
        'replaceRules': replaceRules,
        'txtTocRules': txtTocRules,
      };
}

class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('backupReadout');
  static const Key keyBack = Key('backupBack');
  static const Key keyList = Key('backupList');
  static const Key keyBookmarkCard = Key('backupBookmarkCard');
  static const Key keyBookmarkCount = Key('backupBookmarkCount');
  static const Key keyBookmarkRefresh = Key('backupBookmarkRefresh');
  static const Key keyActionsCard = Key('backupActionsCard');
  static const Key keyExportButton = Key('backupExportButton');
  static const Key keyImportButton = Key('backupImportButton');
  static const Key keyExportResultCard = Key('backupExportResultCard');
  static const Key keyExportSummary = Key('backupExportSummary');
  static const Key keyExportFileName = Key('backupExportFileName');
  static const Key keyExportBytes = Key('backupExportBytes');
  static const Key keyExportUri = Key('backupExportUri');
  static const Key keyExportWritten = Key('backupExportWritten');
  static const Key keyExportSkippedEmpty = Key('backupExportSkippedEmpty');
  static const Key keyExportUnsupported = Key('backupExportUnsupported');
  static const Key keyImportResultCard = Key('backupImportResultCard');
  static const Key keyImportSummary = Key('backupImportSummary');
  static const Key keyImportFormat = Key('backupImportFormat');
  static const Key keyImportVersion = Key('backupImportVersion');
  static const Key keyImportFiles = Key('backupImportFiles');
  static const Key keyImportSkipped = Key('backupImportSkipped');
  static const Key keyImportUnsupported = Key('backupImportUnsupported');
  static const Key keyImportNoWriteNote = Key('backupImportNoWriteNote');
  static const Key keyImportConfirmDialog = Key('backupImportConfirmDialog');
  static const Key keyImportConfirmCancel = Key('backupImportConfirmCancel');
  static const Key keyImportConfirmOk = Key('backupImportConfirmOk');
  static const Key keyBusyOverlay = Key('backupBusyOverlay');
  static const Key keyBusyText = Key('backupBusyText');
  static const Key keyRestoreResultCard = Key('backupRestoreResultCard');
  static const Key keyRestoreSummary = Key('backupRestoreSummary');
  static const Key keyRestoreFiles = Key('backupRestoreFiles');
  static const Key keyRestoreSkipped = Key('backupRestoreSkipped');
  static const Key keyRestoreUnsupported = Key('backupRestoreUnsupported');
  static const Key keyRestoreCounts = Key('backupRestoreCounts');
  static const Key keyRestoreBookSource = Key('backupRestoreBookSource');
  static const Key keyRestoreReadConfig = Key('backupRestoreReadConfig');

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;

  bool _busy = false;
  String _busyAction = '';
  String _lastAction = '尚未执行备份操作';

  int _bookmarkEpoch = 0;
  int _bookmarkCount = 0;
  bool _bookmarkLoaded = false;
  bool _bookmarkLoading = false;
  BusException? _bookmarkError;
  String _bookmarkErrorText = '';

  _ExportResult? _exportResult;
  BusException? _exportError;
  String _exportErrorText = '';

  _ImportResult? _importResult;
  BusException? _importError;
  String _importErrorText = '';

  _RestoreResult? _restoreResult;
  BusException? _restoreError;
  String _restoreErrorText = '';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  /// boot 门（同其它迁移屏）：ensureConnected 幂等；ready 后才调 bookmark.list。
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
    if (hub.phase != 'ready') {
      return;
    }
    await _refreshBookmarks();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _bookmarkError = null;
      _bookmarkErrorText = '';
      _bookmarkLoading = false;
    });
    await _boot();
  }

  /// 书签数：bookmark.list 统一分页信封，limit=1 只取 total 作为总数。
  Future<void> _refreshBookmarks() async {
    _bookmarkEpoch += 1;
    final int epoch = _bookmarkEpoch;
    setState(() {
      _bookmarkLoading = true;
      _bookmarkError = null;
      _bookmarkErrorText = '';
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .bookmarkList(limit: 1);
      final int total = _asInt(page['total']);
      if (!mounted || epoch != _bookmarkEpoch) {
        return;
      }
      setState(() {
        _bookmarkCount = total;
        _bookmarkLoaded = true;
        _bookmarkLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _bookmarkEpoch) {
        return;
      }
      setState(() {
        _bookmarkLoading = false;
        _bookmarkError = error;
        _bookmarkErrorText = '读取书签数失败：${error.message}';
      });
    } catch (error) {
      if (!mounted || epoch != _bookmarkEpoch) {
        return;
      }
      setState(() {
        _bookmarkLoading = false;
        _bookmarkError = null;
        _bookmarkErrorText = '读取书签数失败：$error';
      });
    }
  }

  Future<void> _doExport() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _busyAction = 'export';
      _exportError = null;
      _exportErrorText = '';
      _lastAction = '正在导出备份…';
    });
    bool succeeded = false;
    try {
      final Map<String, Object?> raw = await BusHub.instance.client
          .backupExport();
      final _ExportResult result = _ExportResult.fromMap(raw);
      if (!mounted) {
        return;
      }
      setState(() {
        _exportResult = result;
        if (result.cancelled) {
          _lastAction = '导出备份 → 已取消（cancelled=true）';
        } else {
          final String fileCount = '${result.writtenFiles.length}';
          final String emptyCount = '${result.skippedEmptyFiles.length}';
          final String unsupportedCount = '${result.unsupportedFiles.length}';
          _lastAction =
              '导出备份 → ${result.fileName}（${result.bytes} B，写 $fileCount 个文件，跳过空 $emptyCount，未支持 $unsupportedCount）';
        }
      });
      _showMessage(result.cancelled ? '已取消' : '备份已导出');
      succeeded = !result.cancelled;
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _exportResult = null;
        _exportError = error;
        _exportErrorText = '导出失败：${error.message}';
        _lastAction = '导出备份失败（${error.arktsCode}）：${error.message}';
      });
      _showMessage('导出失败：${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _exportResult = null;
        _exportError = null;
        _exportErrorText = '导出失败：$error';
        _lastAction = '导出备份失败：$error';
      });
      _showMessage('导出失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyAction = '';
        });
      }
    }
    if (succeeded && mounted) {
      await _refreshBookmarks();
    }
  }

  Future<void> _confirmImport() async {
    if (_busy) {
      return;
    }
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: BackupPage.keyImportConfirmDialog,
          title: const Text('导入备份'),
          content: const Text(
            '将打开系统文件选择器，选择 .json（本应用旧版备份）或 .zip（Android Legado 备份）文件；'
            '选完即解析并调用 backup.restore 写入恢复（按备份内类别落库）；取消文件选择即返回。',
          ),
          actions: <Widget>[
            TextButton(
              key: BackupPage.keyImportConfirmCancel,
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              key: BackupPage.keyImportConfirmOk,
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('选择文件'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _doImport();
  }

  Future<void> _doImport() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _busyAction = 'import';
      _importError = null;
      _importErrorText = '';
      _restoreResult = null;
      _restoreError = null;
      _restoreErrorText = '';
      _lastAction = '正在选择并解析备份…';
    });
    bool restored = false;
    try {
      final Map<String, Object?> raw = await BusHub.instance.client
          .backupImport();
      final _ImportResult result = _ImportResult.fromMap(raw);
      if (!mounted) {
        return;
      }
      setState(() {
        _importResult = result;
        if (result.cancelled) {
          _lastAction = '导入备份 → 已取消（cancelled=true）';
        } else if (result.isEmpty) {
          _lastAction = '导入备份 → 格式 ${result.format}，备份里没有可用数据';
        } else {
          final int markCount = result.counts['bookmarks'] ?? 0;
          final int totalCount = result.countTotal;
          _lastAction =
              '导入备份 → 格式 ${result.format}，书签 $markCount 条，解析计数合计 $totalCount';
        }
      });
      final Map<String, Object?>? payload = result.restorePayload;
      if (result.cancelled) {
        _showMessage('已取消');
      } else if (result.isEmpty) {
        _showMessage('备份里没有可用数据');
      } else if (payload == null) {
        setState(() {
          _restoreError = null;
          _restoreErrorText =
              '恢复失败：backup.import 未回传 restorePayload，已拒绝调用 backup.restore（fail-closed）';
          _lastAction =
              '导入备份 → 格式 ${result.format}，restorePayload 缺失，恢复已拒绝（fail-closed）';
        });
        _showMessage('恢复失败：backup.import 未返回 restorePayload');
      } else {
        await _restoreFromImport(result, payload);
        restored = _restoreResult != null;
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importResult = null;
        _importError = error;
        _importErrorText = '导入失败：${error.message}';
        _lastAction = '导入备份失败（${error.arktsCode}）：${error.message}';
      });
      _showMessage('导入失败：${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _importResult = null;
        _importError = null;
        _importErrorText = '导入失败：$error';
        _lastAction = '导入备份失败：$error';
      });
      _showMessage('导入失败：$error');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyAction = '';
        });
      }
    }
    if (restored && mounted) {
      await _refreshBookmarks();
    }
  }

  /// #803：把 backup.import 回传的 restorePayload 原样交给 backup.restore 落库（空数据/取消不调用）。
  Future<void> _restoreFromImport(
    _ImportResult result,
    Map<String, Object?> payload,
  ) async {
    try {
      final Map<String, Object?> raw = await BusHub.instance.client
          .backupRestore(payload: payload);
      final _RestoreResult restoreResult = _RestoreResult.fromMap(raw);
      if (!mounted) {
        return;
      }
      setState(() {
        _restoreResult = restoreResult;
        _restoreError = null;
        _restoreErrorText = '';
        _lastAction =
            '导入并恢复 → 格式 ${result.format}，backup.restore files=${restoreResult.files.length} books=${restoreResult.books} bookmarks=${restoreResult.bookmarks} readConfigApplied=${restoreResult.readConfigApplied}';
      });
      _showMessage('恢复完成（格式 ${result.format}）');
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _restoreResult = null;
        _restoreError = error;
        _restoreErrorText = '恢复失败：${error.message}';
        _lastAction = '恢复失败（${error.arktsCode}）：${error.message}';
      });
      _showMessage('恢复失败：${error.message}');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _restoreResult = null;
        _restoreError = null;
        _restoreErrorText = '恢复失败：$error';
        _lastAction = '恢复失败：$error';
      });
      _showMessage('恢复失败：$error');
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
    final String bookmarkText = _bookmarkLoaded ? '$_bookmarkCount 条' : '-';
    return 'backup.export / backup.import / backup.restore / bookmark.list · phase=$_phase'
        ' · 书签 $bookmarkText（bookmark.list total，limit=1）'
        ' · $_lastAction';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: BackupPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('备份与恢复'),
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
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        Material(
          color: scheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: BackupPage.keyReadout,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(
          child: Stack(
            children: <Widget>[
              RefreshIndicator(
                onRefresh: () => _refreshBookmarks(),
                child: ListView(
                  key: BackupPage.keyList,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  children: <Widget>[
                    _buildBookmarkCard(context),
                    const SizedBox(height: 12),
                    _buildActionsCard(context),
                    if (_exportResult != null ||
                        _exportError != null) ...<Widget>[
                      const SizedBox(height: 12),
                      _buildExportResultCard(context),
                    ],
                    if (_importResult != null ||
                        _importError != null) ...<Widget>[
                      const SizedBox(height: 12),
                      _buildImportResultCard(context),
                    ],
                    if (_restoreResult != null ||
                        _restoreError != null ||
                        _restoreErrorText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 12),
                      _buildRestoreResultCard(context),
                    ],
                  ],
                ),
              ),
              if (_busy)
                Positioned.fill(
                  child: ColoredBox(
                    color: scheme.scrim.withAlpha(80),
                    child: Center(
                      child: Card(
                        key: BackupPage.keyBusyOverlay,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              const CircularProgressIndicator(),
                              const SizedBox(height: 12),
                              Text(
                                '处理中…',
                                key: BackupPage.keyBusyText,
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _busyAction == 'export'
                                    ? '正在导出全量备份，请在系统保存框确认或取消'
                                    : '正在打开文件选择器解析备份并写入恢复，取消选择即返回',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBookmarkCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    Widget body;
    if (_bookmarkErrorText.isNotEmpty) {
      body = ErrorView(
        message: _bookmarkErrorText,
        error: _bookmarkError,
        onRetry: () => unawaited(_refreshBookmarks()),
      );
    } else if (!_bookmarkLoaded) {
      body = const LoadingView(label: '正在读取书签数…');
    } else if (_bookmarkCount == 0) {
      body = Column(
        children: <Widget>[
          _buildBookmarkRow(theme),
          const EmptyState(
            icon: Icons.bookmark_border,
            message: '当前没有书签；仍可导出/导入备份文件。',
          ),
        ],
      );
    } else {
      body = _buildBookmarkRow(theme);
    }
    return Card(
      key: BackupPage.keyBookmarkCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('书签数', style: theme.textTheme.titleSmall),
            if (_bookmarkLoading && _bookmarkLoaded) ...<Widget>[
              const SizedBox(height: 4),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 4),
            body,
          ],
        ),
      ),
    );
  }

  Widget _buildBookmarkRow(ThemeData theme) {
    return Row(
      children: <Widget>[
        Expanded(child: Text('当前书签', style: theme.textTheme.bodyLarge)),
        Text(
          '$_bookmarkCount 条',
          key: BackupPage.keyBookmarkCount,
          style: theme.textTheme.titleMedium,
        ),
        IconButton(
          key: BackupPage.keyBookmarkRefresh,
          tooltip: '刷新书签数',
          onPressed: _busy ? null : () => unawaited(_refreshBookmarks()),
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }

  Widget _buildActionsCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      key: BackupPage.keyActionsCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('备份操作', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            _buildActionRow(
              context,
              title: '导出备份',
              hint:
                  '全量备份：把书架、书签、划线笔记、分组、书源、RSS 源、净化规则、分章规则、阅读排版写成 ZIP 备份文件（目标文件由系统保存框选择）',
              buttonKey: BackupPage.keyExportButton,
              buttonLabel: '导出',
              icon: Icons.upload_file,
              onPressed: _busy ? null : () => unawaited(_doExport()),
            ),
            const Divider(height: 20),
            _buildActionRow(
              context,
              title: '从备份文件恢复',
              hint:
                  '选择 .json（本应用旧版备份）或 .zip（Android Legado 备份）文件；解析后立即调用 backup.restore 写入恢复并显示恢复结果',
              buttonKey: BackupPage.keyImportButton,
              buttonLabel: '导入',
              icon: Icons.download,
              onPressed: _busy ? null : () => unawaited(_confirmImport()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionRow(
    BuildContext context, {
    required String title,
    required String hint,
    required Key buttonKey,
    required String buttonLabel,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 2),
        Text(
          hint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            key: buttonKey,
            onPressed: onPressed,
            icon: Icon(icon),
            label: Text(buttonLabel),
          ),
        ),
      ],
    );
  }

  Widget _buildExportResultCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final _ExportResult? result = _exportResult;
    final List<Widget> children = <Widget>[
      Text('导出结果', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
    ];
    if (_exportError != null) {
      children.add(
        ErrorView(
          message: _exportErrorText,
          error: _exportError,
          onRetry: _busy ? null : () => unawaited(_doExport()),
        ),
      );
    } else if (result != null) {
      if (result.cancelled) {
        children.add(
          Text(
            '已取消',
            key: BackupPage.keyExportSummary,
            style: theme.textTheme.bodyLarge,
          ),
        );
      } else {
        children.addAll(<Widget>[
          Text(
            '备份已导出',
            key: BackupPage.keyExportSummary,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 8),
          _buildField(
            context,
            '文件名',
            result.fileName,
            BackupPage.keyExportFileName,
          ),
          _buildField(
            context,
            '大小',
            '${result.bytes} 字节',
            BackupPage.keyExportBytes,
          ),
          _buildField(context, '保存位置', result.uri, BackupPage.keyExportUri),
          _buildField(
            context,
            '已写文件（${result.writtenFiles.length}）',
            result.writtenFiles.isEmpty ? '无' : result.writtenFiles.join('、'),
            BackupPage.keyExportWritten,
          ),
          _buildField(
            context,
            '空数据跳过（${result.skippedEmptyFiles.length}）',
            result.skippedEmptyFiles.isEmpty
                ? '无'
                : result.skippedEmptyFiles.join('、'),
            BackupPage.keyExportSkippedEmpty,
          ),
          _buildUnsupportedField(
            context,
            '未支持类别（${result.unsupportedFiles.length}）',
            result.unsupportedFiles,
            BackupPage.keyExportUnsupported,
          ),
        ]);
      }
    }
    return Card(
      key: BackupPage.keyExportResultCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  Widget _buildImportResultCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final _ImportResult? result = _importResult;
    final List<Widget> children = <Widget>[
      Text('导入结果', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
    ];
    if (_importError != null) {
      children.add(
        ErrorView(
          message: _importErrorText,
          error: _importError,
          onRetry: _busy ? null : () => unawaited(_confirmImport()),
        ),
      );
    } else if (result != null) {
      if (result.cancelled) {
        children.add(
          Text(
            '已取消',
            key: BackupPage.keyImportSummary,
            style: theme.textTheme.bodyLarge,
          ),
        );
      } else {
        children.addAll(<Widget>[
          Text(
            result.isEmpty ? '备份里没有可用数据' : '解析完成（格式 ${result.format}）',
            key: BackupPage.keyImportSummary,
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 8),
          _buildField(context, '格式', result.format, BackupPage.keyImportFormat),
          if (result.format == 'json')
            _buildField(
              context,
              '版本 / 导出时间',
              'version=${result.version} · exportedAt=${result.exportedAt}',
              BackupPage.keyImportVersion,
            ),
          if (result.format == 'zip') ...<Widget>[
            _buildField(
              context,
              '已解析类别（${result.files.length}）',
              result.files.isEmpty ? '无' : result.files.join('、'),
              BackupPage.keyImportFiles,
            ),
            _buildField(
              context,
              '跳过/缺失（${result.skipped.length}）',
              result.skipped.isEmpty ? '无' : result.skipped.join('、'),
              BackupPage.keyImportSkipped,
            ),
            _buildUnsupportedField(
              context,
              '未支持类别（${result.unsupportedFiles.length}）',
              result.unsupportedFiles,
              BackupPage.keyImportUnsupported,
            ),
          ],
          const SizedBox(height: 4),
          Text('统计', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          ..._buildCountRows(context, result.counts, 'backupImportCount'),
          const SizedBox(height: 8),
          Text(
            _importNoteText(),
            key: BackupPage.keyImportNoWriteNote,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ]);
      }
    }
    return Card(
      key: BackupPage.keyImportResultCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  List<Widget> _buildCountRows(
    BuildContext context,
    Map<String, int> counts,
    String keyPrefix,
  ) {
    final ThemeData theme = Theme.of(context);
    final List<Widget> rows = <Widget>[];
    for (final MapEntry<String, int> entry in counts.entries) {
      final String label = _kImportCountLabels[entry.key] ?? entry.key;
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '$label（${entry.key}）',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Text(
                '${entry.value}',
                key: Key('$keyPrefix-${entry.key}'),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      );
    }
    return rows;
  }

  Widget _buildField(
    BuildContext context,
    String label,
    String value,
    Key key,
  ) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(value, key: key, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildUnsupportedField(
    BuildContext context,
    String label,
    List<_UnsupportedFile> items,
    Key key,
  ) {
    final ThemeData theme = Theme.of(context);
    final Widget content;
    if (items.isEmpty) {
      content = Text('无', style: theme.textTheme.bodySmall);
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (final _UnsupportedFile item in items)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '${item.fileName}：${item.reason}',
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          content,
        ],
      ),
    );
  }

  String _importNoteText() {
    if (_restoreResult != null) {
      return '说明：backup.import 回传的 restorePayload 已原样传给 backup.restore 落库，写入结果见下方恢复结果卡。';
    }
    if (_restoreErrorText.isNotEmpty) {
      return '说明：backup.import 已解析，但本次未完成落库，原因见下方恢复结果卡。';
    }
    return '说明：backup.import 只做选择与解析投影，本次未调用 backup.restore（未写入任何数据）。';
  }

  String _bookSourceResultText(Map<String, Object?>? result) {
    if (result == null) {
      return '未写入（null）';
    }
    final String summary = _asString(result['summary']);
    final String detail = summary.isNotEmpty
        ? summary
        : '新增 ${_asInt(result['inserted'])} · 更新 ${_asInt(result['updated'])} · '
            '跳过 ${_asInt(result['skipped'])} · 失败 ${_asInt(result['failed'])}';
    return '共 ${_asInt(result['total'])} 条：$detail';
  }

  Widget _buildRestoreResultCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final _RestoreResult? result = _restoreResult;
    final List<Widget> children = <Widget>[
      Text('恢复结果', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
    ];
    if (_restoreError != null || _restoreErrorText.isNotEmpty) {
      children.add(
        ErrorView(
          message: _restoreErrorText,
          error: _restoreError,
          onRetry: _busy ? null : () => unawaited(_confirmImport()),
        ),
      );
    } else if (result != null) {
      children.addAll(<Widget>[
        Text(
          '已写入恢复',
          key: BackupPage.keyRestoreSummary,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: 8),
        _buildField(
          context,
          '已落库文件（${result.files.length}）',
          result.files.isEmpty ? '无' : result.files.join('、'),
          BackupPage.keyRestoreFiles,
        ),
        _buildField(
          context,
          '跳过/缺失（${result.skipped.length}）',
          result.skipped.isEmpty ? '无' : result.skipped.join('、'),
          BackupPage.keyRestoreSkipped,
        ),
        _buildUnsupportedField(
          context,
          '未支持类别（${result.unsupported.length}）',
          result.unsupported,
          BackupPage.keyRestoreUnsupported,
        ),
        Column(
          key: BackupPage.keyRestoreCounts,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('落库计数', style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            ..._buildCountRows(context, result.counts, 'backupRestoreCount'),
          ],
        ),
        const SizedBox(height: 8),
        _buildField(
          context,
          '阅读排版已落库（readConfigApplied）',
          result.readConfigApplied ? '是' : '否',
          BackupPage.keyRestoreReadConfig,
        ),
        _buildField(
          context,
          '书源写入结果（bookSourceResult）',
          _bookSourceResultText(result.bookSourceResult),
          BackupPage.keyRestoreBookSource,
        ),
      ]);
    }
    return Card(
      key: BackupPage.keyRestoreResultCard,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}
