// read_record_page.dart —— 阅读记录屏（#527 迁移批；消费 record.overview / record.detail / record.sessions，registry 77）。
//
// 真源（只读）：entry/src/main/ets/ui/book/readRecord/
//   ReadRecordScreen.ets（三视图主屏 + 多选/更多操作）/ ReadRecordOverviewScreen.ets（总览页）
//   ReadRecordOverviewUseCase.ets / ReadRecordCharts.ets（统计宫格 + 柱状图）/ ReadRecordFormatter.ets
//   ReadRecordModels.ets（ReadRecordDate 本地日期工具）/ ReadRecordViewModel.ets（连续时段合并 20 分钟）
// 契约：entry/src/main/ets/bridge/methods/RecordMethods.ets（record.overview / record.detail / record.sessions，
//   统一分页信封 {items,total,nextCursor}，limit 默认 50；cursor 原样回传）；Dart typed client 见
//   bus_typed.g.dart 的 recordOverview / recordDetail / recordSessions。
// 路由：MainNavKey.ets:106 ROUTE_READ_RECORD='read_record' → main.dart 命名路由 /read_record。
//
// 功能点映射（ArkTS → Flutter）：
//   1. 主屏三视图（汇总/时间线/最后阅读）与总览页 → 本页三个 Tab：
//      · 总览：record.overview 每书 {name,totalMs,lastRead}；周期切换 日/周/月/年/总 + 日期导航
//        （range={start,end}，总=不传 range，与 ReadRecordOverviewScreen 周期/日期口径一致）；
//        汇总卡（累计阅读成就：共阅读 X / 已读 X · 已读 N 本书）；柱状图（ReadRecordCharts 向上对齐分档）；
//      · 按日明细：record.detail(date) 分页列表（书名/作者/时长），日期前翻/后翻/点选；
//      · 阅读时段：record.sessions(date) 分页列表，同书同作者间隔 ≤20 分钟合并连续时段并倒序（ViewModel 移植）。
//   2. 搜索：书名/作者不区分大小写包含过滤（ArkTS matches 同口径）；契约无服务端搜索 → 仅过滤已加载项。
//   3. 格式化：ReadRecordFormatter 逐函数移植（formatDuration/formatTotalReadingTime/formatReadDurationDone/formatClock）。
//   4. 分页：统一分页信封 nextCursor 加载（limit=50），页脚显示已加载/总数与「加载更多」。
//   5. 加载/空态/失败态：LoadingView / EmptyState / ErrorView（retry；BusException.arktsCode 透传）。
//
// 取舍（不迁移 / 不伪造）：
//   - 写面向（多选删除/清空/扫描修复/恢复删除确认/开启阅读记录开关）在 record.* 契约里没有写方法 → 不迁移、不造按钮；
//   - 总览页「阅读天数/已读完/在读」依赖每日明细全量或书架实体，契约未提供 → 不展示（汇总卡如实注明）；
//   - 总览柱状图的数据面：契约只给每书 totalMs（无逐日聚合）→ 按书累计时长前 10 画柱状图，分档/柱高/最小柱高
//     逐条移植 ReadRecordCharts；Y 轴标签用 formatDuration；
//   - 总览分页时汇总卡/图表基于「已加载项」并在卡片上标注已加载/总数；
//   - 明细行点击打开书籍需要 bookUrl（detail 实体无 bookUrl）；Flutter /book 以 bookUrl 为参数 → 明细/时段行不跳转，
//     总览行有 bookUrl 时跳 /book。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封的默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kRecordPageLimit = 50;

/// 连续阅读时段合并阈值：20 分钟（ReadRecordModels.ets CONTINUOUS_READ_SESSION_GAP_MILLIS）。
const int _kContinuousReadSessionGapMs = 20 * 60 * 1000;

/// 柱状图尺寸（ReadRecordCharts.ets CHART_HEIGHT / CHART_LABEL_HEIGHT）。
const double _kChartHeight = 140;
const double _kChartLabelHeight = 20;

/// 统计周期（ReadRecordModels.ets ReadPeriod；code 用于读数/句柄，range 走 record.overview）。
enum _RecordPeriod {
  day('DAY', '日'),
  week('WEEK', '周'),
  month('MONTH', '月'),
  year('YEAR', '年'),
  all('ALL', '总');

  const _RecordPeriod(this.code, this.label);

  final String code;
  final String label;
}

