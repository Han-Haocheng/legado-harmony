// flutter_module/lib/main.dart —— Flutter 前端入口（issue #511 B0；#518 B1 拆出书架/设置页；
// #527 批③ P3 主题接入：ThemeData 挂载 + theme.set 即时切换；#527 批⑤ P5：默认入口翻面后
// bus.phase != ready 落引导/断连屏（重试=重拉 bootstrap.status），/pending 承载迁移中清单页。
//
// boot 门：先 app.bootstrap.status（BusHub.ensureConnected），ready 之前不调任何其它能力；
// ready 后进书架页；命名路由 /settings /settings/read /settings/theme /settings/other /settings/backup /book /book/info/edit /book/manage /cache /book/knowledge /explore/show /pending /reader /read_record /about /replace/rules /replace/edit /rss/subscription /dict/rule /highlight/tag/rule /book/readaloud /book/readaloud/cast/regex /book/readaloud/cast/effects /book/readaloud/cast/roles /book/readaloud/cast/voices /book/readaloud/cast/capsule_style /book/readaloud/cloudtts /book/readaloud/multitts/import /book/cache/manage /book/cache/maintenance /search /book/searchContent /import/local /import/remote /source/book/debug /source/book/edit /book/audio/play /ai/chat 见 routes 表（#522 缺表缺陷修复口径）。
// #527 settings 子路由深链：/settings/read、/settings/theme、/settings/other 复用 SettingsPage 对应 section 面板。
// 主题：AppThemeController 单例（state 提升），light/dark 双 ThemeData 由 app_theme.dart
// 从 appTheme 序号 + 12 套静态色板映射；themeMode（appShell 实体）'1' 亮/'2' 暗/其它跟随系统。
// 桥接调用全部经 bus/ 的 typed client（生成自 ArkTS 注册表，23 点契约冻结）。
//
// B15 红屏根因（device-b15 bisect + ErrorWidget 栈 OCR 定因）：P5 曾在 root build 里按
// phase 切换两个 MaterialApp 形态（booting=home 版、ready=routes 版）——phase 变 ready 时
// WidgetsApp didUpdateWidget 把 home 置 null，而 Navigator 里既存 MaterialPageRoute 的
// builder 闭包 `(context) => widget.home!`（widgets/app.dart:1620）在 update 期重建，
// widget.home 已 null → `Null check operator used on a null value` → 全屏红 ErrorWidget。
// 修法：MaterialApp 形态恒定（恒 routes 表），'/' 恒定渲染 _BusGateHome——它自持 BusState，
// 未 ready 渲染引导/断连门屏（BusGate + 句柄），ready 渲染 ShelfPage，页面内容响应式切换，
// Navigator 与既存 route 不重建。

import 'dart:async';

import 'package:flutter/material.dart';

import 'bus/bus_hub.dart';
import 'pages/about_page.dart';
import 'pages/ai_chat_page.dart';
import 'pages/audio_play_page.dart';
import 'pages/backup_page.dart';
import 'pages/book_info_edit_page.dart';
import 'pages/book_knowledge_page.dart';
import 'pages/book_manage_page.dart';
import 'pages/book_page.dart';
import 'pages/book_source_debug_page.dart';
import 'pages/book_source_edit_page.dart';
import 'pages/cache_maintenance_page.dart';
import 'pages/cache_manage_page.dart';
import 'pages/cast_capsule_style_page.dart';
import 'pages/cast_effects_page.dart';
import 'pages/cast_regex_rules_page.dart';
import 'pages/cast_roles_page.dart';
import 'pages/cast_voices_page.dart';
import 'pages/cloud_tts_engines_page.dart';
import 'pages/crash_report_page.dart';
import 'pages/dict_rules_page.dart';
import 'pages/explore_page.dart';
import 'pages/global_search_page.dart';
import 'pages/highlight_rules_page.dart';
import 'pages/import_local_page.dart';
import 'pages/multitts_import_page.dart';
import 'pages/pending_page.dart';
import 'pages/read_record_page.dart';
import 'pages/readaloud_page.dart';
import 'pages/reader_page.dart';
import 'pages/remote_servers_page.dart';
import 'pages/replace_edit_page.dart';
import 'pages/replace_rules_page.dart';
import 'pages/rss_subscription_page.dart';
import 'pages/search_content_page.dart';
import 'pages/settings_page.dart';
import 'pages/shelf_page.dart';
import 'pages/txt_toc_preview_page.dart';
import 'pages/txt_toc_rule_page.dart';
import 'pages/widget_gallery_page.dart';
import 'theme/theme_provider.dart';
import 'widgets/bus_gate.dart';
import 'widgets/bus_state.dart';

