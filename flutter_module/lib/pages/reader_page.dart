// reader_page.dart —— 文本阅读器（issue #540 B2 批一 + 批二；命名路由 /reader，参数 = bookUrl 字符串
// 或 Map{bookUrl, chapterIndex}（#527 书内搜索跳章；chapterIndex >= 0 = 指定起始章，-1/缺省 = 按库里进度）。
//
// 批一（已并 #547）：进度恢复 / 目录 / 章节导航 / 章节粒度进度上行 / 样式消费 / reader.progress 事件读数。
// 批二（已并 #574）：页级分页引擎 + 页级进度真实上报（还批一页级三参欠账）：
//   - 方案 a 纯 Dart 自绘分页（3c 探针证据与选择理由见 PR 正文）：TextPainter 按 viewport 高度
//     逐段测量、行级二分切片、贪心装页；翻页 = 左右 swipe + 点击左右缘；页码指示 + 读数行。
//   - style.get 22 字段参与排版：fontSize/lineHeight(倍数)/letterSpacing(fp 绝对字距)/
//     paragraphSpacing(行高×值/10)/pagePadding/textBold/textItalic/theme(0亮1暗2护眼选色)。
//   - 页级三参真实计算经 reader.progress.up 上报：chapterCurrentPage=0 基页索引(0..n-1)、
//     chapterTotalPages>=1、percentage=0..100（0 基页 + 百分比取整，渲染器自有语义，PR 正文登记）。
//   - 批一的纵向滚动实现整体删除（替换即删除，无第二模式并行）。
//
// 数据化句柄：readerChapterBanner / readerPageReadout / readerStyleReadout / readerPageView /
//   readerPageIndicator / btnReaderPrev / btnReaderNext / btnReaderToc / btnReaderReadAloud /
//   readerTocSheet / readerTocItem<i>（设备点检断言面；分页正确性断言归 gate 批）。
// 批五（#733 O-R4-4）：AppBar 朗读入口 btnReaderReadAloud → 命名路由 /book/readaloud
//   （arguments = Map{bookUrl, autoPlay:false}；reader 无 bookTitle，不传）。
// 批三（已并 #586）：阅读器样式调节面板（btnReaderStyle 进入 → reader.style.get 初值 →
//   面板只把改动字段组成 patch → reader.style.set → 回包全量写回 _style，布局键变化触发重排；
//   句柄：readerStylePanel / style* 控件 / btnReaderStyleApply / readerStylePanelReadout /
//   readerStylePanelError / readerStyleReadout（含 persisted 读数））。
// 批四（本提交，#527）：样式字段落地补全（批三未验证项清零）：
//   - 页眉 / 页脚真实渲染：页眉 = 章节标题（受 showChapterTitle 语义门控，titleMode==2 隐藏），
//     页脚 = 页码 + 进度百分比；字号分别取契约读回的 headerFontSize / footerFontSize。
//     提示行与正文区分离（同 ArkTS ReaderView.tipRow：正文视口之外），分页高度扣除提示行占高，
//     不叠在正文上、不改点击三分区 / 横向滑动命中（GestureDetector 仍包整页）。句柄：
//     readerPageHeader / readerPageFooter（无内容时不渲染，不留空占位）。
//   - 翻页动画：pageAnim（0..8，上游 constant/PageAnim.kt）/ pageAnimSpeed（0..3 → 240/300/360/540ms）
//     接入 _turnPage 过渡；各档映射见 _PageTurnKind 注释，5=无动画与未知值瞬时切换。
//   - textFont / titleFont：上游是字体文件路径（fontPath，见 LegacyReaderPaginationStyleFactory），
//     Flutter 侧无字体文件读取契约 → 不接（已知缺口，PR 登记，不硬造）。
// #608 修复：分页引擎原先经 compute() 放进后台 isolate 调 TextPainter，运行时必抛
//   「UI actions are only available on root isolate.」（分页失败 page=0/0）。现改方案 a：
//   分页整体回到 root isolate 执行，按时间预算分片、片间 await 一帧再继续（让帧保响应，
//   避免长章节一次性占满帧预算）；方案 b（自算行高/切行）需复刻 dart:ui 断行，无法与
//   TextPainter 逐像素一致，风险高不选。载荷仍走 _PaginateRequest + 标量缩放因子 /
//   TextScaler.linear 重建，布局键/回填/页眉页脚/翻页/进度口径不变。
// #802 修复（D-R8-1）：_loadChapter 曾在 catch「不适用于卷」后递归 _loadChapter(index+1)，
//   但入口守卫 `if (_loadingChapter || index < 0) return;` 此时仍为 true，递归调用被直接
//   吞掉，只置了 _skippedVolume=true → banner 显示「卷章跳过」却停在卷章空正文 page=0/1。
//   修法：卷章跳过改为同一次 _loadingChapter=true 在途保护内的 while 循环（不再递归重入），
//   并按目录 isVolume 先行收敛落点/方向候选；后端仍报「不适用于卷」时继续循环下一候选。
//   语义依据（ArkTS 侧）：entry/src/main/ets/view/ReaderView.ets:1382-1391（findReadable：
//   按方向跳过卷章）、:1397-1406（normalizeReadableIndex：落点先向后、再向前兜底）、
//   :2229-2248（goChapter：上一章/下一章跳过卷，到书首/书尾提示「已经是第一章/最后一章」
//   并留在当前章）、:1332-1350（emptyHint：卷无正文 / 目录只有卷的空态文案）；
//   entry/src/main/ets/bridge/methods/ReaderMethods.ets:115-117（卷章 processed=true 抛
//   「不适用于卷」）；上游 legado-with-MD3 BookChapter.kt:45（isVolume=卷名，无正文）。
//   _skippedVolume 只记「本次加载确实跳过了卷章」，与 _index/_content/_pages 同一次
//   setState 落定，不再出现 skip=true 与停在卷章空页的错位。
// boot 门沿用 B1 口径：app.bootstrap.status ready 之前不调任何其它能力（BusHub.ensureConnected）。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;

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

/// 排版投影（reader.style.get / reader.style.set 同一出参形状；22 字段全量）。
/// 字段口径以归属契约 entry/src/main/ets/bridge/methods/ReaderMethods.ets:152-178 为准：
/// textBold 是 number（上游字重 0 常规 / 1 粗体 / 2 细体 / 100..900 直取），不是布尔；
/// lineHeight 是 lineSpacingExtra / 10 的别名；showChapterTitle 是 titleMode != 2 的别名。
/// 写路径只用可写别名：lineHeight（不写 lineSpacingExtra）、showChapterTitle（不写 titleMode）。
class _ReaderStyle {
  _ReaderStyle({
    this.styleSelect = 0,
    this.shareLayout = false,
    this.name = '',
    this.fontSize = 20,
    this.lineHeight = 1.2,
    this.pagePadding = 16,
    this.showChapterTitle = true,
    this.textColor = '#3E3D3B',
    this.textColorNight = '#ADADAD',
    this.textFont = '',
    this.titleFont = '',
    this.textBold = 500,
    this.textItalic = false,
    this.letterSpacing = 0.1,
    this.lineSpacingExtra = 12,
    this.paragraphSpacing = 2,
    this.headerFontSize = 12,
    this.footerFontSize = 12,
    this.titleMode = 0,
    this.pageAnim = 0,
    this.pageAnimSpeed = 2,
    this.theme = 0,
  });

