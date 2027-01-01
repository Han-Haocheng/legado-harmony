// txt_toc_preview_page.dart —— TXT 目录规则预览屏（#527 迁移批；消费 toc.preview/shelf.getBook/updateBook/
// reader.chapter.content/txtTocRule.list，registry 99）。
//
// 真源（只读）：entry/src/main/ets/ui/book/toc/rule/preview/TxtTocRulePreviewScreen.ets（655 行）
// 契约：entry/src/main/ets/bridge/methods/RuleMethods.ets
//   toc.preview(bookUrl:string, ruleId?:number) → {chapters:[{title,url}]}（规则现算，不落库；
//     ruleId 缺省用 book.tocUrl，空则取规则表第一条非空 chapterRule；非法正则 0 章；章名最多 500 条，
//     url = md5Encode16(originName + 命中序号 + title)）
//   txtTocRule.list(limit?,cursor?) → {items,total,nextCursor}；txtTocRule.save(rule:object) → TxtTocRule
//   shelf.getBook(bookUrl) → bookRow（9 字段，无 tocUrl）；shelf.updateBook(patch含 bookUrl, tocUrl) → bookRow
//   reader.chapter.content(bookUrl,index,processed?) → {bookUrl,index,title,content,chapterCount,processed}
//   shelf.listBooks() → Book[]（选书用）
// 路由：MainNavKey.ets:123 ROUTE_TXT_TOC_RULE_PREVIEW='txt/toc/rule/preview' → main.dart 命名路由
//   /txt/toc/rule/preview；参数同 TxtTocRulePreviewParam（MainNavKey.ets:262-265）：arguments Map
//   {bookUrl, currentTocRegex}（也兼容 arguments 直接为 bookUrl 字符串）。
//
// 功能点映射（ArkTS 预览屏 → Flutter）：
//   1. 选书：路由带 bookUrl 直接装载（shelf.getBook）；未带 bookUrl 时本页书架选书（shelf.listBooks）
//      + 顶栏「选书」可随时切换；shelf.getBook 失败走 ErrorView（arktsCode 透传 + retry）；
//   2. 规则列表：txtTocRule.list 统一分页信封（limit=50、nextCursor「加载更多」）；规则卡显示名称/正则/
//      示例/已试算章数；搜索过滤 name/chapterRule/example contains ignoreCase（ArkTS filterRules 同口径）；
//      网格/列表切换（ArkTS layout 1=网格 0=列表）；当前规则高亮描边（currentTocRegex || 应用后的规则）；
//   3. 试算：点规则卡 → toc.preview(bookUrl, ruleId) → 缓存结果并弹章节列表（最多 500 条；满 500 标
//      「≥500 章」——契约不提供总数，不假装总数）；顶栏「当前规则」→ toc.preview(bookUrl)（ruleId 缺省，
//      走 book.tocUrl / 首条非空规则）；已缓存章节点开直接复用，避免重复 32MB 正文重读；
//   4. 章节弹层：章节标题列表 + 序号 + url 读数；点章节看正文预览（reader.chapter.content(index，
//      processed=true)，取当前章节库章节）；「编辑」「应用」；空命中提示与 ArkTS 同文本；
//   5. 应用规则（ArkTS ApplyRule）：shelf.updateBook(patch:{bookUrl,tocUrl=rule.chapterRule}) → 成功记
//      selectedRule、SnackBar「已应用规则：X（回目录页重新解析后生效）」并回退上一页（ArkTS onApplied→back）；
//   6. 编辑规则（ArkTS saveRuleAndRefresh）：共用规则屏的编辑对话框（txtTocRule.save）→ 替换该条 + 立即
//      重算本条（toc.preview(ruleId) 回填章数缓存）并高亮，与「保存后重算」一致；
//   7. 管理（ArkTS onOpenManage）：跳 /txt/toc/rule 带 pickForBookUrl=bookUrl、initialRule=selectedRule；
//      返回后重拉规则首页并清试算缓存；
//   8. 空/加载/失败：LoadingView / EmptyState / ErrorView（arktsCode 透传 + retry）；
//   9. 读数行 txtTocPreviewReadout：phase / 书 / 规则已加载-总数 / 搜索 / 布局 / 已试算数 / 当前规则 / 最近操作。
//
// 取舍（如实标注，不伪造契约外语义）：
//   - 上游/ArkTS 进页即对全部规则一次性试算章数：本端 toc.preview 按单条规则现算且服务端每次重读正文，
//     改为点卡按需试算 + 缓存，避免 N 次正文重读；
//   - ArkTS 预览屏展示「实际命中总数」（不封顶）+ 前 500 标题；契约只回 chapters 数组（最多 500），
//     故本端章数显示为数组长度，满 500 显示「≥500 章」，不显示提示性总数；
//   - shelf.getBook 投影（ShelfMethods.ets#bookRow:20-30）不含 tocUrl → 无法从回包读回当前生效规则；
//     currentTocRegex 由路由参数带入，应用成功后以本地 selectedRule 记录；
//   - shelf.updateBook 回包同样不含 tocUrl → 应用成功以成功回执 + 本地 selectedRule 为准（读回字段不可得，
//     已在读数行注明）；
//   - 32MB 截断提示：截断发生在服务端 readTocPreviewText，契约无 truncated 字段 → 本页不伪造截断提示；
//   - 中文/本地文件 charset 解码与 Java 正则方言均在服务端 toc.preview 内既有实现，本页不重复实现。

