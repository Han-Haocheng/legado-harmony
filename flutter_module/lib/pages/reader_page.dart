// reader_page.dart —— 文本阅读器（issue #540 B2 批一 + 批二；命名路由 /reader，参数 = bookUrl 字符串）。
//
// 批一（已并 #547）：进度恢复 / 目录 / 章节导航 / 章节粒度进度上行 / 样式消费 / reader.progress 事件读数。
// 批二（本提交）：页级分页引擎 + 页级进度真实上报（还批一页级三参欠账）：
//   - 方案 a 纯 Dart 自绘分页（3c 探针证据与选择理由见 PR 正文）：TextPainter 按 viewport 高度
//     逐段测量、行级二分切片、贪心装页；翻页 = 左右 swipe + 点击左右缘；页码指示 + 读数行。
//   - style.get 22 字段参与排版：fontSize/lineHeight(倍数)/letterSpacing(fp 绝对字距)/
//     paragraphSpacing(行高×值/10)/pagePadding/textBold/textItalic/theme(0亮1暗2护眼选色)。
//   - 页级三参真实计算经 reader.progress.up 上报：chapterCurrentPage=0 基页索引(0..n-1)、
//     chapterTotalPages>=1、percentage=0..100（0 基页 + 百分比取整，渲染器自有语义，PR 正文登记）。
//   - 批一的纵向滚动实现整体删除（替换即删除，无第二模式并行）。
//
// 数据化句柄：readerChapterBanner / readerPageReadout / readerStyleReadout / readerPageView /
//   readerPageIndicator / btnReaderPrev / btnReaderNext / btnReaderToc / readerTocSheet /
//   readerTocItem<i>（设备点检断言面；分页正确性断言归 gate 批）。
// boot 门沿用 B1 口径：app.bootstrap.status ready 之前不调任何其它能力（BusHub.ensureConnected）。

import 'dart:async';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 目录抽屉行（chapters.list 投影：index/title/isVolume）。
class _TocEntry {
  const _TocEntry(this.index, this.title, this.isVolume);

  final int index;
  final String title;
  final bool isVolume;
}

/// 排版投影（reader.style.get 消费面；语义证据 .tmp-work/refs/b2-design.md §3）。
class _ReaderStyle {
  const _ReaderStyle({
    this.styleSelect = 0,
    this.fontSize = 18,
    this.lineHeight = 1.2,
    this.pagePadding = 16,
    this.showChapterTitle = true,
    this.textColor = '',
    this.textColorNight = '',
    this.textBold = false,
    this.textItalic = false,
    this.letterSpacing = 0.1,
    this.paragraphSpacing = 0,
    this.theme = 0,
  });

  factory _ReaderStyle.fromMap(Map<String, Object?> map) {
    int asInt(String key, int fallback) =>
        (map[key] is num) ? (map[key]! as num).toInt() : fallback;
    double asDouble(String key, double fallback) =>
        (map[key] is num) ? (map[key]! as num).toDouble() : fallback;
    bool asBool(String key, bool fallback) =>
        (map[key] is bool) ? map[key]! as bool : fallback;
    String asText(String key) => (map[key] is String) ? map[key]! as String : '';
    return _ReaderStyle(
      styleSelect: asInt('styleSelect', 0),
      fontSize: asInt('fontSize', 18),
      lineHeight: asDouble('lineHeight', 1.2),
      pagePadding: asInt('pagePadding', 16),
      showChapterTitle: asBool('showChapterTitle', true),
      textColor: asText('textColor'),
      textColorNight: asText('textColorNight'),
      textBold: asBool('textBold', false),
      textItalic: asBool('textItalic', false),
      letterSpacing: asDouble('letterSpacing', 0.1),
      paragraphSpacing: asDouble('paragraphSpacing', 0),
      theme: asInt('theme', 0),
    );
  }

  final int styleSelect;
  final int fontSize;
  final double lineHeight;
  final int pagePadding;
  final bool showChapterTitle;
  final String textColor;
  final String textColorNight;
  final bool textBold;
  final bool textItalic;
  final double letterSpacing;
  final double paragraphSpacing;
  final int theme;

