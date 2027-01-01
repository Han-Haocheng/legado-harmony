// book_source_debug_page.dart —— 书源调试屏（#527 迁移批；消费 debug.book.start（批 4a #653）+
// debug.book.stop / debug.book.reset（批 2 #602）+ debug.event 事件 topic + source.get，registry 129）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/source/debug/BookSourceDebugScreen.ets（422 行，功能点清单见 :13-27）
//   entry/src/main/ets/model/Debug.ets（DebugEventKind 7 值 + isSourcePayload/isTerminal + 400 条环形）
//   entry/src/main/ets/bridge/methods/DebugMethods.ets（debug.book.start/stop/reset + debug.event 帧语义）
//   entry/src/main/ets/bridge/methods/SourceMethods.ets（source.get → 7 字段）
//   entry/src/main/ets/ui/main/MainNavKey.ets:25 ROUTE_BOOK_SOURCE_DEBUG='source/book/debug'；
//     :271-274 BookSourceDebugParam{sourceUrl}（空串 = 无指定源）；MainNavGraph.ets:755/:805-807（标题「书源调试」）
// 契约（Dart typed client 见 bus/bus_typed.g.dart，生成物只读）：
//   debug.book.start(sourceUrl:string, key:string, type?:string(absUrl/::/++/--，缺省=搜索)) → {sessionId}
//     事件走 debug.event；start 期间（订阅前）已入缓冲的事件在 RPC 回包后按原顺序补发（快照=前后增量）。
//   debug.book.stop(sessionId:string) → {stopped:boolean}（仅命中当前活跃会话才取消；命中时桥补发终帧
//     kind=Completed、message='已停止'、done=true、error=null）。
//   debug.book.reset() → {cleared:number}（只清 Debug 环形事件缓冲并重置计时起点，不取消正在跑的会话）。
//   debug.event 帧：payload {sessionId, kind, payload:{message,timestamp,elapsedMillis}}；kind ∈ DebugEventKind
//     7 值（Message/SearchSource/InfoSource/TocSource/ContentSource/Error/Completed）；
//     终帧 frame.done=true（Error 时 frame.error=message，Completed 为 null），其余 frame.done=false/error=null；
//     新 start 替换旧会话 / stop 命中时旧 run 也补发 done=true 的 Completed 终帧。
//   source.get(sourceUrl) → {sourceUrl,name,group,type,enabled,customOrder,enabledExplore} | null（本页仅用 name）。
// 路由：'/'+source/book/debug = /source/book/debug；arguments = sourceUrl（String；兼容 BookSourceDebugParam
//   形状 Map{sourceUrl}；缺省空串）。
//
// 功能点映射（ArkTS BookSourceDebugScreen.ets 功能点 1-10 → Flutter）：
//   1. 开始调试：目标 chips（搜索/发现/详情/目录/正文）→ 调 debug.book.start(sourceUrl, key=trim(query), type)；
//      type 映射与 ArkTS keyOf 前缀约定一一对应：搜索=不传 type（缺省）、发现='::'（桥拼 explore::）、详情='absUrl'、
//      目录='++'、正文='--'（++/-- 由桥补前缀，Flutter 不重复拼）。前置校验同 ArkTS：运行中→'已在调试中，先停止'；
//      sourceUrl 空→'没有调试目标书源'；query 空白→'先填查询关键字或 URL'；source.get 空→'找不到书源：…'。
//   2. 停止调试：debug.book.stop(sessionId) → {stopped}；本地 running=false/ended=true；桥对命中的当前会话
//      补发终帧（Completed/'已停止'）经 debug.event 落列表；同 ArkTS 关闭提示 '已停止'。
//   3. 清空：本地条目清空 + debug.book.reset() → {cleared}（不影响正在跑的任务）；提示 '已清空本页日志'。
//   4. 条目列表：debug.event 实时追加（当前 sessionId 才收）；每条渲染 kind 中文名 / 正文（maxLines 6 省略）/
//      相对耗时（秒.毫秒 s，同 ArkTS elapsedText）；本地最多保留 400 条（同 MAX_ROWS 环形）。
//   5. 状态：运行中 / 已结束 / 未开始；终态判据 = kind ∈ {Error, Completed} 或 frame.done=true；
//      Error 帧 frame.error 在 payload.message 为空时兜底为正文；Error 行用错误色。
//   6. 过滤：全部 / 消息（Message）/ 书源（isSourcePayload：四类源负载）/ 错误（Error）。
//   7. 源名：路由 sourceUrl 非空时调 source.get，取 name 显示（空回落 sourceUrl 原文）；加载失败不阻塞
//      （同 ArkTS loadSource catch 只记日志）；开始调试成功时以同一调用刷新源名。
//   8. 返回宿主：AppBar 返回（或系统返回）离开页面；dispose 时移除事件监听并 fire-and-forget 调
//      debug.book.stop 停止当前会话（同 ArkTS aboutToDisappear stop()）。
//   9. 错误态：boot 失败走 P6 ErrorView（BusException.arktsCode 透传 + retry）；start/stop/reset/source.get 失败
//      在 SnackBar 与读数行透传 arktsCode + message。
//  10. 未移植（同 ArkTS 文件头 [ ]）：日志条目详情浮层 / 示例请求（ShowEntry/UseExample）；正文直接行内展开；
//      调试状态机细化（Loading/Success/Failed/Cancelled）不臆造枚举，只保留 Running/终止。
//
// 实现取舍：
//   - 事件订阅在 initState 挂 hub.events（BusHub 单点 EventChannel 广播流，不新建第二套 bus client），
//     dispose 取消；ensureConnected → ensureSubscribed 在 _boot 走既有单点接线（debug.event 已在 kBusTopics）。
//   - start 竞态：桥承诺「RPC 回包先发、初始事件快照后补」，本页仍对 start 期间到达的 debug.event 暂存
//     （_startBuffer），拿到 sessionId 后只保留同会话事件并按序落列表；旧会话被替换的终帧（不同 sessionId）
//     丢弃——新开始已清空列表，语义同 ArkTS。
//   - 停止后保留 sessionId，以便接收桥补发的 '已停止' 终帧；再次开始才换新 sessionId。
//   - source.get 只消费 name 字段（ArkTS 屏只显示 source.bookSourceName），其余 6 字段不落 UI；
//     不发明契约外字段。
//   - ArkTS 屏未做「无来源 URL 时选源」；本页同样不发明选源入口，空 sourceUrl 时提示「没有调试目标书源」。
//   - 无持久化状态恢复：ArkTS aboutToDisappear 即 stop，新实例从空列表开始；本页同口径。
//
// 设备点检句柄：bookSourceDebugReadout / bookSourceDebugBack / bookSourceDebugClear /
//   bookSourceDebugSource / bookSourceDebugStatus / bookSourceDebugQuery / bookSourceDebugStart /
//   bookSourceDebugStop / bookSourceDebugCount / bookSourceDebugList / bookSourceDebugEmpty /
//   bookSourceDebugTarget-<search|explore|info|toc|content> /
//   bookSourceDebugFilter-<all|message|source|error> / bookSourceDebugEvent-<i>。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