import 'dart:async';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../models/txt_toc_rule.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';
import 'txt_toc_rule_page.dart' show showTxtTocRuleEditDialog;

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kPreviewPageLimit = 50;

/// toc.preview 契约章节数组上限（RuleMethods.ets TOC_PREVIEW_MAX_TITLES = 500）。
const int _kTocPreviewMaxTitles = 500;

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

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

/// toc.preview 的单章投影（chapters:[{title,url}]）。
class _PreviewChapter {
  const _PreviewChapter(this.title, this.url);

  final String title;
  final String url;
}

/// 章节弹层回传动作。
enum _ChapterSheetAction { edit, apply }

List<_PreviewChapter> _parseChapters(Object? value) {
  final List<Map<String, Object?>> rows = BusClient.asMapList(value);
  return rows
      .map((Map<String, Object?> row) => _PreviewChapter(
            (row['title'] as String?) ?? '',
            (row['url'] as String?) ?? '',
          ))
      .toList();
}

class TxtTocPreviewPage extends StatefulWidget {
  const TxtTocPreviewPage({super.key});

  /// 设备点检句柄。
  static const Key keyReadout = Key('txtTocPreviewReadout');
  static const Key keyBack = Key('txtTocPreviewBack');
  static const Key keyPickBook = Key('txtTocPreviewPickBook');
  static const Key keyManage = Key('txtTocPreviewManage');
  static const Key keyBookHint = Key('txtTocPreviewBookHint');
  static const Key keyBookList = Key('txtTocPreviewBookList');
  static const Key keyBookCard = Key('txtTocPreviewBookCard');
  static const Key keyLayoutToggle = Key('txtTocPreviewLayoutToggle');
  static const Key keyCurrentTrial = Key('txtTocPreviewCurrentTrial');
  static const Key keyCurrentTrialError = Key('txtTocPreviewCurrentTrialError');
  static const Key keySearch = Key('txtTocPreviewSearch');
  static const Key keyList = Key('txtTocPreviewList');
  static const Key keyFooter = Key('txtTocPreviewFooter');
  static const Key keyMore = Key('txtTocPreviewMore');
  static const Key keyMoreRetry = Key('txtTocPreviewMoreRetry');

  @override
  State<TxtTocPreviewPage> createState() => _TxtTocPreviewPageState();
}