  /// theme=ReadTheme：0=LIGHT / 1=DARK / 2=EYE（Constants.ets:16-20）；1 走夜间色，0/2 白天色。
  bool get isNight => theme == 1;

  /// 段距（逻辑 px）= 行高 px × paragraphSpacing / 10（ReaderParagraphStyleFactory.ets:154-155 同式）。
  double paragraphGap() => fontSize * lineHeight * paragraphSpacing / 10;
}

/// 分页装订单元：一段正文切片（通常是排版后的一行）或标题行或段间距。
class _PageItem {
  const _PageItem.text(this.text, this.height) : isTitle = false, isGap = false;
  const _PageItem.title(this.text, this.height) : isTitle = true, isGap = false;
  const _PageItem.gap(this.height)
      : text = '',
        isTitle = false,
        isGap = true;

  final String text;
  final double height;
  final bool isTitle;
  final bool isGap;
}

/// 一页内容（按序渲染的装订单元）。
class _PagedPage {
  const _PagedPage(this.items);

  final List<_PageItem> items;
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
}

/// 分页请求载荷（compute() isolate 序列化边界；字段见 _paginateChapter）。
/// 只送标量 textScaleFactor：MediaQuery 的 SystemTextScaler 持有 PlatformDispatcher
/// 原生单例，直接跨 isolate 发送会抛 Illegal argument in isolate message。
class _PaginateRequest {
  const _PaginateRequest({
    required this.title,
    required this.body,
    required this.width,
    required this.height,
    required this.bodyStyle,
    required this.titleStyle,
    required this.textScaleFactor,
    required this.gap,
    required this.showChapterTitle,
  });

  final String title;
  final String body;
  final double width;
  final double height;
  final TextStyle bodyStyle;
  final TextStyle titleStyle;
  final double textScaleFactor;
  final double gap;
  final bool showChapterTitle;
}

/// 分页引擎（方案 a）顶层化（原 _paginate）：逐段 TextPainter 测量；超页段按行切片
/// （行起点经 getPositionForOffset 反查，行高取 lineMetrics 实测值）；贪心装页。
/// 空输入/零视口给单空页（保持 chapterTotalPages>=1 口径）。在 compute() isolate 中运行。
List<_PagedPage> _paginateChapter(_PaginateRequest req) {
  final double width = req.width;
  final double height = req.height;
  final TextStyle bodyStyle = req.bodyStyle;
  final TextStyle titleStyle = req.titleStyle;
  final TextScaler scaler = TextScaler.linear(req.textScaleFactor);
  if (width <= 0 || height <= 0) {
    return <_PagedPage>[const _PagedPage(<_PageItem>[])];
  }
  final List<_PageItem> items = <_PageItem>[];
  final String title = req.title;
  final String body = req.body;
  if (req.showChapterTitle && title.isNotEmpty) {
    items.add(_PageItem.title(title, _measureHeightAt(title, titleStyle, width, scaler)));
  }
  final double gap = req.gap;
  for (final String paragraph in body.split('\n')) {
    if (paragraph.isEmpty) {
      items.add(_PageItem.gap(gap));
      continue;
    }
    items.addAll(_paragraphItemsAt(paragraph, bodyStyle, width, scaler));
    items.add(_PageItem.gap(gap));
  }
  // 贪心装页：页首 gap 丢弃；页尾 gap 在换页时回退。
  final List<_PagedPage> pages = <_PagedPage>[];
  List<_PageItem> current = <_PageItem>[];
  double used = 0;
  for (final _PageItem item in items) {
    if (item.isGap && current.isEmpty) {
      continue;
    }
    if (used + item.height > height && current.isNotEmpty) {
      while (current.isNotEmpty && current.last.isGap) {
        current.removeLast();
      }
      if (current.isNotEmpty) {
        pages.add(_PagedPage(current));
      }
      current = <_PageItem>[];
      used = 0;
      if (item.isGap) {
        continue;
      }
    }
    current.add(item);
    used += item.height;
  }
  while (current.isNotEmpty && current.last.isGap) {
    current.removeLast();
  }
  if (current.isNotEmpty) {
    pages.add(_PagedPage(current));
  }
  if (pages.isEmpty) {
    pages.add(const _PagedPage(<_PageItem>[]));
  }
  return pages;
}