  factory _ReaderStyle.fromMap(Map<String, Object?> map) {
    int asInt(String key, int fallback) =>
        (map[key] is num) ? (map[key]! as num).toInt() : fallback;
    double asDouble(String key, double fallback) =>
        (map[key] is num) ? (map[key]! as num).toDouble() : fallback;
    bool asBool(String key, bool fallback) =>
        (map[key] is bool) ? map[key]! as bool : fallback;
    String asText(String key, String fallback) =>
        (map[key] is String) ? map[key]! as String : fallback;
    return _ReaderStyle(
      styleSelect: asInt('styleSelect', 0),
      shareLayout: asBool('shareLayout', false),
      name: asText('name', ''),
      fontSize: asInt('fontSize', 20),
      lineHeight: asDouble('lineHeight', 1.2),
      pagePadding: asInt('pagePadding', 16),
      showChapterTitle: asBool('showChapterTitle', true),
      textColor: asText('textColor', '#3E3D3B'),
      textColorNight: asText('textColorNight', '#ADADAD'),
      textFont: asText('textFont', ''),
      titleFont: asText('titleFont', ''),
      textBold: asInt('textBold', 500),
      textItalic: asBool('textItalic', false),
      letterSpacing: asDouble('letterSpacing', 0.1),
      lineSpacingExtra: asDouble('lineSpacingExtra', 12),
      paragraphSpacing: asDouble('paragraphSpacing', 2),
      headerFontSize: asInt('headerFontSize', 12),
      footerFontSize: asInt('footerFontSize', 12),
      titleMode: asInt('titleMode', 0),
      pageAnim: asInt('pageAnim', 0),
      pageAnimSpeed: asInt('pageAnimSpeed', 2),
      theme: asInt('theme', 0),
    );
  }

  // 只读上下文（不在 STYLE_WRITABLE 里，patch 永不上送）。
  int styleSelect;
  bool shareLayout;
  // 可写字段（reader.style.set 部分补丁面；面板草稿与回包共形）。
  String name;
  int fontSize;
  double lineHeight;
  int pagePadding;
  bool showChapterTitle;
  String textColor;
  String textColorNight;
  String textFont;
  String titleFont;
  int textBold;
  bool textItalic;
  double letterSpacing;
  double lineSpacingExtra;
  double paragraphSpacing;
  int headerFontSize;
  int footerFontSize;
  int titleMode;
  int pageAnim;
  int pageAnimSpeed;
  int theme;

  /// theme=ReadTheme：0=LIGHT / 1=DARK / 2=EYE（Constants.ets:16-20）；1 走夜间色，0/2 白天色。
  bool get isNight => theme == 1;

  /// 段距（逻辑 px）= 行高 px × paragraphSpacing / 10（ReaderParagraphStyleFactory.ets:150-151 同式）。
  double paragraphGap() => fontSize * lineHeight * paragraphSpacing / 10;

  /// 上游 resolveWeight()：1 粗体→900 / 2 细体→300 / 100..900 直取 / 其余常规 400。
  int get resolvedTextWeight {
    if (textBold == 1) {
      return 900;
    }
    if (textBold == 2) {
      return 300;
    }
    if (textBold >= 100 && textBold <= 900) {
      return textBold;
    }
    return 400;
  }

  /// 只把有改动的字段组成 reader.style.set 的 patch（部分补丁，未改字段不上送）。
  Map<String, Object?> patchAgainst(_ReaderStyle base) {
    final Map<String, Object?> patch = <String, Object?>{};
    if (name != base.name) {
      patch['name'] = name;
    }
    if (fontSize != base.fontSize) {
      patch['fontSize'] = fontSize;
    }
    if ((lineHeight - base.lineHeight).abs() > 1e-9) {
      patch['lineHeight'] = lineHeight;
    }
    if (pagePadding != base.pagePadding) {
      patch['pagePadding'] = pagePadding;
    }
    if (showChapterTitle != base.showChapterTitle) {
      patch['showChapterTitle'] = showChapterTitle;
    }
    if (textColor != base.textColor) {
      patch['textColor'] = textColor;
    }
    if (textColorNight != base.textColorNight) {
      patch['textColorNight'] = textColorNight;
    }
    if (textFont != base.textFont) {
      patch['textFont'] = textFont;
    }
    if (titleFont != base.titleFont) {
      patch['titleFont'] = titleFont;
    }
    if (textBold != base.textBold) {
      patch['textBold'] = textBold;
    }
    if (textItalic != base.textItalic) {
      patch['textItalic'] = textItalic;
    }
    if ((letterSpacing - base.letterSpacing).abs() > 1e-9) {
      patch['letterSpacing'] = letterSpacing;
    }
    if ((paragraphSpacing - base.paragraphSpacing).abs() > 1e-9) {
      patch['paragraphSpacing'] = paragraphSpacing;
    }
    if (headerFontSize != base.headerFontSize) {
      patch['headerFontSize'] = headerFontSize;
    }
    if (footerFontSize != base.footerFontSize) {
      patch['footerFontSize'] = footerFontSize;
    }
    if (pageAnim != base.pageAnim) {
      patch['pageAnim'] = pageAnim;
    }
    if (pageAnimSpeed != base.pageAnimSpeed) {
      patch['pageAnimSpeed'] = pageAnimSpeed;
    }
    if (theme != base.theme) {
      patch['theme'] = theme;
    }
    return patch;
  }
}

/// 字重数字（100..900）→ Flutter FontWeight（w100..w900）。
FontWeight _fontWeightOf(int weight) {
  int index = (weight / 100).round() - 1;
  if (index < 0) {
    index = 0;
  }
  if (index > 8) {
    index = 8;
  }
  return FontWeight.values[index];
}

/// reader.style.set 回包与提交 patch 对账（number 按数值比较；persisted 读数判据）。
bool _styleValueEquals(Object? left, Object? right) {
  if (left is num && right is num) {
    return (left.toDouble() - right.toDouble()).abs() < 1e-9;
  }
  return left == right;
}

/// reader.style.set 回包与提交 patch 逐键对账，返回不一致的键清单（空 = 一致）。
List<String> _stylePatchMismatches(
    Map<String, Object?> result, Map<String, Object?> patch) {
  final List<String> mismatched = <String>[];
  for (final MapEntry<String, Object?> entry in patch.entries) {
    if (!result.containsKey(entry.key) ||
        !_styleValueEquals(result[entry.key], entry.value)) {
      mismatched.add(entry.key);
    }
  }
  return mismatched;
}

/// 翻页过渡模式（本端 Flutter 分页器能直接实现的最小集合）。
enum _PageTurnKind { cover, slide, fade, parallax, none }