/// 主题控制器唯一实例（LegadoFlutterApp 与设置页主题面板共享）。
final AppThemeController kAppTheme = AppThemeController();

void main() {
  runApp(const LegadoFlutterApp());
}

class LegadoFlutterApp extends StatefulWidget {
  const LegadoFlutterApp({super.key});

  @override
  State<LegadoFlutterApp> createState() => _LegadoFlutterAppState();
}

class _LegadoFlutterAppState extends State<LegadoFlutterApp> {
  @override
  void initState() {
    super.initState();
    kAppTheme.addListener(_onThemeChanged);
    kAppTheme.load();
  }

  @override
  void dispose() {
    kAppTheme.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    // MaterialApp 形态恒定（恒 routes 表，无 home↔routes 切换）；boot 门内化在 '/' 的
    // _BusGateHome 里（见上根因注释）。
    return MaterialApp(
      title: 'legado',
      themeMode: kAppTheme.mode,
      theme: kAppTheme.lightTheme,
      darkTheme: kAppTheme.darkTheme,
      routes: <String, WidgetBuilder>{
        '/': (BuildContext context) => const _BusGateHome(),
        '/settings': (BuildContext context) => const SettingsPage(),
        // issue #527 settings 子路由深链：read/theme/other 三个命名路由复用既有设置面板。
        '/settings/read': (BuildContext context) =>
            const SettingsPage(section: SettingsSection.read),
        '/settings/theme': (BuildContext context) =>
            const SettingsPage(section: SettingsSection.theme),
        '/settings/other': (BuildContext context) =>
            const SettingsPage(section: SettingsSection.other),
        // issue #527 备份恢复屏迁移（消费 backup.export/import + bookmark.list，registry 135；
        // MainNavKey.ets:35 ROUTE_SETTINGS_BACKUP='settings/backup'）。
        '/settings/backup': (BuildContext context) => const BackupPage(),
        // issue #527 批②：/book 新增（书籍详情，arguments=bookUrl），未动既有两行。
        '/book': (BuildContext context) => const BookPage(),
        // issue #527 书籍信息编辑屏迁移（消费 shelf.getBook / shelf.updateBook，registry 139；
        // MainNavKey.ets:100 ROUTE_BOOK_INFO_EDIT='book/info/edit' → '/'+路径；
        // arguments = bookUrl（String；兼容 BookInfoEditParam 形状 Map{bookUrl}））。
        '/book/info/edit': (BuildContext context) => const BookInfoEditPage(),
        // issue #527 书架管理屏迁移（消费 shelf.listBooks / shelf.groups.list / shelf.groups.assign /
        // shelf.removeBooks + bookGroup.countByGroup + settings.read('bookshelf')，registry 139；
        // MainNavKey.ets:62 ROUTE_BOOK_MANAGE='book/manage' → '/'+路径；
        // arguments = groupId（int；兼容 BookManageParam 形状 Map{groupId}；缺省 -1=全部））。
        '/book/manage': (BuildContext context) => const BookManagePage(),
        // issue #527 评审跟进批 3b：'/cache' 路由别名（已迁路由 +1）。ArkTS MainNavGraph.ets:396-402 把
        // ROUTE_BOOK_MANAGE 与 ROUTE_CACHE（MainNavKey.ets:41 'cache'，无 push 参数 → groupId -1）同挂
        // BookshelfManageRouteScreen；本表同样指向 BookManagePage（无 arguments → 缺省 groupId=-1）。
        '/cache': (BuildContext context) => const BookManagePage(),
        // issue #527 知识屏迁移（消费 knowledge.list/save/delete，registry 129；
        // MainNavKey.ets:64 ROUTE_BOOK_KNOWLEDGE='book/knowledge'）。
        // arguments = bookUrl（String；兼容 BookKnowledgeParam 形状 Map{bookUrl}）。
        '/book/knowledge': (BuildContext context) => const BookKnowledgePage(),
        // issue #527 发现页迁移（消费 explore.kinds/explore.books + source.list + shelf.addBook，registry 129；
        // MainNavKey.ets:104 ROUTE_EXPLORE_SHOW='explore/show' → '/'+路径；arguments = ExploreShowParam{bookSourceUrl} 形状 Map 或 String）。
        '/explore/show': (BuildContext context) => const ExplorePage(),
        // issue #527 批⑤ P5：/pending 迁移中清单页（书架页暂不放入口，页面直接可达）。
        '/pending': (BuildContext context) => const PendingPage(),
        // issue #540 B2 批一：/reader 文本阅读器（arguments=bookUrl），纵向滚动渲染闭环。
        '/reader': (BuildContext context) => const ReaderPage(),
        // issue #527 阅读记录屏迁移（消费 record.overview/detail/sessions，registry 77）。
        '/read_record': (BuildContext context) => const ReadRecordPage(),
        // issue #527 替换规则屏迁移（消费 replaceRule.list/get/save/delete/setEnabled，registry 99）。
        // /replace/edit arguments = ruleId（int，0=新增；MainNavKey.ets#ReplaceEditParam）。
        '/replace/rules': (BuildContext context) => const ReplaceRulesPage(),
        '/replace/edit': (BuildContext context) =>
            ReplaceEditPage(ruleId: _routeRuleIdOf(context)),
        // 零契约屏提前迁批：/debug/widget_gallery 组件画廊（纯前端自检，零 bus 依赖）。
        '/debug/widget_gallery': (BuildContext context) => const WidgetGalleryPage(),
        // issue #527 TXT-TOC 规则屏迁移（消费 txtTocRule.list/save/delete/enable + toc.preview，registry 99）。
        // MainNavKey.ets:121/123：txt/toc/rule 与 txt/toc/rule/preview；参数走命名路由 arguments。
        '/txt/toc/rule': (BuildContext context) => const TxtTocRulePage(),
        '/txt/toc/rule/preview': (BuildContext context) =>
            const TxtTocPreviewPage(),
        // issue #527 关于页迁移（消费 app.info 契约，registry 66）。
        '/about': (BuildContext context) => const AboutPage(),
        // 零契约屏提前迁批：/about/crashReport 崩溃报告（errorText 路由参数直传，零 bus 依赖）。
        '/about/crashReport': (BuildContext context) => const CrashReportPage(),
        // issue #527 规则订阅屏迁移（消费 rssRuleSub.list/save/delete，registry 99；MainNavKey.ets:110 ROUTE_RULE_SUB）。
        '/rss/subscription': (BuildContext context) => const RssSubscriptionPage(),
        // issue #527 朗读主屏迁移（消费 readaloud.control + readaloud.state 事件 + readaloud.capability +
        // settings.readAloud.get/update + readaloud.voice.list + cast.role.list，registry 138；
        // MainNavKey.ets:49 ROUTE_READ_ALOUD='book/readaloud' → '/'+路径；
        // arguments = ReadAloudParam 形状 Map{bookUrl,bookTitle,autoPlay} 或 bookUrl String）。
        '/book/readaloud': (BuildContext context) => const ReadAloudPage(),
        // issue #527 朗读 cast 正则规则屏/音效与 BGM 场景屏迁移（消费 cast.regex.list/save/delete +
        // voiceEffect.list/save + bgmScene.list/save，registry 116；MainNavKey.ets:70/:75
        // ROUTE_CAST_REGEX / ROUTE_CAST_EFFECTS → '/'+路径；effects 路由 arguments = CastPageParam 形状 Map）。
        '/book/readaloud/cast/regex': (BuildContext context) =>
            const CastRegexRulesPage(),
        '/book/readaloud/cast/effects': (BuildContext context) =>
            const CastEffectsPage(),
        // issue #527 词典规则屏迁移（消费 dictRule.list/save/delete，registry 99；MainNavKey.ets:125 ROUTE_DICT_RULE='dict/rule'）。
        '/dict/rule': (BuildContext context) => const DictRulesPage(),
        // issue #527 高亮标签规则屏迁移（消费 highlightRule.* + bookGroup.* + shelf.groups.list，registry 99；
        // MainNavKey.ets:126-127 ROUTE_HIGHLIGHT_TAG_RULE）。
        '/highlight/tag/rule': (BuildContext context) =>
            const HighlightRulesPage(),
        // issue #527 朗读 cast 角色列表屏迁移（消费 cast.role.list/bind、readaloud.voice.list，registry 116）。
        // arguments = bookUrl（String；同 ArkTS CastPageParam.bookUrl；MainNavKey.ets:66 ROUTE_CAST_ROLES）。
        '/book/readaloud/cast/roles': (BuildContext context) => const CastRolesPage(),
        // issue #527 音色池屏迁移（消费 readaloud.voice.list/save，registry 116；MainNavKey.ets:68 ROUTE_CAST_VOICES）。
        '/book/readaloud/cast/voices': (BuildContext context) => const CastVoicesPage(),
        // issue #527 朗读胶囊样式屏迁移（消费 capsuleStyle.get / capsuleStyle.set，registry 125；
        // MainNavKey.ets:80 ROUTE_CAST_CAPSULE_STYLE='book/readaloud/cast/capsule_style'；无路由参数）。
        '/book/readaloud/cast/capsule_style': (BuildContext context) =>
            const CastCapsuleStylePage(),
        // issue #527 云 TTS 引擎管理屏迁移（消费 cloudTts.list/save/delete，registry 116；
        // MainNavKey.ets:84 ROUTE_CLOUD_TTS='book/readaloud/cloudtts'）。
        '/book/readaloud/cloudtts': (BuildContext context) =>
            const CloudTtsEnginesPage(),
        // issue #527 MultiTTS 语音包导入屏迁移（消费 multitts.inspect/import，registry 135；
        // MainNavKey.ets:89 ROUTE_MULTITTS_IMPORT='book/readaloud/multitts/import'；无路由参数）。
        '/book/readaloud/multitts/import': (BuildContext context) =>
            const MultiTtsImportPage(),
        // issue #527 缓存管理/维护屏迁移（消费 cache.overview/chapters/deleteChapters/clearBook +
        // cache.maintenance.run，registry 129；MainNavKey.ets:43 ROUTE_BOOK_CACHE_MANAGE='book/cache/manage'、
        // :102 ROUTE_CACHE_MAINTENANCE='book/cache/maintenance'）。
        '/book/cache/manage': (BuildContext context) => const CacheManagePage(),
        '/book/cache/maintenance': (BuildContext context) =>
            const CacheMaintenancePage(),
        // issue #527 全局搜索屏迁移（消费 search.book.run + search.progress 事件 +
        // search.history.list/save/delete + search.scope.groups/sources + rssSource.list +
        // rss.article.listByOrigin + shelf.listBooks，registry 129；MainNavKey.ets:94
        // ROUTE_SEARCH='search' → '/search'，arguments = 关键字 或 {key, scopeRaw}）。
        '/search': (BuildContext context) => const GlobalSearchPage(),
        // issue #527 书内搜索屏迁移（消费 searchContent.run + searchContent.history.list/save/delete，
        // registry 129；MainNavKey.ets:96 ROUTE_SEARCH_CONTENT='book/searchContent'）。
        // arguments = Map{bookUrl, searchWord}（MainNavKey.ets:255-259 SearchContentParam）。
        '/book/searchContent': (BuildContext context) =>
            const SearchContentPage(),
        // issue #527 本地导入屏迁移（消费 book.importLocal，批 4b #667 registry 135；
        // MainNavKey.ets:37 ROUTE_IMPORT_LOCAL='import/local' → '/import/local'；无路由参数，
        // 可选 arguments = List<String> 或 Map{uris} 透传 book.importLocal(uris)，缺省走宿主 picker）。
        '/import/local': (BuildContext context) => const ImportLocalPage(),
        // issue #527 远程服务器管理屏迁移（消费 remoteServer.list/save/delete +
        // settings.read/update(importBook) 当前服务器，registry 129；
        // MainNavKey.ets:39 ROUTE_IMPORT_REMOTE='import/remote'）。
        '/import/remote': (BuildContext context) => const RemoteServersPage(),
        // issue #527 书源调试屏迁移（消费 debug.book.start/stop/reset + debug.event + source.get，
        // registry 129；MainNavKey.ets:25 ROUTE_BOOK_SOURCE_DEBUG='source/book/debug'）。
        // arguments = sourceUrl（String；兼容 BookSourceDebugParam 形状 Map{sourceUrl}）。
        '/source/book/debug': (BuildContext context) =>
            const BookSourceDebugPage(),
        // issue #527 书源编辑屏迁移（消费 source.get/source.save + source.delete + source.import，
        // registry 138；MainNavKey.ets:19 ROUTE_BOOK_SOURCE_EDIT='source/book/edit' → '/'+路径）。
        // arguments = sourceUrl（String；兼容 BookSourceEditParam 形状 Map{sourceUrl}，空串 = 新建）。
        '/source/book/edit': (BuildContext context) =>
            BookSourceEditPage(sourceUrl: _routeSourceUrlOf(context)),
        // issue #527 听书播放屏迁移（消费 audio.control + audio.state 事件 + audio.playlist.get，
        // registry 138；MainNavKey.ets:55 ROUTE_AUDIO_PLAY='book/audio/play' → '/'+路径）。
        // arguments = bookUrl（String；兼容 AudioPlayParam 形状 Map{bookUrl}）。
        '/book/audio/play': (BuildContext context) => const AudioPlayPage(),
        // issue #527 AI 助手屏迁移（消费 ai.chat.send + ai.stream 事件 + ai.conversation.* / ai.message.* /
        // ai.branch.* / ai.profile.* / ai.model.default / ai.reasoning.set，registry 139，BUS_TOPICS 20；
        // MainNavKey.ets:129 ROUTE_AI_CHAT='ai/chat' → '/'+路径；无路由参数（同 MainShell 传 new Object()）；
        // 无 ai.chat.stop：停止生成不可用，已在页内与读数行明示）。
        '/ai/chat': (BuildContext context) => const AiChatPage(),
      },
    );
  }
}