double _measureHeightAt(String text, TextStyle style, double width, TextScaler scaler) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  );
  try {
    painter.layout(maxWidth: width);
    return painter.height;
  } finally {
    painter.dispose();
  }
}

/// 一段正文 -> 行级装订单元列表（行高 = lineMetrics 实测；行起点经 getPositionForOffset
/// 反查后切片，保证渲染切片宽度行为与测量一致）。
List<_PageItem> _paragraphItemsAt(
    String paragraph, TextStyle style, double width, TextScaler scaler) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: paragraph, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  );
  try {
    painter.layout(maxWidth: width);
    final List<LineMetrics> metrics = painter.computeLineMetrics();
    final List<_PageItem> out = <_PageItem>[];
    if (metrics.length <= 1) {
      out.add(_PageItem.text(paragraph, painter.height));
      return out;
    }
    final List<int> starts = <int>[];
    for (final LineMetrics line in metrics) {
      final TextPosition pos =
          painter.getPositionForOffset(Offset(0, line.baseline - line.height / 2));
      starts.add(pos.offset.clamp(0, paragraph.length));
    }
    for (int i = 0; i < metrics.length; i++) {
      final int start = starts[i];
      final int end = i + 1 < starts.length ? starts[i + 1] : paragraph.length;
      if (end <= start) {
        continue;
      }
      final String slice = paragraph.substring(start, end).trimRight();
      if (slice.isEmpty) {
        continue;
      }
      out.add(_PageItem.text(slice, metrics[i].height));
    }
    return out;
  } finally {
    painter.dispose();
  }
}

class _ReaderPageState extends State<ReaderPage> {
  String _phase = 'booting';
  String _detail = '';
  String _bookUrl = '';
  bool _booted = false;

  // 进度恢复值（progress.get）：chapterPos 全页保持恢复值上行（不伪造页内位置）。
  int _index = 0;
  int _pos = 0;
  int _chapterCount = 0;
  int _restoredCount = -1;

  Map<String, Object?>? _content;
  List<_TocEntry> _toc = const <_TocEntry>[];
  _ReaderStyle _style = const _ReaderStyle();

  // 分页状态（批二）：pages 与页指针；_pagesKey 记录当前有效排页的布局键（变更即重排）。
  List<_PagedPage> _pages = const <_PagedPage>[];
  int _page = 0; // 0 基
  /// compute 重排的失效/去重标记（#527 前端质量批）。
  bool _pagesValid = false;
  String? _pagesKey;
  String? _pendingKey;
  String? _paginateError;
  BusException? _error;
  bool _skippedVolume = false;
  bool _loadingChapter = false;