const List<String> _kTargetLabels = <String>['搜索', '发现', '详情', '目录', '正文'];
const List<String> _kTargetKeys = <String>[
  'search',
  'explore',
  'info',
  'toc',
  'content',
];

/// 目标 → debug.book.start 的 type（与 ArkTS keyOf 前缀约定一一对应；搜索缺省=搜索，不传 type）。
const List<String?> _kTargetTypes = <String?>[null, '::', 'absUrl', '++', '--'];
const List<String> _kFilterLabels = <String>['全部', '消息', '书源', '错误'];
const List<String> _kFilterKeys = <String>['all', 'message', 'source', 'error'];
const int _kMaxRows = 400;

const String _kKindMessage = 'Message';
const String _kKindSearchSource = 'SearchSource';
const String _kKindInfoSource = 'InfoSource';
const String _kKindTocSource = 'TocSource';
const String _kKindContentSource = 'ContentSource';
const String _kKindError = 'Error';
const String _kKindCompleted = 'Completed';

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

bool _isTerminalKind(String kind) {
  return kind == _kKindError || kind == _kKindCompleted;
}

/// 上游 DebugEventKind.isSourcePayload：只有四类解析源负载算书源负载。
bool _isSourcePayloadKind(String kind) {
  return kind == _kKindSearchSource ||
      kind == _kKindInfoSource ||
      kind == _kKindTocSource ||
      kind == _kKindContentSource;
}