/// 命名路由参数解析：/replace/edit 的 arguments 为 ruleId（int，0=新增）。
int _routeRuleIdOf(BuildContext context) {
  final Object? args = ModalRoute.of(context)?.settings.arguments;
  if (args is int) {
    return args;
  }
  if (args is num) {
    return args.toInt();
  }
  if (args is Map) {
    final Object? raw = args['ruleId'];
    if (raw is int) {
      return raw;
    }
    if (raw is num) {
      return raw.toInt();
    }
  }
  return 0;
}

/// 命名路由参数解析：/source/book/edit 的 arguments 为 sourceUrl（String，空=新建；
/// 兼容 MainNavKey.ets#BookSourceEditParam 形状 Map{sourceUrl}）。
String _routeSourceUrlOf(BuildContext context) {
  final Object? args = ModalRoute.of(context)?.settings.arguments;
  if (args is String) {
    return args;
  }
  if (args is Map) {
    final Object? raw = args['sourceUrl'];
    if (raw is String) {
      return raw;
    }
    if (raw != null) {
      return raw.toString();
    }
  }
  return '';
}

/// '/' 路由页：自持 BusState 的 boot 门——phase != ready 渲染引导/断连屏，ready 渲染书架。
class _BusGateHome extends StatefulWidget {
  const _BusGateHome();

