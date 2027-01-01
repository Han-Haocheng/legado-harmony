// book_knowledge_page.dart —— 知识（人物 / 事件 / 知识点）屏（#527 迁移批；消费 knowledge.list /
// knowledge.save / knowledge.delete，registry 129）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/book/knowledge/BookKnowledgeRouteScreen.ets（路由宿主：tab 人物/事件/知识 × 列表/详情）
//   + BookKnowledgeScreens.ets（知识列表/详情）、BookEventScreens.ets（事件列表/详情）、
//   BookCharacterScreens.ets（人物列表/详情/关系网）、KnowledgeSharedComponents.ets（编辑字段/标签编辑/空态/页头）、
//   KnowledgeModels.ets（角色/声音/知识类型常量 + JSON 工具 + toIntOrNull/uuid）、
//   KnowledgeDataSource.ets（数据端口：trim / limit 夹取口径）、README.md（差异登记）
//   + ui/main/MainNavKey.ets:63-64 ROUTE_BOOK_KNOWLEDGE='book/knowledge'；:150-153 BookKnowledgeParam{bookUrl}
// 契约：entry/src/main/ets/bridge/methods/KnowledgeMethods.ets
//   knowledge.list(bookUrl:string, kind:string(knowledge/character/event), limit?:int, cursor?:string)
//     → {items:[实体全字段],total,nextCursor}（BusPage 默认 limit 50；kind 其它值 fail-closed）
//   knowledge.save(entry:object，含 kind) → {saved}（五实体 upsert：knowledge/character/event/relation/outline；
//     title/name/content 去空白非空、bookUrl 非空；updatedAt 恒为 now；缺省字段取实体默认值；id 缺省生成 UUID）
//   knowledge.delete(kind:string, id:string, bookUrl?:string, deleteRelations?:bool, deleteEvents?:bool) → {removed}
//     （knowledge/relation 恒 removed=1；character 先按 bookUrl+id 查存在性给 0/1；event/outline fail-closed）
//   Dart typed client 见 bus_typed.g.dart 的 knowledgeList / knowledgeSave / knowledgeDelete（生成物只读，禁手改）。
// 路由：MainNavKey.ets:64 ROUTE_BOOK_KNOWLEDGE='book/knowledge' → main.dart 命名路由 /book/knowledge，
//   arguments=bookUrl（String；兼容 BookKnowledgeParam 形状 Map{bookUrl}）。
//
// 功能点映射（ArkTS 知识屏 → Flutter）：
//   1. 路由宿主：三 tab（人物/事件/知识，默认人物）；每个列表 knowledge.list(bookUrl, kind, limit=50, cursor)
//      按 nextCursor 分页（页脚「加载更多」）；下拉刷新；未带 bookUrl 时页内从书架选书（shelf.listBooks；
//      选中后 shelf.getBook 取书名展示，失败不阻塞），不调任何 knowledge.*。
//   2. 人物列表：角色过滤（全部/男主/女主/男配/女配）+ 角色排序（male_lead 0 / female_lead 1 /
//      male_supporting 2 / female_supporting 3 / 其它 99，稳定排序同 ArkTS applyFilter）；行 = 头像
//      （http(s) 图 + 首字占位）/ 姓名 / 角色标签 / 标签 / 简介（空 →「暂无简介」）；「新增」→ 新增人物。
//   3. 事件列表：事件行 + 人物全量名表映射 characterId→name；行 = 角色名（空 →「未关联人物」）/
//      重要度星（★ 最多 5 个，≤0 不显示）/ 内容（2 行）/ 章节标题（空 →「未关联章节」）+ 事件时间；「新增事件」。
//   4. 知识列表：类型过滤（全部 + 8 类型：世界规则/地点/势力/物品/术语/时间线/风格/主题）+ 行 = 标题 /
//      类型标签 / 摘要（content 前 100 字）；「新增知识」。
//   5. 知识详情：类型 chips（8）、标题（必填 trim 非空）、内容、关键词标签编辑（去重、按索引删）、
//      起始/结束章节（空 = 不限，toIntOrNull）、优先级（数字，非法/空 → 0）；
//      保存 = knowledge.save(kind=knowledge, id/bookUrl/type/title/keywordsJson/content/scopeStartChapter/
//      scopeEndChapter/priority/source/confidence/schemaVersion/createdAt；新建 source=user、confidence=1、
//      schemaVersion=1、createdAt=now)；删除（确认弹窗「删除知识条目？」/「删除后无法恢复。」）→
//      knowledge.delete(kind=knowledge, id) → 返回列表并刷新。
//   6. 人物详情：名称（必填）、别名（, ， 换行 分隔 → 去重 JSON）、头像 URI（空 → null）、标签标签编辑、
//      角色 chips（含未分类 ''）、声音性别（未指定/男声/女声）、声音池（未分配/儿童/少年/青年/成年/老年）、
//      性格、简介；事记（读取 event 全量按 characterId 过滤，最多 30 条；标题 = chapterTitle · eventTimeText
//      或「事记」，正文 3 行）；保存 = knowledge.save(kind=character, ... source=user；status/confidence/
//      schemaVersion/createdAt 保留 existing 否则 1/1/1/now)；删除 = 确认弹窗含「同时删除关联关系」
//      「同时删除人物事件」两开关（默认 false）→ knowledge.delete(kind=character, id, bookUrl,
//      deleteRelations, deleteEvents) → removed 1/0 → 返回列表并刷新。
//   7. 事件详情：角色名（保存时按名字绑定，找不到就新建 user 人物档案：knowledge.save(kind=character,
//      id=uuid, name, ...)）、章节标题、事件时间、内容（必填 trim 非空）、重要度 0–5；保存 =
//      knowledge.save(kind=event, id/bookUrl/characterId/chapterTitle/eventTimeText/content/importance/
//      source/confidence/schemaVersion/createdAt)。事件无删除按钮（knowledge.delete kind=event fail-closed；
//      ArkTS 事件详情同样无删除入口）。
//   8. 写后重读：写操作一律「回包读数 → 重读 knowledge.list 全量分页按 id 找回」后才提示结果；详情返回后
//      刷新当前 tab（其余 tab 置脏，切换时重读）。
//   9. 空/加载/失败：LoadingView / EmptyState / ErrorView（BusException 透传 arktsCode + retry）；
//      写失败 SnackBar 带 arktsCode；写成功/未命中提示同 ArkTS 文案。
//  10. 读数行：bookKnowledgeReadout（主）/ bookKnowledgeDetailReadout / characterDetailReadout / eventDetailReadout。
//
// 取舍（如实登记，不伪造契约外能力）：
//   - 搜索：ArkTS 知识屏无搜索框（searchKnowledgeEntries 的 query 恒为 ''）；契约 knowledge.list 无 query 参数
//     → 不造搜索框，只保留筛选（人物 role / 知识 type）。
//   - 人物关系列表与关系网：ArkTS 有 getCharacterRelations / getBookCharacterRelations + BookCharacterNetworkScreen；
//     契约 knowledge.list 仅开放 knowledge/character/event（relation 未开放查询）→ 人物关系区与关系网不迁移、
//     不放死按钮，人物详情以说明条登记；knowledge.save/delete 的 relation 语义本页不使用。
//   - 大纲：ArkTS 本批无大纲页面（README §6）；契约无 outline 查询方法 → 不建页面。
//   - 事件删除：桥 knowledge.delete 对 kind=event fail-closed，ArkTS 事件详情同样无删除入口 → 不提供。
//   - 头像选图/裁剪、AI 识别人物：ArkTS 已删占位/未移植（README §4）→ 不提供；仅保留图片链接/本地路径输入与
//     http(s) 头像展示，其余回落首字占位（本地路径图片不渲染）。
//   - 筛选口径差异：ArkTS 知识列表把 type 过滤下推 repository；Flutter 用 knowledge.list 分页拉取后客户端过滤
//     （服务端仓储上限知识/事件 80、人物 500）。加载更多后过滤覆盖更全；未加载完时筛选仅覆盖已加载行
//     （页脚/读数行给出 loaded/total）。
//   - 详情查找：ArkTS 用 limit 200 一次查询找 id；Flutter 以 limit=50 逐页 nextCursor 拉全（仓储上限内）找 id。
//   - 人物详情事记：knowledge.list(event) 不开放 characterId 过滤（仓储先取前 80 条事件再分页），故按 characterId
//     过滤结果是「前 80 条事件里的该人物事记」；事件总数 >80 时可能少于 ArkTS 按 characterId 直查的 30 条。
//
// 设备点检句柄：bookKnowledgeReadout / bookKnowledgeAdd / bookKnowledgePickBook /
//   bookKnowledgeTab-character|event|knowledge / bookKnowledgeRoleFilter-all|<role> /
//   bookKnowledgeTypeFilter-all|<type> / bookKnowledgeCharacterRow-<id> / bookKnowledgeEventRow-<id> /
//   bookKnowledgeEntryRow-<id> / bookKnowledgeNoBook / bookKnowledgeCharacterEmpty / bookKnowledgeEventEmpty /
//   bookKnowledgeEntryEmpty / bookKnowledgeCharactersLoadMore / bookKnowledgeEventsLoadMore /
//   bookKnowledgeEntriesLoadMore / bookKnowledgeSave|bookKnowledgeDeleteButton|bookKnowledgeDeleteConfirm /
//   bookKnowledgeTypeChip-<type> / characterSave|characterDeleteButton|bookKnowledgeDeleteRelations|
//   bookKnowledgeDeleteEvents / eventSave / bookKnowledgeCharacterRelationsNotice / bookKnowledgeDetailReadout /
//   characterDetailReadout / eventDetailReadout。

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 统一分页信封默认 limit（BusPage.ets DEFAULT_LIMIT = 50）。
const int _kKnowledgePageLimit = 50;

