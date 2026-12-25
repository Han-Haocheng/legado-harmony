// reader_page.dart —— 文本阅读器（issue #540 B2 批一；命名路由 /reader，页面参数 = bookUrl 字符串）。
//
// 批一范围 = 文本渲染闭环（纵向滚动；排版/翻页引擎在批二另派，不引第三方库）：
//   1. 打开流程：reader.progress.get 恢复进度 → reader.chapters.list 目录 →
//      reader.chapter.content(processed=true) 渲染正文（canonical 处理链，ReaderMethods.ets:86-99）。
//   2. 章节导航：上一章/下一章按钮 + 目录抽屉（chapters.list 全量，点章跳转，当前章高亮；
//      isVolume 卷章为不可跳 header 行——卷无正文，reader.chapter.content(processed=true) 对卷抛错，
//      ReaderMethods.ets:114）。
//   3. 进度上行：章节切换 / 退出页 reader.progress.up（章节粒度：chapterIndex/chapterPos
//      取 progress.get 恢复值或 0——纵向滚动无页码语义，不伪造页级三参，批二排版器再接）。
//   4. 样式消费：reader.style.get 字段映射 TextStyle（语义证据 .tmp-work/refs/b2-design.md §3：
//      fontSize=fp、lineHeight=行高倍数、letterSpacing=fp 绝对字距、paragraphSpacing=行高×值/10、
//      theme=ReadTheme 0亮/1暗/2护眼）。styleSelect 等全局态只读展示。
//   5. 事件消费：reader.progress 下行 → readerPageReadout 读数行（bus_hub kBusTopics 本批已补第 15 类）。
//
// 数据化句柄：readerChapterBanner / readerPageReadout / readerStyleReadout / readerContent /
//   readerChapterTitle / btnReaderPrev / btnReaderNext / btnReaderToc / readerTocSheet /
//   readerTocItem<i>（设备点检断言面）。
// boot 门沿用 B1 口径：app.bootstrap.status ready 之前不调任何其它能力（BusHub.ensureConnected）。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/error_view.dart';

/// 目录抽屉行（chapters.list 投影：index/title/isVolume）。
class _TocEntry {
  const _TocEntry(this.index, this.title, this.isVolume);

  final int index;
  final String title;
  final bool isVolume;
}

/// 排版投影（reader.style.get 消费面；只列映射进 TextStyle 的字段，语义见文件头 §4）。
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

  /// reader.style.get 信封 -> 投影；字段名与信封逐一同名（不发明），缺失走默认（防御性，
  /// 不改信封语义；解析读数见 readerStyleReadout）。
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
}

class ReaderPage extends StatefulWidget {
  const ReaderPage({super.key});

  @override
  State<ReaderPage> createState() => _ReaderPageState();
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
  int _restoredCount = -1; // progress.get 的 chapterCount（与 chapters.list count 对账用）

  Map<String, Object?>? _content; // reader.chapter.content 回包
  List<_TocEntry> _toc = const <_TocEntry>[];
  _ReaderStyle _style = const _ReaderStyle();

  bool _loadingChapter = false; // 章节切换进行中（乐观 index 串行化）
  bool _skippedVolume = false; // 卷章+processed 抛错后跳下一章的登记