String _kindText(String kind) {
  switch (kind) {
    case _kKindError:
      return '错误';
    case _kKindCompleted:
      return '完成';
    case _kKindSearchSource:
      return '搜索';
    case _kKindInfoSource:
      return '详情';
    case _kKindTocSource:
      return '目录';
    case _kKindContentSource:
      return '正文';
    default:
      return '消息';
  }
}

/// 同 ArkTS elapsedText：秒 + '.' + (毫秒 < 100 时补一个 0) + 毫秒 + 's'。
String _elapsedText(int elapsedMillis) {
  final int total = elapsedMillis < 0 ? 0 : elapsedMillis;
  final int seconds = total ~/ 1000;
  final int millis = total % 1000;
  return '$seconds.${millis < 100 ? '0' : ''}${millis}s';
}

class _DebugEntry {
  const _DebugEntry({
    required this.kind,
    required this.message,
    required this.elapsedMillis,
  });

  final String kind;
  final String message;
  final int elapsedMillis;
}

class _BufferedEvent {
  const _BufferedEvent(this.sessionId, this.entry, this.done);

  final String sessionId;
  final _DebugEntry entry;
  final bool done;
}

class BookSourceDebugPage extends StatefulWidget {
  const BookSourceDebugPage({super.key});

  @override
  State<BookSourceDebugPage> createState() => _BookSourceDebugPageState();
}