/// pageAnim（上游 constant/PageAnim.kt 0..8；同 view/SettingsSheet.ets PAGE_ANIM_OPTIONS）映射：
///   0 覆盖 → cover（新页滑入覆盖旧页）；1 滑动 → slide（两页同向横移）；
///   4 淡入淡出 → fade；8 视差 → parallax（旧页按上游 ReaderParallaxPolicy.movementFraction=0.22 慢移）；
///   5 无动画 → none（瞬时切换）；
///   2 仿真 / 6 iOS 卷曲 / 7 谷歌卷曲 → 本端无卷曲几何引擎，显式回退 cover（不静默随机映射）；
///   3 滚动 → 本端只有分页模式，显式回退 slide；
///   其它未定义值 → none（同上游 ReaderTransitionMode.fromPageAnim 的 else → NONE）。
_PageTurnKind _pageTurnKindOf(int pageAnim) {
  switch (pageAnim) {
    case 0:
      return _PageTurnKind.cover;
    case 1:
      return _PageTurnKind.slide;
    case 2:
      return _PageTurnKind.cover;
    case 3:
      return _PageTurnKind.slide;
    case 4:
      return _PageTurnKind.fade;
    case 5:
      return _PageTurnKind.none;
    case 6:
      return _PageTurnKind.cover;
    case 7:
      return _PageTurnKind.cover;
    case 8:
      return _PageTurnKind.parallax;
    default:
      return _PageTurnKind.none;
  }
}

/// pageAnimSpeed 挡位 → 单次翻页基准时长 ms（上游 ReaderPageTurnSpeed：0=240 1=300 2=360 3=540）；
/// 越界回落 360（fromValue → Default=MODERATE）。
int _pageTurnDurationMs(int speed) {
  switch (speed) {
    case 0:
      return 240;
    case 1:
      return 300;
    case 2:
      return 360;
    case 3:
      return 540;
    default:
      return 360;
  }
}

/// 页眉 / 页脚提示行行高倍数（Text 的 height 同值，保证预留高度与实际渲染一致）。
const double _kTipLineHeight = 1.2;