  @override
  State<_BusGateHome> createState() => _BusGateHomeState();
}

class _BusGateHomeState extends State<_BusGateHome> {
  BusState _state = const BusState();
  bool _connecting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_connect());
  }

  /// boot 门：重试按钮重入本方法（ensureConnected 幂等，可同时被 kAppTheme.load 共享）。
  Future<void> _connect() async {
    if (_connecting) {
      return;
    }
    _connecting = true;
    try {
      await BusHub.instance.ensureConnected(onPhase: (String phase, String detail) {
        if (mounted) {
          setState(() {
            _state = BusState(phase: phase, detail: detail);
          });
        }
      });
    } finally {
      _connecting = false;
      if (mounted) {
        final BusHub hub = BusHub.instance;
        setState(() {
          _state = BusState(phase: hub.phase, detail: hub.detail);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_state.phase != 'ready') {
      // 引导/断连态：走 P6 BusGate。booting/idle→LoadingView（loadingLabel），
      // bus-error / boot-timeout→ErrorView（onRetry = ensureConnected 重拉 bootstrap.status）。
      // P5 点检句柄 busGateTitle / busGateReadout 保留；BusGate 的 loadingLabel / guideIcon
      // 参数值一并写进读数行（device 对读口径）。
      const String loadingLabel = '正在引导…';
      const String gateIconName = 'hourglass_top';
      final String gateTitle = _state.hasError
          ? (_state.phase == 'boot-timeout' ? '连接超时' : '连接失败')
          : '正在引导…';
      // Theme.of 必须用 MaterialApp 之下的子 context（Builder），不能用 root 的——
      // 祖先层无 _InheritedTheme，会触发框架内 null 断言（同红屏家族的第二个炸点）。
      return Scaffold(
        body: Builder(
          builder: (BuildContext gateContext) => SafeArea(
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      gateTitle,
                      key: const Key('busGateTitle'),
                      style: Theme.of(gateContext).textTheme.titleSmall,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'phase=' + _state.phase +
                      ' · ' + (_state.detail.isEmpty ? '-' : _state.detail) +
                      ' · loadingLabel=' + loadingLabel +
                      ' · guideIcon=' + gateIconName +
                      ' · retry=ensureConnected',
                      key: const Key('busGateReadout'),
                      style: Theme.of(gateContext).textTheme.bodySmall,
                    ),
                  ),
                ),
                Expanded(
                  child: BusGate(
                    state: _state,
                    loadingLabel: loadingLabel,
                    guideIcon: Icons.hourglass_top,
                    onRetry: () => unawaited(_connect()),
                    builder: (BuildContext context) => const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return const ShelfPage();
  }
}