  bool _lastUpPersisted = false;
  bool _lastUpPublished = false;
  bool _exitUpFired = false;
  int _progressEvents = 0;
  StreamSubscription<BusEvent>? _sub;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    _bookUrl = args is String ? args : '';
    _booted = true;
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    // 退出页上行（fire-and-forget：dispose 不能 await）；页级三参带最后已知值。
    if (_bookUrl.isNotEmpty && _content != null && !_exitUpFired) {
      _exitUpFired = true;
      unawaited(BusHub.instance.client.readerProgressUp(
        bookUrl: _bookUrl,
        chapterIndex: _index < 0 ? 0 : _index,
        chapterPos: _pos < 0 ? 0 : _pos,
        chapterTitle: _chapterTitleOf(_index),
        chapterCurrentPage: _page < 0 ? 0 : _page,
        chapterTotalPages: _totalPages,
        percentage: _percentageOf(),
      ));
    }
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    await hub.ensureConnected(onPhase: (String phase, String detail) {
      if (mounted) {
        setState(() {
          _phase = phase;
          _detail = detail;
        });
      }
    });
    if (hub.phase != 'ready') {
      if (mounted) {
        setState(() {
          _phase = hub.phase;
          _detail = hub.detail;
        });
      }
      return;
    }
    try {
      await hub.ensureSubscribed();
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _detail = 'subscribe failed: $error';
        });
      }
    }
    await _sub?.cancel();
    _sub = hub.events.listen((BusEvent event) {
      if (event.topic == 'reader.progress' &&
          (event.payload['bookUrl'] as String?) == _bookUrl &&
          mounted) {
        setState(() {
          _progressEvents += 1;
        });
      }
    });
    await _loadAll();
  }

  Future<void> _loadAll() async {
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> progress =
          await bus.readerProgressGet(bookUrl: _bookUrl);
      final int restored = ((progress['durChapterIndex'] as num?) ?? 0).toInt();
      final int restoredPos = ((progress['durChapterPos'] as num?) ?? 0).toInt();
      final int restoredCount = ((progress['chapterCount'] as num?) ?? 0).toInt();
      final Map<String, Object?> chapters =
          await bus.readerChaptersList(bookUrl: _bookUrl);
      final List<Map<String, Object?>> rows =
          BusClient.asMapList(chapters['chapters']);
      final List<_TocEntry> toc = rows
          .map((Map<String, Object?> row) => _TocEntry(
              ((row['index'] as num?) ?? 0).toInt(),
              (row['title'] as String?) ?? '',
              (row['isVolume'] as bool?) ?? false))
          .toList();
      final Map<String, Object?> style = await bus.readerStyleGet();
      if (!mounted) {
        return;
      }
      setState(() {
        _index = restored < 0 ? 0 : restored;
        _pos = restoredPos < 0 ? 0 : restoredPos;
        _chapterCount = toc.length;
        _restoredCount = restoredCount;
        _toc = toc;
        _style = _ReaderStyle.fromMap(style);
        _pages = const <_PagedPage>[];
        _pagesValid = false;
        _pagesKey = null;
        _pendingKey = null;
        _paginateError = null;
        _error = null;
        _page = 0;
        _phase = 'ready';
      });
      await _loadChapter(_index);
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _phase = 'bus-error';
          _detail = error.toString();
          _error = error;
        });
      }
    }
  }

  Future<void> _loadChapter(int index) async {
    if (_loadingChapter || index < 0) {
      return;
    }
    _loadingChapter = true;
    if (mounted) {
      setState(() {});
    }
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> chapter = await bus.readerChapterContent(
        bookUrl: _bookUrl,
        index: index,
        processed: true,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _content = chapter;
        _index = ((chapter['index'] as num?) ?? index).toInt();
        _chapterCount =
            ((chapter['chapterCount'] as num?) ?? _chapterCount).toInt();
        _skippedVolume = false;
        _pages = const <_PagedPage>[];
        _pagesValid = false;
        _pagesKey = null;
        _pendingKey = null;
        _paginateError = null;
        _error = null;
        _page = 0;
      });
      await _uploadProgress();
    } on BusException catch (error) {
      final bool volumeSkip = error.message.contains('不适用于卷');
      if (volumeSkip && index + 1 < _chapterCount) {
        if (mounted) {
          setState(() {
            _skippedVolume = true;
          });
        }
        await _loadChapter(index + 1);
        return;
      }
      if (mounted) {
        setState(() {
          _phase = 'bus-error';
          _detail = error.toString();
          _error = error;
        });
      }
    } finally {
      _loadingChapter = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  /// 进度上行：章节字段 + 页级三参（真实计算值，见文件头口径；后端要求章节字段非负）。
  Future<void> _uploadProgress() async {
    try {
      final Map<String, Object?> up =
          await BusHub.instance.client.readerProgressUp(
        bookUrl: _bookUrl,
        chapterIndex: _index < 0 ? 0 : _index,
        chapterPos: _pos < 0 ? 0 : _pos,
        chapterTitle: _chapterTitleOf(_index),
        chapterCurrentPage: _page < 0 ? 0 : _page,
        chapterTotalPages: _totalPages,
        percentage: _percentageOf(),
      );
      if (mounted) {
        setState(() {
          _lastUpPersisted = (up['persisted'] as bool?) ?? false;
          _lastUpPublished = (up['published'] as bool?) ?? false;
        });
      }
    } on BusException {
      // 上行失败不阻塞渲染；读数行 persisted=false 即断言面。
    }
  }

  /// chapterTotalPages 契约 ≥1：compute 回填前按 1 上报（回填后自动重报真实页数）。
  int get _totalPages => _pages.isEmpty ? 1 : _pages.length;

  int _percentageOf() {
    final int total = _pages.length;
    if (total <= 0) {
      return 0;
    }
    return (((_page + 1) / total) * 100).round().clamp(0, 100);
  }

  String _chapterTitleOf(int index) {
    for (final _TocEntry entry in _toc) {
      if (entry.index == index) {
        return entry.title;
      }
    }
    return (_content?['title'] as String?) ?? '';
  }

  void _goChapter(int index) {
    if (index < 0 || (_chapterCount > 0 && index >= _chapterCount)) {
      return;
    }
    unawaited(_loadChapter(index));
  }

  void _turnPage(int delta) {
    final int next = _page + delta;
    if (next < 0 || next >= _pages.length) {
      return;
    }
    setState(() {
      _page = next;
    });
    unawaited(_uploadProgress());
  }

  Color? _colorOf(String hex) {
    if (hex.length != 7 || !hex.startsWith('#')) {
      return null;
    }
    final int? value = int.tryParse(hex.substring(1), radix: 16);
    if (value == null) {
      return null;
    }
    return Color(0xFF000000 | value);
  }

  TextStyle _bodyStyle(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color? parsed =
        _colorOf(_style.isNight ? _style.textColorNight : _style.textColor);
    return theme.textTheme.bodyLarge!.copyWith(
      fontSize: _style.fontSize.toDouble(),
      height: _style.lineHeight,
      letterSpacing: _style.letterSpacing,
      color: parsed,
      fontWeight: _style.textBold ? FontWeight.bold : null,
      fontStyle: _style.textItalic ? FontStyle.italic : null,
    );
  }

  /// 视口/字号缩放/样式/内容未变时复用已排页；否则调度 compute isolate 重排（异步）。
  /// 重排期间返回旧排页或空列表（build 端 _pages.isEmpty 时渲染占位），防大书在
  /// root isolate build/layout 期同步重排卡帧（#527 前端质量批）。
  List<_PagedPage> _ensurePages(
      double width, double height, TextStyle bodyStyle, TextStyle titleStyle,
      TextScaler scaler) {
    final String key = _layoutKey(width, height, scaler);
    if (_pagesValid && _pagesKey == key) {
      return _pages;
    }
    unawaited(_scheduleRepaginate(key, width, height, bodyStyle, titleStyle, scaler));
    return _pages;
  }

  /// 跨 isolate 只传标量缩放因子：SystemTextScaler 持有 PlatformDispatcher，
  /// 原生单例不可作为 isolate 消息发送；isolate 内按同一因子重建 TextScaler.linear。
  double _textScaleFactorOf(TextScaler scaler) {
    final double factor = scaler.scale(10.0) / 10.0;
    return factor.isFinite ? factor : 1.0;
  }

  /// 布局键：内容标识 + 视口 + 字号缩放 + 影响分页的样式字段（色值不影响分页，不入键）。
  String _layoutKey(double width, double height, TextScaler scaler) =>
      '$_index-${_content?['title'] ?? ''}:'
      '${(_content?['content'] as String?)?.length ?? 0}:'
      '${width.round()}x${height.round()}:s${_textScaleFactorOf(scaler).toStringAsFixed(2)}:'
      '${_style.fontSize}:${_style.lineHeight}:${_style.letterSpacing}:'
      '${_style.paragraphSpacing}:${_style.pagePadding}:${_style.textBold}:'
      '${_style.textItalic}:${_style.showChapterTitle}';

  /// compute() isolate 重排调度（同 key 去重；完成回填 _pages 并标记 _pagesValid）。
  Future<void> _scheduleRepaginate(String key, double width, double height,
      TextStyle bodyStyle, TextStyle titleStyle, TextScaler scaler) async {
    if (_pendingKey == key) {
      return;
    }
    _pendingKey = key;
    try {
      final List<_PagedPage> pages = await compute(
        _paginateChapter,
        _PaginateRequest(
          title: (_content?['title'] as String?) ?? '',
          body: (_content?['content'] as String?) ?? '',
          width: width,
          height: height,
          bodyStyle: bodyStyle,
          titleStyle: titleStyle,
          textScaleFactor: _textScaleFactorOf(scaler),
          gap: _style.paragraphGap(),
          showChapterTitle: _style.showChapterTitle,
        ),
      );
      if (!mounted || _pendingKey != key) {
        return;
      }
      final int previousTotal = _pages.length;
      final int previousPage = _page;
      setState(() {
        _pages = pages;
        _pagesKey = key;
        _pagesValid = true;
        _paginateError = null;
        if (_page >= pages.length) {
          _page = 0;
        }
      });
      if (previousTotal != pages.length || previousPage != _page) {
        unawaited(_uploadProgress());
      }
    } catch (error) {
      if (!mounted || _pendingKey != key) {
        return;
      }
      setState(() {
        _paginateError = error.toString();
      });
    }
  }

  /// 重排失败后的显式重试：清 dedupe/valid 标记并在下一帧重新调度。
  void _retryRepaginate() {
    setState(() {
      _pendingKey = null;
      _paginateError = null;
      _pagesValid = false;
      _pagesKey = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_phase != 'ready') {
      final bool failed = _phase == 'bus-error' || _phase == 'boot-timeout';
      return Scaffold(
        appBar: AppBar(title: const Text('阅读器')),
        body: failed
            ? ErrorView(
                message: _detail.isEmpty ? '阅读器加载失败' : _detail,
                error: _error,
                onRetry: () {
                  setState(() {
                    _phase = 'booting';
                    _detail = '';
                    _error = null;
                  });
                  unawaited(_boot());
                },
              )
            : LoadingView(
                label: _detail.isEmpty
                    ? 'boot gate: $_phase'
                    : 'boot gate: $_phase · $_detail',
              ),
      );
    }
    final String title = _chapterTitleOf(_index);
    final bool hasPrevChapter = _index > 0;
    final bool hasNextChapter =
        _chapterCount <= 0 || _index + 1 < _chapterCount;
    final String readout = 'phase=ready chapter=$_index/$_chapterCount pos=$_pos'
        ' page=$_page/${_pages.length} restCount=$_restoredCount'
        ' skip=$_skippedVolume up=$_lastUpPersisted pub=$_lastUpPublished'
        ' exit=$_exitUpFired ev=$_progressEvents';
    final String styleReadout = 'style=${_style.styleSelect} fs=${_style.fontSize}'
        ' lh=${_style.lineHeight} ls=${_style.letterSpacing}'
        ' ps=${_style.paragraphSpacing} pad=${_style.pagePadding}'
        ' theme=${_style.theme} bold=${_style.textBold}'
        ' italic=${_style.textItalic} sct=${_style.showChapterTitle}';
    return Scaffold(
      appBar: AppBar(
        title: Text(title.isEmpty ? '阅读器' : title),
        actions: <Widget>[
          IconButton(
            key: const Key('btnReaderToc'),
            icon: const Icon(Icons.menu_book_outlined),
            tooltip: '目录（reader.chapters.list）',
            onPressed: () => unawaited(_openToc()),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double pad = _style.pagePadding.toDouble();
            final double width = (constraints.maxWidth - pad * 2).clamp(0, double.infinity);
            final double height = (constraints.maxHeight - pad * 2).clamp(0, double.infinity);
            final TextStyle bodyStyle = _bodyStyle(context);
            final TextStyle titleStyle =
                Theme.of(context).textTheme.titleLarge!;
            final TextScaler scaler = MediaQuery.textScalerOf(context);
            final List<_PagedPage> pages =
                _ensurePages(width, height, bodyStyle, titleStyle, scaler);
            if (pages.isEmpty) {
              // compute 重排进行中 / 失败：占位防空列表下标越界（排版完成后回填）。
              if (_paginateError != null) {
                return ErrorView(
                  message: '分页失败：$_paginateError',
                  onRetry: _retryRepaginate,
                );
              }
              return GestureDetector(
                key: const Key('readerPageView'),
                behavior: HitTestBehavior.opaque,
                child: LoadingView(label: '正在排版…'),
              );
            }
            final _PagedPage page = pages[_page.clamp(0, pages.length - 1)];
            final List<Widget> children = <Widget>[];
            for (final _PageItem item in page.items) {
              if (item.isGap) {
                children.add(SizedBox(height: item.height));
              } else if (item.isTitle) {
                children.add(Text(item.text, style: titleStyle));
              } else {
                children.add(Text(item.text, style: bodyStyle));
              }
            }
            return GestureDetector(
              key: const Key('readerPageView'),
              behavior: HitTestBehavior.opaque,
              onHorizontalDragEnd: (DragEndDetails details) {
                final double v = details.primaryVelocity ?? 0;
                if (v < -200) {
                  _turnPage(1);
                } else if (v > 200) {
                  _turnPage(-1);
                }
              },
              onTapUp: (TapUpDetails details) {
                final double dx = details.localPosition.dx;
                final double w = constraints.maxWidth;
                if (dx < w / 3) {
                  _turnPage(-1);
                } else if (dx > w * 2 / 3) {
                  _turnPage(1);
                }
              },
              child: Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '第 ${_index + 1}/$_chapterCount 章${_skippedVolume ? ' · 卷章跳过' : ''}',
                key: const Key('readerChapterBanner'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Text(readout,
                  key: const Key('readerPageReadout'),
                  style: Theme.of(context).textTheme.bodySmall),
              Text(styleReadout,
                  key: const Key('readerStyleReadout'),
                  style: Theme.of(context).textTheme.bodySmall),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.tonal(
                      key: const Key('btnReaderPrev'),
                      onPressed: hasPrevChapter
                          ? () => unawaited(_loadChapter(_index - 1))
                          : null,
                      child: const Text('上一章'),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      '${_pages.isEmpty ? 0 : _page + 1}/${_pages.length}',
                      key: const Key('readerPageIndicator'),
                    ),
                  ),
                  Expanded(
                    child: FilledButton.tonal(
                      key: const Key('btnReaderNext'),
                      onPressed: hasNextChapter
                          ? () => unawaited(_loadChapter(_index + 1))
                          : null,
                      child: const Text('下一章'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 目录抽屉（chapters.list 全量懒加载；当前章高亮；卷章=不可跳 header 行）。
  Future<void> _openToc() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          builder: (BuildContext sheetInner, ScrollController controller) {
            return Column(
              key: const Key('readerTocSheet'),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text('目录（$_chapterCount 章）',
                      style: Theme.of(sheetInner).textTheme.titleMedium),
                ),
                Expanded(
                  child: _toc.isEmpty
                      ? const EmptyState(
                          icon: Icons.menu_book_outlined,
                          message: '目录为空',
                        )
                      : ListView.builder(
                          controller: controller,
                          // >500 章按可见窗口分段懒构建（不一次性建全量 ListTile）。
                          addAutomaticKeepAlives: false,
                          itemCount: _toc.length,
                          itemBuilder: (BuildContext itemContext, int i) {
                      final _TocEntry entry = _toc[i];
                      final bool current = entry.index == _index;
                      return ListTile(
                        key: Key('readerTocItem${entry.index}'),
                        dense: true,
                        selected: current,
                        enabled: !entry.isVolume,
                        title: Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: entry.isVolume
                              ? Theme.of(sheetInner).textTheme.titleSmall
                              : Theme.of(sheetInner).textTheme.bodyMedium,
                        ),
                        onTap: entry.isVolume
                            ? null
                            : () {
                                Navigator.of(itemContext).pop();
                                _goChapter(entry.index);
                              },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