/// 提示行字号：契约读回值；超过视口 1/4 时钳到视口 1/4（同 ReaderView.tipFontSize）。
double _effectiveTipFontSize(int configured, double viewportHeight) {
  final double size = configured.toDouble();
  final double cap = viewportHeight / 4 < 1 ? 1 : viewportHeight / 4;
  return size < cap ? size : cap;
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

/// 分页请求载荷（字段见 _paginateChapter；#608 后不再跨 isolate，但保留该结构固定
/// 排版输入口径）。只携带标量 textScaleFactor：MediaQuery 的 SystemTextScaler 持有
/// PlatformDispatcher 原生单例，原方案跨 isolate 发送会抛 Illegal argument in isolate
/// message；分片引擎内按同一因子重建 TextScaler.linear。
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

/// 分片预算（ms）：分页引擎在 root isolate 上每片最多连续排版这么久，超预算就
/// await 下一帧再继续（#608）。单段 TextPainter.layout 不可再切，超长无换行段独占一片。
const int _kPaginateSliceBudgetMs = 6;

/// 分页引擎（方案 a）顶层化（原 _paginate）：逐段 TextPainter 测量；超页段按行切片
/// （行起点经 getPositionForOffset 反查，行高取 lineMetrics 实测值）；贪心装页。
/// 空输入/零视口给单空页（保持 chapterTotalPages>=1 口径）。
///
/// #608：TextPainter / computeLineMetrics / getPositionForOffset 是 dart:ui 的
/// root-isolate-only API，放进 compute() 后台 isolate 必抛「UI actions are only
/// available on root isolate.」。分页整体在 root isolate 执行，按时间预算分片、
/// 片间 await 一帧（SchedulerBinding.endOfFrame），保持输入/动画响应；请求仍走
/// `_PaginateRequest`（标量 textScaleFactor），按同一因子重建 TextScaler.linear，
/// 测量与切行口径不变。取消由 isCancelled 在片间检查，被取消返回 null。
/// 性能取舍：片间按帧间隔等待（endOfFrame），长章节可能明显慢于后台 compute（未实测），
/// 换单次连续阻塞不超过一片；isCancelled 命中后立即停止剩余排版。
Future<List<_PagedPage>?> _paginateChapter(_PaginateRequest req,
    {bool Function()? isCancelled}) async {
  bool cancelled() => isCancelled?.call() ?? false;
  // 先让出当前帧构建，避免从 build 期同步进入第一片排版。
  await SchedulerBinding.instance.endOfFrame;
  if (cancelled()) {
    return null;
  }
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
  final Stopwatch sliceWatch = Stopwatch()..start();
  final double gap = req.gap;
  for (final String paragraph in body.split('\n')) {
    if (paragraph.isEmpty) {
      items.add(_PageItem.gap(gap));
      continue;
    }
    items.addAll(_paragraphItemsAt(paragraph, bodyStyle, width, scaler));
    items.add(_PageItem.gap(gap));
    if (sliceWatch.elapsedMilliseconds >= _kPaginateSliceBudgetMs) {
      await SchedulerBinding.instance.endOfFrame;
      if (cancelled()) {
        return null;
      }
      sliceWatch.reset();
    }
  }
  if (cancelled()) {
    return null;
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

class _ReaderPageState extends State<ReaderPage>
    with SingleTickerProviderStateMixin {
  String _phase = 'booting';
  String _detail = '';
  String _bookUrl = '';
  /// #527 书内搜索跳章：/reader arguments Map{bookUrl, chapterIndex} 的起始章（-1 = 按库里进度打开）。
  int _initialChapterIndex = -1;
  bool _booted = false;

  // 进度恢复值（progress.get）：chapterPos 全页保持恢复值上行（不伪造页内位置）。
  int _index = 0;
  int _pos = 0;
  int _chapterCount = 0;
  int _restoredCount = -1;

  Map<String, Object?>? _content;
  List<_TocEntry> _toc = const <_TocEntry>[];
  _ReaderStyle _style = _ReaderStyle();
  // 批三样式调节：reader.style.set 回包与提交 patch 对账结果（persisted 读数判据）与错误提示。
  bool _stylePersisted = false;
  String _styleError = '';

  // 分页状态（批二）：pages 与页指针；_pagesKey 记录当前有效排页的布局键（变更即重排）。
  List<_PagedPage> _pages = const <_PagedPage>[];
  int _page = 0; // 0 基
  // 批四翻页动画（pageAnim / pageAnimSpeed）：过渡中的旧页索引与方向；null = 无过渡。
  int? _turnFromPage;
  int _turnDirection = 1;
  int _turnSerial = 0;
  late final AnimationController _turnAnimController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 360));
  /// 分片重排的失效/去重标记（#527 前端质量批；#608 改为 root isolate 分片）。
  bool _pagesValid = false;
  String? _pagesKey;
  String? _pendingKey;
  /// 重排任务代数：每次新调度自增，用于取消旧任务（键 A→B→A 时旧 A 不会复活）。
  int _paginateSerial = 0;
  String? _paginateError;
  BusException? _error;
  bool _skippedVolume = false;
  /// 目录只有卷、没有任何可读章节（空卷目录）：正文区按 ArkTS ReaderView.emptyHint 给空态。
  bool _noReadableChapter = false;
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
    if (args is String) {
      _bookUrl = args;
    } else if (args is Map) {
      final Object? bookUrl = args['bookUrl'];
      final Object? chapterIndex = args['chapterIndex'];
      _bookUrl = bookUrl is String ? bookUrl : '';
      _initialChapterIndex = chapterIndex is num ? chapterIndex.toInt() : -1;
    }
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
    _turnAnimController.dispose();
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
      _resetTurnTransition();
      final bool openAtChapter = _initialChapterIndex >= 0;
      setState(() {
        _index = openAtChapter
            ? _initialChapterIndex
            : (restored < 0 ? 0 : restored);
        _pos = openAtChapter ? 0 : (restoredPos < 0 ? 0 : restoredPos);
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
        _skippedVolume = false;
        _noReadableChapter = false;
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

  /// 目录中 index 对应条目的 isVolume 标记（目录未覆盖返回 null，交后端兜底判定）。
  bool? _volumeFlagAt(int index) {
    for (final _TocEntry entry in _toc) {
      if (entry.index == index) {
        return entry.isVolume;
      }
    }
    return null;
  }

  /// 从 [from]（含）沿 [delta] 找下一个可加载候选章：跳过目录已标卷章与 [tried] 中已被
  /// 后端判卷的索引；目录未覆盖的 index 不判卷、原样返回，等后端报「不适用于卷」再推进。
  /// 依据 ArkTS ReaderView.findReadable（entry/src/main/ets/view/ReaderView.ets:1382-1391）。
  int _nextReadableCandidate(int from, int delta, Set<int> tried) {
    int target = from;
    while (target >= 0 && target < _chapterCount) {
      if (!tried.contains(target) && _volumeFlagAt(target) != true) {
        return target;
      }
      target += delta;
    }
    return -1;
  }

  /// 加载章节正文。[direction] 语义：0 = 落点（打开/进度恢复/目录跳转，卷章先向后找、
  /// 找不到再向前兜底）；+1/-1 = 下一章/上一章方向（只沿该方向跳过卷章）。
  /// #802：卷章跳过在后端错误分支与目录 isVolume 上均走「同一次在途加载内循环」，
  /// 不再递归调用自身，因此不会再被入口 _loadingChapter 守卫自锁。
  Future<void> _loadChapter(int index, {int direction = 0}) async {
    if (_loadingChapter || index < 0) {
      return;
    }
    _loadingChapter = true;
    if (mounted) {
      setState(() {});
    }
    final BusClient bus = BusHub.instance.client;
    try {
      final Set<int> tried = <int>{};
      bool fallbackBackward = direction == 0;
      int searchDir = direction < 0 ? -1 : 1;
      int target;
      if (_toc.isEmpty ||
          _chapterCount <= 0 ||
          (direction == 0 && index >= _chapterCount)) {
        // 目录未就绪或落点越界：不做本地卷判定，保持原行为交后端校验。
        // 与 ArkTS 边界偏差（#802 只修自锁不扩边界）：direction=0 且落点
        // index >= _chapterCount 时不照 normalizeReadableIndex 回退重定位，仍保留
        // 原行为的 bus-error。
        target = index;
        fallbackBackward = false;
      } else {
        target = _nextReadableCandidate(index, searchDir, tried);
        if (target < 0 && fallbackBackward) {
          // 末尾卷落点：向后再向前兜底（ArkTS normalizeReadableIndex，ReaderView.ets:1397-1406）。
          fallbackBackward = false;
          searchDir = -1;
          target = _nextReadableCandidate(index - 1, -1, tried);
        }
      }
      if (target < 0) {
        // 方向尽头没有可读章：当前正文/页数/进度保持不动，对齐 ArkTS goChapter 提示。
        if (mounted) {
          if (direction == 0) {
            setState(() {
              _noReadableChapter = true;
              _skippedVolume = false;
            });
          } else {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(direction < 0 ? '已经是第一章' : '已经是最后一章'),
            ));
          }
        }
        return;
      }
      bool skippedVolume = target != index;
      while (true) {
        tried.add(target);
        try {
          final Map<String, Object?> chapter = await bus.readerChapterContent(
            bookUrl: _bookUrl,
            index: target,
            processed: true,
          );
          if (!mounted) {
            return;
          }
          _resetTurnTransition();
          setState(() {
            _content = chapter;
            _index = ((chapter['index'] as num?) ?? target).toInt();
            _chapterCount =
                ((chapter['chapterCount'] as num?) ?? _chapterCount).toInt();
            // skip 标记只记本次加载确实跳过了卷章，与 _index/_content/_pages 同一帧落定。
            _skippedVolume = skippedVolume;
            _noReadableChapter = false;
            _pages = const <_PagedPage>[];
            _pagesValid = false;
            _pagesKey = null;
            _pendingKey = null;
            _paginateError = null;
            _error = null;
            _page = 0;
          });
          await _uploadProgress();
          return;
        } on BusException catch (error) {
          if (error.message.contains('不适用于卷')) {
            // 目录未标卷或标记过期（后端 ReaderMethods.ets:115-117 仍判卷）：留在同一次
            // 在途加载内按方向继续找下一候选，绝不递归重入 _loadChapter。
            int next =
                _nextReadableCandidate(target + searchDir, searchDir, tried);
            if (next < 0 && fallbackBackward) {
              fallbackBackward = false;
              searchDir = -1;
              next = _nextReadableCandidate(index - 1, -1, tried);
            }
            if (next >= 0) {
              target = next;
              skippedVolume = true;
              continue;
            }
            // 卷章错误且已无可读候选：落到既有错误态（保留原提示），不置 skip。
            // 与 ArkTS 边界偏差（#802 只修自锁不扩边界）：±1 方向且目录未标卷、
            // 后端判卷为方向末候选时落 bus-error，而非 goChapter 的
            // 「已经是第一章/最后一章」尽头提示（该提示只在本地目录判定已无
            // 可读候选时给出，见上方 target < 0 分支）。
          }
          if (mounted) {
            setState(() {
              _phase = 'bus-error';
              _detail = error.toString();
              _error = error;
            });
          }
          return;
        }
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

  /// chapterTotalPages 契约 ≥1：重排回填前按 1 上报（回填后自动重报真实页数）。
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

  /// 中止进行中的翻页过渡（章节切换 / 重排时调用，避免旧页索引悬空）。
  void _resetTurnTransition() {
    _turnSerial += 1;
    if (_turnAnimController.isAnimating) {
      _turnAnimController.stop();
    }
    _turnFromPage = null;
  }

  void _turnPage(int delta) {
    final int next = _page + delta;
    if (next < 0 || next >= _pages.length) {
      return;
    }
    final _PageTurnKind kind = _pageTurnKindOf(_style.pageAnim);
    if (kind == _PageTurnKind.none) {
      // 5=无动画 / 未定义档位：瞬时切换，不启动过渡控制器（也不沿用上一次过渡）。
      _resetTurnTransition();
      setState(() {
        _page = next;
      });
      unawaited(_uploadProgress());
      return;
    }
    final int serial = ++_turnSerial;
    _turnAnimController.duration =
        Duration(milliseconds: _pageTurnDurationMs(_style.pageAnimSpeed));
    setState(() {
      _turnFromPage = _page;
      _turnDirection = delta > 0 ? 1 : -1;
      _page = next;
    });
    unawaited(_runTurnAnimation(serial));
    unawaited(_uploadProgress());
  }

  /// 等本次翻页过渡完成再清旧页；被取消（新翻页 / 章节切换 / 重排）时 orCancel 抛错退出。
  Future<void> _runTurnAnimation(int serial) async {
    try {
      await _turnAnimController.forward(from: 0).orCancel;
    } catch (_) {
      return;
    }
    if (!mounted ||
        serial != _turnSerial ||
        _turnAnimController.status != AnimationStatus.completed) {
      return;
    }
    setState(() {
      _turnFromPage = null;
    });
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
      fontWeight: _fontWeightOf(_style.resolvedTextWeight),
      fontStyle: _style.textItalic ? FontStyle.italic : null,
    );
  }

  /// 视口/字号缩放/样式/内容未变时复用已排页；否则调度 root isolate 分片重排（异步）。
  /// 重排期间返回旧排页或空列表（build 端 _pages.isEmpty 时渲染占位），防大书在
  /// root isolate build/layout 期同步重排卡帧（#527 前端质量批；#608 改分片让帧）。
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

  /// 只传标量缩放因子：SystemTextScaler 持有 PlatformDispatcher 原生单例，原方案
  /// 跨 isolate 发送会抛 Illegal argument in isolate message；分片引擎按同一因子重建
  /// TextScaler.linear（#608 后不再跨 isolate，但布局口径保持不变）。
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
      '${_style.textItalic}:${_style.showChapterTitle}:'
      '${_style.headerFontSize}:${_style.footerFontSize}';

  /// root isolate 分片重排调度（#608；同 key 去重；完成回填 _pages 并标记 _pagesValid）。
  Future<void> _scheduleRepaginate(String key, double width, double height,
      TextStyle bodyStyle, TextStyle titleStyle, TextScaler scaler) async {
    if (_pendingKey == key) {
      return;
    }
    _pendingKey = key;
    final int serial = ++_paginateSerial;
    try {
      final List<_PagedPage>? pages = await _paginateChapter(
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
        isCancelled: () =>
            !mounted || _pendingKey != key || _paginateSerial != serial,
      );
      if (!mounted || _pendingKey != key || _paginateSerial != serial) {
        return;
      }
      if (pages == null) {
        // 片间取消：由新调度/章节重置接管 _pendingKey，这里不改状态。
        return;
      }
      _resetTurnTransition();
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
      if (!mounted || _pendingKey != key || _paginateSerial != serial) {
        return;
      }
      setState(() {
        _pendingKey = null;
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

  /// 渲染一页的装订单元（行级 Text / 段距 / 章首标题），当前页与翻页过渡共用。
  Widget _buildPageColumn(List<_PagedPage> pages, int pageIndex,
      TextStyle titleStyle, TextStyle bodyStyle) {
    final _PagedPage page = pages[pageIndex.clamp(0, pages.length - 1)];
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
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  /// 批四翻页过渡：按 pageAnim 选过渡几何、pageAnimSpeed 定时长；_turnFromPage == null
  /// 或 none 档直接返回新页（瞬时切换）。FractionalTranslation 只动绘制、不改布局与命中。
  Widget _buildBodyTransition(
      List<_PagedPage> pages, TextStyle titleStyle, TextStyle bodyStyle) {
    final int? from = _turnFromPage;
    final _PageTurnKind kind = _pageTurnKindOf(_style.pageAnim);
    if (from == null ||
        from < 0 ||
        from >= pages.length ||
        from == _page ||
        kind == _PageTurnKind.none) {
      return _buildPageColumn(pages, _page, titleStyle, bodyStyle);
    }
    final double d = _turnDirection >= 0 ? 1.0 : -1.0;
    return AnimatedBuilder(
      animation: _turnAnimController,
      builder: (BuildContext context, Widget? child) {
        final double t = _turnAnimController.value.clamp(0.0, 1.0);
        double incomingDx = 0;
        double outgoingDx = 0;
        double incomingOpacity = 1;
        double outgoingOpacity = 1;
        switch (kind) {
          case _PageTurnKind.cover:
            incomingDx = d * (1 - t);
            break;
          case _PageTurnKind.slide:
            incomingDx = d * (1 - t);
            outgoingDx = -d * t;
            break;
          case _PageTurnKind.fade:
            incomingOpacity = t;
            outgoingOpacity = 1 - t;
            break;
          case _PageTurnKind.parallax:
            incomingDx = d * (1 - t);
            outgoingDx = -d * 0.22 * t;
            break;
          case _PageTurnKind.none:
            break;
        }
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: <Widget>[
            FractionalTranslation(
              translation: Offset(outgoingDx, 0),
              child: Opacity(
                opacity: outgoingOpacity,
                child: _buildPageColumn(pages, from, titleStyle, bodyStyle),
              ),
            ),
            FractionalTranslation(
              translation: Offset(incomingDx, 0),
              child: Opacity(
                opacity: incomingOpacity,
                child: _buildPageColumn(pages, _page, titleStyle, bodyStyle),
              ),
            ),
          ],
        );
      },
    );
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
    final bool hasPrevChapter = !_noReadableChapter && _index > 0;
    final bool hasNextChapter =
        !_noReadableChapter && (_chapterCount <= 0 || _index + 1 < _chapterCount);
    final String readout = 'phase=ready chapter=$_index/$_chapterCount pos=$_pos'
        ' page=$_page/${_pages.length} restCount=$_restoredCount'
        ' skip=$_skippedVolume up=$_lastUpPersisted pub=$_lastUpPublished'
        ' exit=$_exitUpFired ev=$_progressEvents';
    final String styleReadout = 'style=${_style.styleSelect} fs=${_style.fontSize}'
        ' lh=${_style.lineHeight} lse=${_style.lineSpacingExtra}'
        ' ls=${_style.letterSpacing} ps=${_style.paragraphSpacing}'
        ' pad=${_style.pagePadding} theme=${_style.theme}'
        ' bold=${_style.textBold} italic=${_style.textItalic}'
        ' sct=${_style.showChapterTitle} tm=${_style.titleMode}'
        ' hfs=${_style.headerFontSize} ffs=${_style.footerFontSize}'
        ' anim=${_style.pageAnim} speed=${_style.pageAnimSpeed}'
        ' name=${_style.name} tcol=${_style.textColor}'
        ' tnight=${_style.textColorNight} tfont=${_style.textFont}'
        ' titleFont=${_style.titleFont} persisted=$_stylePersisted';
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
          IconButton(
            key: const Key('btnReaderStyle'),
            icon: const Icon(Icons.tune),
            tooltip: '样式调节（reader.style.get/set）',
            onPressed: () => unawaited(_openStylePanel()),
          ),
          IconButton(
            key: const Key('btnReaderReadAloud'),
            icon: const Icon(Icons.record_voice_over_outlined),
            tooltip: '朗读（/book/readaloud）',
            onPressed: () => unawaited(
              Navigator.of(context).pushNamed(
                '/book/readaloud',
                arguments: <String, Object?>{'bookUrl': _bookUrl, 'autoPlay': false},
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // 目录只有卷、没有可读章节：与 ArkTS ReaderView.emptyHint 同口径（ReaderView.ets:1346-1348）。
            if (_noReadableChapter) {
              return const EmptyState(
                icon: Icons.menu_book_outlined,
                message: '本书目录只有卷，没有可读的章节',
              );
            }
            // 分页失败优先于旧页/占位：无论 _pages 是否非空都展示失败态与重试入口。
            if (_paginateError != null) {
              return ErrorView(
                message: '分页失败：$_paginateError',
                onRetry: _retryRepaginate,
              );
            }
            final double pad = _style.pagePadding.toDouble();
            final TextScaler scaler = MediaQuery.textScalerOf(context);
            final double width =
                (constraints.maxWidth - pad * 2).clamp(0, double.infinity);
            // 批四页眉 / 页脚：提示行在正文区之外，与 ArkTS ReaderView.tipRow 同构
            // （正文 Stack layoutWeight(1) 被上下提示行挤出剩余高度）。
            final bool headerVisible =
                _style.showChapterTitle && title.isNotEmpty;
            final double headerFontSize =
                _effectiveTipFontSize(_style.headerFontSize, constraints.maxHeight);
            final double footerFontSize =
                _effectiveTipFontSize(_style.footerFontSize, constraints.maxHeight);
            final double headerHeight = headerVisible
                ? scaler.scale(headerFontSize) * _kTipLineHeight
                : 0;
            final double footerHeight =
                scaler.scale(footerFontSize) * _kTipLineHeight;
            final double height = (constraints.maxHeight -
                    pad * 2 -
                    headerHeight -
                    footerHeight)
                .clamp(0, double.infinity);
            final TextStyle bodyStyle = _bodyStyle(context);
            final TextStyle titleStyle =
                Theme.of(context).textTheme.titleLarge!;
            final List<_PagedPage> pages =
                _ensurePages(width, height, bodyStyle, titleStyle, scaler);
            if (pages.isEmpty) {
              // 分片重排进行中：占位防空列表下标越界（排版完成后回填）。
              return GestureDetector(
                key: const Key('readerPageView'),
                behavior: HitTestBehavior.opaque,
                child: LoadingView(label: '正在排版…'),
              );
            }
            final Color? tipColor = bodyStyle.color;
            final String footerText =
                '第 ${_page + 1}/${pages.length} 页 · ${_percentageOf()}%';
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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (headerVisible)
                      SizedBox(
                        height: headerHeight,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            title,
                            key: const Key('readerPageHeader'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: headerFontSize,
                              height: _kTipLineHeight,
                              color: tipColor,
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: ClipRect(
                        child: _buildBodyTransition(
                            pages, titleStyle, bodyStyle),
                      ),
                    ),
                    SizedBox(
                      height: footerHeight,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          footerText,
                          key: const Key('readerPageFooter'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: footerFontSize,
                            height: _kTipLineHeight,
                            color: tipColor,
                          ),
                        ),
                      ),
                    ),
                  ],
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
              if (_styleError.isNotEmpty)
                Text(_styleError,
                    key: const Key('readerStyleError'),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.error)),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.tonal(
                      key: const Key('btnReaderPrev'),
                      onPressed: hasPrevChapter
                          ? () => unawaited(
                              _loadChapter(_index - 1, direction: -1))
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
                          ? () => unawaited(
                              _loadChapter(_index + 1, direction: 1))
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

  /// 样式调节面板入口（批三）：进入面板前先 reader.style.get 取全量初值（改前先 get 一次）。
  Future<void> _openStylePanel() async {
    final BusClient bus = BusHub.instance.client;
    Map<String, Object?>? initial;
    try {
      initial = await bus.readerStyleGet();
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _styleError = '样式读取失败：${error.arktsCode} · ${error.message}';
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    final Map<String, Object?> style = initial;
    setState(() {
      _styleError = '';
    });
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) {
        return _ReaderStylePanel(
          initialStyle: style,
          onApply: _applyStylePatch,
        );
      },
    );
  }

  /// reader.style.set：只上送改动字段（面板 patch）；回包与 get 同形全量，
  /// 写回本地 _style（布局键变化由 _ensurePages 自动触发重排）并刷新 persisted 读数。
  Future<Map<String, Object?>> _applyStylePatch(Map<String, Object?> patch) async {
    final BusClient bus = BusHub.instance.client;
    try {
      final Map<String, Object?> result = await bus.readerStyleSet(patch: patch);
      final bool matched = _stylePatchMismatches(result, patch).isEmpty;
      if (mounted) {
        setState(() {
          _style = _ReaderStyle.fromMap(result);
          _stylePersisted = matched;
          _styleError = matched ? '' : '样式回包与提交补丁不一致';
        });
      }
      return result;
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _stylePersisted = false;
          _styleError = '样式写入失败：${error.arktsCode} · ${error.message}';
        });
      }
      rethrow;
    }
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
                          // ListView.builder 按可见窗口懒构建（不一次性建全量 ListTile；关闭 keepAlive 不保活离屏项）。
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

// ── 批三：样式调节面板（reader.style.get/set）──────────────────────────────

/// 翻页动画 pageAnim 取值（上游 constant/PageAnim.kt 顺序，同 view/SettingsSheet.ets:66-76）。
const Map<int, String> _kPageAnimLabels = <int, String>{
  0: '覆盖',
  1: '滑动',
  2: '仿真',
  3: '滚动',
  4: '淡入淡出',
  5: '无动画',
  6: 'iOS 卷曲',
  7: '谷歌卷曲',
  8: '视差',
};

/// 翻页动画速度挡位（ReadBookConfig.ets:190-191 注释：0 极速240ms … 3 优雅540ms）。
const Map<int, String> _kPageAnimSpeedLabels = <int, String>{
  0: '极速',
  1: '快速',
  2: '适中',
  3: '优雅',
};

/// 正文字重档位（view/SettingsSheet.ets:63-64 TEXT_WEIGHT_VALUES：2 细体 / 0 常规 / 500 中粗 / 1 粗体）。
const List<int> _kTextWeightValues = <int>[2, 0, 500, 1];

/// 主题三态（Constants.ets:16-20 ReadTheme）：0 亮 / 1 暗 / 2 护眼。
const List<int> _kThemeValues = <int>[0, 1, 2];
const Map<int, String> _kThemeLabels = <int, String>{0: '浅色', 1: '深色', 2: '护眼'};

String _textWeightLabel(int value) {
  switch (value) {
    case 2:
      return '细体';
    case 0:
      return '常规';
    case 500:
      return '中粗';
    case 1:
      return '粗体';
    default:
      return '$value';
  }
}

/// 样式调节面板（批三）：消费 reader.style.get/set。
/// 初值 = 进入面板时父页 reader.style.get 全量回包；面板内仅持编辑草稿（_draft）与
/// 基线（_baseline），「应用」只把有改动字段组成 patch 交给父页 reader.style.set，
/// 父页以回包全量刷新 _style（排版布局键变化自动触发 _ensurePages 重排）。
class _ReaderStylePanel extends StatefulWidget {
  const _ReaderStylePanel({
    required this.initialStyle,
    required this.onApply,
  });

  final Map<String, Object?> initialStyle;
  final Future<Map<String, Object?>> Function(Map<String, Object?> patch) onApply;

  @override
  State<_ReaderStylePanel> createState() => _ReaderStylePanelState();
}

class _ReaderStylePanelState extends State<_ReaderStylePanel> {
  late _ReaderStyle _draft;
  late _ReaderStyle _baseline;
  late final TextEditingController _nameController;
  late final TextEditingController _textColorController;
  late final TextEditingController _textColorNightController;
  late final TextEditingController _textFontController;
  late final TextEditingController _titleFontController;
  bool _busy = false;
  String _errorText = '';
  String _resultText = '';

  static final RegExp _hexColorPattern = RegExp(r'^#[0-9a-fA-F]{6}$');

  @override
  void initState() {
    super.initState();
    _baseline = _ReaderStyle.fromMap(widget.initialStyle);
    _draft = _ReaderStyle.fromMap(widget.initialStyle);
    _nameController = TextEditingController(text: _draft.name);
    _textColorController = TextEditingController(text: _draft.textColor);
    _textColorNightController = TextEditingController(text: _draft.textColorNight);
    _textFontController = TextEditingController(text: _draft.textFont);
    _titleFontController = TextEditingController(text: _draft.titleFont);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _textColorController.dispose();
    _textColorNightController.dispose();
    _textFontController.dispose();
    _titleFontController.dispose();
    super.dispose();
  }

  String get _draftReadout => 'draft fs=${_draft.fontSize} lh=${_draft.lineHeight}'
      ' ps=${_draft.paragraphSpacing} ls=${_draft.letterSpacing}'
      ' pad=${_draft.pagePadding} theme=${_draft.theme}'
      ' bold=${_draft.textBold} italic=${_draft.textItalic}'
      ' sct=${_draft.showChapterTitle} hfs=${_draft.headerFontSize}'
      ' ffs=${_draft.footerFontSize} anim=${_draft.pageAnim}'
      ' speed=${_draft.pageAnimSpeed} name=${_draft.name}'
      ' tcol=${_draft.textColor} tnight=${_draft.textColorNight}'
      ' tfont=${_draft.textFont} titleFont=${_draft.titleFont}';

  void _setControllerText(TextEditingController controller, String text) {
    if (controller.text == text) {
      return;
    }
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _syncFieldsFromDraft() {
    _setControllerText(_nameController, _draft.name);
    _setControllerText(_textColorController, _draft.textColor);
    _setControllerText(_textColorNightController, _draft.textColorNight);
    _setControllerText(_textFontController, _draft.textFont);
    _setControllerText(_titleFontController, _draft.titleFont);
  }

  Future<void> _apply() async {
    setState(() {
      _draft.textColor = _draft.textColor.trim();
      _draft.textColorNight = _draft.textColorNight.trim();
    });
    _syncFieldsFromDraft();
    if (_draft.textColor != _baseline.textColor &&
        !_hexColorPattern.hasMatch(_draft.textColor)) {
      setState(() {
        _errorText = 'textColor 须为 #RRGGBB 格式（收到：${_draft.textColor}）';
        _resultText = '';
      });
      return;
    }
    if (_draft.textColorNight != _baseline.textColorNight &&
        !_hexColorPattern.hasMatch(_draft.textColorNight)) {
      setState(() {
        _errorText = 'textColorNight 须为 #RRGGBB 格式（收到：${_draft.textColorNight}）';
        _resultText = '';
      });
      return;
    }
    final Map<String, Object?> patch = _draft.patchAgainst(_baseline);
    if (patch.isEmpty) {
      setState(() {
        _errorText = '没有改动的字段，空 patch 不上送';
        _resultText = '';
      });
      return;
    }
    setState(() {
      _busy = true;
      _errorText = '';
      _resultText = '';
    });
    try {
      final Map<String, Object?> result = await widget.onApply(patch);
      if (!mounted) {
        return;
      }
      final List<String> mismatched = _stylePatchMismatches(result, patch);
      setState(() {
        _busy = false;
        // 回包写回 baseline/draft 不变：后续 patch 以实际落库值为基线，不因旧值重复上送而二次误报。
        _baseline = _ReaderStyle.fromMap(result);
        _draft = _ReaderStyle.fromMap(result);
        if (mismatched.isEmpty) {
          _errorText = '';
          _resultText = '已应用：${patch.keys.join(', ')}';
        } else {
          _errorText = '回包与提交补丁不一致：${mismatched.join(', ')}';
          _resultText = '';
        }
      });
      _syncFieldsFromDraft();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _errorText = '写入失败：${error.arktsCode} · ${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _errorText = '写入失败：$error';
      });
    }
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }

  Widget _sliderTile(
    BuildContext context, {
    required Key key,
    required String label,
    required String valueText,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text(label, style: theme.textTheme.labelLarge)),
            Text(valueText, style: theme.textTheme.bodyMedium),
          ],
        ),
        Slider(
          key: key,
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          label: valueText,
          onChanged: onChanged,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (BuildContext sheetInner, ScrollController controller) {
        final ThemeData sheetTheme = Theme.of(sheetInner);
        final List<DropdownMenuItem<int>> animItems = _kPageAnimLabels.entries
            .map((MapEntry<int, String> entry) => DropdownMenuItem<int>(
                  value: entry.key,
                  child: Text('${entry.key} · ${entry.value}'),
                ))
            .toList();
        if (!_kPageAnimLabels.containsKey(_draft.pageAnim)) {
          animItems.add(DropdownMenuItem<int>(
            value: _draft.pageAnim,
            child: Text('${_draft.pageAnim} · 未知'),
          ));
        }
        return Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            key: const Key('readerStylePanel'),
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text('样式调节', style: sheetTheme.textTheme.titleMedium),
                    ),
                    Text('styleSelect=${_draft.styleSelect}',
                        style: sheetTheme.textTheme.bodySmall),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: <Widget>[
                    _sliderTile(
                      sheetInner,
                      key: const Key('styleFontSizeSlider'),
                      label: '字号 fontSize',
                      valueText: '${_draft.fontSize}',
                      value: _draft.fontSize.toDouble(),
                      min: 12,
                      max: 40,
                      divisions: 28,
                      onChanged: (double value) {
                        setState(() {
                          _draft.fontSize = value.round();
                        });
                      },
                    ),
                    _sliderTile(
                      sheetInner,
                      key: const Key('styleLineHeightSlider'),
                      label: '行距 lineHeight',
                      valueText: _draft.lineHeight.toStringAsFixed(1),
                      value: _draft.lineHeight,
                      min: 1.0,
                      max: 3.0,
                      divisions: 20,
                      onChanged: (double value) {
                        setState(() {
                          _draft.lineHeight = (value * 10).round() / 10;
                        });
                      },
                    ),
                    _sliderTile(
                      sheetInner,
                      key: const Key('styleParagraphSpacingSlider'),
                      label: '段距 paragraphSpacing',
                      valueText: _draft.paragraphSpacing.toStringAsFixed(1),
                      value: _draft.paragraphSpacing,
                      min: 0,
                      max: 10,
                      divisions: 20,
                      onChanged: (double value) {
                        setState(() {
                          _draft.paragraphSpacing = (value * 2).round() / 2;
                        });
                      },
                    ),
                    _sliderTile(
                      sheetInner,
                      key: const Key('styleLetterSpacingSlider'),
                      label: '字距 letterSpacing',
                      valueText: _draft.letterSpacing.toStringAsFixed(1),
                      value: _draft.letterSpacing,
                      min: 0,
                      max: 2,
                      divisions: 20,
                      onChanged: (double value) {
                        setState(() {
                          _draft.letterSpacing = (value * 10).round() / 10;
                        });
                      },
                    ),
                    _sliderTile(
                      sheetInner,
                      key: const Key('stylePagePaddingSlider'),
                      label: '页边距 pagePadding',
                      valueText: '${_draft.pagePadding}',
                      value: _draft.pagePadding.toDouble(),
                      min: 0,
                      max: 64,
                      divisions: 64,
                      onChanged: (double value) {
                        setState(() {
                          _draft.pagePadding = value.round();
                        });
                      },
                    ),
                    _sectionTitle(sheetInner, '主题 theme'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: _kThemeValues.map((int value) {
                        return ChoiceChip(
                          key: Key('styleTheme$value'),
                          label: Text(_kThemeLabels[value] ?? '$value'),
                          selected: _draft.theme == value,
                          onSelected: (bool selected) {
                            if (!selected) {
                              return;
                            }
                            setState(() {
                              _draft.theme = value;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    _sectionTitle(sheetInner, '加粗 textBold（当前 ${_draft.textBold}）'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: _kTextWeightValues.map((int value) {
                        return ChoiceChip(
                          key: Key('styleTextBold$value'),
                          label: Text(_textWeightLabel(value)),
                          selected: _draft.textBold == value,
                          onSelected: (bool selected) {
                            if (!selected) {
                              return;
                            }
                            setState(() {
                              _draft.textBold = value;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    SwitchListTile(
                      key: const Key('styleTextItalicSwitch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('斜体 textItalic'),
                      value: _draft.textItalic,
                      onChanged: (bool value) {
                        setState(() {
                          _draft.textItalic = value;
                        });
                      },
                    ),
                    _sliderTile(
                      sheetInner,
                      key: const Key('styleHeaderFontSizeSlider'),
                      label: '页眉字号 headerFontSize',
                      valueText: '${_draft.headerFontSize}',
                      value: _draft.headerFontSize.toDouble(),
                      min: 6,
                      max: 32,
                      divisions: 26,
                      onChanged: (double value) {
                        setState(() {
                          _draft.headerFontSize = value.round();
                        });
                      },
                    ),
                    _sliderTile(
                      sheetInner,
                      key: const Key('styleFooterFontSizeSlider'),
                      label: '页脚字号 footerFontSize',
                      valueText: '${_draft.footerFontSize}',
                      value: _draft.footerFontSize.toDouble(),
                      min: 6,
                      max: 32,
                      divisions: 26,
                      onChanged: (double value) {
                        setState(() {
                          _draft.footerFontSize = value.round();
                        });
                      },
                    ),
                    SwitchListTile(
                      key: const Key('styleShowChapterTitleSwitch'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('章节标题 showChapterTitle'),
                      value: _draft.showChapterTitle,
                      onChanged: (bool value) {
                        setState(() {
                          _draft.showChapterTitle = value;
                        });
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          Text('翻页动画 pageAnim',
                              style: sheetTheme.textTheme.labelLarge),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButton<int>(
                              key: const Key('stylePageAnimDropdown'),
                              value: _draft.pageAnim,
                              isExpanded: true,
                              items: animItems,
                              onChanged: (int? value) {
                                if (value == null) {
                                  return;
                                }
                                setState(() {
                                  _draft.pageAnim = value;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    _sectionTitle(sheetInner, '动画速度 pageAnimSpeed'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: _kPageAnimSpeedLabels.entries
                          .map((MapEntry<int, String> entry) => ChoiceChip(
                                key: Key('stylePageAnimSpeed${entry.key}'),
                                label: Text('${entry.key} · ${entry.value}'),
                                selected: _draft.pageAnimSpeed == entry.key,
                                onSelected: (bool selected) {
                                  if (!selected) {
                                    return;
                                  }
                                  setState(() {
                                    _draft.pageAnimSpeed = entry.key;
                                  });
                                },
                              ))
                          .toList(),
                    ),
                    _sectionTitle(sheetInner, '文本与颜色（可选，hex 须 #RRGGBB）'),
                    TextField(
                      key: const Key('styleNameField'),
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: '样式名 name',
                        isDense: true,
                      ),
                      onChanged: (String value) {
                        setState(() {
                          _draft.name = value;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('styleTextColorField'),
                      controller: _textColorController,
                      decoration: const InputDecoration(
                        labelText: '正文颜色 textColor（#RRGGBB）',
                        isDense: true,
                      ),
                      onChanged: (String value) {
                        setState(() {
                          _draft.textColor = value;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('styleTextColorNightField'),
                      controller: _textColorNightController,
                      decoration: const InputDecoration(
                        labelText: '夜间正文颜色 textColorNight（#RRGGBB）',
                        isDense: true,
                      ),
                      onChanged: (String value) {
                        setState(() {
                          _draft.textColorNight = value;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('styleTextFontField'),
                      controller: _textFontController,
                      decoration: const InputDecoration(
                        labelText: '正文字体 textFont',
                        isDense: true,
                      ),
                      onChanged: (String value) {
                        setState(() {
                          _draft.textFont = value;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const Key('styleTitleFontField'),
                      controller: _titleFontController,
                      decoration: const InputDecoration(
                        labelText: '标题字体 titleFont',
                        isDense: true,
                      ),
                      onChanged: (String value) {
                        setState(() {
                          _draft.titleFont = value;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _draftReadout,
                      key: const Key('readerStylePanelReadout'),
                      style: sheetTheme.textTheme.bodySmall,
                    ),
                    if (_errorText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        _errorText,
                        key: const Key('readerStylePanelError'),
                        style: sheetTheme.textTheme.bodySmall
                            ?.copyWith(color: sheetTheme.colorScheme.error),
                      ),
                    ],
                    if (_resultText.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        _resultText,
                        key: const Key('readerStylePanelResult'),
                        style: sheetTheme.textTheme.bodySmall
                            ?.copyWith(color: sheetTheme.colorScheme.primary),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: FilledButton.tonal(
                            key: const Key('btnReaderStyleClose'),
                            onPressed: _busy
                                ? null
                                : () {
                                    Navigator.of(sheetInner).pop();
                                  },
                            child: const Text('关闭'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            key: const Key('btnReaderStyleApply'),
                            onPressed: _busy
                                ? null
                                : () {
                                    unawaited(_apply());
                                  },
                            child: const Text('应用'),
                          ),
                        ),
                      ],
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
}