class _BookSourceDebugPageState extends State<BookSourceDebugPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;
  String _sourceUrl = '';
  String _sourceName = '';
  String _query = '';
  int _targetIndex = 0;
  int _filterIndex = 0;
  List<_DebugEntry> _events = <_DebugEntry>[];
  String? _sessionId;
  bool _running = false;
  bool _ended = false;
  bool _starting = false;
  bool _stopping = false;
  String _lastAction = '尚未执行操作';
  StreamSubscription<BusEvent>? _sub;
  final List<_BufferedEvent> _startBuffer = <_BufferedEvent>[];

  @override
  void initState() {
    super.initState();
    // 事件订阅在 init 挂上（BusHub 单点广播流，不新建 EventChannel），dispose 释放。
    _sub = BusHub.instance.events.listen(_onBusEvent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _sourceUrl = args;
    } else if (args is Map) {
      final Object? raw = args['sourceUrl'];
      if (raw is String) {
        _sourceUrl = raw;
      }
    }
    _booted = true;
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sub = null;
    final String? sid = _sessionId;
    if (_running && sid != null && sid.isNotEmpty) {
      // 离开宿主时停止会话，避免后台任务继续投递（同 ArkTS aboutToDisappear stop()）。
      unawaited(_stopDetached(sid));
    }
    super.dispose();
  }

  Future<void> _stopDetached(String sid) async {
    try {
      await BusHub.instance.client.debugBookStop(sessionId: sid);
    } on BusException catch (_) {
      return;
    } catch (_) {
      return;
    }
  }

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
    try {
      await hub.ensureSubscribed();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _detail = 'subscribe failed: ${error.message}（${error.arktsCode}）';
        _lastAction =
            'subscribe 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
    }
    if (!mounted) {
      return;
    }
    if (_sourceUrl.isNotEmpty) {
      await _loadSource();
    }
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
    });
    await _boot();
  }

  /// source.get：取源名展示（仅 name 字段参与 UI）；失败不阻塞页面（同 ArkTS loadSource）。
  Future<void> _loadSource() async {
    if (_sourceUrl.isEmpty || !mounted) {
      return;
    }
    try {
      final Object? raw = await BusHub.instance.client.sourceGet(
        sourceUrl: _sourceUrl,
      );
      if (!mounted) {
        return;
      }
      if (raw is Map) {
        final Map<String, Object?> row = Map<String, Object?>.from(raw);
        setState(() {
          _sourceName = _asString(row['name']);
        });
      } else {
        setState(() {
          _lastAction = 'source.get 未命中：$_sourceUrl';
        });
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction =
            'source.get 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'source.get 失败 $error';
      });
    }
  }

  void _onBusEvent(BusEvent event) {
    if (event.topic != 'debug.event') {
      return;
    }
    final String sid = _asString(event.payload['sessionId']);
    if (sid.isEmpty) {
      return;
    }
    final _DebugEntry entry = _entryOf(event);
    final bool done = event.done || _isTerminalKind(entry.kind);
    if (_starting) {
      _startBuffer.add(_BufferedEvent(sid, entry, done));
      return;
    }
    if (_sessionId == null || sid != _sessionId || !mounted) {
      return;
    }
    setState(() {
      _appendEntry(entry, done);
    });
  }

  _DebugEntry _entryOf(BusEvent event) {
    final Map<String, Object?> top = event.payload;
    final Object? rawBody = top['payload'];
    final Map<String, Object?> body = rawBody is Map
        ? Map<String, Object?>.from(rawBody)
        : const <String, Object?>{};
    final String kind = _asString(top['kind']);
    String message = _asString(body['message']);
    if (message.isEmpty && event.error != null) {
      message = event.error!;
    }
    return _DebugEntry(
      kind: kind,
      message: message,
      elapsedMillis: _asInt(body['elapsedMillis']),
    );
  }

  void _appendEntry(_DebugEntry entry, bool done) {
    final List<_DebugEntry> next = <_DebugEntry>[..._events, entry];
    _events = next.length > _kMaxRows
        ? next.sublist(next.length - _kMaxRows)
        : next;
    if (done || _isTerminalKind(entry.kind)) {
      _running = false;
      _ended = true;
    }
  }

  Future<void> _start() async {
    if (_running) {
      _showMessage('已在调试中，先停止');
      return;
    }
    if (_starting) {
      return;
    }
    if (_sourceUrl.isEmpty) {
      _showMessage('没有调试目标书源');
      return;
    }
    final String key = _query.trim();
    if (key.isEmpty) {
      _showMessage('先填查询关键字或 URL');
      return;
    }
    final BusClient bus = BusHub.instance.client;
    final String typeText = _kTargetTypes[_targetIndex] ?? '(缺省)';
    setState(() {
      _starting = true;
      _startBuffer.clear();
      _lastAction = 'start 请求中 key=$key type=$typeText';
    });
    try {
      final Object? rawSource = await bus.sourceGet(sourceUrl: _sourceUrl);
      if (!mounted) {
        return;
      }
      if (rawSource == null) {
        setState(() {
          _starting = false;
          _startBuffer.clear();
          _lastAction = 'start 找不到书源：$_sourceUrl';
        });
        _showMessage('找不到书源：$_sourceUrl');
        return;
      }
      final String name = rawSource is Map
          ? _asString(Map<String, Object?>.from(rawSource)['name'])
          : '';
      setState(() {
        _events = <_DebugEntry>[];
        _ended = false;
        _sourceName = name;
        _lastAction = 'start 请求中 key=$key type=$typeText';
      });
      final Map<String, Object?> result = await bus.debugBookStart(
        sourceUrl: _sourceUrl,
        key: key,
        type: _kTargetTypes[_targetIndex],
      );
      final String sid = _asString(result['sessionId']);
      if (!mounted) {
        if (sid.isNotEmpty) {
          unawaited(_stopDetached(sid));
        }
        return;
      }
      if (sid.isEmpty) {
        setState(() {
          _starting = false;
          _startBuffer.clear();
          _running = false;
          _lastAction = 'start 回包缺少 sessionId';
        });
        _showMessage('开始调试失败：回包缺少 sessionId');
        return;
      }
      setState(() {
        _starting = false;
        _sessionId = sid;
        _running = true;
        _ended = false;
        final List<_BufferedEvent> buffered = List<_BufferedEvent>.of(
          _startBuffer,
        );
        _startBuffer.clear();
        for (final _BufferedEvent item in buffered) {
          if (item.sessionId == sid) {
            _appendEntry(item.entry, item.done);
          }
        }
        _lastAction = 'start ok sessionId=$sid';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _starting = false;
        _startBuffer.clear();
        _running = false;
        _lastAction =
            'start 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('开始调试失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _starting = false;
        _startBuffer.clear();
        _running = false;
        _lastAction = 'start 失败 $error';
      });
      _showMessage('开始调试失败：$error');
    }
  }

  Future<void> _stop() async {
    if (_stopping) {
      return;
    }
    final String? sid = _sessionId;
    setState(() {
      _stopping = true;
      if (_running) {
        _running = false;
        _ended = true;
      }
      _lastAction = 'stop 请求中 sessionId=${sid ?? '-'}';
    });
    try {
      bool stopped = false;
      if (sid != null && sid.isNotEmpty) {
        final Map<String, Object?> result = await BusHub.instance.client
            .debugBookStop(sessionId: sid);
        stopped = result['stopped'] == true;
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _stopping = false;
        _lastAction = 'stop ok stopped=$stopped';
      });
      _showMessage('已停止');
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _stopping = false;
        _lastAction =
            'stop 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('停止调试失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _stopping = false;
        _lastAction = 'stop 失败 $error';
      });
      _showMessage('停止调试失败：$error');
    }
  }

  Future<void> _clear() async {
    setState(() {
      _events = <_DebugEntry>[];
      _startBuffer.clear();
      _lastAction = 'reset 请求中';
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .debugBookReset();
      final int cleared = _asInt(result['cleared']);
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'reset ok cleared=$cleared';
      });
      _showMessage('已清空本页日志');
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction =
            'reset 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('清空失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'reset 失败 $error';
      });
      _showMessage('清空失败：$error');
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

  List<_DebugEntry> _filteredEvents() {
    if (_filterIndex == 0) {
      return _events;
    }
    return _events.where((_DebugEntry entry) {
      if (_filterIndex == 1) {
        return entry.kind == _kKindMessage;
      }
      if (_filterIndex == 2) {
        return _isSourcePayloadKind(entry.kind);
      }
      return entry.kind == _kKindError;
    }).toList();
  }

  String _statusText() {
    if (_running) {
      return '运行中';
    }
    return _ended ? '已结束' : '未开始';
  }

  String _sourceLabel() {
    if (_sourceName.isNotEmpty) {
      return _sourceName;
    }
    if (_sourceUrl.isNotEmpty) {
      return _sourceUrl;
    }
    return '（未指定书源）';
  }

  String _emptyMessage() {
    if (_running) {
      return '等待调试事件…\n\n会话已建立，解析过程中的每条日志会实时出现在这里。';
    }
    return '暂无日志\n\n点底部「开始调试」：搜索填关键字；发现/详情填 URL；目录/正文填对应页 URL（自动加前缀）。';
  }

  String _readout() {
    final String source = _sourceUrl.isEmpty ? '-' : _sourceUrl;
    final String name = _sourceName.isEmpty ? '-' : _sourceName;
    final String query = _query.trim().isEmpty ? '-' : _query.trim();
    final String detail = _detail.isEmpty ? '' : ' · detail=$_detail';
    return 'debug.book · phase=$_phase · source=$source · name=$name'
        ' · target=${_kTargetKeys[_targetIndex]} · filter=${_kFilterKeys[_filterIndex]}'
        ' · query=$query · status=${_statusText()} · session=${_sessionId ?? '-'}'
        ' · events=${_events.length} · filtered=${_filteredEvents().length}'
        ' · $_lastAction$detail';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('bookSourceDebugBack'),
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('书源调试'),
        actions: <Widget>[
          TextButton(
            key: const Key('bookSourceDebugClear'),
            onPressed: _phase == 'ready' ? () => unawaited(_clear()) : null,
            child: const Text('清空'),
          ),
        ],
      ),
      body: _buildBody(context),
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
    final List<_DebugEntry> filtered = _filteredEvents();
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
                key: const Key('bookSourceDebugReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _sourceLabel(),
                      key: const Key('bookSourceDebugSource'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _statusText(),
                    key: const Key('bookSourceDebugStatus'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: _running ? scheme.primary : scheme.outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: <Widget>[
                  for (int i = 0; i < _kTargetLabels.length; i++)
                    FilterChip(
                      key: Key('bookSourceDebugTarget-${_kTargetKeys[i]}'),
                      label: Text(_kTargetLabels[i]),
                      selected: i == _targetIndex,
                      visualDensity: VisualDensity.compact,
                      onSelected: (bool value) {
                        setState(() {
                          _targetIndex = i;
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('bookSourceDebugQuery'),
                onChanged: (String value) {
                  setState(() {
                    _query = value;
                  });
                },
                decoration: const InputDecoration(
                  hintText: '关键字 / 详情 URL / 目录 URL / 正文 URL',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: <Widget>[
                  for (int i = 0; i < _kFilterLabels.length; i++)
                    FilterChip(
                      key: Key('bookSourceDebugFilter-${_kFilterKeys[i]}'),
                      label: Text(_kFilterLabels[i]),
                      selected: i == _filterIndex,
                      visualDensity: VisualDensity.compact,
                      onSelected: (bool value) {
                        setState(() {
                          _filterIndex = i;
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? EmptyState(
                  key: const Key('bookSourceDebugEmpty'),
                  icon: Icons.bug_report_outlined,
                  message: _emptyMessage(),
                )
              : _buildEventList(theme, filtered),
        ),
        _buildBottomBar(theme, scheme, filtered.length),
      ],
    );
  }

  Widget _buildEventList(ThemeData theme, List<_DebugEntry> filtered) {
    final ColorScheme scheme = theme.colorScheme;
    return ListView.separated(
      key: const Key('bookSourceDebugList'),
      itemCount: filtered.length,
      separatorBuilder: (BuildContext context, int index) =>
          const Divider(height: 1),
      itemBuilder: (BuildContext context, int index) {
        final _DebugEntry entry = filtered[index];
        final bool isError = entry.kind == _kKindError;
        return Padding(
          key: Key('bookSourceDebugEvent-$index'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 52,
                child: Text(
                  _kindText(entry.kind),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isError ? scheme.error : scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      entry.message,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _elapsedText(entry.elapsedMillis),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBottomBar(ThemeData theme, ColorScheme scheme, int count) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: <Widget>[
            FilledButton(
              key: const Key('bookSourceDebugStart'),
              onPressed: _starting ? null : () => unawaited(_start()),
              child: Text(_running ? '调试中…' : '开始调试'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: const Key('bookSourceDebugStop'),
              onPressed: _stopping || _starting
                  ? null
                  : () => unawaited(_stop()),
              child: const Text('停止'),
            ),
            const Spacer(),
            Text(
              '条目 $count',
              key: const Key('bookSourceDebugCount'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