class _TxtTocPreviewPageState extends State<TxtTocPreviewPage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;

  String _bookUrl = '';
  String _currentTocRegex = '';
  String _selectedRule = '';
  Map<String, Object?>? _book;
  bool _bookLoading = false;
  BusException? _bookError;
  String _bookErrorText = '';
  bool _applying = false;

  List<TxtTocRule> _rules = <TxtTocRule>[];
  int _total = 0;
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  BusException? _rulesError;
  String _rulesErrorText = '';
  String _moreErrorText = '';
  int _epoch = 0;

  String _searchKey = '';
  bool _gridLayout = true;
  final Map<int, List<_PreviewChapter>> _trials = <int, List<_PreviewChapter>>{};
  final Set<int> _trialing = <int>{};
  final Map<int, String> _trialErrors = <int, String>{};
  List<_PreviewChapter>? _currentTrial;
  bool _currentTrialing = false;
  String _currentTrialError = '';

  List<Map<String, Object?>> _shelfBooks = <Map<String, Object?>>[];
  bool _shelfBooksLoaded = false;
  bool _shelfBooksLoading = false;
  BusException? _shelfBooksError;
  String _shelfBooksErrorText = '';

  String _lastAction = '尚未执行操作';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_booted) {
      return;
    }
    _booted = true;
    final Object? args = ModalRoute.of(context)?.settings.arguments;
    if (args is String) {
      _bookUrl = args;
    } else if (args is Map) {
      final Object? bookUrl = args['bookUrl'];
      final Object? current = args['currentTocRegex'];
      _bookUrl = bookUrl is String ? bookUrl : '';
      _currentTocRegex = current is String ? current : '';
      _selectedRule = _currentTocRegex;
    }
    unawaited(_boot());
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
    if (_bookUrl.isEmpty) {
      await _ensureShelfBooks();
    } else {
      await _loadBookAndRules();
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

  Future<void> _ensureShelfBooks({bool force = false}) async {
    if (_shelfBooksLoaded && !force) {
      return;
    }
    setState(() {
      _shelfBooksLoading = true;
      _shelfBooksError = null;
      _shelfBooksErrorText = '';
    });
    try {
      final List<Map<String, Object?>> rows =
          await BusHub.instance.client.shelfListBooks();
      if (!mounted) {
        return;
      }
      setState(() {
        _shelfBooks = rows;
        _shelfBooksLoaded = true;
        _shelfBooksLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _shelfBooksLoading = false;
        _shelfBooksError = error;
        _shelfBooksErrorText = '读取书架失败：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _shelfBooksLoading = false;
        _shelfBooksError = null;
        _shelfBooksErrorText = '读取书架失败：$error';
      });
    }
  }

  Future<void> _loadBookAndRules() async {
    if (_bookUrl.isEmpty) {
      return;
    }
    _epoch += 1;
    setState(() {
      _bookLoading = true;
      _bookError = null;
      _bookErrorText = '';
      _book = null;
      _rules = <TxtTocRule>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _loadingMore = false;
      _rulesError = null;
      _rulesErrorText = '';
      _moreErrorText = '';
      _trials.clear();
      _trialing.clear();
      _trialErrors.clear();
      _currentTrial = null;
      _currentTrialing = false;
      _currentTrialError = '';
    });
    try {
      final Map<String, Object?> book = await BusHub.instance.client
          .shelfGetBook(bookUrl: _bookUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _book = book;
        _bookLoading = false;
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _bookLoading = false;
        _bookError = error;
        _bookErrorText = '读取书籍失败：${error.message}';
      });
      return;
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _bookLoading = false;
        _bookError = null;
        _bookErrorText = '读取书籍失败：$error';
      });
      return;
    }
    await _resetAndLoadRules();
  }

  Future<void> _resetAndLoadRules() async {
    _epoch += 1;
    setState(() {
      _rules = <TxtTocRule>[];
      _total = 0;
      _nextCursor = null;
      _loading = false;
      _loadingMore = false;
      _rulesError = null;
      _rulesErrorText = '';
      _moreErrorText = '';
    });
    await _loadRules();
  }

  Future<void> _loadRules({bool append = false}) async {
    if (append) {
      if (_loading || _loadingMore || _nextCursor == null) {
        return;
      }
    } else if (_loading) {
      return;
    }
    final int epoch = _epoch;
    final String? cursor = append ? _nextCursor : null;
    setState(() {
      if (append) {
        _loadingMore = true;
        _moreErrorText = '';
      } else {
        _loading = true;
        _rulesError = null;
        _rulesErrorText = '';
        _moreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client
          .txtTocRuleList(limit: _kPreviewPageLimit, cursor: cursor);
      if (!mounted || epoch != _epoch) {
        return;
      }
      final List<Map<String, Object?>> rows = BusClient.asMapList(
        page['items'],
      );
      final List<TxtTocRule> parsed =
          rows.map(TxtTocRule.fromMap).toList();
      final int total = _asInt(page['total']);
      final String? next = _asCursor(page['nextCursor']);
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (append) {
          _rules = <TxtTocRule>[..._rules, ...parsed];
        } else {
          _rules = parsed;
        }
        _total = total;
        _nextCursor = next;
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMore = false;
          _moreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _loading = false;
          _rulesError = error;
          _rulesErrorText = 'TXT 分章规则加载失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _epoch) {
        return;
      }
      setState(() {
        if (append) {
          _loadingMore = false;
          _moreErrorText = '加载更多失败：$error';
        } else {
          _loading = false;
          _rulesError = null;
          _rulesErrorText = 'TXT 分章规则加载失败：$error';
        }
      });
    }
  }

  List<TxtTocRule> get _filteredRules {
    final String key = _searchKey.trim().toLowerCase();
    if (key.isEmpty) {
      return _rules;
    }
    return _rules.where((TxtTocRule rule) {
      final String hay =
          '${rule.name} ${rule.chapterRule} ${rule.example ?? ''}'.toLowerCase();
      return hay.contains(key);
    }).toList();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _readout() {
    final String book = _bookUrl.isEmpty ? '未选' : _bookUrl;
    final String current = _selectedRule.isEmpty ? '未指定' : _selectedRule;
    final String search =
        _searchKey.trim().isEmpty ? '无' : _searchKey.trim();
    return 'toc.preview · phase=$_phase · 书=$book · 规则 ${_rules.length}/$_total 条'
        ' · 搜索=$search · 布局=${_gridLayout ? '网格' : '列表'}'
        ' · 已试算 ${_trials.length} 条 · 当前规则=$current · $_lastAction';
  }

  Future<void> _selectBook(String url) async {
    if (url.isEmpty) {
      return;
    }
    setState(() {
      _bookUrl = url;
      _selectedRule = '';
      _currentTocRegex = '';
      _lastAction = '选书 → $url';
    });
    await _loadBookAndRules();
  }

  Future<void> _openBookPicker() async {
    await _ensureShelfBooks(force: true);
    if (!mounted) {
      return;
    }
    final String? chosen = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('选择书籍'),
        content: SizedBox(
          width: double.maxFinite,
          height: 360,
          child: _buildBookList(popOnTap: true, dialogContext: dialogContext),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (!mounted || chosen == null || chosen.isEmpty) {
      return;
    }
    await _selectBook(chosen);
  }

  Future<void> _applyRule(TxtTocRule rule) async {
    if (_applying || _bookUrl.isEmpty) {
      return;
    }
    setState(() {
      _applying = true;
    });
    try {
      final Map<String, Object?> row = await BusHub.instance.client
          .shelfUpdateBook(patch: <String, Object?>{
        'bookUrl': _bookUrl,
        'tocUrl': rule.chapterRule,
      });
      if (!mounted) {
        return;
      }
      setState(() {
        _applying = false;
        _selectedRule = rule.chapterRule;
        _currentTrial = null;
        _currentTrialError = '';
        _lastAction = 'shelf.updateBook(bookUrl=$_bookUrl, tocUrl=${rule.chapterRule})'
            ' ok → 回包 name=${row['name']}（bookRow 无 tocUrl，按成功回执）';
      });
      _showMessage('已应用规则：${rule.displayName}（回目录页重新解析后生效）');
      final NavigatorState navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop(true);
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _applying = false;
        _lastAction = 'shelf.updateBook(tocUrl=${rule.chapterRule})'
            ' 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('应用失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _applying = false;
        _lastAction = 'shelf.updateBook(tocUrl=${rule.chapterRule}) 失败 $error';
      });
      _showMessage('应用失败：$error');
    }
  }

  Future<void> _editRule(TxtTocRule rule) async {
    final TxtTocRule? saved = await showTxtTocRuleEditDialog(
      context,
      initial: rule,
    );
    if (!mounted || saved == null) {
      return;
    }
    setState(() {
      final List<TxtTocRule> next = List<TxtTocRule>.of(_rules);
      final int index = next.indexWhere(
        (TxtTocRule r) => r.id == saved.id || r.id == rule.id,
      );
      if (index >= 0) {
        next[index] = saved;
      } else {
        next.add(saved);
        _total += 1;
      }
      _rules = next;
      _selectedRule = saved.chapterRule;
      _currentTrial = null;
      _currentTrialError = '';
      _lastAction =
          'txtTocRule.save(id=${saved.id}, name=${saved.name}) ok → 更新并重算';
    });
    _showMessage('已保存：${saved.displayName}');
    await _computeTrial(saved, openSheet: false);
  }

  Future<void> _openManage() async {
    if (_bookUrl.isEmpty) {
      return;
    }
    await Navigator.of(context).pushNamed(
      '/txt/toc/rule',
      arguments: <String, Object?>{
        'pickForBookUrl': _bookUrl,
        'initialRule': _selectedRule,
      },
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _trials.clear();
      _trialing.clear();
      _trialErrors.clear();
      _currentTrial = null;
      _currentTrialError = '';
    });
    await _resetAndLoadRules();
  }

  Future<void> _openTrialSheet(
    TxtTocRule? rule,
    List<_PreviewChapter> chapters,
  ) async {
    if (!mounted) {
      return;
    }
    final _ChapterSheetAction? action = await showModalBottomSheet<_ChapterSheetAction>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (BuildContext sheetContext) => _ChapterSheet(
        bookUrl: _bookUrl,
        rule: rule,
        chapters: chapters,
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    if (action == _ChapterSheetAction.edit && rule != null) {
      await _editRule(rule);
    } else if (action == _ChapterSheetAction.apply && rule != null) {
      await _applyRule(rule);
    }
  }

  Future<void> _computeTrial(
    TxtTocRule rule, {
    bool openSheet = true,
  }) async {
    if (_bookUrl.isEmpty || _trialing.contains(rule.id)) {
      return;
    }
    setState(() {
      _trialing.add(rule.id);
      _trialErrors.remove(rule.id);
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .tocPreview(bookUrl: _bookUrl, ruleId: rule.id);
      final List<_PreviewChapter> chapters = _parseChapters(result['chapters']);
      if (!mounted) {
        return;
      }
      setState(() {
        _trialing.remove(rule.id);
        _trials[rule.id] = chapters;
        _lastAction = 'toc.preview(bookUrl=$_bookUrl, ruleId=${rule.id}) ok'
            ' → chapters=${chapters.length}（契约上限 $_kTocPreviewMaxTitles）';
      });
      if (openSheet) {
        await _openTrialSheet(rule, chapters);
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _trialing.remove(rule.id);
        _trialErrors[rule.id] = '${error.message}（${error.arktsCode}）';
        _lastAction = 'toc.preview(bookUrl=$_bookUrl, ruleId=${rule.id})'
            ' 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('试算失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _trialing.remove(rule.id);
        _trialErrors[rule.id] = '$error';
      });
      _showMessage('试算失败：$error');
    }
  }

  Future<void> _trialCurrentRule() async {
    if (_bookUrl.isEmpty || _currentTrialing) {
      return;
    }
    final List<_PreviewChapter>? cached = _currentTrial;
    if (cached != null) {
      await _openTrialSheet(null, cached);
      return;
    }
    setState(() {
      _currentTrialing = true;
      _currentTrialError = '';
    });
    try {
      final Map<String, Object?> result = await BusHub.instance.client
          .tocPreview(bookUrl: _bookUrl);
      final List<_PreviewChapter> chapters = _parseChapters(result['chapters']);
      if (!mounted) {
        return;
      }
      setState(() {
        _currentTrialing = false;
        _currentTrial = chapters;
        _lastAction = 'toc.preview(bookUrl=$_bookUrl, ruleId=null) ok'
            ' → chapters=${chapters.length}（契约上限 $_kTocPreviewMaxTitles）';
      });
      if (_rules.isEmpty) {
        unawaited(_resetAndLoadRules());
      }
      await _openTrialSheet(null, chapters);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _currentTrialing = false;
        _currentTrialError = '${error.message}（${error.arktsCode}）';
        _lastAction = 'toc.preview(bookUrl=$_bookUrl, ruleId=null)'
            ' 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('试算失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _currentTrialing = false;
        _currentTrialError = '试算失败：$error';
      });
      _showMessage('试算失败：$error');
    }
  }

  String _trialCountText(TxtTocRule rule) {
    if (_trialing.contains(rule.id)) {
      return '试算中…';
    }
    if (_trialErrors.containsKey(rule.id)) {
      return '试算失败';
    }
    final List<_PreviewChapter>? chapters = _trials[rule.id];
    if (chapters == null) {
      return '点按试算';
    }
    return chapters.length >= _kTocPreviewMaxTitles
        ? '≥$_kTocPreviewMaxTitles 章'
        : '${chapters.length} 章';
  }

  String _currentTrialLabel() {
    if (_currentTrialing) {
      return '当前规则试算中…';
    }
    final List<_PreviewChapter>? chapters = _currentTrial;
    if (chapters == null) {
      return '试算当前规则';
    }
    final String count = chapters.length >= _kTocPreviewMaxTitles
        ? '≥$_kTocPreviewMaxTitles'
        : '${chapters.length}';
    return '当前规则 $count 章';
  }

  Widget _buildBookList({
    required bool popOnTap,
    BuildContext? dialogContext,
  }) {
    if (_shelfBooksLoading) {
      return const LoadingView(label: '正在读取书架…');
    }
    if (_shelfBooksError != null || _shelfBooksErrorText.isNotEmpty) {
      return ErrorView(
        message: _shelfBooksErrorText.isEmpty ? '读取书架失败' : _shelfBooksErrorText,
        error: _shelfBooksError,
        onRetry: () => unawaited(_ensureShelfBooks(force: true)),
      );
    }
    if (_shelfBooks.isEmpty) {
      return const EmptyState(
        icon: Icons.library_books_outlined,
        message: '书架还没有书，先添加书籍再试算目录规则',
      );
    }
    return ListView.separated(
      key: TxtTocPreviewPage.keyBookList,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
      itemCount: _shelfBooks.length,
      separatorBuilder: (BuildContext context, int index) =>
          const SizedBox(height: 6),
      itemBuilder: (BuildContext context, int index) {
        final Map<String, Object?> book = _shelfBooks[index];
        final String bookUrl = (book['bookUrl'] as String?) ?? '';
        final String name = (book['name'] as String?) ?? '';
        final String author = (book['author'] as String?) ?? '';
        return Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            key: Key('txtTocPreviewBookOption-$index'),
            dense: true,
            leading: const Icon(Icons.menu_book_outlined),
            title: Text(
              name.isEmpty ? bookUrl : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${author.isEmpty ? '作者未知' : author} · $bookUrl',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            onTap: () {
              if (bookUrl.isEmpty) {
                return;
              }
              if (popOnTap && dialogContext != null) {
                Navigator.of(dialogContext).pop(bookUrl);
              } else {
                unawaited(_selectBook(bookUrl));
              }
            },
          ),
        );
      },
    );
  }

  Widget _buildBookChooser(BuildContext context) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '选择一本书以试算 TXT 目录规则',
              key: TxtTocPreviewPage.keyBookHint,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ),
        Expanded(child: _buildBookList(popOnTap: false)),
      ],
    );
  }

  Widget _buildRulesFooter(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      key: TxtTocPreviewPage.keyFooter,
      children: <Widget>[
        if (_moreErrorText.isNotEmpty) ...<Widget>[
          Text(
            _moreErrorText,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: TxtTocPreviewPage.keyMoreRetry,
            onPressed: _loadingMore
                ? null
                : () => unawaited(_loadRules(append: true)),
            child: const Text('重试加载更多'),
          ),
        ] else if (_nextCursor != null) ...<Widget>[
          OutlinedButton(
            key: TxtTocPreviewPage.keyMore,
            onPressed: _loadingMore
                ? null
                : () => unawaited(_loadRules(append: true)),
            child: _loadingMore
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('加载更多（已加载 ${_rules.length} / 共 $_total 条）'),
          ),
        ] else if (_rules.isNotEmpty)
          Text(
            '已加载全部 ${_rules.length} 条',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  Widget _buildRulesArea(BuildContext context) {
    if (_rulesError != null || _rulesErrorText.isNotEmpty) {
      return ErrorView(
        message: _rulesErrorText,
        error: _rulesError,
        onRetry: () => unawaited(_resetAndLoadRules()),
      );
    }
    if (_loading && _rules.isEmpty) {
      return const LoadingView(label: '正在读取规则…');
    }
    if (_rules.isEmpty) {
      return EmptyState(
        icon: Icons.format_list_numbered,
        message: '还没有分章规则，点「管理」新建；toc.preview 在规则表为空时会由服务端落内置默认规则',
        actionLabel: '管理规则',
        onAction: () => unawaited(_openManage()),
      );
    }
    final List<TxtTocRule> visible = _filteredRules;
    if (visible.isEmpty) {
      return const EmptyState(icon: Icons.search_off, message: '没有匹配的规则');
    }
    return RefreshIndicator(
      onRefresh: _resetAndLoadRules,
      child: ListView(
        key: TxtTocPreviewPage.keyList,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
        children: <Widget>[
          if (_gridLayout)
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 132,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: visible.length,
              itemBuilder: (BuildContext context, int index) =>
                  _buildRuleCard(context, visible[index], compact: true),
            )
          else
            for (final TxtTocRule rule in visible)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildRuleCard(context, rule, compact: false),
              ),
          _buildRulesFooter(context),
        ],
      ),
    );
  }

  Widget _buildRuleCard(
    BuildContext context,
    TxtTocRule rule, {
    required bool compact,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool highlighted =
        _selectedRule.isNotEmpty && rule.chapterRule == _selectedRule;
    final bool computed = _trials.containsKey(rule.id);
    final bool failed = _trialErrors.containsKey(rule.id);
    final String example = rule.example ?? '';
    final String countText = _trialCountText(rule);
    return Card(
      key: Key('txtTocPreviewRuleCard-${rule.id}'),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: highlighted ? scheme.primary : scheme.outlineVariant,
          width: highlighted ? 1.5 : 0.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (_trialing.contains(rule.id)) {
            return;
          }
          final List<_PreviewChapter>? cached = _trials[rule.id];
          if (cached != null && !failed) {
            unawaited(_openTrialSheet(rule, cached));
          } else {
            unawaited(_computeTrial(rule));
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      rule.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  if (highlighted) ...<Widget>[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '当前',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: failed
                          ? scheme.errorContainer
                          : computed
                              ? scheme.primaryContainer
                              : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      countText,
                      key: Key('txtTocPreviewTrialCount-${rule.id}'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: failed
                            ? scheme.onErrorContainer
                            : computed
                                ? scheme.onPrimaryContainer
                                : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (!compact && example.isNotEmpty) ...<Widget>[
                Text(
                  example,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                rule.chapterRule,
                maxLines: compact ? 2 : 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
              if (!compact) ...<Widget>[
                const SizedBox(height: 2),
                Text(
                  'id=${rule.id} · serialNumber=${rule.serialNumber}'
                  ' · enable=${rule.enable}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.outline,
                  ),
                ),
                if (failed) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    '试算失败：${_trialErrors[rule.id]}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.error,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReadyBody(BuildContext context) {
    if (_bookUrl.isEmpty) {
      return _buildBookChooser(context);
    }
    if (_bookLoading) {
      return const LoadingView(label: '正在读取书籍…');
    }
    if (_bookError != null || _bookErrorText.isNotEmpty) {
      return ErrorView(
        message: _bookErrorText.isEmpty ? '读取书籍失败' : _bookErrorText,
        error: _bookError,
        onRetry: () => unawaited(_loadBookAndRules()),
      );
    }
    final Map<String, Object?> book = _book ?? const <String, Object?>{};
    final String bookName = (book['name'] as String?) ?? '';
    final String author = (book['author'] as String?) ?? '';
    final ThemeData theme = Theme.of(context);
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Card(
            key: TxtTocPreviewPage.keyBookCard,
            margin: EdgeInsets.zero,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.menu_book_outlined),
              title: Text(
                bookName.isEmpty ? _bookUrl : bookName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${author.isEmpty ? '作者未知' : author} · $_bookUrl',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: <Widget>[
              OutlinedButton(
                key: TxtTocPreviewPage.keyLayoutToggle,
                onPressed: () {
                  setState(() {
                    _gridLayout = !_gridLayout;
                  });
                },
                child: Text(_gridLayout ? '列表布局' : '网格布局'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: TxtTocPreviewPage.keyCurrentTrial,
                  onPressed: _currentTrialing
                      ? null
                      : () => unawaited(_trialCurrentRule()),
                  child: Text(_currentTrialLabel()),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            key: TxtTocPreviewPage.keySearch,
            decoration: const InputDecoration(
              hintText: '搜索规则名称 / 正则 / 示例',
              prefixIcon: Icon(Icons.search),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (String value) {
              setState(() {
                _searchKey = value;
              });
            },
          ),
        ),
        if (_currentTrialError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '当前规则试算失败：$_currentTrialError',
                key: TxtTocPreviewPage.keyCurrentTrialError,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
        Expanded(child: _buildRulesArea(context)),
      ],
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
                key: TxtTocPreviewPage.keyReadout,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
        ),
        Expanded(child: _buildReadyBody(context)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: TxtTocPreviewPage.keyBack,
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('选择目录规则'),
        actions: <Widget>[
          TextButton(
            key: TxtTocPreviewPage.keyPickBook,
            onPressed: _phase == 'ready'
                ? () => unawaited(_openBookPicker())
                : null,
            child: const Text('选书'),
          ),
          TextButton(
            key: TxtTocPreviewPage.keyManage,
            onPressed: _phase == 'ready' && _bookUrl.isNotEmpty
                ? () => unawaited(_openManage())
                : null,
            child: const Text('管理'),
          ),
        ],
      ),
      body: SafeArea(child: _buildBody(context)),
    );
  }
}

class _ChapterSheet extends StatefulWidget {
  const _ChapterSheet({
    required this.bookUrl,
    required this.rule,
    required this.chapters,
  });

  final String bookUrl;
  final TxtTocRule? rule;
  final List<_PreviewChapter> chapters;

  @override
  State<_ChapterSheet> createState() => _ChapterSheetState();
}

class _ChapterSheetState extends State<_ChapterSheet> {
  void _openContent(int index, String title) {
    unawaited(showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) => _ChapterContentDialog(
        bookUrl: widget.bookUrl,
        index: index,
        title: title,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TxtTocRule? rule = widget.rule;
    final List<_PreviewChapter> chapters = widget.chapters;
    final double sheetHeight = MediaQuery.of(context).size.height * 0.75;
    return SizedBox(
      height: sheetHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    rule == null ? '本书当前生效规则' : rule.displayName,
                    key: const Key('txtTocPreviewSheetTitle'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (rule != null)
                  TextButton(
                    key: const Key('txtTocPreviewSheetEdit'),
                    onPressed: () =>
                        Navigator.of(context).pop(_ChapterSheetAction.edit),
                    child: const Text('编辑'),
                  ),
                if (rule != null)
                  TextButton(
                    key: const Key('txtTocPreviewSheetApply'),
                    onPressed: () =>
                        Navigator.of(context).pop(_ChapterSheetAction.apply),
                    child: const Text('应用'),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              chapters.isEmpty
                  ? '没有命中章节'
                  : '共返回 ${chapters.length} 章${chapters.length >= _kTocPreviewMaxTitles ? '（已达契约上限 $_kTocPreviewMaxTitles，实际命中数可能更多）' : ''}',
              key: const Key('txtTocPreviewSheetCount'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (rule != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(
                rule.chapterRule,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: chapters.isEmpty
                ? const EmptyState(
                    icon: Icons.inbox_outlined,
                    message: '这条规则在本书没有命中章节。',
                  )
                : ListView.separated(
                    key: const Key('txtTocPreviewSheetList'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    itemCount: chapters.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const Divider(height: 1),
                    itemBuilder: (BuildContext context, int index) {
                      final _PreviewChapter chapter = chapters[index];
                      return ListTile(
                        key: Key('txtTocPreviewChapter-$index'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: SizedBox(
                          width: 32,
                          child: Text(
                            '${index + 1}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        title: Text(
                          chapter.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          chapter.url,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.outline,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openContent(index, chapter.title),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Text(
              '点击章节看正文预览（reader.chapter.content，取当前章节库 index）；应用规则后回目录页重新解析生效。',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChapterContentDialog extends StatefulWidget {
  const _ChapterContentDialog({
    required this.bookUrl,
    required this.index,
    required this.title,
  });

  final String bookUrl;
  final int index;
  final String title;

  @override
  State<_ChapterContentDialog> createState() => _ChapterContentDialogState();
}

class _ChapterContentDialogState extends State<_ChapterContentDialog> {
  bool _loading = true;
  BusException? _error;
  String _errorText = '';
  String _title = '';
  String _content = '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!_loading || _error != null || _errorText.isNotEmpty) {
      setState(() {
        _loading = true;
        _error = null;
        _errorText = '';
      });
    }
    try {
      final Map<String, Object?> chapter = await BusHub.instance.client
          .readerChapterContent(
        bookUrl: widget.bookUrl,
        index: widget.index,
        processed: true,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _title = (chapter['title'] as String?) ?? '';
        _content = (chapter['content'] as String?) ?? '';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error;
        _errorText = '读取正文失败：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = null;
        _errorText = '读取正文失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String title = _title.isEmpty ? widget.title : _title;
    return AlertDialog(
      key: const Key('txtTocPreviewContentDialog'),
      title: Text('正文预览 #${widget.index + 1}'),
      content: SizedBox(
        width: 420,
        height: 360,
        child: _loading
            ? const LoadingView(label: '正在读取正文…')
            : _error != null || _errorText.isNotEmpty
                ? ErrorView(
                    message: _errorText.isEmpty ? '读取正文失败' : _errorText,
                    error: _error,
                    onRetry: () => unawaited(_load()),
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        if (title.isNotEmpty) ...<Widget>[
                          Text(title, style: theme.textTheme.titleSmall),
                          const SizedBox(height: 8),
                        ],
                        Text(
                          _content,
                          key: const Key('txtTocPreviewContentText'),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'reader.chapter.content(bookUrl=${widget.bookUrl}, index=${widget.index}, processed=true)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('txtTocPreviewContentClose'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}