  // 上行与事件读数（readerPageReadout 断言面）。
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
    // 命名路由参数：Navigator.pushNamed('/reader', arguments: <bookUrl 字符串>)。
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    _bookUrl = args is String ? args : '';
    _booted = true;
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    // 退出页上行（fire-and-forget：dispose 不能 await；上行幂等且后端落库即持久）。
    if (_bookUrl.isNotEmpty && _content != null && !_exitUpFired) {
      _exitUpFired = true;
      unawaited(BusHub.instance.client.readerProgressUp(
        bookUrl: _bookUrl,
        chapterIndex: _index < 0 ? 0 : _index,
        chapterPos: _pos < 0 ? 0 : _pos,
        chapterTitle: _chapterTitleOf(_index),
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
    // 重入防重复监听（旧订阅先取消；BusHub.events 是 broadcast 流，多订阅会重复计数）。
    await _sub?.cancel();
    _sub = hub.events.listen((BusEvent event) {
      if (event.topic == 'reader.progress' &&
          (event.payload['bookUrl'] as String?) == _bookUrl &&
          mounted) {
        // 本页自己是上行源；事件只进读数行（无重放语义，BusSubscriptions 口径）。
        setState(() {
          _progressEvents += 1;
        });
      }
    });
    await _loadAll();
  }

  /// 打开流程三步：progress.get → chapters.list → chapter.content(processed=true)。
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
        _chapterCount = toc.length; // 以 chapters.list count 为准（两信封无事务一致性）
        _restoredCount = restoredCount;
        _toc = toc;
        _style = _ReaderStyle.fromMap(style);
        _phase = 'ready';
      });
      await _loadChapter(_index);
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _phase = 'bus-error';
          _detail = error.toString();
        });
      }
    }
  }

  /// 拉正文（乐观 index 串行化：进行中标志防连点乱序；卷章+processed 抛错=契约语义
  /// 「卷不适用」（ReaderMethods.ets:114），catch 后跳下一章并登记 skippedVolume）。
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
        });
      }
    } finally {
      _loadingChapter = false;
      if (mounted) {
        setState(() {});
      }
    }
  }

  /// 进度上行（章节粒度）：chapterIndex/chapterPos 钳非负（后端 ReaderMethods.ets:180-186
  /// 要求非负）；页级三参本批恒 null（勿伪造页码）。
  Future<void> _uploadProgress() async {
    try {
      final Map<String, Object?> up =
          await BusHub.instance.client.readerProgressUp(
        bookUrl: _bookUrl,
        chapterIndex: _index < 0 ? 0 : _index,
        chapterPos: _pos < 0 ? 0 : _pos,
        chapterTitle: _chapterTitleOf(_index),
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

  String _chapterTitleOf(int index) {
    for (final _TocEntry entry in _toc) {
      if (entry.index == index) {
        return entry.title;
      }
    }
    return (_content?['title'] as String?) ?? '';
  }

  /// 跳章（只拉正文；抽屉关闭由抽屉侧自己 pop，本方法不碰 Navigator，避免误退页面）。
  void _goChapter(int index) {
    if (index < 0 || (_chapterCount > 0 && index >= _chapterCount)) {
      return;
    }
    unawaited(_loadChapter(index));
  }

  /// '#RRGGBB' -> Color；非 6 位纯 hex 回退 null（防御性：后端类型 string 无枚举约束，
  /// 不改信封；回退走 Theme 正常色，读数行无该色即未命中）。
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

  @override
  Widget build(BuildContext context) {
    if (_phase != 'ready') {
      // boot 门 / 错误态：ErrorView 承载（重试 = _boot 重入，与 book_page 同口径）。
      final bool failed = _phase == 'bus-error' || _phase == 'boot-timeout';
      return Scaffold(
        appBar: AppBar(title: const Text('阅读器')),
        body: failed
            ? ErrorView(
                message: _detail.isEmpty ? '阅读器加载失败' : _detail,
                onRetry: () {
                  setState(() { _phase = 'booting'; });
                  unawaited(_boot());
                },
              )
            : Center(child: Text('boot gate: $_phase · $_detail')),
      );
    }
    final Map<String, Object?> chapter = _content ?? const <String, Object?>{};
    final String title = (chapter['title'] as String?) ?? '';
    final String body = (chapter['content'] as String?) ?? '';
    final List<Widget> paragraphs = <Widget>[];
    final double paragraphGap =
        _style.fontSize * _style.lineHeight * _style.paragraphSpacing / 10;
    for (final String line in body.split('\n')) {
      if (line.isEmpty) {
        paragraphs.add(SizedBox(height: paragraphGap));
      } else {
        paragraphs.add(
          Text(line, style: _bodyStyle(context), textAlign: TextAlign.start),
        );
      }
    }
    final bool hasPrev = _index > 0;
    final bool hasNext = _chapterCount <= 0 || _index + 1 < _chapterCount;
    final String readout = 'phase=ready chapter=$_index/$_chapterCount pos=$_pos'
        ' restCount=$_restoredCount skip=$_skippedVolume'
        ' up=$_lastUpPersisted pub=$_lastUpPublished'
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
        child: SingleChildScrollView(
          key: const Key('readerContent'),
          padding: EdgeInsets.all(_style.pagePadding.toDouble()),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '第 ${_index + 1}/$_chapterCount 章${_skippedVolume ? ' · 卷章跳过' : ''}',
                key: const Key('readerChapterBanner'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              if (_style.showChapterTitle && title.isNotEmpty)
                Text(title,
                    key: const Key('readerChapterTitle'),
                    style: Theme.of(context).textTheme.titleLarge),
              if (_style.showChapterTitle && title.isNotEmpty)
                const SizedBox(height: 8),
              ...paragraphs,
              const SizedBox(height: 12),
              Text(readout,
                  key: const Key('readerPageReadout'),
                  style: Theme.of(context).textTheme.bodySmall),
              Text(styleReadout,
                  key: const Key('readerStyleReadout'),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.tonal(
                  key: const Key('btnReaderPrev'),
                  onPressed:
                      hasPrev ? () => unawaited(_loadChapter(_index - 1)) : null,
                  child: const Text('上一章'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonal(
                  key: const Key('btnReaderNext'),
                  onPressed:
                      hasNext ? () => unawaited(_loadChapter(_index + 1)) : null,
                  child: const Text('下一章'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 目录抽屉（chapters.list 全量懒加载；当前章高亮；卷章=不可跳 header 行；
  /// 点章 = 先 pop 抽屉再跳章）。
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
                  child: ListView.builder(
                    controller: controller,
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