int _asInt(Object? value) {
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse('$value') ?? 0;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

/// 阅读时长格式化（ReadRecordFormatter.ets 逐函数移植；负数落 "0秒"）。
class _RecordFormatter {
  static const int _msPerMinute = 60 * 1000;
  static const int _msPerHour = 60 * _msPerMinute;
  static const int _msPerDay = 24 * _msPerHour;

  /// 上游 formatReadDuration：最多四段中文，全空返回 "0秒"。
  static String formatDuration(int millis) {
    final int days = (millis / _msPerDay).floor();
    final int hours = (millis.remainder(_msPerDay) / _msPerHour).floor();
    final int minutes = (millis.remainder(_msPerHour) / _msPerMinute).floor();
    final int seconds = (millis.remainder(_msPerMinute) / 1000).floor();
    final String dayPart = days > 0 ? '$days天' : '';
    final String hourPart = hours > 0 ? '$hours小时' : '';
    final String minutePart = minutes > 0 ? '$minutes分钟' : '';
    final String secondPart = seconds > 0 ? '$seconds秒' : '';
    final String text = '$dayPart$hourPart$minutePart$secondPart';
    return text.trim().isEmpty ? '0秒' : text;
  }

  /// 上游 total_reading_time_format: "共阅读 %1$s"。
  static String formatTotalReadingTime(int millis) =>
      '共阅读 ${formatDuration(millis)}';

  /// 上游 read_duration_done: "已读 %1$s"。
  static String formatReadDurationDone(int millis) =>
      '已读 ${formatDuration(millis)}';

  /// 时段起止时刻（时间线用）：HH:mm（本地时区）。
  static String formatClock(int ms) {
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    final String hour = date.hour < 10 ? '0${date.hour}' : '${date.hour}';
    final String minute = date.minute < 10
        ? '0${date.minute}'
        : '${date.minute}';
    return '$hour:$minute';
  }
}

/// 本地日期工具（ReadRecordDate 用到的子集：yyyy-MM-dd 字符串 + 本地时区，周起始为周一）。
class _RecordDate {
  static String _pad(int value) => value < 10 ? '0$value' : '$value';

  /// 毫秒 → 本地日期字符串（上游 ReadRecordDate.format）。
  static String format(int ms) {
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${date.year.toString().padLeft(4, '0')}-${_pad(date.month)}-${_pad(date.day)}';
  }

  static String today() => format(DateTime.now().millisecondsSinceEpoch);

  /// yyyy-MM-dd → 该日本地 0 点的毫秒；格式非法返回 null（上游 LocalDate.parse 抛异常的场景）。
  static int? parse(String day) {
    if (day.length != 10) {
      return null;
    }
    if (day.substring(4, 5) != '-' || day.substring(7, 8) != '-') {
      return null;
    }
    final int? year = int.tryParse(day.substring(0, 4));
    final int? month = int.tryParse(day.substring(5, 7));
    final int? date = int.tryParse(day.substring(8, 10));
    if (year == null || month == null || date == null) {
      return null;
    }
    if (month < 1 || month > 12 || date < 1 || date > 31) {
      return null;
    }
    final DateTime result = DateTime(year, month, date);
    if (result.year != year || result.month != month || result.day != date) {
      return null;
    }
    return result.millisecondsSinceEpoch;
  }

  static String addDays(String day, int delta) {
    final int? ms = parse(day);
    if (ms == null) {
      return day;
    }
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    return format(
      DateTime(date.year, date.month, date.day + delta).millisecondsSinceEpoch,
    );
  }

  static String addMonths(String day, int delta) {
    final int? ms = parse(day);
    if (ms == null) {
      return day;
    }
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    return format(
      DateTime(date.year, date.month + delta, date.day).millisecondsSinceEpoch,
    );
  }

  static String addYears(String day, int delta) {
    final int? ms = parse(day);
    if (ms == null) {
      return day;
    }
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    return format(
      DateTime(date.year + delta, date.month, date.day).millisecondsSinceEpoch,
    );
  }

  /// 周一为一周开始（上游 TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)）。
  static String startOfWeek(String day) {
    final int? ms = parse(day);
    if (ms == null) {
      return day;
    }
    final int weekday = DateTime.fromMillisecondsSinceEpoch(ms).weekday;
    return addDays(day, -(weekday - 1));
  }

  static String endOfWeek(String day) => addDays(startOfWeek(day), 6);

  static String startOfMonth(String day) {
    if (day.length < 8) {
      return day;
    }
    return '${day.substring(0, 8)}01';
  }

  static String endOfMonth(String day) {
    final int? ms = parse(day);
    if (ms == null) {
      return day;
    }
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(ms);
    final DateTime last = DateTime(date.year, date.month + 1, 0);
    return format(last.millisecondsSinceEpoch);
  }

  static String startOfYear(String day) {
    if (day.length < 5) {
      return day;
    }
    return '${day.substring(0, 5)}01-01';
  }

  static String endOfYear(String day) {
    if (day.length < 5) {
      return day;
    }
    return '${day.substring(0, 5)}12-31';
  }

  /// 上游 getPeriodRange：返回 [start, end]；ALL 返回空区间（isAll）。
  static _PeriodRange periodRange(_RecordPeriod period, String referenceDate) {
    switch (period) {
      case _RecordPeriod.day:
        return _PeriodRange(referenceDate, referenceDate);
      case _RecordPeriod.week:
        return _PeriodRange(
          startOfWeek(referenceDate),
          endOfWeek(referenceDate),
        );
      case _RecordPeriod.month:
        return _PeriodRange(
          startOfMonth(referenceDate),
          endOfMonth(referenceDate),
        );
      case _RecordPeriod.year:
        return _PeriodRange(
          startOfYear(referenceDate),
          endOfYear(referenceDate),
        );
      case _RecordPeriod.all:
        return const _PeriodRange('', '');
    }
  }
}

/// 周期范围；start/end 为空表示不限（ReadPeriod.ALL）。
class _PeriodRange {
  const _PeriodRange(this.start, this.end);

  final String start;
  final String end;

  bool get isAll => start.isEmpty;
}

/// record.overview 的一行：{bookUrl,name,totalMs,lastRead}（契约字段，不额外读字段）。
class _OverviewItem {
  const _OverviewItem({
    required this.bookUrl,
    required this.name,
    required this.totalMs,
    required this.lastRead,
  });

  final String bookUrl;
  final String name;
  final int totalMs;
  final int lastRead;
}

/// record.detail 的一行（展示用字段：bookName/bookAuthor/readTime）。
class _DetailItem {
  const _DetailItem({
    required this.bookName,
    required this.bookAuthor,
    required this.readTime,
  });

  final String bookName;
  final String bookAuthor;
  final int readTime;
}

/// record.sessions 的一行（展示用字段：bookName/bookAuthor/startTime/endTime）。
class _SessionItem {
  const _SessionItem({
    required this.bookName,
    required this.bookAuthor,
    required this.startTime,
    required this.endTime,
  });

  final String bookName;
  final String bookAuthor;
  final int startTime;
  final int endTime;

  _SessionItem extendedTo(int newEndTime) => _SessionItem(
    bookName: bookName,
    bookAuthor: bookAuthor,
    startTime: startTime,
    endTime: newEndTime,
  );
}

/// 上游 ReadRecordViewModel.mergeContinuousSessions：同书同作者且相邻间隔 ≤20 分钟的会话合并成一个时段。
/// 输入按 startTime 升序（record.sessions 契约按 DAO ORDER BY startTime ASC 返回）。
List<_SessionItem> _mergeContinuousSessions(List<_SessionItem> sessions) {
  if (sessions.isEmpty) {
    return <_SessionItem>[];
  }
  final List<_SessionItem> merged = <_SessionItem>[sessions.first];
  for (int i = 1; i < sessions.length; i++) {
    final _SessionItem current = sessions[i];
    final _SessionItem last = merged.last;
    if (current.bookName == last.bookName &&
        current.bookAuthor == last.bookAuthor &&
        (current.startTime - last.endTime) <= _kContinuousReadSessionGapMs) {
      merged[merged.length - 1] = last.extendedTo(current.endTime);
    } else {
      merged.add(current);
    }
  }
  return merged.reversed.toList();
}

class _ChartBar {
  const _ChartBar(this.label, this.value);

  final String label;
  final int value;
}

int _rawMaxTime(List<_ChartBar> bars) {
  int max = 1;
  for (final _ChartBar bar in bars) {
    if (bar.value > max) {
      max = bar.value;
    }
  }
  return max;
}

/// 上游 ReadRecordCharts 的向上对齐分档：1 分钟 / 5 分钟 / 1 小时 / 4 小时。
int _roundedMaxTime(int raw) {
  const int minute = 60 * 1000;
  const int hour = 60 * minute;
  if (raw < minute) {
    return minute;
  }
  if (raw < 10 * minute) {
    return ((raw + minute - 1) ~/ minute) * minute;
  }
  if (raw < hour) {
    return ((raw + 5 * minute - 1) ~/ (5 * minute)) * 5 * minute;
  }
  if (raw < 12 * hour) {
    return ((raw + hour - 1) ~/ hour) * hour;
  }
  const int fourHours = 4 * hour;
  return ((raw + fourHours - 1) ~/ fourHours) * fourHours;
}

/// 阅读时长分布柱状图（ReadRecordCharts.ReadingTimeBarChartCard 的 CustomPainter 等价实现）。
class _ReadingTimeBarChart extends StatelessWidget {
  const _ReadingTimeBarChart({required this.bars});

  final List<_ChartBar> bars;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int roundedMax = _roundedMaxTime(_rawMaxTime(bars));
    final TextStyle labelStyle =
        (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
          fontSize: 9,
          color: scheme.onSurfaceVariant,
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 64,
          height: _kChartHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              Text(
                _RecordFormatter.formatDuration(roundedMax),
                style: labelStyle,
                textAlign: TextAlign.end,
              ),
              Text('0', style: labelStyle, textAlign: TextAlign.end),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: _kChartHeight + _kChartLabelHeight,
            child: CustomPaint(
              key: const Key('recordChartBars'),
              painter: _TimeBarChartPainter(
                bars: bars,
                maxValue: roundedMax,
                barColor: scheme.primary,
                emptyBarColor: scheme.surfaceContainerHighest,
                labelStyle: labelStyle,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ],
    );
  }
}

class _TimeBarChartPainter extends CustomPainter {
  _TimeBarChartPainter({
    required this.bars,
    required this.maxValue,
    required this.barColor,
    required this.emptyBarColor,
    required this.labelStyle,
  });

  final List<_ChartBar> bars;
  final int maxValue;
  final Color barColor;
  final Color emptyBarColor;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty || size.width <= 0 || size.height <= _kChartLabelHeight) {
      return;
    }
    final double chartHeight = size.height - _kChartLabelHeight;
    final double slot = size.width / bars.length;
    final double barWidth = slot * 0.6;
    final Paint paint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < bars.length; i++) {
      final _ChartBar bar = bars[i];
      final double ratio = maxValue <= 0 ? 0 : bar.value / maxValue;
      double height = chartHeight * ratio.clamp(0.0, 1.0);
      if (height < 2) {
        height = 2;
      }
      paint.color = bar.value > 0 ? barColor : emptyBarColor;
      final Rect rect = Rect.fromLTWH(
        i * slot + (slot - barWidth) / 2,
        chartHeight - height,
        barWidth,
        height,
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        paint,
      );
      final TextPainter textPainter = TextPainter(
        text: TextSpan(text: bar.label, style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: slot > 4 ? slot - 2 : slot);
      textPainter.paint(
        canvas,
        Offset(i * slot + (slot - textPainter.width) / 2, chartHeight + 2),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimeBarChartPainter oldDelegate) {
    if (oldDelegate.maxValue != maxValue ||
        oldDelegate.barColor != barColor ||
        oldDelegate.emptyBarColor != emptyBarColor ||
        oldDelegate.labelStyle != labelStyle ||
        oldDelegate.bars.length != bars.length) {
      return true;
    }
    for (int i = 0; i < bars.length; i++) {
      if (oldDelegate.bars[i].value != bars[i].value ||
          oldDelegate.bars[i].label != bars[i].label) {
        return true;
      }
    }
    return false;
  }
}

/// 列表页脚：nextCursor 分页加载（加载更多 / 加载中 / 失败重试 / 已加载全部）。
class _PaginationFooter extends StatelessWidget {
  const _PaginationFooter({
    super.key,
    required this.loaded,
    required this.total,
    required this.hasMore,
    required this.loadingMore,
    required this.moreErrorText,
    required this.moreKey,
    required this.retryKey,
    required this.onLoadMore,
  });

  final int loaded;
  final int total;
  final bool hasMore;
  final bool loadingMore;
  final String moreErrorText;
  final Key moreKey;
  final Key retryKey;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    if (moreErrorText.isNotEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: <Widget>[
            Text(
              moreErrorText,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 4),
            OutlinedButton(
              key: retryKey,
              onPressed: loadingMore ? null : onLoadMore,
              child: const Text('重试加载更多'),
            ),
          ],
        ),
      );
    }
    if (hasMore) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: OutlinedButton(
            key: moreKey,
            onPressed: loadingMore ? null : onLoadMore,
            child: loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 $loaded / 共 $total 条）'),
          ),
        ),
      );
    }
    if (loaded > 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(
            '已加载全部 $loaded 条',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

class ReadRecordPage extends StatefulWidget {
  const ReadRecordPage({super.key});

  @override
  State<ReadRecordPage> createState() => _ReadRecordPageState();
}

class _ReadRecordPageState extends State<ReadRecordPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 3,
    vsync: this,
  );
  final TextEditingController _searchController = TextEditingController();

  String _phase = 'booting';
  String _hubDetail = '';
  BusException? _bootError;

  _RecordPeriod _period = _RecordPeriod.all;
  String _referenceDate = _RecordDate.today();
  String _selectedDate = _RecordDate.today();
  String _searchKey = '';

  List<_OverviewItem> _overviewItems = <_OverviewItem>[];
  int _overviewTotal = 0;
  String? _overviewNextCursor;
  bool _overviewLoading = false;
  bool _overviewMoreLoading = false;
  BusException? _overviewError;
  String _overviewErrorText = '';
  String _overviewMoreErrorText = '';
  int _overviewEpoch = 0;

  List<_DetailItem> _detailItems = <_DetailItem>[];
  int _detailTotal = 0;
  String? _detailNextCursor;
  bool _detailLoading = false;
  bool _detailMoreLoading = false;
  BusException? _detailError;
  String _detailErrorText = '';
  String _detailMoreErrorText = '';
  int _detailEpoch = 0;

  List<_SessionItem> _sessionRaw = <_SessionItem>[];
  List<_SessionItem> _sessionMerged = <_SessionItem>[];
  int _sessionTotal = 0;
  String? _sessionNextCursor;
  bool _sessionLoading = false;
  bool _sessionMoreLoading = false;
  BusException? _sessionError;
  String _sessionErrorText = '';
  String _sessionMoreErrorText = '';
  int _sessionEpoch = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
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
              _hubDetail = detail;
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
        _hubDetail = error.toString();
        _bootError = error;
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _phase = hub.phase;
      _hubDetail = hub.detail;
      _bootError = null;
    });
    if (hub.phase != 'ready') {
      return;
    }
    unawaited(_resetAndLoadOverview());
    unawaited(_resetAndLoadDetail());
    unawaited(_resetAndLoadSessions());
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _hubDetail = '';
      _bootError = null;
    });
    await _boot();
  }

  Map<String, Object?>? _overviewRangeParam() {
    if (_period == _RecordPeriod.all) {
      return null;
    }
    final _PeriodRange range = _RecordDate.periodRange(_period, _referenceDate);
    if (range.isAll) {
      return null;
    }
    return <String, Object?>{'start': range.start, 'end': range.end};
  }

  Future<void> _resetAndLoadOverview() async {
    _overviewEpoch += 1;
    setState(() {
      _overviewItems = <_OverviewItem>[];
      _overviewTotal = 0;
      _overviewNextCursor = null;
      _overviewLoading = false;
      _overviewMoreLoading = false;
      _overviewError = null;
      _overviewErrorText = '';
      _overviewMoreErrorText = '';
    });
    await _loadOverview();
  }

  Future<void> _loadOverview({bool append = false}) async {
    if (append) {
      if (_overviewLoading ||
          _overviewMoreLoading ||
          _overviewNextCursor == null) {
        return;
      }
    } else if (_overviewLoading) {
      return;
    }
    final int epoch = _overviewEpoch;
    final Map<String, Object?>? range = _overviewRangeParam();
    final String? cursor = append ? _overviewNextCursor : null;
    setState(() {
      if (append) {
        _overviewMoreLoading = true;
        _overviewMoreErrorText = '';
      } else {
        _overviewLoading = true;
        _overviewError = null;
        _overviewErrorText = '';
        _overviewMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .recordOverview(
            range: range,
            limit: _kRecordPageLimit,
            cursor: cursor,
          );
      if (!mounted || epoch != _overviewEpoch) {
        return;
      }
      final List<_OverviewItem> items = _parseOverviewItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _overviewItems = append
            ? <_OverviewItem>[..._overviewItems, ...items]
            : items;
        _overviewTotal = total;
        _overviewNextCursor = next;
        _overviewLoading = false;
        _overviewMoreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _overviewEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _overviewMoreLoading = false;
          _overviewMoreErrorText =
              '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _overviewLoading = false;
          _overviewError = error;
          _overviewErrorText = '阅读记录加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _overviewEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _overviewMoreLoading = false;
          _overviewMoreErrorText = '加载更多失败：$error';
        } else {
          _overviewLoading = false;
          _overviewError = null;
          _overviewErrorText = '阅读记录加载失败：$error';
        }
      });
    }
  }

  Future<void> _resetAndLoadDetail() async {
    _detailEpoch += 1;
    setState(() {
      _detailItems = <_DetailItem>[];
      _detailTotal = 0;
      _detailNextCursor = null;
      _detailLoading = false;
      _detailMoreLoading = false;
      _detailError = null;
      _detailErrorText = '';
      _detailMoreErrorText = '';
    });
    await _loadDetail();
  }

  Future<void> _loadDetail({bool append = false}) async {
    if (append) {
      if (_detailLoading || _detailMoreLoading || _detailNextCursor == null) {
        return;
      }
    } else if (_detailLoading) {
      return;
    }
    final int epoch = _detailEpoch;
    final String date = _selectedDate;
    final String? cursor = append ? _detailNextCursor : null;
    setState(() {
      if (append) {
        _detailMoreLoading = true;
        _detailMoreErrorText = '';
      } else {
        _detailLoading = true;
        _detailError = null;
        _detailErrorText = '';
        _detailMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .recordDetail(date: date, limit: _kRecordPageLimit, cursor: cursor);
      if (!mounted || epoch != _detailEpoch) {
        return;
      }
      final List<_DetailItem> items = _parseDetailItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _detailItems = append
            ? <_DetailItem>[..._detailItems, ...items]
            : items;
        _detailTotal = total;
        _detailNextCursor = next;
        _detailLoading = false;
        _detailMoreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _detailEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _detailMoreLoading = false;
          _detailMoreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _detailLoading = false;
          _detailError = error;
          _detailErrorText = '按日明细加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _detailEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _detailMoreLoading = false;
          _detailMoreErrorText = '加载更多失败：$error';
        } else {
          _detailLoading = false;
          _detailError = null;
          _detailErrorText = '按日明细加载失败：$error';
        }
      });
    }
  }

  Future<void> _resetAndLoadSessions() async {
    _sessionEpoch += 1;
    setState(() {
      _sessionRaw = <_SessionItem>[];
      _sessionMerged = <_SessionItem>[];
      _sessionTotal = 0;
      _sessionNextCursor = null;
      _sessionLoading = false;
      _sessionMoreLoading = false;
      _sessionError = null;
      _sessionErrorText = '';
      _sessionMoreErrorText = '';
    });
    await _loadSessions();
  }

  Future<void> _loadSessions({bool append = false}) async {
    if (append) {
      if (_sessionLoading ||
          _sessionMoreLoading ||
          _sessionNextCursor == null) {
        return;
      }
    } else if (_sessionLoading) {
      return;
    }
    final int epoch = _sessionEpoch;
    final String date = _selectedDate;
    final String? cursor = append ? _sessionNextCursor : null;
    setState(() {
      if (append) {
        _sessionMoreLoading = true;
        _sessionMoreErrorText = '';
      } else {
        _sessionLoading = true;
        _sessionError = null;
        _sessionErrorText = '';
        _sessionMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .recordSessions(date: date, limit: _kRecordPageLimit, cursor: cursor);
      if (!mounted || epoch != _sessionEpoch) {
        return;
      }
      final List<_SessionItem> items = _parseSessionItems(page['items']);
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _sessionRaw = append ? <_SessionItem>[..._sessionRaw, ...items] : items;
        _sessionMerged = _mergeContinuousSessions(_sessionRaw);
        _sessionTotal = total;
        _sessionNextCursor = next;
        _sessionLoading = false;
        _sessionMoreLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _sessionEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _sessionMoreLoading = false;
          _sessionMoreErrorText = '加载更多失败（${error.arktsCode}）：${error.message}';
        } else {
          _sessionLoading = false;
          _sessionError = error;
          _sessionErrorText = '阅读时段加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _sessionEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _sessionMoreLoading = false;
          _sessionMoreErrorText = '加载更多失败：$error';
        } else {
          _sessionLoading = false;
          _sessionError = null;
          _sessionErrorText = '阅读时段加载失败：$error';
        }
      });
    }
  }

  List<_OverviewItem> _parseOverviewItems(Object? raw) {
    if (raw is! List) {
      return <_OverviewItem>[];
    }
    final List<_OverviewItem> items = <_OverviewItem>[];
    for (final Object? entry in raw) {
      if (entry is! Map) {
        continue;
      }
      final Map<String, Object?> row = Map<String, Object?>.from(entry);
      items.add(
        _OverviewItem(
          bookUrl: _asString(row['bookUrl']),
          name: _asString(row['name']),
          totalMs: _asInt(row['totalMs']),
          lastRead: _asInt(row['lastRead']),
        ),
      );
    }
    return items;
  }

  List<_DetailItem> _parseDetailItems(Object? raw) {
    if (raw is! List) {
      return <_DetailItem>[];
    }
    final List<_DetailItem> items = <_DetailItem>[];
    for (final Object? entry in raw) {
      if (entry is! Map) {
        continue;
      }
      final Map<String, Object?> row = Map<String, Object?>.from(entry);
      items.add(
        _DetailItem(
          bookName: _asString(row['bookName']),
          bookAuthor: _asString(row['bookAuthor']),
          readTime: _asInt(row['readTime']),
        ),
      );
    }
    return items;
  }

  List<_SessionItem> _parseSessionItems(Object? raw) {
    if (raw is! List) {
      return <_SessionItem>[];
    }
    final List<_SessionItem> items = <_SessionItem>[];
    for (final Object? entry in raw) {
      if (entry is! Map) {
        continue;
      }
      final Map<String, Object?> row = Map<String, Object?>.from(entry);
      items.add(
        _SessionItem(
          bookName: _asString(row['bookName']),
          bookAuthor: _asString(row['bookAuthor']),
          startTime: _asInt(row['startTime']),
          endTime: _asInt(row['endTime']),
        ),
      );
    }
    return items;
  }

  bool _matches(String bookName, String bookAuthor) {
    final String lower = _searchKey.toLowerCase();
    if (lower.isEmpty) {
      return true;
    }
    return bookName.toLowerCase().contains(lower) ||
        bookAuthor.toLowerCase().contains(lower);
  }

  Future<void> _setPeriod(_RecordPeriod period) async {
    if (_period == period) {
      return;
    }
    setState(() {
      _period = period;
    });
    await _resetAndLoadOverview();
  }

  void _shiftReferenceDate(int delta) {
    if (_period == _RecordPeriod.all) {
      return;
    }
    final String next = switch (_period) {
      _RecordPeriod.day => _RecordDate.addDays(_referenceDate, delta),
      _RecordPeriod.week => _RecordDate.addDays(_referenceDate, delta * 7),
      _RecordPeriod.month => _RecordDate.addMonths(_referenceDate, delta),
      _RecordPeriod.year => _RecordDate.addYears(_referenceDate, delta),
      _RecordPeriod.all => _referenceDate,
    };
    if (next == _referenceDate) {
      return;
    }
    setState(() {
      _referenceDate = next;
    });
    unawaited(_resetAndLoadOverview());
  }

  Future<String?> _pickDay(String current) async {
    final int? ms = _RecordDate.parse(current);
    final DateTime first = DateTime(2000);
    final DateTime last = DateTime(2100, 12, 31);
    DateTime initial = ms == null
        ? DateTime.now()
        : DateTime.fromMillisecondsSinceEpoch(ms);
    if (initial.isBefore(first)) {
      initial = first;
    }
    if (initial.isAfter(last)) {
      initial = last;
    }
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (picked == null) {
      return null;
    }
    return _RecordDate.format(picked.millisecondsSinceEpoch);
  }

  Future<void> _pickReferenceDate() async {
    final String? day = await _pickDay(_referenceDate);
    if (day == null || !mounted || day == _referenceDate) {
      return;
    }
    setState(() {
      _referenceDate = day;
    });
    await _resetAndLoadOverview();
  }

  Future<void> _applySelectedDate(String date) async {
    if (date == _selectedDate) {
      return;
    }
    setState(() {
      _selectedDate = date;
    });
    await Future.wait(<Future<void>>[
      _resetAndLoadDetail(),
      _resetAndLoadSessions(),
    ]);
  }

  Future<void> _pickSelectedDate() async {
    final String? day = await _pickDay(_selectedDate);
    if (day == null || !mounted) {
      return;
    }
    await _applySelectedDate(day);
  }

  void _shiftSelectedDate(int delta) {
    final String next = _RecordDate.addDays(_selectedDate, delta);
    if (next == _selectedDate) {
      return;
    }
    unawaited(_applySelectedDate(next));
  }

  String _readout() {
    final String range = _period == _RecordPeriod.all
        ? 'all'
        : '${_period.code}:$_referenceDate';
    return 'phase=$_phase range=$range date=$_selectedDate '
        'overview=${_overviewItems.length}/$_overviewTotal '
        'detail=${_detailItems.length}/$_detailTotal '
        'sessions=${_sessionRaw.length}/$_sessionTotal merged=${_sessionMerged.length} '
        'nextOverview=${_overviewNextCursor ?? '-'}';
  }

  String _rangeLabel() {
    if (_period == _RecordPeriod.all) {
      return '全部（无 range：record.overview 取最后阅读聚合）';
    }
    final _PeriodRange range = _RecordDate.periodRange(_period, _referenceDate);
    return '${_period.label}：${range.start} ~ ${range.end}';
  }

  Widget _buildBody(BuildContext context) {
    final bool hubFailed = _phase == 'bus-error' || _phase == 'boot-timeout';
    if (hubFailed) {
      return ErrorView(
        message: 'bus 引导失败：${_hubDetail.isEmpty ? _phase : _hubDetail}',
        error: _bootError,
        onRetry: () => unawaited(_retryBoot()),
      );
    }
    if (_phase != 'ready') {
      return LoadingView(
        label:
            'boot gate: $_phase${_hubDetail.isEmpty ? '' : ' · $_hubDetail'}',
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
                key: const Key('recordReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            key: const Key('recordSearch'),
            controller: _searchController,
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search, size: 20),
              hintText: '搜索书名 / 作者（仅过滤已加载项）',
              border: OutlineInputBorder(),
            ),
            onChanged: (String value) {
              setState(() {
                _searchKey = value;
              });
            },
          ),
        ),
        TabBar(
          controller: _tabController,
          tabs: const <Widget>[
            Tab(key: Key('recordTabOverview'), text: '总览'),
            Tab(key: Key('recordTabDetail'), text: '按日明细'),
            Tab(key: Key('recordTabSessions'), text: '阅读时段'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: <Widget>[
              _buildOverviewTab(context),
              _buildDetailTab(context),
              _buildSessionsTab(context),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPeriodBar(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: <Widget>[
          for (final _RecordPeriod period in _RecordPeriod.values) ...<Widget>[
            ChoiceChip(
              key: Key('recordPeriod-${period.code}'),
              label: Text(period.label),
              selected: _period == period,
              onSelected: (bool selected) {
                if (selected) {
                  unawaited(_setPeriod(period));
                }
              },
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildReferenceDateBar(BuildContext context) {
    final bool isAll = _period == _RecordPeriod.all;
    return Row(
      children: <Widget>[
        IconButton(
          key: const Key('recordOverviewDatePrev'),
          icon: const Icon(Icons.chevron_left),
          tooltip: '上一周期',
          onPressed: isAll ? null : () => _shiftReferenceDate(-1),
        ),
        Expanded(
          child: TextButton(
            key: const Key('recordOverviewDatePick'),
            onPressed: isAll ? null : () => unawaited(_pickReferenceDate()),
            child: Text(isAll ? '全部' : _referenceDate),
          ),
        ),
        IconButton(
          key: const Key('recordOverviewDateNext'),
          icon: const Icon(Icons.chevron_right),
          tooltip: '下一周期',
          onPressed: isAll ? null : () => _shiftReferenceDate(1),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int totalMs = _overviewItems.fold<int>(
      0,
      (int sum, _OverviewItem item) => sum + item.totalMs,
    );
    final bool partial =
        _overviewNextCursor != null || _overviewItems.length < _overviewTotal;
    final String booksLine = partial
        ? '${_RecordFormatter.formatReadDurationDone(totalMs)} · 已加载 ${_overviewItems.length} / 共 $_overviewTotal 本书'
        : '${_RecordFormatter.formatReadDurationDone(totalMs)} · 已读 ${_overviewItems.length} 本书';
    return Card(
      key: const Key('recordSummary'),
      color: scheme.primary,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '累计阅读成就',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _RecordFormatter.formatTotalReadingTime(totalMs),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: scheme.onPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              booksLine,
              key: const Key('recordSummaryLine'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '范围：${_rangeLabel()}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onPrimary,
              ),
            ),
            Text(
              '阅读天数 / 已读完 / 在读：record.* 契约未提供，未展示',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartCard(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_OverviewItem> ranked = List<_OverviewItem>.of(_overviewItems)
      ..sort(
        (_OverviewItem a, _OverviewItem b) => b.totalMs.compareTo(a.totalMs),
      );
    final List<_ChartBar> bars = ranked
        .take(10)
        .map(
          (_OverviewItem item) =>
              _ChartBar(item.name.isEmpty ? '（未命名）' : item.name, item.totalMs),
        )
        .toList();
    if (bars.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      key: const Key('recordChart'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.bar_chart, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text('阅读时长分布', style: theme.textTheme.titleSmall),
              ],
            ),
            Text(
              '按书累计阅读时长（当前范围前 ${bars.length} 本；向上对齐分档）',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            _ReadingTimeBarChart(bars: bars),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewRow(
    BuildContext context,
    int index,
    _OverviewItem item,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String name = item.name.isEmpty ? '（未命名）' : item.name;
    return ListTile(
      key: Key('recordOverviewItem-$index'),
      dense: true,
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '最后阅读 ${_RecordDate.format(item.lastRead)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        _RecordFormatter.formatDuration(item.totalMs),
        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary),
      ),
      onTap: () => _openBook(context, item.bookUrl),
    );
  }

  void _openBook(BuildContext context, String bookUrl) {
    if (bookUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('该书未在书架中（bookUrl 为空），无法打开详情')),
      );
      return;
    }
    unawaited(Navigator.of(context).pushNamed('/book', arguments: bookUrl));
  }

  Widget _buildOverviewTab(BuildContext context) {
    if (_overviewError != null || _overviewErrorText.isNotEmpty) {
      return ErrorView(
        message: _overviewErrorText,
        error: _overviewError,
        onRetry: () => unawaited(_resetAndLoadOverview()),
      );
    }
    if (_overviewLoading && _overviewItems.isEmpty) {
      return const LoadingView(label: '正在读取阅读记录…');
    }
    final List<_OverviewItem> visible = _overviewItems
        .where((_OverviewItem item) => _matches(item.name, ''))
        .toList();
    return RefreshIndicator(
      onRefresh: _resetAndLoadOverview,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: <Widget>[
          _buildPeriodBar(context),
          _buildReferenceDateBar(context),
          _buildSummaryCard(context),
          if (_overviewItems.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _buildChartCard(context),
          ],
          const SizedBox(height: 4),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: EmptyState(
                icon: Icons.menu_book_outlined,
                message: _overviewItems.isEmpty
                    ? '暂无阅读记录'
                    : '没有匹配“$_searchKey”的阅读记录',
              ),
            )
          else
            for (int i = 0; i < visible.length; i++)
              _buildOverviewRow(context, i, visible[i]),
          _PaginationFooter(
            key: const Key('recordOverviewFooter'),
            loaded: _overviewItems.length,
            total: _overviewTotal,
            hasMore: _overviewNextCursor != null,
            loadingMore: _overviewMoreLoading,
            moreErrorText: _overviewMoreErrorText,
            moreKey: const Key('recordOverviewMore'),
            retryKey: const Key('recordOverviewMoreRetry'),
            onLoadMore: () => unawaited(_loadOverview(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedDateBar(BuildContext context, String prefix) {
    return Row(
      children: <Widget>[
        IconButton(
          key: Key('record${prefix}DatePrev'),
          icon: const Icon(Icons.chevron_left),
          tooltip: '前一天',
          onPressed: () => _shiftSelectedDate(-1),
        ),
        Expanded(
          child: TextButton(
            key: Key('record${prefix}DatePick'),
            onPressed: () => unawaited(_pickSelectedDate()),
            child: Text(_selectedDate),
          ),
        ),
        IconButton(
          key: Key('record${prefix}DateNext'),
          icon: const Icon(Icons.chevron_right),
          tooltip: '后一天',
          onPressed: () => _shiftSelectedDate(1),
        ),
      ],
    );
  }

  Widget _buildDetailTab(BuildContext context) {
    return Column(
      children: <Widget>[
        _buildSelectedDateBar(context, 'Detail'),
        Expanded(child: _buildDetailBody(context)),
      ],
    );
  }

  Widget _buildDetailBody(BuildContext context) {
    if (_detailError != null || _detailErrorText.isNotEmpty) {
      return ErrorView(
        message: _detailErrorText,
        error: _detailError,
        onRetry: () => unawaited(_resetAndLoadDetail()),
      );
    }
    if (_detailLoading && _detailItems.isEmpty) {
      return LoadingView(label: '正在读取 $_selectedDate 的阅读明细…');
    }
    final List<_DetailItem> visible = _detailItems
        .where((_DetailItem item) => _matches(item.bookName, item.bookAuthor))
        .toList();
    if (visible.isEmpty && _detailNextCursor == null) {
      return EmptyState(
        icon: Icons.menu_book_outlined,
        message: _detailItems.isEmpty
            ? '$_selectedDate 没有阅读明细'
            : '没有匹配“$_searchKey”的阅读明细',
      );
    }
    return RefreshIndicator(
      onRefresh: _resetAndLoadDetail,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: <Widget>[
          for (int i = 0; i < visible.length; i++)
            _buildDetailRow(context, i, visible[i]),
          _PaginationFooter(
            key: const Key('recordDetailFooter'),
            loaded: _detailItems.length,
            total: _detailTotal,
            hasMore: _detailNextCursor != null,
            loadingMore: _detailMoreLoading,
            moreErrorText: _detailMoreErrorText,
            moreKey: const Key('recordDetailMore'),
            retryKey: const Key('recordDetailMoreRetry'),
            onLoadMore: () => unawaited(_loadDetail(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, int index, _DetailItem item) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String author = item.bookAuthor.isEmpty ? '未知作者' : item.bookAuthor;
    return ListTile(
      key: Key('recordDetailItem-$index'),
      dense: true,
      title: Text(item.bookName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(author, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(
        _RecordFormatter.formatDuration(item.readTime),
        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary),
      ),
    );
  }

  Widget _buildSessionsTab(BuildContext context) {
    return Column(
      children: <Widget>[
        _buildSelectedDateBar(context, 'Sessions'),
        Expanded(child: _buildSessionsBody(context)),
      ],
    );
  }

  Widget _buildSessionsBody(BuildContext context) {
    if (_sessionError != null || _sessionErrorText.isNotEmpty) {
      return ErrorView(
        message: _sessionErrorText,
        error: _sessionError,
        onRetry: () => unawaited(_resetAndLoadSessions()),
      );
    }
    if (_sessionLoading && _sessionRaw.isEmpty) {
      return LoadingView(label: '正在读取 $_selectedDate 的阅读时段…');
    }
    final List<_SessionItem> visible = _sessionMerged
        .where((_SessionItem item) => _matches(item.bookName, item.bookAuthor))
        .toList();
    if (visible.isEmpty && _sessionNextCursor == null) {
      return EmptyState(
        icon: Icons.timeline,
        message: _sessionRaw.isEmpty
            ? '$_selectedDate 没有阅读时段记录'
            : '没有匹配“$_searchKey”的阅读时段',
      );
    }
    final ThemeData theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: _resetAndLoadSessions,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '已加载原始时段 ${_sessionRaw.length} 段，合并后 ${_sessionMerged.length} 段（同书同作者间隔 ≤20 分钟合并，倒序）',
              key: const Key('recordSessionMergeNote'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (int i = 0; i < visible.length; i++)
            _buildSessionRow(context, i, visible[i]),
          _PaginationFooter(
            key: const Key('recordSessionsFooter'),
            loaded: _sessionRaw.length,
            total: _sessionTotal,
            hasMore: _sessionNextCursor != null,
            loadingMore: _sessionMoreLoading,
            moreErrorText: _sessionMoreErrorText,
            moreKey: const Key('recordSessionsMore'),
            retryKey: const Key('recordSessionsMoreRetry'),
            onLoadMore: () => unawaited(_loadSessions(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionRow(BuildContext context, int index, _SessionItem item) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String author = item.bookAuthor.isEmpty ? '未知作者' : item.bookAuthor;
    final String clock =
        '${_RecordFormatter.formatClock(item.startTime)} - ${_RecordFormatter.formatClock(item.endTime)}';
    return ListTile(
      key: Key('recordSessionItem-$index'),
      dense: true,
      title: Text(item.bookName, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '$clock · $author',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        _RecordFormatter.formatDuration(item.endTime - item.startTime),
        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('阅读记录')),
      body: SafeArea(
        child: Builder(
          builder: (BuildContext bodyContext) => _buildBody(bodyContext),
        ),
      ),
    );
  }
}