/// 上游 BookCharacterProfile.SOURCE_USER：新建条目统一写 user。
const String _kSourceUser = 'user';

const List<String> _kKnowledgeTypes = <String>[
  'world_rule',
  'location',
  'faction',
  'object',
  'terminology',
  'timeline',
  'style',
  'theme',
];

const List<String> _kCharacterRoles = <String>[
  'male_lead',
  'female_lead',
  'male_supporting',
  'female_supporting',
];

const List<String> _kVoiceAgeBands = <String>[
  'unknown',
  'child',
  'teen',
  'young_adult',
  'adult',
  'elderly',
];

const List<String> _kVoiceGenders = <String>[
  'unknown',
  'male',
  'female',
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

num _asNum(Object? value) {
  if (value is num) {
    return value;
  }
  if (value is String) {
    return num.tryParse(value) ?? 0;
  }
  return 0;
}

int? _asIntOrNull(Object? value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

bool _asBool(Object? value) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    return value == 'true' || value == '1';
  }
  return false;
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

String _knowledgeTypeLabel(String type) {
  if (type == 'world_rule') {
    return '世界规则';
  }
  if (type == 'location') {
    return '地点';
  }
  if (type == 'faction') {
    return '势力';
  }
  if (type == 'object') {
    return '物品';
  }
  if (type == 'terminology') {
    return '术语';
  }
  if (type == 'timeline') {
    return '时间线';
  }
  if (type == 'style') {
    return '风格';
  }
  if (type == 'theme') {
    return '主题';
  }
  return type.isNotEmpty ? type : '未分类';
}

String _characterRoleLabel(String role) {
  if (role == 'male_lead') {
    return '男主';
  }
  if (role == 'female_lead') {
    return '女主';
  }
  if (role == 'male_supporting') {
    return '男配';
  }
  if (role == 'female_supporting') {
    return '女配';
  }
  return '未分类';
}

int _characterRoleOrder(String role) {
  if (role == 'male_lead') {
    return 0;
  }
  if (role == 'female_lead') {
    return 1;
  }
  if (role == 'male_supporting') {
    return 2;
  }
  if (role == 'female_supporting') {
    return 3;
  }
  return 99;
}

String _voiceGenderLabel(String value) {
  if (value == 'male') {
    return '男声';
  }
  if (value == 'female') {
    return '女声';
  }
  return '未指定';
}

String _voiceAgeBandLabel(String value) {
  if (value == 'child') {
    return '儿童';
  }
  if (value == 'teen') {
    return '少年';
  }
  if (value == 'young_adult') {
    return '青年';
  }
  if (value == 'adult') {
    return '成年';
  }
  if (value == 'elderly') {
    return '老年';
  }
  return '未分配';
}

String _importanceStars(int value) {
  if (value <= 0) {
    return '';
  }
  final int count = value < 5 ? value : 5;
  return List<String>.filled(count, '★').join();
}

List<String> _toStringList(String json) {
  if (json.isEmpty) {
    return <String>[];
  }
  try {
    final Object? parsed = jsonDecode(json);
    if (parsed is! List) {
      return <String>[];
    }
    final List<String> result = <String>[];
    for (final Object? item in parsed) {
      if (item is String) {
        result.add(item);
      }
    }
    return result;
  } catch (_) {
    return <String>[];
  }
}

String _fromStringList(List<String> values) {
  final List<String> unique = <String>[];
  for (final String value in values) {
    if (!unique.contains(value)) {
      unique.add(value);
    }
  }
  return jsonEncode(unique);
}

String _aliasesToText(String json) {
  return _toStringList(json).join(', ');
}

String _aliasesFromText(String text) {
  final List<String> expanded = <String>[];
  for (final String part in text.split(',')) {
    for (final String piece in part.split('，')) {
      for (final String line in piece.split('\n')) {
        expanded.add(line.trim());
      }
    }
  }
  final List<String> filtered = <String>[];
  for (final String value in expanded) {
    if (value.isNotEmpty) {
      filtered.add(value);
    }
  }
  return _fromStringList(filtered);
}

int? _toIntOrNull(String text) {
  final String trimmed = text.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  if (!RegExp(r'^[+-]?\d+$').hasMatch(trimmed)) {
    return null;
  }
  return int.tryParse(trimmed);
}

String _randomUuid() {
  final Random random = Random();
  final String time = DateTime.now().millisecondsSinceEpoch.toRadixString(16);
  final String hex1 = random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0');
  final String hex2 = random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0');
  return '$time-$hex1-$hex2';
}

/// 按 nextCursor 拉全某个 kind 的全部分页（limit=50；上限 100 页兜底）。
Future<List<Map<String, Object?>>> _fetchAllRows(String bookUrl, String kind) async {
  final List<Map<String, Object?>> rows = <Map<String, Object?>>[];
  String? cursor;
  int pages = 0;
  while (true) {
    final Map<String, Object?> page = await BusHub.instance.client.knowledgeList(
      bookUrl: bookUrl,
      kind: kind,
      limit: _kKnowledgePageLimit,
      cursor: cursor,
    );
    rows.addAll(BusClient.asMapList(page['items']));
    cursor = _asCursor(page['nextCursor']);
    pages += 1;
    if (cursor == null || pages >= 100) {
      break;
    }
  }
  return rows;
}

class _KnowledgeEntryRow {
  const _KnowledgeEntryRow({
    required this.id,
    required this.bookUrl,
    required this.type,
    required this.title,
    required this.keywordsJson,
    required this.content,
    required this.scopeStartChapter,
    required this.scopeEndChapter,
    required this.priority,
    required this.source,
    required this.confidence,
    required this.evidenceJson,
    required this.schemaVersion,
    required this.createdAt,
    required this.updatedAt,
  });

  factory _KnowledgeEntryRow.fromMap(Map<String, Object?> map) {
    return _KnowledgeEntryRow(
      id: _asString(map['id']),
      bookUrl: _asString(map['bookUrl']),
      type: _asString(map['type']),
      title: _asString(map['title']),
      keywordsJson: _asString(map['keywordsJson']),
      content: _asString(map['content']),
      scopeStartChapter: _asIntOrNull(map['scopeStartChapter']),
      scopeEndChapter: _asIntOrNull(map['scopeEndChapter']),
      priority: _asInt(map['priority']),
      source: _asString(map['source']),
      confidence: _asNum(map['confidence']),
      evidenceJson: _asString(map['evidenceJson']),
      schemaVersion: _asInt(map['schemaVersion']),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String id;
  final String bookUrl;
  final String type;
  final String title;
  final String keywordsJson;
  final String content;
  final int? scopeStartChapter;
  final int? scopeEndChapter;
  final int priority;
  final String source;
  final num confidence;
  final String evidenceJson;
  final int schemaVersion;
  final int createdAt;
  final int updatedAt;
}

class _CharacterProfile {
  const _CharacterProfile({
    required this.id,
    required this.bookUrl,
    required this.name,
    required this.aliasesJson,
    required this.avatarUri,
    required this.tagsJson,
    required this.role,
    required this.voiceGender,
    required this.voiceAgeBand,
    required this.personality,
    required this.summary,
    required this.status,
    required this.source,
    required this.confidence,
    required this.schemaVersion,
    required this.createdAt,
    required this.updatedAt,
  });

  factory _CharacterProfile.fromMap(Map<String, Object?> map) {
    return _CharacterProfile(
      id: _asString(map['id']),
      bookUrl: _asString(map['bookUrl']),
      name: _asString(map['name']),
      aliasesJson: _asString(map['aliasesJson']),
      avatarUri: _asString(map['avatarUri']),
      tagsJson: _asString(map['tagsJson']),
      role: _asString(map['role']),
      voiceGender: _asString(map['voiceGender']),
      voiceAgeBand: _asString(map['voiceAgeBand']),
      personality: _asString(map['personality']),
      summary: _asString(map['summary']),
      status: _asInt(map['status']),
      source: _asString(map['source']),
      confidence: _asNum(map['confidence']),
      schemaVersion: _asInt(map['schemaVersion']),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String id;
  final String bookUrl;
  final String name;
  final String aliasesJson;
  final String avatarUri;
  final String tagsJson;
  final String role;
  final String voiceGender;
  final String voiceAgeBand;
  final String personality;
  final String summary;
  final int status;
  final String source;
  final num confidence;
  final int schemaVersion;
  final int createdAt;
  final int updatedAt;
}

class _CharacterEvent {
  const _CharacterEvent({
    required this.id,
    required this.bookUrl,
    required this.characterId,
    required this.chapterIndex,
    required this.chapterTitle,
    required this.eventTimeText,
    required this.content,
    required this.importance,
    required this.sourceTextHash,
    required this.evidenceJson,
    required this.source,
    required this.confidence,
    required this.schemaVersion,
    required this.createdAt,
    required this.updatedAt,
  });

  factory _CharacterEvent.fromMap(Map<String, Object?> map) {
    return _CharacterEvent(
      id: _asString(map['id']),
      bookUrl: _asString(map['bookUrl']),
      characterId: _asString(map['characterId']),
      chapterIndex: _asIntOrNull(map['chapterIndex']),
      chapterTitle: _asString(map['chapterTitle']),
      eventTimeText: _asString(map['eventTimeText']),
      content: _asString(map['content']),
      importance: _asInt(map['importance']),
      sourceTextHash: _asString(map['sourceTextHash']),
      evidenceJson: _asString(map['evidenceJson']),
      source: _asString(map['source']),
      confidence: _asNum(map['confidence']),
      schemaVersion: _asInt(map['schemaVersion']),
      createdAt: _asInt(map['createdAt']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String id;
  final String bookUrl;
  final String characterId;
  final int? chapterIndex;
  final String chapterTitle;
  final String eventTimeText;
  final String content;
  final int importance;
  final String sourceTextHash;
  final String evidenceJson;
  final String source;
  final num confidence;
  final int schemaVersion;
  final int createdAt;
  final int updatedAt;
}

/// 列表页脚：nextCursor 分页加载（加载更多 / 加载中 / 失败重试 / 已加载全部）。
class _KnowledgePagerFooter extends StatelessWidget {
  const _KnowledgePagerFooter({
    required this.keyPrefix,
    required this.loaded,
    required this.total,
    required this.hasMore,
    required this.loadingMore,
    required this.moreErrorText,
    required this.onLoadMore,
  });

  final String keyPrefix;
  final int loaded;
  final int total;
  final bool hasMore;
  final bool loadingMore;
  final String moreErrorText;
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
              key: Key('${keyPrefix}LoadMoreRetry'),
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
            key: Key('${keyPrefix}LoadMore'),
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

class BookKnowledgePage extends StatefulWidget {
  const BookKnowledgePage({super.key});

  @override
  State<BookKnowledgePage> createState() => _BookKnowledgePageState();
}

class _BookKnowledgePageState extends State<BookKnowledgePage> {
  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  bool _booted = false;
  String _bookUrl = '';
  String _bookName = '';
  String _tab = 'character';
  String _lastAction = '尚未执行操作';

  List<_CharacterProfile> _characters = <_CharacterProfile>[];
  int _charactersTotal = 0;
  String? _charactersCursor;
  bool _charactersLoading = false;
  bool _charactersMoreLoading = false;
  bool _charactersLoaded = false;
  int _charactersPages = 0;
  BusException? _charactersError;
  String _charactersErrorText = '';
  String _charactersMoreErrorText = '';
  int _charactersEpoch = 0;
  String _roleFilter = '';

  List<_CharacterEvent> _events = <_CharacterEvent>[];
  Map<String, String> _characterNames = <String, String>{};
  int _eventsTotal = 0;
  String? _eventsCursor;
  bool _eventsLoading = false;
  bool _eventsMoreLoading = false;
  bool _eventsLoaded = false;
  int _eventsPages = 0;
  BusException? _eventsError;
  String _eventsErrorText = '';
  String _eventsMoreErrorText = '';
  int _eventsEpoch = 0;

  List<_KnowledgeEntryRow> _entries = <_KnowledgeEntryRow>[];
  int _entriesTotal = 0;
  String? _entriesCursor;
  bool _entriesLoading = false;
  bool _entriesMoreLoading = false;
  bool _entriesLoaded = false;
  int _entriesPages = 0;
  BusException? _entriesError;
  String _entriesErrorText = '';
  String _entriesMoreErrorText = '';
  int _entriesEpoch = 0;
  String _typeFilter = '';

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
      final Object? raw = args['bookUrl'];
      if (raw is String) {
        _bookUrl = raw;
      }
    }
    _booted = true;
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
    if (_bookUrl.isNotEmpty) {
      unawaited(_loadBookName());
      await _ensureTabLoaded();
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

  Future<void> _loadBookName() async {
    if (_bookUrl.isEmpty) {
      return;
    }
    try {
      final Map<String, Object?> book = await BusHub.instance.client.shelfGetBook(bookUrl: _bookUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _bookName = _asString(book['name']);
      });
    } on BusException catch (_) {
      return;
    } catch (_) {
      return;
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickBook() async {
    List<Map<String, Object?>> books;
    try {
      books = await BusHub.instance.client.shelfListBooks();
    } on BusException catch (error) {
      _showMessage('读取书架失败：${error.message}（${error.arktsCode}）');
      return;
    } catch (error) {
      _showMessage('读取书架失败：$error');
      return;
    }
    if (!mounted) {
      return;
    }
    if (books.isEmpty) {
      _showMessage('书架为空');
      return;
    }
    final Map<String, Object?>? picked = await showModalBottomSheet<Map<String, Object?>>(
      context: context,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              const ListTile(title: Text('从书架选择书籍')),
              for (final Map<String, Object?> book in books)
                ListTile(
                  key: Key('bookKnowledgeBookOption-${_asString(book['bookUrl'])}'),
                  title: Text(
                    _asString(book['name']).isEmpty
                        ? _asString(book['bookUrl'])
                        : _asString(book['name']),
                  ),
                  subtitle: Text(_asString(book['author'])),
                  onTap: () => Navigator.of(sheetContext).pop(book),
                ),
            ],
          ),
        );
      },
    );
    if (picked == null || !mounted) {
      return;
    }
    _selectBook(_asString(picked['bookUrl']), _asString(picked['name']));
  }

  void _selectBook(String bookUrl, String name) {
    if (bookUrl.isEmpty) {
      return;
    }
    setState(() {
      _bookUrl = bookUrl;
      _bookName = name;
      _tab = 'character';
      _roleFilter = '';
      _typeFilter = '';
      _charactersLoaded = false;
      _eventsLoaded = false;
      _entriesLoaded = false;
      _lastAction = '选书：$bookUrl';
    });
    if (_phase == 'ready') {
      unawaited(_ensureTabLoaded());
    }
  }

  void _switchTab(String tab) {
    if (_tab == tab) {
      return;
    }
    setState(() {
      _tab = tab;
    });
    if (_phase == 'ready') {
      unawaited(_ensureTabLoaded());
    }
  }

  Future<void> _ensureTabLoaded() async {
    if (_bookUrl.isEmpty) {
      return;
    }
    if (_tab == 'character' && !_charactersLoaded) {
      await _reloadCharacters();
    } else if (_tab == 'event' && !_eventsLoaded) {
      await _reloadEvents();
    } else if (_tab == 'knowledge' && !_entriesLoaded) {
      await _reloadEntries();
    }
  }

  Future<void> _refreshAfterDetail() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _charactersLoaded = false;
      _eventsLoaded = false;
      _entriesLoaded = false;
      _lastAction = '详情返回 → 重读 $_tab 列表';
    });
    await _ensureTabLoaded();
  }

  Future<void> _openCharacterDetail(String characterId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => _CharacterDetailPage(
          bookUrl: _bookUrl,
          characterId: characterId,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _refreshAfterDetail();
  }

  Future<void> _openEventDetail(String eventId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => _EventDetailPage(
          bookUrl: _bookUrl,
          eventId: eventId,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _refreshAfterDetail();
  }

  Future<void> _openEntryDetail(String entryId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => _KnowledgeDetailPage(
          bookUrl: _bookUrl,
          entryId: entryId,
        ),
      ),
    );
    if (!mounted) {
      return;
    }
    await _refreshAfterDetail();
  }

  Future<void> _openDetailForNew() async {
    if (_tab == 'event') {
      await _openEventDetail('');
    } else if (_tab == 'knowledge') {
      await _openEntryDetail('');
    } else {
      await _openCharacterDetail('');
    }
  }

  Future<void> _reloadCharacters() async {
    if (!mounted) {
      return;
    }
    _charactersEpoch += 1;
    setState(() {
      _characters = <_CharacterProfile>[];
      _charactersTotal = 0;
      _charactersCursor = null;
      _charactersLoading = false;
      _charactersMoreLoading = false;
      _charactersError = null;
      _charactersErrorText = '';
      _charactersMoreErrorText = '';
      _charactersPages = 0;
      _charactersLoaded = false;
    });
    if (_bookUrl.isEmpty) {
      return;
    }
    await _loadCharactersPage();
  }

  Future<void> _loadCharactersPage({bool append = false}) async {
    if (_bookUrl.isEmpty) {
      return;
    }
    if (append) {
      if (_charactersLoading || _charactersMoreLoading || _charactersCursor == null) {
        return;
      }
    } else if (_charactersLoading) {
      return;
    }
    final int epoch = _charactersEpoch;
    final String? cursor = append ? _charactersCursor : null;
    setState(() {
      if (append) {
        _charactersMoreLoading = true;
        _charactersMoreErrorText = '';
      } else {
        _charactersLoading = true;
        _charactersError = null;
        _charactersErrorText = '';
        _charactersMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client.knowledgeList(
        bookUrl: _bookUrl,
        kind: 'character',
        limit: _kKnowledgePageLimit,
        cursor: cursor,
      );
      final List<_CharacterProfile> parsed = BusClient.asMapList(page['items'])
          .map((Map<String, Object?> row) => _CharacterProfile.fromMap(row))
          .toList();
      if (!mounted || epoch != _charactersEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _characters = <_CharacterProfile>[..._characters, ...parsed];
          _charactersMoreLoading = false;
        } else {
          _characters = parsed;
          _charactersLoading = false;
          _charactersLoaded = true;
        }
        _charactersTotal = _asInt(page['total']);
        _charactersCursor = _asCursor(page['nextCursor']);
        _charactersPages += 1;
        _lastAction = 'knowledge.list(kind=character) 第$_charactersPages页 → ${parsed.length} 条';
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _charactersEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _charactersMoreLoading = false;
          _charactersMoreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _charactersLoading = false;
          _charactersLoaded = true;
          _charactersError = error;
          _charactersErrorText = '加载人物失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _charactersEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _charactersMoreLoading = false;
          _charactersMoreErrorText = '加载更多失败：$error';
        } else {
          _charactersLoading = false;
          _charactersLoaded = true;
          _charactersError = null;
          _charactersErrorText = '加载人物失败：$error';
        }
      });
    }
  }

  Future<void> _reloadEvents() async {
    if (!mounted) {
      return;
    }
    _eventsEpoch += 1;
    setState(() {
      _events = <_CharacterEvent>[];
      _characterNames = <String, String>{};
      _eventsTotal = 0;
      _eventsCursor = null;
      _eventsLoading = false;
      _eventsMoreLoading = false;
      _eventsError = null;
      _eventsErrorText = '';
      _eventsMoreErrorText = '';
      _eventsPages = 0;
      _eventsLoaded = false;
    });
    if (_bookUrl.isEmpty) {
      return;
    }
    await _loadEventsPage();
  }

  Future<void> _loadEventsPage({bool append = false}) async {
    if (_bookUrl.isEmpty) {
      return;
    }
    if (append) {
      if (_eventsLoading || _eventsMoreLoading || _eventsCursor == null) {
        return;
      }
    } else if (_eventsLoading) {
      return;
    }
    final int epoch = _eventsEpoch;
    final String? cursor = append ? _eventsCursor : null;
    setState(() {
      if (append) {
        _eventsMoreLoading = true;
        _eventsMoreErrorText = '';
      } else {
        _eventsLoading = true;
        _eventsError = null;
        _eventsErrorText = '';
        _eventsMoreErrorText = '';
      }
    });
    try {
      Map<String, String> names = _characterNames;
      if (!append) {
        final List<Map<String, Object?>> profiles = await _fetchAllRows(_bookUrl, 'character');
        names = <String, String>{};
        for (final Map<String, Object?> row in profiles) {
          final _CharacterProfile profile = _CharacterProfile.fromMap(row);
          names[profile.id] = profile.name;
        }
      }
      final Map<String, Object?> page = await BusHub.instance.client.knowledgeList(
        bookUrl: _bookUrl,
        kind: 'event',
        limit: _kKnowledgePageLimit,
        cursor: cursor,
      );
      final List<_CharacterEvent> parsed = BusClient.asMapList(page['items'])
          .map((Map<String, Object?> row) => _CharacterEvent.fromMap(row))
          .toList();
      if (!mounted || epoch != _eventsEpoch) {
        return;
      }
      setState(() {
        if (!append) {
          _characterNames = names;
        }
        if (append) {
          _events = <_CharacterEvent>[..._events, ...parsed];
          _eventsMoreLoading = false;
        } else {
          _events = parsed;
          _eventsLoading = false;
          _eventsLoaded = true;
        }
        _eventsTotal = _asInt(page['total']);
        _eventsCursor = _asCursor(page['nextCursor']);
        _eventsPages += 1;
        _lastAction = 'knowledge.list(kind=event) 第$_eventsPages页 → ${parsed.length} 条';
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _eventsEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _eventsMoreLoading = false;
          _eventsMoreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _eventsLoading = false;
          _eventsLoaded = true;
          _eventsError = error;
          _eventsErrorText = '加载事件列表失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _eventsEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _eventsMoreLoading = false;
          _eventsMoreErrorText = '加载更多失败：$error';
        } else {
          _eventsLoading = false;
          _eventsLoaded = true;
          _eventsError = null;
          _eventsErrorText = '加载事件列表失败：$error';
        }
      });
    }
  }

  Future<void> _reloadEntries() async {
    if (!mounted) {
      return;
    }
    _entriesEpoch += 1;
    setState(() {
      _entries = <_KnowledgeEntryRow>[];
      _entriesTotal = 0;
      _entriesCursor = null;
      _entriesLoading = false;
      _entriesMoreLoading = false;
      _entriesError = null;
      _entriesErrorText = '';
      _entriesMoreErrorText = '';
      _entriesPages = 0;
      _entriesLoaded = false;
    });
    if (_bookUrl.isEmpty) {
      return;
    }
    await _loadEntriesPage();
  }

  Future<void> _loadEntriesPage({bool append = false}) async {
    if (_bookUrl.isEmpty) {
      return;
    }
    if (append) {
      if (_entriesLoading || _entriesMoreLoading || _entriesCursor == null) {
        return;
      }
    } else if (_entriesLoading) {
      return;
    }
    final int epoch = _entriesEpoch;
    final String? cursor = append ? _entriesCursor : null;
    setState(() {
      if (append) {
        _entriesMoreLoading = true;
        _entriesMoreErrorText = '';
      } else {
        _entriesLoading = true;
        _entriesError = null;
        _entriesErrorText = '';
        _entriesMoreErrorText = '';
      }
    });
    try {
      final Map<String, Object?> page = await BusHub.instance.client.knowledgeList(
        bookUrl: _bookUrl,
        kind: 'knowledge',
        limit: _kKnowledgePageLimit,
        cursor: cursor,
      );
      final List<_KnowledgeEntryRow> parsed = BusClient.asMapList(page['items'])
          .map((Map<String, Object?> row) => _KnowledgeEntryRow.fromMap(row))
          .toList();
      if (!mounted || epoch != _entriesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _entries = <_KnowledgeEntryRow>[..._entries, ...parsed];
          _entriesMoreLoading = false;
        } else {
          _entries = parsed;
          _entriesLoading = false;
          _entriesLoaded = true;
        }
        _entriesTotal = _asInt(page['total']);
        _entriesCursor = _asCursor(page['nextCursor']);
        _entriesPages += 1;
        _lastAction = 'knowledge.list(kind=knowledge) 第$_entriesPages页 → ${parsed.length} 条';
      });
    } on BusException catch (error) {
      if (!mounted || epoch != _entriesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _entriesMoreLoading = false;
          _entriesMoreErrorText = '加载更多失败：${error.message}（${error.arktsCode}）';
        } else {
          _entriesLoading = false;
          _entriesLoaded = true;
          _entriesError = error;
          _entriesErrorText = '加载知识列表失败：${error.message}';
        }
      });
    } catch (error) {
      if (!mounted || epoch != _entriesEpoch) {
        return;
      }
      setState(() {
        if (append) {
          _entriesMoreLoading = false;
          _entriesMoreErrorText = '加载更多失败：$error';
        } else {
          _entriesLoading = false;
          _entriesLoaded = true;
          _entriesError = null;
          _entriesErrorText = '加载知识列表失败：$error';
        }
      });
    }
  }

  List<_CharacterProfile> _filteredCharacters() {
    final List<_CharacterProfile> filtered = _characters
        .where((_CharacterProfile p) => _roleFilter.isEmpty || p.role == _roleFilter)
        .toList();
    final List<int> order = List<int>.generate(filtered.length, (int index) => index);
    order.sort((int a, int b) {
      final int cmp = _characterRoleOrder(filtered[a].role)
          .compareTo(_characterRoleOrder(filtered[b].role));
      if (cmp != 0) {
        return cmp;
      }
      return a.compareTo(b);
    });
    return order.map((int index) => filtered[index]).toList();
  }

  List<_KnowledgeEntryRow> _filteredEntries() {
    return _entries
        .where((_KnowledgeEntryRow e) => _typeFilter.isEmpty || e.type == _typeFilter)
        .toList();
  }

  String _tabTitle() {
    if (_tab == 'event') {
      return '事件列表';
    }
    if (_tab == 'knowledge') {
      return '知识列表';
    }
    return '人物列表';
  }

  String _addLabel() {
    if (_tab == 'event') {
      return '新增事件';
    }
    if (_tab == 'knowledge') {
      return '新增知识';
    }
    return '新增';
  }

  String _readout() {
    return 'knowledge.list · phase=$_phase · book=$_bookUrl${_bookName.isEmpty ? '' : ' · 书名=$_bookName'}'
        ' · tab=$_tab'
        ' · 人物 ${_characters.length}/$_charactersTotal'
        ' · 事件 ${_events.length}/$_eventsTotal'
        ' · 知识 ${_entries.length}/$_entriesTotal'
        ' · filter role=${_roleFilter.isEmpty ? '-' : _roleFilter} type=${_typeFilter.isEmpty ? '-' : _typeFilter}'
        ' · $_lastAction';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_tabTitle()),
        actions: <Widget>[
          if (_bookUrl.isNotEmpty)
            TextButton(
              key: const Key('bookKnowledgeAdd'),
              onPressed: _phase == 'ready' ? () => unawaited(_openDetailForNew()) : null,
              child: Text(_addLabel()),
            ),
          IconButton(
            key: const Key('bookKnowledgePickBook'),
            tooltip: '选书',
            onPressed: () => unawaited(_pickBook()),
            icon: const Icon(Icons.library_books_outlined),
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
                key: const Key('bookKnowledgeReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_phase == 'ready' && _bookUrl.isEmpty)
          Expanded(
            child: EmptyState(
              key: const Key('bookKnowledgeNoBook'),
              icon: Icons.menu_book_outlined,
              message: '未指定书籍：从书籍详情进入本页（arguments=bookUrl），或点击「选书」从书架选择。',
              actionLabel: '从书架选书',
              onAction: () => unawaited(_pickBook()),
            ),
          )
        else ...<Widget>[
          _buildTabBar(theme),
          _buildFilters(),
          Expanded(child: _buildListBody(context, theme)),
        ],
      ],
    );
  }

  Widget _buildTabBar(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _buildTabButton(
              key: const Key('bookKnowledgeTab-character'),
              label: '人物',
              selected: _tab == 'character',
              onTap: () => _switchTab('character'),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _buildTabButton(
              key: const Key('bookKnowledgeTab-event'),
              label: '事件',
              selected: _tab == 'event',
              onTap: () => _switchTab('event'),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: _buildTabButton(
              key: const Key('bookKnowledgeTab-knowledge'),
              label: '知识',
              selected: _tab == 'knowledge',
              onTap: () => _switchTab('knowledge'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final Widget text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    if (selected) {
      return SizedBox(
        height: 36,
        child: FilledButton(
          key: key,
          onPressed: onTap,
          style: FilledButton.styleFrom(padding: EdgeInsets.zero),
          child: text,
        ),
      );
    }
    return SizedBox(
      height: 36,
      child: OutlinedButton(
        key: key,
        onPressed: onTap,
        style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
        child: text,
      ),
    );
  }

  Widget _buildFilters() {
    if (_tab == 'event') {
      return const SizedBox.shrink();
    }
    final List<Widget> chips = <Widget>[];
    if (_tab == 'character') {
      chips.add(_filterChip('全部', _roleFilter.isEmpty, const Key('bookKnowledgeRoleFilter-all'), () {
        setState(() {
          _roleFilter = '';
        });
      }));
      for (final String role in _kCharacterRoles) {
        chips.add(_filterChip(_characterRoleLabel(role), _roleFilter == role, Key('bookKnowledgeRoleFilter-$role'), () {
          setState(() {
            _roleFilter = role;
          });
        }));
      }
    } else {
      chips.add(_filterChip('全部', _typeFilter.isEmpty, const Key('bookKnowledgeTypeFilter-all'), () {
        setState(() {
          _typeFilter = '';
        });
      }));
      for (final String type in _kKnowledgeTypes) {
        chips.add(_filterChip(_knowledgeTypeLabel(type), _typeFilter == type, Key('bookKnowledgeTypeFilter-$type'), () {
          setState(() {
            _typeFilter = type;
          });
        }));
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(spacing: 6, runSpacing: 4, children: chips),
      ),
    );
  }

  Widget _filterChip(String label, bool selected, Key key, VoidCallback onTap) {
    return FilterChip(
      key: key,
      label: Text(label),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: (bool value) => onTap(),
    );
  }

  Widget _buildListBody(BuildContext context, ThemeData theme) {
    if (_tab == 'character') {
      return _buildCharacterList(context, theme);
    }
    if (_tab == 'event') {
      return _buildEventList(context, theme);
    }
    return _buildEntryList(context, theme);
  }

  Widget _buildCharacterList(BuildContext context, ThemeData theme) {
    if (_charactersError != null || _charactersErrorText.isNotEmpty) {
      return ErrorView(
        message: _charactersErrorText.isEmpty ? '加载人物失败' : _charactersErrorText,
        error: _charactersError,
        onRetry: () => unawaited(_reloadCharacters()),
      );
    }
    if (_charactersLoading && _characters.isEmpty) {
      return const LoadingView(label: '正在读取人物…');
    }
    final List<_CharacterProfile> rows = _filteredCharacters();
    if (rows.isEmpty) {
      return const EmptyState(
        key: Key('bookKnowledgeCharacterEmpty'),
        icon: Icons.people_outline,
        message: '还没有人物档案',
      );
    }
    return RefreshIndicator(
      onRefresh: _reloadCharacters,
      child: ListView(
        key: const Key('bookKnowledgeCharacterList'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: <Widget>[
          for (final _CharacterProfile profile in rows) _buildCharacterRow(theme, profile),
          _KnowledgePagerFooter(
            keyPrefix: 'bookKnowledgeCharacters',
            loaded: _characters.length,
            total: _charactersTotal,
            hasMore: _charactersCursor != null,
            loadingMore: _charactersMoreLoading,
            moreErrorText: _charactersMoreErrorText,
            onLoadMore: () => unawaited(_loadCharactersPage(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildCharacterRow(ThemeData theme, _CharacterProfile profile) {
    final String tags = _toStringList(profile.tagsJson).join(', ');
    final String summary = profile.summary.isNotEmpty ? profile.summary : '暂无简介';
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      key: Key('bookKnowledgeCharacterRow-${profile.id}'),
      margin: const EdgeInsets.only(top: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_openCharacterDetail(profile.id)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _buildAvatar(theme, profile),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            profile.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: scheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _characterRoleLabel(profile.role),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (tags.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        tags,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: profile.summary.isNotEmpty
                            ? scheme.onSurfaceVariant
                            : scheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(ThemeData theme, _CharacterProfile profile) {
    final String uri = profile.avatarUri;
    final Widget fallback = Text(
      profile.name.isNotEmpty ? profile.name.substring(0, 1) : '?',
      style: theme.textTheme.titleMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    Widget child;
    if (uri.startsWith('http://') || uri.startsWith('https://')) {
      child = Image.network(
        uri,
        width: 40,
        height: 40,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext context, Object error, StackTrace? stackTrace) {
          return Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            color: theme.colorScheme.surfaceContainerHighest,
            child: fallback,
          );
        },
      );
    } else {
      child = Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: fallback,
      );
    }
    return ClipRRect(borderRadius: BorderRadius.circular(8), child: child);
  }

  Widget _buildEventList(BuildContext context, ThemeData theme) {
    if (_eventsError != null || _eventsErrorText.isNotEmpty) {
      return ErrorView(
        message: _eventsErrorText.isEmpty ? '加载事件列表失败' : _eventsErrorText,
        error: _eventsError,
        onRetry: () => unawaited(_reloadEvents()),
      );
    }
    if (_eventsLoading && _events.isEmpty) {
      return const LoadingView(label: '正在读取事件…');
    }
    if (_events.isEmpty) {
      return const EmptyState(
        key: Key('bookKnowledgeEventEmpty'),
        icon: Icons.event_note_outlined,
        message: '还没有剧情事件',
      );
    }
    return RefreshIndicator(
      onRefresh: _reloadEvents,
      child: ListView(
        key: const Key('bookKnowledgeEventList'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: <Widget>[
          for (final _CharacterEvent event in _events) _buildEventRow(theme, event),
          _KnowledgePagerFooter(
            keyPrefix: 'bookKnowledgeEvents',
            loaded: _events.length,
            total: _eventsTotal,
            hasMore: _eventsCursor != null,
            loadingMore: _eventsMoreLoading,
            moreErrorText: _eventsMoreErrorText,
            onLoadMore: () => unawaited(_loadEventsPage(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildEventRow(ThemeData theme, _CharacterEvent event) {
    final String characterName = _characterNames[event.characterId] ?? '';
    final String stars = _importanceStars(event.importance);
    final String chapter = event.chapterTitle.isNotEmpty ? event.chapterTitle : '未关联章节';
    final String meta = event.eventTimeText.isNotEmpty ? '$chapter · ${event.eventTimeText}' : chapter;
    return Card(
      key: Key('bookKnowledgeEventRow-${event.id}'),
      margin: const EdgeInsets.only(top: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_openEventDetail(event.id)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      characterName.isNotEmpty ? characterName : '未关联人物',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
                    ),
                  ),
                  Text(stars, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.tertiary)),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                event.content,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                meta,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEntryList(BuildContext context, ThemeData theme) {
    if (_entriesError != null || _entriesErrorText.isNotEmpty) {
      return ErrorView(
        message: _entriesErrorText.isEmpty ? '加载知识列表失败' : _entriesErrorText,
        error: _entriesError,
        onRetry: () => unawaited(_reloadEntries()),
      );
    }
    if (_entriesLoading && _entries.isEmpty) {
      return const LoadingView(label: '正在读取知识条目…');
    }
    final List<_KnowledgeEntryRow> rows = _filteredEntries();
    if (rows.isEmpty) {
      return const EmptyState(
        key: Key('bookKnowledgeEntryEmpty'),
        icon: Icons.library_books_outlined,
        message: '还没有知识条目',
      );
    }
    return RefreshIndicator(
      onRefresh: _reloadEntries,
      child: ListView(
        key: const Key('bookKnowledgeEntryList'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: <Widget>[
          for (final _KnowledgeEntryRow entry in rows) _buildEntryRow(theme, entry),
          _KnowledgePagerFooter(
            keyPrefix: 'bookKnowledgeEntries',
            loaded: _entries.length,
            total: _entriesTotal,
            hasMore: _entriesCursor != null,
            loadingMore: _entriesMoreLoading,
            moreErrorText: _entriesMoreErrorText,
            onLoadMore: () => unawaited(_loadEntriesPage(append: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryRow(ThemeData theme, _KnowledgeEntryRow entry) {
    final String summary = entry.content.length > 100 ? entry.content.substring(0, 100) : entry.content;
    final ColorScheme scheme = theme.colorScheme;
    return Card(
      key: Key('bookKnowledgeEntryRow-${entry.id}'),
      margin: const EdgeInsets.only(top: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => unawaited(_openEntryDetail(entry.id)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      entry.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _knowledgeTypeLabel(entry.type),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                summary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LabeledTextField extends StatelessWidget {
  const _LabeledTextField({
    required this.label,
    required this.controller,
    this.placeholder = '',
    this.multiline = false,
    this.keyboardType,
    this.onChanged,
    this.fieldKey,
  });

  final String label;
  final TextEditingController controller;
  final String placeholder;
  final bool multiline;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            key: fieldKey,
            controller: controller,
            maxLines: multiline ? 5 : 1,
            keyboardType: keyboardType,
            onChanged: onChanged,
            decoration: InputDecoration(
              hintText: placeholder,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}

class _TagEditor extends StatefulWidget {
  const _TagEditor({
    required this.title,
    required this.tags,
    required this.keyPrefix,
    required this.onAdd,
    required this.onRemove,
    this.placeholder = '新增',
  });

  final String title;
  final List<String> tags;
  final String keyPrefix;
  final ValueChanged<String> onAdd;
  final ValueChanged<int> onRemove;
  final String placeholder;

  @override
  State<_TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<_TagEditor> {
  final TextEditingController _inputController = TextEditingController();

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  void _submit() {
    final String value = _inputController.text.trim();
    if (value.isEmpty) {
      return;
    }
    widget.onAdd(value);
    _inputController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(widget.title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (int i = 0; i < widget.tags.length; i++)
                InputChip(
                  key: Key('${widget.keyPrefix}-tag-$i'),
                  label: Text(widget.tags[i]),
                  onDeleted: () => widget.onRemove(i),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  key: Key('${widget.keyPrefix}-input'),
                  controller: _inputController,
                  decoration: InputDecoration(
                    hintText: widget.placeholder,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  onSubmitted: (String value) => _submit(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: Key('${widget.keyPrefix}-add'),
                onPressed: _submit,
                child: const Text('添加'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SelectChip extends StatelessWidget {
  const _SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      visualDensity: VisualDensity.compact,
      onSelected: (bool value) {
        if (value) {
          onTap();
        }
      },
    );
  }
}

class _KnowledgeDetailPage extends StatefulWidget {
  const _KnowledgeDetailPage({required this.bookUrl, required this.entryId});

  final String bookUrl;
  final String entryId;

  @override
  State<_KnowledgeDetailPage> createState() => _KnowledgeDetailPageState();
}

class _KnowledgeDetailPageState extends State<_KnowledgeDetailPage> {
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _scopeStartController = TextEditingController();
  final TextEditingController _scopeEndController = TextEditingController();
  final TextEditingController _priorityController = TextEditingController(text: '0');
  String _bookUrl = '';
  String _entryId = '';
  String _type = 'world_rule';
  List<String> _keywords = <String>[];
  int _priority = 0;
  _KnowledgeEntryRow? _existing;
  bool _loading = false;
  bool _saving = false;
  bool _deleting = false;
  BusException? _loadError;
  String _loadErrorText = '';
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    _bookUrl = widget.bookUrl;
    _entryId = widget.entryId;
    if (_entryId.isNotEmpty) {
      _loading = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _scopeStartController.dispose();
    _scopeEndController.dispose();
    _priorityController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _loadErrorText = '';
    });
    try {
      final List<Map<String, Object?>> rows = await _fetchAllRows(_bookUrl, 'knowledge');
      _KnowledgeEntryRow? found;
      for (final Map<String, Object?> row in rows) {
        final _KnowledgeEntryRow entry = _KnowledgeEntryRow.fromMap(row);
        if (entry.id == _entryId) {
          found = entry;
          break;
        }
      }
      if (!mounted) {
        return;
      }
      final _KnowledgeEntryRow? entry = found;
      setState(() {
        _loading = false;
        _existing = entry;
        if (entry != null) {
          _type = entry.type;
          _titleController.text = entry.title;
          _contentController.text = entry.content;
          _keywords = _toStringList(entry.keywordsJson);
          _scopeStartController.text = entry.scopeStartChapter == null ? '' : '${entry.scopeStartChapter}';
          _scopeEndController.text = entry.scopeEndChapter == null ? '' : '${entry.scopeEndChapter}';
          _priority = entry.priority;
          _priorityController.text = '${entry.priority}';
        }
      });
      if (entry == null) {
        _showMessage('知识条目不存在');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = error;
        _loadErrorText = '加载知识条目失败：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = null;
        _loadErrorText = '加载知识条目失败：$error';
      });
    }
  }

  Future<void> _save() async {
    final String title = _titleController.text.trim();
    if (title.isEmpty) {
      _showMessage('标题不能为空');
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final _KnowledgeEntryRow? existing = _existing;
      final String id = existing != null ? existing.id : (_entryId.isNotEmpty ? _entryId : _randomUuid());
      final Map<String, Object?> entry = <String, Object?>{
        'kind': 'knowledge',
        'id': id,
        'bookUrl': _bookUrl,
        'type': _type,
        'title': title,
        'keywordsJson': _fromStringList(_keywords),
        'content': _contentController.text.trim(),
        'scopeStartChapter': _toIntOrNull(_scopeStartController.text),
        'scopeEndChapter': _toIntOrNull(_scopeEndController.text),
        'priority': _priority,
        'source': existing != null ? existing.source : _kSourceUser,
        'confidence': existing != null ? existing.confidence : 1,
        'schemaVersion': existing != null ? existing.schemaVersion : 1,
        'createdAt': existing != null ? existing.createdAt : now,
        'updatedAt': now,
      };
      final Map<String, Object?> ack = await BusHub.instance.client.knowledgeSave(entry: entry);
      final bool saved = _asBool(ack['saved']);
      final List<Map<String, Object?>> rows = await _fetchAllRows(_bookUrl, 'knowledge');
      _KnowledgeEntryRow? reread;
      for (final Map<String, Object?> row in rows) {
        final _KnowledgeEntryRow item = _KnowledgeEntryRow.fromMap(row);
        if (item.id == id) {
          reread = item;
          break;
        }
      }
      if (!mounted) {
        return;
      }
      final bool found = reread != null;
      setState(() {
        _saving = false;
        _existing = reread;
        _entryId = id;
        _lastAction = 'save(id=$id) ok saved=$saved → 重读${found ? '命中' : '未命中'}';
      });
      if (!saved) {
        _showMessage('保存失败：saved=false');
      } else if (found) {
        _showMessage('已保存');
      } else {
        _showMessage('保存回包成功，但重读未找到该条目');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('保存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 $error';
      });
      _showMessage('保存失败：$error');
    }
  }

  Future<void> _confirmDelete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('删除知识条目？'),
          content: const Text('删除后无法恢复。'),
          actions: <Widget>[
            TextButton(
              key: const Key('bookKnowledgeDeleteCancel'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const Key('bookKnowledgeDeleteConfirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error,
              ),
              child: const Text('删除'),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await _delete();
    }
  }

  Future<void> _delete() async {
    if (_entryId.isEmpty) {
      return;
    }
    setState(() {
      _deleting = true;
    });
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.knowledgeDelete(
        kind: 'knowledge',
        id: _entryId,
      );
      final int removed = _asInt(ack['removed']);
      if (!mounted) {
        return;
      }
      _showMessage(removed > 0 ? '已删除' : '未找到知识条目（removed=0）');
      Navigator.of(context).pop();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'delete(id=$_entryId) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'delete(id=$_entryId) 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Widget body;
    if (_loading) {
      body = const LoadingView(label: '正在读取知识条目…');
    } else if (_loadError != null || _loadErrorText.isNotEmpty) {
      body = ErrorView(
        message: _loadErrorText.isEmpty ? '加载知识条目失败' : _loadErrorText,
        error: _loadError,
        onRetry: () => unawaited(_load()),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Text(
            'knowledge.save/delete · entryId=$_entryId · existing=${_existing != null} · type=$_type · $_lastAction',
            key: const Key('bookKnowledgeDetailReadout'),
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(
            '类型',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              for (final String type in _kKnowledgeTypes)
                _SelectChip(
                  key: Key('bookKnowledgeTypeChip-$type'),
                  label: _knowledgeTypeLabel(type),
                  selected: _type == type,
                  onTap: () {
                    setState(() {
                      _type = type;
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          _LabeledTextField(
            label: '标题',
            controller: _titleController,
            placeholder: '输入标题',
            fieldKey: const Key('bookKnowledgeTitleField'),
          ),
          _LabeledTextField(
            label: '内容',
            controller: _contentController,
            placeholder: '输入内容',
            multiline: true,
            fieldKey: const Key('bookKnowledgeContentField'),
          ),
          _TagEditor(
            title: '关键词',
            tags: _keywords,
            keyPrefix: 'bookKnowledgeKeywords',
            placeholder: '新增关键词',
            onAdd: (String tag) {
              if (!_keywords.contains(tag)) {
                setState(() {
                  _keywords = <String>[..._keywords, tag];
                });
              }
            },
            onRemove: (int index) {
              setState(() {
                final List<String> next = _keywords.toList();
                next.removeAt(index);
                _keywords = next;
              });
            },
          ),
          Row(
            children: <Widget>[
              Expanded(
                child: _LabeledTextField(
                  label: '起始章节',
                  controller: _scopeStartController,
                  placeholder: '空 = 不限',
                  fieldKey: const Key('bookKnowledgeScopeStartField'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _LabeledTextField(
                  label: '结束章节',
                  controller: _scopeEndController,
                  placeholder: '空 = 不限',
                  fieldKey: const Key('bookKnowledgeScopeEndField'),
                ),
              ),
            ],
          ),
          _LabeledTextField(
            label: '优先级（数字越大越靠前）',
            controller: _priorityController,
            placeholder: '0',
            keyboardType: TextInputType.number,
            fieldKey: const Key('bookKnowledgePriorityField'),
            onChanged: (String value) {
              _priority = _toIntOrNull(value) ?? 0;
            },
          ),
          if (_entryId.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: FilledButton.tonalIcon(
                key: const Key('bookKnowledgeDeleteButton'),
                onPressed: _saving || _deleting ? null : () => unawaited(_confirmDelete()),
                icon: const Icon(Icons.delete_outline),
                label: const Text('删除知识条目'),
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.errorContainer,
                  foregroundColor: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_entryId.isNotEmpty ? '知识详情' : '新增知识'),
        actions: <Widget>[
          TextButton(
            key: const Key('bookKnowledgeSave'),
            onPressed: _loading || _saving || _deleting ? null : () => unawaited(_save()),
            child: const Text('保存'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_saving || _deleting) const LinearProgressIndicator(),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _CharacterDetailPage extends StatefulWidget {
  const _CharacterDetailPage({required this.bookUrl, required this.characterId});

  final String bookUrl;
  final String characterId;

  @override
  State<_CharacterDetailPage> createState() => _CharacterDetailPageState();
}

class _CharacterDetailPageState extends State<_CharacterDetailPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _aliasesController = TextEditingController();
  final TextEditingController _avatarController = TextEditingController();
  final TextEditingController _personalityController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();
  String _bookUrl = '';
  String _characterId = '';
  String _role = '';
  String _voiceGender = 'unknown';
  String _voicePool = 'unknown';
  List<String> _tags = <String>[];
  List<_CharacterEvent> _events = <_CharacterEvent>[];
  _CharacterProfile? _existing;
  bool _loading = false;
  bool _saving = false;
  bool _deleting = false;
  bool _deleteRelations = false;
  bool _deleteEvents = false;
  BusException? _loadError;
  String _loadErrorText = '';
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    _bookUrl = widget.bookUrl;
    _characterId = widget.characterId;
    if (_characterId.isNotEmpty) {
      _loading = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _aliasesController.dispose();
    _avatarController.dispose();
    _personalityController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _loadErrorText = '';
    });
    try {
      final List<Map<String, Object?>> profileRows = await _fetchAllRows(_bookUrl, 'character');
      _CharacterProfile? found;
      for (final Map<String, Object?> row in profileRows) {
        final _CharacterProfile item = _CharacterProfile.fromMap(row);
        if (item.id == _characterId) {
          found = item;
          break;
        }
      }
      final _CharacterProfile? profile = found;
      final List<_CharacterEvent> events = <_CharacterEvent>[];
      if (profile != null) {
        final List<Map<String, Object?>> eventRows = await _fetchAllRows(_bookUrl, 'event');
        for (final Map<String, Object?> row in eventRows) {
          final _CharacterEvent event = _CharacterEvent.fromMap(row);
          if (event.characterId == profile.id) {
            events.add(event);
            if (events.length >= 30) {
              break;
            }
          }
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _existing = profile;
        _events = events;
        if (profile != null) {
          _characterId = profile.id;
          _nameController.text = profile.name;
          _aliasesController.text = _aliasesToText(profile.aliasesJson);
          _avatarController.text = profile.avatarUri;
          _tags = _toStringList(profile.tagsJson);
          _role = profile.role;
          _voiceGender = profile.voiceGender;
          _voicePool = profile.voiceAgeBand;
          _personalityController.text = profile.personality;
          _summaryController.text = profile.summary;
        }
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = error;
        _loadErrorText = '加载人物失败：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = null;
        _loadErrorText = '加载人物失败：$error';
      });
    }
  }

  Future<void> _save() async {
    final String name = _nameController.text.trim();
    if (name.isEmpty) {
      _showMessage('人物名称不能为空');
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final _CharacterProfile? existing = _existing;
      final String id = existing != null ? existing.id : (_characterId.isNotEmpty ? _characterId : _randomUuid());
      final String avatar = _avatarController.text.trim();
      final Map<String, Object?> entry = <String, Object?>{
        'kind': 'character',
        'id': id,
        'bookUrl': _bookUrl,
        'name': name,
        'aliasesJson': _aliasesFromText(_aliasesController.text),
        'avatarUri': avatar.isEmpty ? null : avatar,
        'tagsJson': _fromStringList(_tags),
        'role': _role,
        'voiceGender': _voiceGender,
        'voiceAgeBand': _voicePool,
        'personality': _personalityController.text.trim(),
        'summary': _summaryController.text.trim(),
        'status': existing != null ? existing.status : 1,
        'source': _kSourceUser,
        'confidence': existing != null ? existing.confidence : 1,
        'schemaVersion': existing != null ? existing.schemaVersion : 1,
        'createdAt': existing != null ? existing.createdAt : now,
        'updatedAt': now,
      };
      final Map<String, Object?> ack = await BusHub.instance.client.knowledgeSave(entry: entry);
      final bool saved = _asBool(ack['saved']);
      final List<Map<String, Object?>> rows = await _fetchAllRows(_bookUrl, 'character');
      _CharacterProfile? reread;
      for (final Map<String, Object?> row in rows) {
        final _CharacterProfile item = _CharacterProfile.fromMap(row);
        if (item.id == id) {
          reread = item;
          break;
        }
      }
      if (!mounted) {
        return;
      }
      final bool found = reread != null;
      setState(() {
        _saving = false;
        _existing = reread;
        _characterId = id;
        _lastAction = 'save(id=$id) ok saved=$saved → 重读${found ? '命中' : '未命中'}';
      });
      if (!saved) {
        _showMessage('保存失败：saved=false');
      } else if (found) {
        _showMessage('已保存人物档案');
      } else {
        _showMessage('保存回包成功，但重读未找到该人物');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('保存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 $error';
      });
      _showMessage('保存失败：$error');
    }
  }

  Future<void> _confirmDelete() async {
    bool deleteRelations = _deleteRelations;
    bool deleteEvents = _deleteEvents;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              title: const Text('删除此人物资料？'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text('除非在下方选择，否则会保留关联数据。'),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      const Expanded(child: Text('同时删除关联关系')),
                      Switch(
                        key: const Key('bookKnowledgeDeleteRelations'),
                        value: deleteRelations,
                        onChanged: (bool value) {
                          setDialogState(() {
                            deleteRelations = value;
                          });
                        },
                      ),
                    ],
                  ),
                  Row(
                    children: <Widget>[
                      const Expanded(child: Text('同时删除人物事件')),
                      Switch(
                        key: const Key('bookKnowledgeDeleteEvents'),
                        value: deleteEvents,
                        onChanged: (bool value) {
                          setDialogState(() {
                            deleteEvents = value;
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  key: const Key('bookKnowledgeCharacterDeleteCancel'),
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('取消'),
                ),
                TextButton(
                  key: const Key('bookKnowledgeCharacterDeleteConfirm'),
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(dialogContext).colorScheme.error,
                  ),
                  child: const Text('删除'),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirmed == true) {
      _deleteRelations = deleteRelations;
      _deleteEvents = deleteEvents;
      await _delete();
    }
  }

  Future<void> _delete() async {
    if (_characterId.isEmpty) {
      return;
    }
    setState(() {
      _deleting = true;
    });
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.knowledgeDelete(
        kind: 'character',
        id: _characterId,
        bookUrl: _bookUrl,
        deleteRelations: _deleteRelations,
        deleteEvents: _deleteEvents,
      );
      final int removed = _asInt(ack['removed']);
      if (!mounted) {
        return;
      }
      _showMessage(removed > 0 ? '已删除人物' : '未找到人物（removed=0）');
      Navigator.of(context).pop();
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'delete(id=$_characterId) 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('删除失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _lastAction = 'delete(id=$_characterId) 失败 $error';
      });
      _showMessage('删除失败：$error');
    }
  }

  Widget _sectionTitle(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 6),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
  }

  Widget _buildEventCard(ThemeData theme, _CharacterEvent event) {
    final List<String> parts = <String>[];
    if (event.chapterTitle.isNotEmpty) {
      parts.add(event.chapterTitle);
    }
    if (event.eventTimeText.isNotEmpty) {
      parts.add(event.eventTimeText);
    }
    final String title = parts.isNotEmpty ? parts.join(' · ') : '事记';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            title,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
          ),
          const SizedBox(height: 2),
          Text(
            event.content,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Widget body;
    if (_loading) {
      body = const LoadingView(label: '正在读取人物…');
    } else if (_loadError != null || _loadErrorText.isNotEmpty) {
      body = ErrorView(
        message: _loadErrorText.isEmpty ? '加载人物失败' : _loadErrorText,
        error: _loadError,
        onRetry: () => unawaited(_load()),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Text(
            'character.save/delete · characterId=$_characterId · existing=${_existing != null}'
                ' · role=$_role · voiceGender=$_voiceGender · voicePool=$_voicePool · $_lastAction',
            key: const Key('characterDetailReadout'),
            style: theme.textTheme.bodySmall,
          ),
          _LabeledTextField(
            label: '人物名称',
            controller: _nameController,
            placeholder: '必填',
            fieldKey: const Key('characterNameField'),
          ),
          _LabeledTextField(
            label: '别名（逗号 / 换行分隔）',
            controller: _aliasesController,
            placeholder: '例如：小凡, 鬼厉',
            fieldKey: const Key('characterAliasesField'),
          ),
          _sectionTitle(theme, '头像'),
          _LabeledTextField(
            label: '图片链接 / 本地路径',
            controller: _avatarController,
            placeholder: '可留空',
            fieldKey: const Key('characterAvatarField'),
          ),
          _TagEditor(
            title: '标签',
            tags: _tags,
            keyPrefix: 'characterTags',
            placeholder: '新增标签',
            onAdd: (String tag) {
              if (!_tags.contains(tag)) {
                setState(() {
                  _tags = <String>[..._tags, tag];
                });
              }
            },
            onRemove: (int index) {
              setState(() {
                final List<String> next = _tags.toList();
                next.removeAt(index);
                _tags = next;
              });
            },
          ),
          _sectionTitle(theme, '角色'),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              for (final String role in _kCharacterRoles)
                _SelectChip(
                  key: Key('characterRole-$role'),
                  label: _characterRoleLabel(role),
                  selected: _role == role,
                  onTap: () {
                    setState(() {
                      _role = role;
                    });
                  },
                ),
              _SelectChip(
                key: const Key('characterRole-unspecified'),
                label: '未分类',
                selected: _role == '',
                onTap: () {
                  setState(() {
                    _role = '';
                  });
                },
              ),
            ],
          ),
          _sectionTitle(theme, '声音性别'),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              for (final String value in _kVoiceGenders)
                _SelectChip(
                  key: Key('characterVoiceGender-$value'),
                  label: _voiceGenderLabel(value),
                  selected: _voiceGender == value,
                  onTap: () {
                    setState(() {
                      _voiceGender = value;
                    });
                  },
                ),
            ],
          ),
          _sectionTitle(theme, '声音池'),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              for (final String value in _kVoiceAgeBands)
                _SelectChip(
                  key: Key('characterVoicePool-$value'),
                  label: _voiceAgeBandLabel(value),
                  selected: _voicePool == value,
                  onTap: () {
                    setState(() {
                      _voicePool = value;
                    });
                  },
                ),
            ],
          ),
          _sectionTitle(theme, '性格'),
          _LabeledTextField(
            label: '性格',
            controller: _personalityController,
            placeholder: '可留空',
            multiline: true,
            fieldKey: const Key('characterPersonalityField'),
          ),
          _LabeledTextField(
            label: '简介',
            controller: _summaryController,
            placeholder: '可留空',
            multiline: true,
            fieldKey: const Key('characterSummaryField'),
          ),
          _sectionTitle(theme, '事记'),
          if (_events.isEmpty)
            Text(
              '还没有事记',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
            )
          else
            for (final _CharacterEvent event in _events) _buildEventCard(theme, event),
          _sectionTitle(theme, '人物关系'),
          Text(
            '契约未开放人物关系查询（knowledge.list 只开放 knowledge / character / event），'
            '人物关系列表与关系网未迁移；不显示伪造数据。',
            key: const Key('bookKnowledgeCharacterRelationsNotice'),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 24),
            child: FilledButton.tonalIcon(
              key: const Key('characterDeleteButton'),
              onPressed: _characterId.isEmpty || _saving || _deleting
                  ? null
                  : () => unawaited(_confirmDelete()),
              icon: const Icon(Icons.delete_outline),
              label: const Text('删除人物'),
              style: FilledButton.styleFrom(
                backgroundColor: theme.colorScheme.errorContainer,
                foregroundColor: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_characterId.isNotEmpty ? '人物详情' : '新增人物'),
        actions: <Widget>[
          TextButton(
            key: const Key('characterSave'),
            onPressed: _loading || _saving || _deleting ? null : () => unawaited(_save()),
            child: const Text('保存'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_saving || _deleting) const LinearProgressIndicator(),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _EventDetailPage extends StatefulWidget {
  const _EventDetailPage({required this.bookUrl, required this.eventId});

  final String bookUrl;
  final String eventId;

  @override
  State<_EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<_EventDetailPage> {
  final TextEditingController _characterController = TextEditingController();
  final TextEditingController _chapterController = TextEditingController();
  final TextEditingController _timeController = TextEditingController();
  final TextEditingController _contentController = TextEditingController();
  String _bookUrl = '';
  String _eventId = '';
  int _importance = 0;
  _CharacterEvent? _existing;
  bool _loading = false;
  bool _saving = false;
  BusException? _loadError;
  String _loadErrorText = '';
  String _lastAction = '尚未执行写操作';

  @override
  void initState() {
    super.initState();
    _bookUrl = widget.bookUrl;
    _eventId = widget.eventId;
    if (_eventId.isNotEmpty) {
      _loading = true;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _characterController.dispose();
    _chapterController.dispose();
    _timeController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _loadErrorText = '';
    });
    try {
      final List<Map<String, Object?>> rows = await _fetchAllRows(_bookUrl, 'event');
      _CharacterEvent? found;
      for (final Map<String, Object?> row in rows) {
        final _CharacterEvent item = _CharacterEvent.fromMap(row);
        if (item.id == _eventId) {
          found = item;
          break;
        }
      }
      final _CharacterEvent? event = found;
      String characterName = '';
      if (event != null && event.characterId.isNotEmpty) {
        final List<Map<String, Object?>> profileRows = await _fetchAllRows(_bookUrl, 'character');
        for (final Map<String, Object?> row in profileRows) {
          final _CharacterProfile profile = _CharacterProfile.fromMap(row);
          if (profile.id == event.characterId) {
            characterName = profile.name;
            break;
          }
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _existing = event;
        if (event != null) {
          _characterController.text = characterName;
          _chapterController.text = event.chapterTitle;
          _timeController.text = event.eventTimeText;
          _contentController.text = event.content;
          _importance = event.importance;
        }
      });
      if (event == null) {
        _showMessage('事件不存在');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = error;
        _loadErrorText = '加载事件失败：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = null;
        _loadErrorText = '加载事件失败：$error';
      });
    }
  }

  Future<void> _save() async {
    final String content = _contentController.text.trim();
    if (content.isEmpty) {
      _showMessage('事件内容不能为空');
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final int now = DateTime.now().millisecondsSinceEpoch;
      final String characterName = _characterController.text.trim();
      String characterId = '';
      bool characterCreated = false;
      bool profileSaved = true;
      if (characterName.isNotEmpty) {
        final List<Map<String, Object?>> profileRows = await _fetchAllRows(_bookUrl, 'character');
        String? matchedId;
        for (final Map<String, Object?> row in profileRows) {
          final _CharacterProfile profile = _CharacterProfile.fromMap(row);
          if (profile.id == characterName || profile.name == characterName) {
            matchedId = profile.id;
            break;
          }
        }
        if (matchedId != null) {
          characterId = matchedId;
        } else {
          final String newId = _randomUuid();
          final Map<String, Object?> profileAck = await BusHub.instance.client.knowledgeSave(
            entry: <String, Object?>{
              'kind': 'character',
              'id': newId,
              'bookUrl': _bookUrl,
              'name': characterName,
              'source': _kSourceUser,
              'createdAt': now,
              'updatedAt': now,
            },
          );
          profileSaved = _asBool(profileAck['saved']);
          characterId = newId;
          characterCreated = true;
        }
      }
      final _CharacterEvent? existing = _existing;
      final String id = existing != null ? existing.id : (_eventId.isNotEmpty ? _eventId : _randomUuid());
      final Map<String, Object?> entry = <String, Object?>{
        'kind': 'event',
        'id': id,
        'bookUrl': _bookUrl,
        'characterId': characterId,
        'chapterTitle': _chapterController.text.trim(),
        'eventTimeText': _timeController.text.trim(),
        'content': content,
        'importance': _importance,
        'source': existing != null ? existing.source : _kSourceUser,
        'confidence': existing != null ? existing.confidence : 1,
        'schemaVersion': existing != null ? existing.schemaVersion : 1,
        'createdAt': existing != null ? existing.createdAt : now,
        'updatedAt': now,
      };
      final Map<String, Object?> ack = await BusHub.instance.client.knowledgeSave(entry: entry);
      final bool saved = _asBool(ack['saved']);
      final List<Map<String, Object?>> rows = await _fetchAllRows(_bookUrl, 'event');
      _CharacterEvent? reread;
      for (final Map<String, Object?> row in rows) {
        final _CharacterEvent item = _CharacterEvent.fromMap(row);
        if (item.id == id) {
          reread = item;
          break;
        }
      }
      bool characterConfirmed = characterId.isEmpty;
      if (characterId.isNotEmpty) {
        final List<Map<String, Object?>> profileRows2 = await _fetchAllRows(_bookUrl, 'character');
        for (final Map<String, Object?> row in profileRows2) {
          final _CharacterProfile profile = _CharacterProfile.fromMap(row);
          if (profile.id == characterId) {
            characterConfirmed = true;
            break;
          }
        }
      }
      if (!mounted) {
        return;
      }
      final bool found = reread != null;
      setState(() {
        _saving = false;
        _existing = reread;
        _eventId = id;
        _lastAction = 'save(id=$id) ok saved=$saved · 人物${characterCreated ? '新建' : '复用'} profileSaved=$profileSaved'
            ' characterConfirmed=$characterConfirmed → 重读${found ? '命中' : '未命中'}';
      });
      if (!saved || !profileSaved) {
        _showMessage('保存失败：saved=$saved profileSaved=$profileSaved');
      } else if (found && characterConfirmed) {
        _showMessage('已保存');
      } else {
        _showMessage('保存回包成功，但重读未确认（event=${found ? '命中' : '未命中'} character=${characterConfirmed ? '命中' : '未命中'}）');
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('保存失败：${error.message}（${error.arktsCode}）');
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _lastAction = 'save 失败 $error';
      });
      _showMessage('保存失败：$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Widget body;
    if (_loading) {
      body = const LoadingView(label: '正在读取事件…');
    } else if (_loadError != null || _loadErrorText.isNotEmpty) {
      body = ErrorView(
        message: _loadErrorText.isEmpty ? '加载事件失败' : _loadErrorText,
        error: _loadError,
        onRetry: () => unawaited(_load()),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: <Widget>[
          Text(
            'event.save · eventId=$_eventId · existing=${_existing != null} · importance=$_importance · $_lastAction',
            key: const Key('eventDetailReadout'),
            style: theme.textTheme.bodySmall,
          ),
          _LabeledTextField(
            label: '角色名（保存时按名字绑定，找不到会新建人物档案）',
            controller: _characterController,
            placeholder: '可留空',
            fieldKey: const Key('eventCharacterField'),
          ),
          _LabeledTextField(
            label: '章节标题',
            controller: _chapterController,
            placeholder: '可留空',
            fieldKey: const Key('eventChapterField'),
          ),
          _LabeledTextField(
            label: '事件时间',
            controller: _timeController,
            placeholder: '例如：第三章前夕',
            fieldKey: const Key('eventTimeField'),
          ),
          _LabeledTextField(
            label: '事件内容',
            controller: _contentController,
            placeholder: '必填',
            multiline: true,
            fieldKey: const Key('eventContentField'),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '重要度',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              for (int value = 0; value <= 5; value++)
                _SelectChip(
                  key: Key('bookKnowledgeEventImportance-$value'),
                  label: '$value',
                  selected: _importance == value,
                  onTap: () {
                    setState(() {
                      _importance = value;
                    });
                  },
                ),
            ],
          ),
        ],
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(_eventId.isNotEmpty ? '事件详情' : '新增事件'),
        actions: <Widget>[
          TextButton(
            key: const Key('eventSave'),
            onPressed: _loading || _saving ? null : () => unawaited(_save()),
            child: const Text('保存'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          if (_saving) const LinearProgressIndicator(),
          Expanded(child: body),
        ],
      ),
    );
  }
}


