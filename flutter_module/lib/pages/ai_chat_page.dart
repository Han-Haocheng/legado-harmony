// ai_chat_page.dart —— AI 助手屏（#527 迁移批；消费 ai.chat.send + ai.stream（批 4d，registry 139，
// BUS_TOPICS 20）以及既有 ai.conversation.* / ai.message.* / ai.branch.* / ai.profile.* /
// ai.model.default / ai.reasoning.set）。
//
// 真源（只读）：
//   entry/src/main/ets/ui/ai/AiChatRouteScreen.ets（170 行，宿主/状态快照/未就绪占位）
//   entry/src/main/ets/ui/ai/chat/AiChatContract.ets（379 行，状态/意图/effects/思考强度 7 档）
//   entry/src/main/ets/ui/ai/chat/AiChatModel.ets（393 行，会话/消息/发送/分支/思考强度状态机）
//   entry/src/main/ets/ui/ai/chat/AiChatScreen.ets（412 行，顶栏/消息列表/输入栏/会话面板）
//   entry/src/main/ets/ui/ai/chat/AiChatMessageParts.ets（99 行，分组：reasoning+tool→思考块）
//   entry/src/main/ets/ui/ai/chat/AiGeneratedMessageContent.ets（122 行，文本/书卡/工具/思考卡）
//   entry/src/main/ets/ui/ai/chat/AiThinkingCard.ets / AiReasoningCard.ets / AiThinkingStepsCard.ets
//   entry/src/main/ets/ui/ai/AiReasoningModeButton.ets（33 行，7 档循环）
//   entry/src/main/ets/ui/ai/AiTaskResultSheet.ets（74 行，通用弹层；AI 对话屏未调用）
//   entry/src/main/ets/domain/model/AiMessageParts.ets（partsJson 编解码形状）
//   entry/src/main/ets/ui/main/MainNavKey.ets:129 ROUTE_AI_CHAT='ai/chat'；
//     MainNavGraph.ets:560-567 AiChatRouteScreen({generation, onBack})（不传阅读上下文/自定义 onOpenBook）；
//     MainShell.ets:632-634 MyScreen.onNavigateToChat → ROUTE_AI_CHAT。
// 契约（Dart typed client 见 bus/bus_typed.g.dart，生成物只读；注册表真源 bridge/methods/AiMethods.ets）：
//   ai.conversation.list(limit?, cursor?) → {items,total,nextCursor}（updatedAt DESC；limit 默认 50/上限 200）
//   ai.conversation.get(id) → AiChatConversation|null
//   ai.conversation.create(title) → AiChatConversation
//   ai.conversation.rename(id, title) → AiChatConversation|null（回读会话）
//   ai.conversation.delete(id) → {removed}（先删消息再删会话；removed 为删除前是否存在）
//   ai.message.list(conversationId, limit?, cursor?) → {items,total,nextCursor}（createdAt ASC；含未选中分支）
//   ai.message.save(conversationId, role, partsJson, parentMessageId?, thinkingDuration?) → AiChatMessage
//     （parentMessageId 空/缺省=saveMessage branchIndex 0；非空=saveRegeneratedMessage 同 parent 反选兄弟）
//   ai.branch.count(parentMessageId) → {count}；ai.branch.select(messageId) → {selected:true}（缺失消息 no-op）
//   ai.reasoning.set(conversationId, level) → AiChatConversation|null（level 落库原样，传存储值小写）
//   ai.profile.providers(limit?, cursor?) → {items:AiProviderProfile[],total,nextCursor}
//   ai.profile.models(providerId, limit?, cursor?) → {items:AiModelProfile[],total,nextCursor}
//   ai.model.default() → AiModelSelection|null（{provider,model,label}；未配置 null）
//   ai.chat.send(conversationId, content, reasoningLevel?, bookName?, chapterTitle?) → RPC 快返 {runId}；
//     增量/终帧走事件 ai.stream（frame.done=false：payload{runId,conversationId,delta}，
//     delta.kind='text'|'reasoning'（带 text）/ 'toolCall'（带 toolCallId/toolName/argumentsDelta）；
//     frame.done=true：payload{runId,conversationId,partsJson,error}，成功 partsJson 非空/error=null，
//     失败 partsJson=null/error 可读串且 frame.error 同一串）；桥不落库（assistant 由本页 ai.message.save 落库）。
//     参数非法/同会话活动 run 冲突 → RPC err 信封（带活动 runId）；无 ai.chat.stop（批 4a 裁定）。
// 路由：'/'+ai/chat = /ai/chat（无路由参数；arguments 忽略；同 MainShell 传 new Object()）。
//
// 功能点映射（ArkTS 真源 → Flutter）：
//   1. 启动/未就绪：boot 门沿用 ensureConnected→ensureSubscribed→hub.events.listen（ai.stream 已在
//      kBusTopics 20 类中）；会话列表/默认模型失败走 ErrorView（BusException.arktsCode 透传 + retry），
//      AI 数据层未就绪（'AI 数据层未就绪：…'）同 ErrorView 展示，不白屏（同 ArkTS notReady 占位语义）。
//   2. 会话列表/新建/切换/重命名/删除：顶栏「记录」打开端侧 Drawer（对应 ArkTS 覆盖面板）：
//      ai.conversation.list 按 nextCursor 逐页拉全（limit=200；同 ArkTS 整表语义）；
//      新建 ai.conversation.create('新的对话')（同 ArkTS createConversation）；
//      切换 ai.conversation.get + ai.message.list；重命名 ai.conversation.rename（ArkTS 仅 Model 有
//      RenameConversationIntent、屏上无入口，本页补会话行入口）；删除 ai.conversation.delete
//      （无确认，同 ArkTS 删除动作），删当前会话后自动选列表第一条；selected 高亮按 currentConversationId。
//   3. 消息历史：ai.message.list 分页拉全（limit=200，cursor 原样回传），只渲染 isSelected=1 的消息
//      （同 AiChatModel.loadMessages）；未选中分支保留在本地 _allMessages 供分支切换定位；
//      ai.branch.count(parentMessageId) 按 parent 去重拉分支总数（失败回落本地同 parent 计数并留 _lastError）。
//   4. 发送（先落 user 再 send；同会话并发 send 桥拒绝时本页 busy 前置拦截 + err 透传）：
//      a) 无当前会话时 ai.conversation.create(shortTitle(content))（同 ArkTS shortTitle：trim 后 20 字截断）；
//      b) ai.message.save(role='user', partsJson=[{type:'text',text:content}] 形状, parentMessageId=null,
//         thinkingDuration=0) → 回包行入列表，记 userMessageId；
//      c) ai.chat.send(conversationId, content, reasoningLevel=<枚举名>, bookName=null, chapterTitle=null)
//         → {runId}；订阅期先于 RPC 返回到达的 ai.stream 帧暂存 _pendingStreamEvents，拿到 runId 后按
//         runId 过滤回放（防 RPC/事件乱序）；
//      d) 增量：按 runId 匹配、conversationId 定位当前会话；delta.kind=text 追加正文、reasoning 追加
//         思考、toolCall 记录工具名+参数片段（只展示不执行）；流式气泡渲染（思考卡自动展开 + 正文）；
//      e) 终帧：成功取 partsJson，按本轮计时 floor((now-start)/1000) 作 thinkingDuration，
//         ai.message.save(role='assistant', partsJson, parentMessageId=userMessageId, thinkingDuration)
//         → 重拉 ai.message.list + 分支计数 + 会话列表（updatedAt 排序）；失败置 _lastError +
//         SnackBar 并重拉消息（user 消息保留，桥不落 assistant）；
//      f) 终帧后重新进页：历史从 ai.conversation.list→ai.message.list 恢复（无本地缓存）。
//   5. 思考强度：输入栏下方按钮按 AiReasoningLevel 顺序循环 OFF→AUTO→LOW→MEDIUM→HIGH→XHIGH→MAX；
//      展示名同真源（关闭思考/自动/低/中/高/很高/最高）；切换调 ai.reasoning.set(level=存储值小写)，
//      回读 conversation.reasoningLevel 对账；ai.chat.send 传枚举名（桥两者都收，非法值 fail-closed）。
//   6. 消息渲染（parts 渲染同真源能力）：
//      - 解析 partsJson：text / reasoning / tool（含旧 tool_call/tool_result 迁移）/ book_result；
//        未知 type 忽略、坏 JSON 回退空数组（同 AiMessagePartJson.decode）；
//      - 分组同 groupMessageParts：连续 reasoning/tool → 思考块（折叠卡：「思考了 N 秒」/「思考过程」，
//        streaming 自动展开），其它分片按序成内容块；text 分片 SelectableText 保留换行；
//        book_result 书卡（点按 → /book 书籍详情页，bookUrl 非空时）；
//      - 流式气泡只有 reasoning/tool 时同思考卡；正文为空显示「正在生成…」；
//      - 无新依赖：不做 Markdown 解析（ArkTS AiGeneratedMessageContent 同样纯 Text 渲染）。
//   7. 分支展示与切换：totalBranches>1 时显示「分支 <branchIndex+1> / <totalBranches>」+ 上一分支/下一分支
//      按钮（消费 ai.branch.select；ArkTS 屏仅展示角标、未挂切换入口，本页把 ai.branch.select 接上）；
//      切换后重拉 ai.message.list + 分支计数；读数行与 _lastAction 保留 branchIndex 原值（0-based）。
//   8. 模型/供应商只读展示：顶栏副标题「默认模型：<label 或 未配置>」（ai.model.default）；
//      顶栏「模型」按钮打开底表：默认模型 + ai.model.default 当前项 + ai.profile.providers 逐页拉全，
//      点供应商展开 ai.profile.models（逐页拉全）显示 displayName/modelId/contextWindow/maxOutputTokens/
//      capabilities/enabled；凭据字段（apiKey/secretRef/headersJson/customHeadersJson）不显示、不进读数行。
//   9. 停止生成：契约无 ai.chat.stop（批 4a 裁定）→ 不造停止按钮；发送中按钮禁用显示进度，
//      页内显示「正在生成…（当前契约无 ai.chat.stop，生成中无法中止）」。
//  10. 空/加载/错误：P6 LoadingView（boot gate / 会话列表 / 消息 / 模型面板）/ EmptyState（无消息 +
//      无模型提示；抽屉空列表）/ ErrorView（boot 失败 / 会话列表失败 / 消息失败 / 模型面板失败），
//      BusException 的 arktsCode 原样透传；操作失败进 SnackBar + 读数行 + 页内错误条。
//  11. 未迁/不可用（如实登记，对应 ArkTS 真源也无实现或契约未覆盖）：
//      - 无 ai.chat.stop：停止生成不可用；生成中离开本页（dispose 取消事件订阅）时终帧无人接收 →
//        本次 assistant 回复不落库；重进页只能从 ai.message.list 恢复已落库历史；
//      - 工具调用：ai.stream toolCall 分片与落库 tool 分片只在思考块展示，不执行、无工具确认弹层
//        （同 ArkTS 无工具运行时，pendingToolConfirmation 恒空）；
//      - 阅读上下文条（bookName/chapterTitle）：MainNavGraph 未向 AI 屏传阅读上下文、无路由参数 →
//        ai.chat.send 不传 bookName/chapterTitle，不显示上下文条（同 ArkTS 路由实参）；
//      - 附件/图片、语音输入、TTS 朗读、消息编辑、长按菜单、自动生成会话标题、重新生成（ArkTS
//        regenerateMessage 也只是占位提示）不迁；
//      - AiTaskResultSheet 通用任务结果弹层：AI 对话屏与 MainNavGraph 无调用点，不迁；
//      - system/tool 角色消息：无桥内写入路径，按 assistant 样式渲染兜底。
//  12. 实现取舍：ai.message.save 的 role 用桥字面量 'user'/'assistant'（同 AiMessageRole 常量值）；
//      branchIndex 0-based 展示为 1-based；同会话发送被桥拒绝时保留已落库的 user 消息（无删消息契约），
//      仅置 _sending=false 并透传 err 信封；生成中只禁用发送，不锁会话切换（流式气泡按
//      _activeConversationId 隔离，仅所属会话显示）。
//
// 设备点检句柄：aiChatReadout / aiChatBack / aiChatTitle / aiChatModelLabel / aiChatNewConversation /
//   aiChatModelButton / aiChatHistoryButton / aiChatConversationDrawer / aiChatDrawerNew /
//   aiChatDrawerClose / aiChatConversationList / aiChatConversationRow-<id> /
//   aiChatConversationTitle-<id> / aiChatConversationRename-<id> / aiChatConversationDelete-<id> /
//   aiChatMessageList / aiChatMessage-<id> / aiChatMessageText-<id> / aiChatMessageText-<id>-<i> /
//   aiChatThinking-<id>-<i> / aiChatThinkingToggle-<id>-<i> / aiChatBookCard-<id>-<i> /
//   aiChatBranch-<id> / aiChatBranchPrev-<id> / aiChatBranchNext-<id> / aiChatStreaming /
//   aiChatStreamingText / aiChatStreamingPending / aiChatInput / aiChatSend / aiChatReasoningButton /
//   aiChatReasoningLabel / aiChatNoStopHint / aiChatLastError / aiChatRenameDialog / aiChatRenameField /
//   aiChatRenameCancel / aiChatRenameConfirm / aiChatModelSheet / aiChatModelSheetClose /
//   aiChatModelSheetDefault / aiChatModelSheetReadout / aiChatProviderRow-<id> /
//   aiChatModelRow-<id>；空/加载/失败复用 P6 自带句柄（keyEmptyState / keyLoadingView / keyErrorView*）。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../bus/bus_client.dart';
import '../bus/bus_exception.dart';
import '../bus/bus_hub.dart';
import '../bus/bus_typed.g.dart';
import '../widgets/empty_state.dart';
import '../widgets/error_view.dart';
import '../widgets/loading_view.dart';

/// 分页契约的默认/上限（BusPage.ets：DEFAULT_LIMIT=50、MAX_LIMIT=200；本页整表读取用上限）。
const int _kAiPageLimit = 200;

const String _kDefaultConversationTitle = '新的对话';
const String _kRoleUser = 'user';
const String _kRoleAssistant = 'assistant';

/// 思考强度 7 档（同 AiReasoningLevel.ORDER 声明顺序；按钮按此循环）。
const List<String> _kReasoningOrder = <String>[
  'OFF',
  'AUTO',
  'LOW',
  'MEDIUM',
  'HIGH',
  'XHIGH',
  'MAX',
];

String _asString(Object? value) {
  if (value is String) {
    return value;
  }
  return value == null ? '' : '$value';
}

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

bool _asBool(Object? value, {bool fallback = false}) {
  if (value is bool) {
    return value;
  }
  if (value is num) {
    return value != 0;
  }
  if (value is String) {
    final String lower = value.toLowerCase();
    if (lower == 'true' || lower == '1') {
      return true;
    }
    if (lower == 'false' || lower == '0') {
      return false;
    }
  }
  return fallback;
}

String? _asCursor(Object? value) {
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

Map<String, Object?> _asMap(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.from(value);
  }
  return <String, Object?>{};
}

/// 存储值（小写枚举名）→ 枚举名；认不出回落 fallback（同 AiReasoningLevel.fromStorage）。
String _reasoningFromStorage(String storage, String fallback) {
  for (final String level in _kReasoningOrder) {
    if (level.toLowerCase() == storage) {
      return level;
    }
  }
  return fallback;
}

String _reasoningStorageValue(String level) {
  return level.toLowerCase();
}

String _reasoningNext(String level) {
  final int index = _kReasoningOrder.indexOf(level);
  if (index < 0) {
    return 'AUTO';
  }
  return _kReasoningOrder[(index + 1) % _kReasoningOrder.length];
}

String _reasoningDisplayName(String level) {
  if (level == 'OFF') {
    return '关闭思考';
  }
  if (level == 'AUTO') {
    return '自动';
  }
  if (level == 'LOW') {
    return '低';
  }
  if (level == 'MEDIUM') {
    return '中';
  }
  if (level == 'HIGH') {
    return '高';
  }
  if (level == 'XHIGH') {
    return '很高';
  }
  return '最高';
}

String _formatTimestamp(int timestamp) {
  if (timestamp <= 0) {
    return '';
  }
  final DateTime date = DateTime.fromMillisecondsSinceEpoch(timestamp);
  final String hour = date.hour.toString().padLeft(2, '0');
  final String minute = date.minute.toString().padLeft(2, '0');
  return '${date.month}-${date.day} $hour:$minute';
}

/// 同 ArkTS AiChatModel.shortTitle：trim 后 20 字截断，空串回落「新的对话」。
String _shortTitle(String content) {
  final String trimmed = content.trim();
  if (trimmed.isEmpty) {
    return _kDefaultConversationTitle;
  }
  return trimmed.length > 20 ? trimmed.substring(0, 20) : trimmed;
}

/// 同 ArkTS AiChatModel.textParts：'[{"type":"text","text":...}]'（紧凑 JSON）。
String _textPartsJson(String content) {
  return '[{"type":"text","text":${jsonEncode(content)}}]';
}

class _AiConversation {
  const _AiConversation({
    required this.id,
    required this.title,
    required this.reasoningLevel,
    required this.updatedAt,
  });

  factory _AiConversation.fromMap(Map<String, Object?> map) {
    return _AiConversation(
      id: _asString(map['id']),
      title: _asString(map['title']),
      reasoningLevel: _asString(map['reasoningLevel']),
      updatedAt: _asInt(map['updatedAt']),
    );
  }

  final String id;
  final String title;
  final String reasoningLevel;
  final int updatedAt;
}

class _AiPart {
  const _AiPart({
    required this.kind,
    this.text = '',
    this.toolCallId = '',
    this.toolName = '',
    this.input = '',
    this.output = '',
    this.bookUrl = '',
    this.name = '',
    this.author = '',
    this.latestChapterTitle = '',
  });

  final String kind;
  final String text;
  final String toolCallId;
  final String toolName;
  final String input;
  final String output;
  final String bookUrl;
  final String name;
  final String author;
  final String latestChapterTitle;
}

class _PartBlock {
  const _PartBlock({
    required this.thinking,
    this.steps = const <_AiPart>[],
    this.part,
  });

  final bool thinking;
  final List<_AiPart> steps;
  final _AiPart? part;
}

/// partsJson 解码（同 AiMessagePart.archive decode：未知 type 忽略、坏 JSON 回退空数组、
/// 旧 tool_call/tool_result 迁移成 tool）。
List<_AiPart> _decodeParts(String partsJson) {
  if (partsJson.trim().isEmpty) {
    return const <_AiPart>[];
  }
  Object? raw;
  try {
    raw = jsonDecode(partsJson);
  } catch (_) {
    return const <_AiPart>[];
  }
  if (raw is! List) {
    return const <_AiPart>[];
  }
  final List<_AiPart> parts = <_AiPart>[];
  for (final Object? item in raw) {
    if (item is! Map) {
      continue;
    }
    final Map<String, Object?> record = _asMap(item);
    final String type = _asString(record['type']);
    if (type == 'text') {
      parts.add(_AiPart(kind: 'text', text: _asString(record['text'])));
    } else if (type == 'reasoning') {
      parts.add(_AiPart(kind: 'reasoning', text: _asString(record['text'])));
    } else if (type == 'tool') {
      parts.add(_AiPart(
        kind: 'tool',
        toolCallId: _asString(record['toolCallId']),
        toolName: _asString(record['toolName']),
        input: _asString(record['input']),
        output: _asString(record['output']),
      ));
    } else if (type == 'tool_call') {
      parts.add(_AiPart(
        kind: 'tool',
        toolCallId: _asString(record['id']),
        toolName: _asString(record['name']),
        input: _asString(record['arguments']),
      ));
    } else if (type == 'tool_result') {
      parts.add(_AiPart(
        kind: 'tool',
        toolCallId: _asString(record['callId']),
        toolName: _asString(record['name']),
        output: _asString(record['content']),
      ));
    } else if (type == 'book_result') {
      parts.add(_AiPart(
        kind: 'book',
        bookUrl: _asString(record['bookUrl']),
        name: _asString(record['name']),
        author: _asString(record['author']),
        latestChapterTitle: _asString(record['latestChapterTitle']),
      ));
    }
  }
  return parts;
}

/// 同 ArkTS groupMessageParts：连续 reasoning/tool 合成思考块，其余内容块按序保留。
List<_PartBlock> _groupParts(List<_AiPart> parts) {
  final List<_PartBlock> blocks = <_PartBlock>[];
  List<_AiPart> steps = <_AiPart>[];
  for (final _AiPart part in parts) {
    if (part.kind == 'reasoning' || part.kind == 'tool') {
      steps.add(part);
      continue;
    }
    if (steps.isNotEmpty) {
      blocks.add(_PartBlock(thinking: true, steps: List<_AiPart>.from(steps)));
      steps = <_AiPart>[];
    }
    blocks.add(_PartBlock(thinking: false, part: part));
  }
  if (steps.isNotEmpty) {
    blocks.add(_PartBlock(thinking: true, steps: List<_AiPart>.from(steps)));
  }
  return blocks;
}

class _AiMessage {
  const _AiMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.partsJson,
    required this.createdAt,
    required this.branchIndex,
    required this.isSelected,
    required this.parentMessageId,
    required this.thinkingDuration,
  });

  factory _AiMessage.fromMap(Map<String, Object?> map) {
    String? parentId;
    final Object? rawParent = map['parentMessageId'];
    if (rawParent is String && rawParent.isNotEmpty) {
      parentId = rawParent;
    }
    return _AiMessage(
      id: _asString(map['id']),
      conversationId: _asString(map['conversationId']),
      role: _asString(map['role']),
      partsJson: _asString(map['partsJson']),
      createdAt: _asInt(map['createdAt']),
      branchIndex: _asInt(map['branchIndex']),
      isSelected: _asBool(map['isSelected'], fallback: true),
      parentMessageId: parentId,
      thinkingDuration: _asInt(map['thinkingDuration']),
    );
  }

  final String id;
  final String conversationId;
  final String role;
  final String partsJson;
  final int createdAt;
  final int branchIndex;
  final bool isSelected;
  final String? parentMessageId;
  final int thinkingDuration;

  bool get isUser => role == _kRoleUser;

  List<_AiPart> parts() => _decodeParts(partsJson);

  String textContent() {
    final StringBuffer buffer = StringBuffer();
    for (final _AiPart part in parts()) {
      if (part.kind == 'text') {
        buffer.write(part.text);
      }
    }
    return buffer.toString();
  }
}

class _ConversationPage {
  const _ConversationPage({
    required this.list,
    required this.total,
    required this.pages,
  });

  final List<_AiConversation> list;
  final int total;
  final int pages;
}

class _MessagePage {
  const _MessagePage({
    required this.all,
    required this.selected,
    required this.total,
    required this.pages,
  });

  final List<_AiMessage> all;
  final List<_AiMessage> selected;
  final int total;
  final int pages;
}

class _StreamingTool {
  _StreamingTool({
    required this.callId,
    required this.toolName,
    required this.arguments,
  });

  final String callId;
  String toolName;
  String arguments;
}

class _ProviderItem {
  const _ProviderItem({
    required this.id,
    required this.name,
    required this.protocol,
    required this.enabled,
  });

  factory _ProviderItem.fromMap(Map<String, Object?> map) {
    return _ProviderItem(
      id: _asString(map['id']),
      name: _asString(map['name']),
      protocol: _asString(map['protocol']),
      enabled: _asBool(map['enabled'], fallback: true),
    );
  }

  final String id;
  final String name;
  final String protocol;
  final bool enabled;
}

class _ModelItem {
  const _ModelItem({
    required this.id,
    required this.providerId,
    required this.displayName,
    required this.modelId,
    required this.contextWindow,
    required this.maxOutputTokens,
    required this.capabilities,
    required this.enabled,
  });

  factory _ModelItem.fromMap(Map<String, Object?> map) {
    return _ModelItem(
      id: _asString(map['id']),
      providerId: _asString(map['providerId']),
      displayName: _asString(map['displayName']),
      modelId: _asString(map['modelId']),
      contextWindow: _asInt(map['contextWindow']),
      maxOutputTokens: _asInt(map['maxOutputTokens']),
      capabilities: _asString(map['capabilities']),
      enabled: _asBool(map['enabled'], fallback: true),
    );
  }

  final String id;
  final String providerId;
  final String displayName;
  final String modelId;
  final int contextWindow;
  final int maxOutputTokens;
  final String capabilities;
  final bool enabled;
}

class _ProviderModelsState {
  _ProviderModelsState({
    this.loading = false,
    this.loaded = false,
    this.error,
    this.errorText = '',
    this.models = const <_ModelItem>[],
    this.total = 0,
  });

  bool loading;
  bool loaded;
  BusException? error;
  String errorText;
  List<_ModelItem> models;
  int total;
}

class AiChatPage extends StatefulWidget {
  const AiChatPage({super.key});

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

class _AiChatPageState extends State<AiChatPage> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _draftController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<BusEvent> _pendingStreamEvents = <BusEvent>[];

  String _phase = 'booting';
  String _detail = '';
  BusException? _bootError;
  StreamSubscription<BusEvent>? _sub;

  bool _initialized = false;
  bool _listLoading = false;
  BusException? _listError;
  String _listErrorText = '';

  List<_AiConversation> _conversations = <_AiConversation>[];
  int _conversationTotal = 0;
  int _conversationPages = 0;
  String? _currentConversationId;

  List<_AiMessage> _allMessages = <_AiMessage>[];
  List<_AiMessage> _selectedMessages = <_AiMessage>[];
  Map<String, int> _branchCounts = <String, int>{};
  bool _messagesLoading = false;
  BusException? _messagesError;
  String _messagesErrorText = '';

  String _reasoningLevel = 'AUTO';
  String _draftText = '';
  String _modelLabel = '';
  String _modelWarning = '';

  bool _sending = false;
  String? _activeRunId;
  String? _activeConversationId;
  String _streamingText = '';
  String _streamingReasoning = '';
  List<_StreamingTool> _streamingTools = <_StreamingTool>[];
  int _streamStartedAtMs = 0;
  String _lastUserMessageId = '';

  String _lastAction = '尚未操作';
  String _lastError = '';

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _draftController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final BusHub hub = BusHub.instance;
    try {
      await hub.ensureConnected(onPhase: (String phase, String detail) {
        if (!mounted) {
          return;
        }
        setState(() {
          if (_phase != 'ready') {
            _phase = phase;
            _detail = detail;
          }
        });
      });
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
      if (mounted) {
        setState(() {
          _detail = 'subscribe failed: ${error.message}（${error.arktsCode}）';
          _lastError = '事件订阅失败（${error.arktsCode}）：${error.message}';
        });
      }
    }
    if (!mounted) {
      return;
    }
    await _sub?.cancel();
    _sub = hub.events.listen(_onEvent);
    await _loadInitial();
  }

  Future<void> _retryBoot() async {
    setState(() {
      _phase = 'booting';
      _detail = '';
      _bootError = null;
      _listError = null;
      _listErrorText = '';
      _listLoading = false;
      _messagesLoading = false;
      _messagesError = null;
      _messagesErrorText = '';
    });
    await _boot();
  }

  Future<void> _loadInitial() async {
    setState(() {
      _listLoading = true;
      _listError = null;
      _listErrorText = '';
      _messagesLoading = false;
      _messagesError = null;
      _messagesErrorText = '';
    });
    try {
      await _refreshDefaultModel();
      final _ConversationPage page = await _listAllConversations();
      if (!mounted) {
        return;
      }
      if (page.list.isEmpty) {
        setState(() {
          _conversations = page.list;
          _conversationTotal = page.total;
          _conversationPages = page.pages;
          _currentConversationId = null;
          _messagesLoading = false;
          _messagesError = null;
          _messagesErrorText = '';
          _allMessages = const <_AiMessage>[];
          _selectedMessages = const <_AiMessage>[];
          _branchCounts = <String, int>{};
          _reasoningLevel = 'AUTO';
          _listLoading = false;
          _initialized = true;
          _lastAction = 'initialize ok：无会话 · 默认模型=${_modelLabel.isEmpty ? '未配置' : _modelLabel}';
        });
        return;
      }
      final String firstId = page.list.first.id;
      setState(() {
        _conversations = page.list;
        _conversationTotal = page.total;
        _conversationPages = page.pages;
        _listLoading = false;
        _initialized = true;
        _currentConversationId = firstId;
      });
      await _selectConversation(firstId);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _listLoading = false;
        _initialized = true;
        _listError = error;
        _listErrorText = '读取对话失败：${error.message}';
        _lastError = 'ai.conversation.list 失败（${error.arktsCode}）：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _listLoading = false;
        _initialized = true;
        _listError = null;
        _listErrorText = '读取对话失败：$error';
        _lastError = '读取对话失败：$error';
      });
    }
  }

  Future<void> _refreshDefaultModel() async {
    try {
      final Object? raw = await BusHub.instance.client.aiModelDefault();
      if (!mounted) {
        return;
      }
      String label = '';
      if (raw is Map) {
        final Map<String, Object?> selection = _asMap(raw);
        label = _asString(selection['label']).trim();
      }
      setState(() {
        _modelLabel = label;
        _modelWarning = '';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _modelWarning = '读取默认模型失败（${error.arktsCode}）：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _modelWarning = '读取默认模型失败：$error';
      });
    }
  }

  Future<_ConversationPage> _listAllConversations() async {
    final List<_AiConversation> all = <_AiConversation>[];
    String? cursor;
    int total = 0;
    int pages = 0;
    while (true) {
      final Map<String, Object?> page = await BusHub.instance.client.aiConversationList(
        limit: _kAiPageLimit,
        cursor: cursor,
      );
      all.addAll(BusClient.asMapList(page['items']).map(_AiConversation.fromMap));
      total = _asInt(page['total']);
      pages += 1;
      cursor = _asCursor(page['nextCursor']);
      if (cursor == null || pages >= 500) {
        break;
      }
    }
    return _ConversationPage(list: all, total: total, pages: pages);
  }

  List<_AiConversation> _withUpdatedConversation(
    List<_AiConversation> source,
    _AiConversation updated,
  ) {
    final List<_AiConversation> next = <_AiConversation>[];
    for (final _AiConversation item in source) {
      next.add(item.id == updated.id ? updated : item);
    }
    return next;
  }

  Future<_MessagePage> _loadMessagesOf(String conversationId) async {
    final List<_AiMessage> all = <_AiMessage>[];
    String? cursor;
    int total = 0;
    int pages = 0;
    while (true) {
      final Map<String, Object?> page = await BusHub.instance.client.aiMessageList(
        conversationId: conversationId,
        limit: _kAiPageLimit,
        cursor: cursor,
      );
      all.addAll(BusClient.asMapList(page['items']).map(_AiMessage.fromMap));
      total = _asInt(page['total']);
      pages += 1;
      cursor = _asCursor(page['nextCursor']);
      if (cursor == null || pages >= 500) {
        break;
      }
    }
    final List<_AiMessage> selected = <_AiMessage>[];
    for (final _AiMessage item in all) {
      if (item.isSelected) {
        selected.add(item);
      }
    }
    return _MessagePage(all: all, selected: selected, total: total, pages: pages);
  }

  Future<Map<String, int>> _loadBranchCounts(
    List<_AiMessage> selected,
    List<_AiMessage> all,
  ) async {
    final Map<String, int> localCounts = <String, int>{};
    for (final _AiMessage message in all) {
      final String? pid = message.parentMessageId;
      if (pid == null || pid.isEmpty) {
        continue;
      }
      localCounts[pid] = (localCounts[pid] ?? 0) + 1;
    }
    final Map<String, int> counts = <String, int>{};
    for (final _AiMessage message in selected) {
      final String? pid = message.parentMessageId;
      if (pid == null || pid.isEmpty || counts.containsKey(pid)) {
        continue;
      }
      try {
        final Map<String, Object?> ack = await BusHub.instance.client.aiBranchCount(
          parentMessageId: pid,
        );
        final int count = _asInt(ack['count']);
        counts[pid] = count > 0 ? count : (localCounts[pid] ?? 1);
      } on BusException catch (error) {
        counts[pid] = localCounts[pid] ?? 1;
        if (mounted) {
          setState(() {
            _lastError = 'ai.branch.count 失败（${error.arktsCode}）：${error.message}（回落本地计数）';
          });
        }
      } catch (error) {
        counts[pid] = localCounts[pid] ?? 1;
        if (mounted) {
          setState(() {
            _lastError = 'ai.branch.count 失败：$error（回落本地计数）';
          });
        }
      }
    }
    return counts;
  }

  Future<void> _selectConversation(String id) async {
    setState(() {
      _currentConversationId = id;
      _messagesLoading = true;
      _messagesError = null;
      _messagesErrorText = '';
      _allMessages = const <_AiMessage>[];
      _selectedMessages = const <_AiMessage>[];
      _branchCounts = <String, int>{};
    });
    try {
      final Object? rawConversation = await BusHub.instance.client.aiConversationGet(id: id);
      _AiConversation? conversation;
      String storageLevel = 'auto';
      if (rawConversation is Map) {
        conversation = _AiConversation.fromMap(_asMap(rawConversation));
        if (conversation.reasoningLevel.isNotEmpty) {
          storageLevel = conversation.reasoningLevel;
        }
      }
      final _MessagePage page = await _loadMessagesOf(id);
      final Map<String, int> counts = await _loadBranchCounts(page.selected, page.all);
      if (!mounted || _currentConversationId != id) {
        return;
      }
      setState(() {
        _reasoningLevel = _reasoningFromStorage(storageLevel, 'AUTO');
        _allMessages = page.all;
        _selectedMessages = page.selected;
        _branchCounts = counts;
        _messagesLoading = false;
        _messagesError = null;
        _messagesErrorText = '';
        _lastError = '';
        if (conversation != null) {
          _conversations = _withUpdatedConversation(_conversations, conversation);
        }
        _lastAction = 'selectConversation id=$id：消息 ${page.selected.length}/${page.all.length} 条'
            '（total=${page.total}，${page.pages} 页）· 思考=$_reasoningLevel（存储 ${_reasoningStorageValue(_reasoningLevel)}）';
      });
      _scheduleScrollToBottom(force: true);
    } on BusException catch (error) {
      if (!mounted || _currentConversationId != id) {
        return;
      }
      setState(() {
        _messagesLoading = false;
        _messagesError = error;
        _messagesErrorText = '加载消息失败：${error.message}';
        _lastError = '加载消息失败（${error.arktsCode}）：${error.message}';
      });
    } catch (error) {
      if (!mounted || _currentConversationId != id) {
        return;
      }
      setState(() {
        _messagesLoading = false;
        _messagesError = null;
        _messagesErrorText = '加载消息失败：$error';
        _lastError = '加载消息失败：$error';
      });
    }
  }

  Future<void> _reloadMessages() async {
    final String? cid = _currentConversationId;
    if (cid == null) {
      return;
    }
    try {
      final _MessagePage page = await _loadMessagesOf(cid);
      final Map<String, int> counts = await _loadBranchCounts(page.selected, page.all);
      if (!mounted || _currentConversationId != cid) {
        return;
      }
      setState(() {
        _allMessages = page.all;
        _selectedMessages = page.selected;
        _branchCounts = counts;
        _messagesError = null;
        _messagesErrorText = '';
        _messagesLoading = false;
      });
      _scheduleScrollToBottom(force: true);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastError = '刷新消息失败（${error.arktsCode}）：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastError = '刷新消息失败：$error';
      });
    }
  }

  Future<void> _refreshConversationListQuiet() async {
    try {
      final _ConversationPage page = await _listAllConversations();
      if (!mounted) {
        return;
      }
      setState(() {
        _conversations = page.list;
        _conversationTotal = page.total;
        _conversationPages = page.pages;
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = '$_lastAction · 刷新会话列表失败（${error.arktsCode}）：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = '$_lastAction · 刷新会话列表失败：$error';
      });
    }
  }

  void _recordFailure(String prefix, BusException error) {
    if (!mounted) {
      return;
    }
    setState(() {
      _lastError = '$prefix（${error.arktsCode}）：${error.message}';
      _lastAction = '$prefix arktsCode=${error.arktsCode} message=${error.message}';
    });
    _showMessage('$prefix（${error.arktsCode}）：${error.message}');
  }

  void _recordFailureText(String prefix, Object error) {
    if (!mounted) {
      return;
    }
    setState(() {
      _lastError = '$prefix：$error';
      _lastAction = '$prefix：$error';
    });
    _showMessage('$prefix：$error');
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _newConversation() async {
    try {
      final Object? raw = await BusHub.instance.client.aiConversationCreate(
        title: _kDefaultConversationTitle,
      );
      final _AiConversation created = _AiConversation.fromMap(BusClient.asMap(raw));
      if (!mounted) {
        return;
      }
      setState(() {
        _lastAction = 'ai.conversation.create → id=${created.id} title=${created.title}';
        _lastError = '';
      });
      await _refreshConversationListQuiet();
      if (!mounted) {
        return;
      }
      await _selectConversation(created.id);
      if (!mounted) {
        return;
      }
      _showMessage('已新建对话');
    } on BusException catch (error) {
      _recordFailure('新建对话失败', error);
    } catch (error) {
      _recordFailureText('新建对话失败', error);
    }
  }

  Future<void> _renameConversation(_AiConversation conversation) async {
    final String? title = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => _RenameDialog(
        initialTitle: conversation.title,
      ),
    );
    if (title == null || !mounted) {
      return;
    }
    final String trimmed = title.trim();
    if (trimmed.isEmpty) {
      _showMessage('标题不能为空');
      return;
    }
    try {
      final Object? raw = await BusHub.instance.client.aiConversationRename(
        id: conversation.id,
        title: trimmed,
      );
      if (!mounted) {
        return;
      }
      if (raw is Map) {
        final _AiConversation updated = _AiConversation.fromMap(_asMap(raw));
        setState(() {
          _conversations = _withUpdatedConversation(_conversations, updated);
          _lastError = '';
          _lastAction = 'ai.conversation.rename id=${conversation.id} → title=${updated.title}';
        });
        _showMessage('已重命名');
      } else {
        setState(() {
          _lastAction = 'ai.conversation.rename id=${conversation.id} → 回包 null（会话不存在）';
        });
        await _refreshConversationListQuiet();
        _showMessage('重命名失败：会话不存在（回包 null）');
      }
    } on BusException catch (error) {
      _recordFailure('重命名失败', error);
    } catch (error) {
      _recordFailureText('重命名失败', error);
    }
  }

  Future<void> _deleteConversation(_AiConversation conversation) async {
    if (_sending &&
        (_activeConversationId == conversation.id || _currentConversationId == conversation.id)) {
      _showMessage('生成中无法删除当前会话');
      return;
    }
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.aiConversationDelete(
        id: conversation.id,
      );
      final int removed = _asInt(ack['removed']);
      if (!mounted) {
        return;
      }
      if (_currentConversationId == conversation.id) {
        setState(() {
          _currentConversationId = null;
          _messagesLoading = false;
          _messagesError = null;
          _messagesErrorText = '';
          _selectedMessages = const <_AiMessage>[];
          _allMessages = const <_AiMessage>[];
          _branchCounts = <String, int>{};
          _reasoningLevel = 'AUTO';
          _lastAction = 'ai.conversation.delete id=${conversation.id} → removed=$removed';
        });
      } else {
        setState(() {
          _lastError = '';
          _lastAction = 'ai.conversation.delete id=${conversation.id} → removed=$removed';
        });
      }
      await _refreshConversationListQuiet();
      if (!mounted) {
        return;
      }
      _showMessage(removed > 0 ? '已删除对话' : '未找到该对话（removed=0）');
      if (_currentConversationId == null && _conversations.isNotEmpty) {
        await _selectConversation(_conversations.first.id);
      }
    } on BusException catch (error) {
      _recordFailure('删除对话失败', error);
    } catch (error) {
      _recordFailureText('删除对话失败', error);
    }
  }

  Future<void> _cycleReasoningLevel() async {
    final String next = _reasoningNext(_reasoningLevel);
    final String storage = _reasoningStorageValue(next);
    final String? cid = _currentConversationId;
    setState(() {
      _reasoningLevel = next;
      _lastAction = cid == null
          ? '思考强度本地切换为 $next（尚无会话；发送时传 reasoningLevel=$next）'
          : '思考强度切换为 $next（存储 $storage）→ ai.reasoning.set…';
    });
    if (cid == null) {
      return;
    }
    try {
      final Object? raw = await BusHub.instance.client.aiReasoningSet(
        conversationId: cid,
        level: storage,
      );
      if (!mounted) {
        return;
      }
      if (raw is Map) {
        final _AiConversation updated = _AiConversation.fromMap(_asMap(raw));
        setState(() {
          _conversations = _withUpdatedConversation(_conversations, updated);
          _lastError = '';
          _lastAction = 'ai.reasoning.set id=$cid level=$storage → 回读 reasoningLevel=${updated.reasoningLevel}';
        });
      } else {
        setState(() {
          _lastAction = 'ai.reasoning.set id=$cid level=$storage → 回包 null（会话不存在）';
        });
      }
    } on BusException catch (error) {
      _recordFailure('保存思考强度失败', error);
    } catch (error) {
      _recordFailureText('保存思考强度失败', error);
    }
  }

  void _onEvent(BusEvent event) {
    if (event.topic != 'ai.stream') {
      return;
    }
    final String runId = _asString(event.payload['runId']);
    if (_activeRunId == null) {
      if (_sending) {
        _pendingStreamEvents.add(event);
      }
      return;
    }
    if (runId != _activeRunId) {
      return;
    }
    unawaited(_handleStreamEvent(event));
  }

  Future<void> _handleStreamEvent(BusEvent event) async {
    final Map<String, Object?> payload = event.payload;
    final String runId = _asString(payload['runId']);
    if (!event.done) {
      if (_activeRunId != runId) {
        return;
      }
      final Object? rawDelta = payload['delta'];
      if (rawDelta is! Map) {
        return;
      }
      final Map<String, Object?> delta = _asMap(rawDelta);
      final String kind = _asString(delta['kind']);
      if (kind == 'text') {
        final String chunk = _asString(delta['text']);
        if (chunk.isEmpty) {
          return;
        }
        setState(() {
          _streamingText += chunk;
        });
        _scheduleScrollToBottom();
        return;
      }
      if (kind == 'reasoning') {
        final String chunk = _asString(delta['text']);
        if (chunk.isEmpty) {
          return;
        }
        setState(() {
          _streamingReasoning += chunk;
        });
        _scheduleScrollToBottom();
        return;
      }
      if (kind == 'toolCall') {
        final String callId = _asString(delta['toolCallId']);
        final String toolName = _asString(delta['toolName']);
        final String args = _asString(delta['argumentsDelta']);
        setState(() {
          _StreamingTool? target;
          for (final _StreamingTool tool in _streamingTools) {
            if (callId.isNotEmpty && tool.callId == callId) {
              target = tool;
              break;
            }
            if (callId.isEmpty && toolName.isNotEmpty && tool.toolName == toolName) {
              target = tool;
              break;
            }
          }
          if (target == null) {
            _streamingTools = <_StreamingTool>[
              ..._streamingTools,
              _StreamingTool(callId: callId, toolName: toolName, arguments: args),
            ];
          } else {
            if (toolName.isNotEmpty) {
              target.toolName = toolName;
            }
            target.arguments += args;
          }
        });
        _scheduleScrollToBottom();
      }
      return;
    }
    if (_activeRunId != runId) {
      return;
    }
    final String conversationId = _asString(payload['conversationId']);
    final String partsJson = _asString(payload['partsJson']);
    final String payloadError = _asString(payload['error']);
    final String frameError = _asString(event.error);
    final String errorText = payloadError.isNotEmpty ? payloadError : frameError;
    final int durationSeconds = _streamStartedAtMs > 0
        ? ((DateTime.now().millisecondsSinceEpoch - _streamStartedAtMs) / 1000).floor()
        : 0;
    final String userMessageId = _lastUserMessageId;
    final bool sameConversation = _currentConversationId == conversationId;
    final bool failed = errorText.isNotEmpty || partsJson.isEmpty;
    setState(() {
      _activeRunId = null;
      _activeConversationId = null;
      _streamingText = '';
      _streamingReasoning = '';
      _streamingTools = <_StreamingTool>[];
      _streamStartedAtMs = 0;
      _lastUserMessageId = '';
      if (failed) {
        _sending = false;
        _lastError = 'run $runId 失败：${errorText.isEmpty ? '终帧缺少 partsJson' : errorText}';
        _lastAction = 'ai.stream 终帧 runId=$runId 失败：${errorText.isEmpty ? 'partsJson 缺失' : errorText}';
      } else {
        _lastAction = 'ai.stream 终帧 runId=$runId done：partsJson ${partsJson.length} 字符 · duration=${durationSeconds}s';
      }
    });
    if (failed) {
      _showMessage('AI 生成失败：${errorText.isEmpty ? '终帧缺少 partsJson' : errorText}');
      if (sameConversation) {
        await _reloadMessages();
      }
      await _refreshConversationListQuiet();
      return;
    }
    try {
      final Object? rawSaved = await BusHub.instance.client.aiMessageSave(
        conversationId: conversationId,
        role: _kRoleAssistant,
        partsJson: partsJson,
        parentMessageId: userMessageId.isEmpty ? null : userMessageId,
        thinkingDuration: durationSeconds,
      );
      final _AiMessage saved = _AiMessage.fromMap(BusClient.asMap(rawSaved));
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _lastError = '';
        _lastAction = 'ai.stream 终帧 runId=$runId → ai.message.save assistant id=${saved.id}'
            ' branchIndex=${saved.branchIndex} thinkingDuration=${durationSeconds}s';
      });
      if (_currentConversationId == conversationId) {
        await _reloadMessages();
      }
      await _refreshConversationListQuiet();
    } on BusException catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _lastError = 'ai.message.save 落库失败（${error.arktsCode}）：${error.message}';
          _lastAction = 'run $runId 终帧已到，但 ai.message.save assistant 失败 arktsCode=${error.arktsCode}';
        });
        _showMessage('保存 AI 回复失败（${error.arktsCode}）：${error.message}');
      }
      if (sameConversation) {
        await _reloadMessages();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _sending = false;
          _lastError = 'ai.message.save 落库失败：$error';
          _lastAction = 'run $runId 终帧已到，但 ai.message.save assistant 失败：$error';
        });
        _showMessage('保存 AI 回复失败：$error');
      }
      if (sameConversation) {
        await _reloadMessages();
      }
    }
  }

  Future<void> _send() async {
    if (_sending) {
      return;
    }
    final String content = _draftController.text.trim();
    if (content.isEmpty) {
      return;
    }
    setState(() {
      _sending = true;
      _activeRunId = null;
      _activeConversationId = null;
      _lastError = '';
      _pendingStreamEvents.clear();
      _streamingText = '';
      _streamingReasoning = '';
      _streamingTools = <_StreamingTool>[];
      _streamStartedAtMs = 0;
      _lastUserMessageId = '';
      _lastAction = 'send 准备中：content=${content.length} 字';
    });
    final String? existingId = _currentConversationId;
    final String conversationId;
    try {
      if (existingId == null || existingId.isEmpty) {
        final Object? rawConversation = await BusHub.instance.client.aiConversationCreate(
          title: _shortTitle(content),
        );
        final _AiConversation created = _AiConversation.fromMap(BusClient.asMap(rawConversation));
        conversationId = created.id;
        if (!mounted) {
          return;
        }
        setState(() {
          _currentConversationId = conversationId;
          _reasoningLevel = _reasoningFromStorage(created.reasoningLevel, 'AUTO');
        });
        await _refreshConversationListQuiet();
      } else {
        conversationId = existingId;
      }
      if (!mounted) {
        return;
      }
      final Object? rawUser = await BusHub.instance.client.aiMessageSave(
        conversationId: conversationId,
        role: _kRoleUser,
        partsJson: _textPartsJson(content),
        parentMessageId: null,
        thinkingDuration: 0,
      );
      final _AiMessage userMessage = _AiMessage.fromMap(BusClient.asMap(rawUser));
      if (!mounted) {
        return;
      }
      setState(() {
        _activeConversationId = conversationId;
        _lastUserMessageId = userMessage.id;
        if (_currentConversationId == conversationId) {
          _allMessages = <_AiMessage>[..._allMessages, userMessage];
          _selectedMessages = <_AiMessage>[..._selectedMessages, userMessage];
        }
        _draftController.clear();
        _draftText = '';
        _streamStartedAtMs = DateTime.now().millisecondsSinceEpoch;
        _lastAction = 'ai.message.save user id=${userMessage.id} → 等待 ai.chat.send';
      });
      _scheduleScrollToBottom(force: true);
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _activeRunId = null;
        _activeConversationId = null;
        _lastUserMessageId = '';
      });
      _recordFailure('发送准备失败', error);
      return;
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _activeRunId = null;
        _activeConversationId = null;
        _lastUserMessageId = '';
      });
      _recordFailureText('发送准备失败', error);
      return;
    }
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.aiChatSend(
        conversationId: conversationId,
        content: content,
        reasoningLevel: _reasoningLevel,
        bookName: null,
        chapterTitle: null,
      );
      if (!mounted) {
        return;
      }
      final String runId = _asString(ack['runId']);
      if (runId.isEmpty) {
        setState(() {
          _sending = false;
          _activeRunId = null;
          _activeConversationId = null;
          _lastError = 'ai.chat.send 回包缺少 runId';
          _lastAction = 'ai.chat.send 回包缺少 runId（keys=${ack.keys.join(',')}）';
        });
        _showMessage('发送失败：ai.chat.send 未返回 runId');
        return;
      }
      setState(() {
        _activeRunId = runId;
        _lastAction = 'ai.chat.send ok：runId=$runId conversationId=$conversationId 等待 ai.stream';
      });
      final List<BusEvent> buffered = _pendingStreamEvents
          .where((BusEvent event) => _asString(event.payload['runId']) == runId)
          .toList();
      _pendingStreamEvents.clear();
      for (final BusEvent event in buffered) {
        unawaited(_handleStreamEvent(event));
      }
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _activeRunId = null;
        _activeConversationId = null;
        _lastUserMessageId = '';
        _lastError = 'ai.chat.send 失败（${error.arktsCode}）：${error.message}';
        _lastAction = 'ai.chat.send 被拒绝 arktsCode=${error.arktsCode} message=${error.message}';
      });
      _showMessage('发送失败（${error.arktsCode}）：${error.message}');
      await _refreshConversationListQuiet();
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _sending = false;
        _activeRunId = null;
        _activeConversationId = null;
        _lastUserMessageId = '';
        _lastError = 'ai.chat.send 失败：$error';
        _lastAction = 'ai.chat.send 失败：$error';
      });
      _showMessage('发送失败：$error');
      await _refreshConversationListQuiet();
    }
  }

  Future<void> _switchBranch(String messageId) async {
    if (_sending) {
      _showMessage('生成中无法切换分支');
      return;
    }
    try {
      final Map<String, Object?> ack = await BusHub.instance.client.aiBranchSelect(
        messageId: messageId,
      );
      final bool selected = _asBool(ack['selected'], fallback: true);
      if (!mounted) {
        return;
      }
      setState(() {
        _lastError = '';
        _lastAction = 'ai.branch.select messageId=$messageId → selected=$selected';
      });
      await _reloadMessages();
    } on BusException catch (error) {
      _recordFailure('切换分支失败', error);
    } catch (error) {
      _recordFailureText('切换分支失败', error);
    }
  }

  _AiMessage? _branchNeighbor(_AiMessage message, int delta) {
    final String? pid = message.parentMessageId;
    if (pid == null || pid.isEmpty) {
      return null;
    }
    final List<_AiMessage> siblings = <_AiMessage>[];
    for (final _AiMessage item in _allMessages) {
      if (item.parentMessageId == pid) {
        siblings.add(item);
      }
    }
    siblings.sort((_AiMessage a, _AiMessage b) => a.branchIndex.compareTo(b.branchIndex));
    final int index = siblings.indexWhere((_AiMessage item) => item.id == message.id);
    if (index < 0) {
      return null;
    }
    final int target = index + delta;
    if (target < 0 || target >= siblings.length) {
      return null;
    }
    return siblings[target];
  }

  int _totalBranchesOf(_AiMessage message) {
    final String? pid = message.parentMessageId;
    if (pid == null || pid.isEmpty) {
      return 1;
    }
    final int count = _branchCounts[pid] ?? 1;
    return count > 0 ? count : 1;
  }

  String _currentTitle() {
    final String? id = _currentConversationId;
    if (id != null) {
      for (final _AiConversation conversation in _conversations) {
        if (conversation.id == id) {
          return conversation.title;
        }
      }
    }
    return 'AI 对话';
  }

  void _scheduleScrollToBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      final ScrollPosition position = _scrollController.position;
      final double distance = position.maxScrollExtent - position.pixels;
      if (!force && distance > 160) {
        return;
      }
      if (position.maxScrollExtent > position.pixels) {
        _scrollController.jumpTo(position.maxScrollExtent);
      }
    });
  }

  String _readout() {
    final String currentId = _currentConversationId ?? '-';
    final String modelText = _modelLabel.isEmpty ? '未配置' : _modelLabel;
    final String runText = _sending
        ? 'busy${_activeRunId == null ? '（等待 runId）' : ' runId=$_activeRunId'}'
        : 'idle';
    final StringBuffer buffer = StringBuffer();
    buffer.write('ai.chat · phase=$_phase · 会话=${_conversations.length}/$_conversationTotal（$_conversationPages 页）');
    buffer.write(' · 当前会话=$currentId');
    buffer.write(' · 消息=${_selectedMessages.length}/${_allMessages.length}');
    buffer.write(' · 思考强度=$_reasoningLevel（存储 ${_reasoningStorageValue(_reasoningLevel)}）');
    buffer.write(' · 默认模型=$modelText');
    buffer.write(' · 运行=$runText');
    buffer.write(' · 停止生成=不可用（无 ai.chat.stop）');
    buffer.write(' · 事件=ai.stream');
    if (_modelWarning.isNotEmpty) {
      buffer.write(' · $_modelWarning');
    }
    buffer.write(' · $_lastAction');
    return buffer.toString();
  }

  Future<void> _openModelSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) => const _ModelSheet(),
    );
    if (!mounted) {
      return;
    }
    await _refreshDefaultModel();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('aiChatBack'),
          tooltip: '返回',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              _currentTitle(),
              key: const Key('aiChatTitle'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            Text(
              '默认模型：${_modelLabel.isEmpty ? '未配置' : _modelLabel}',
              key: const Key('aiChatModelLabel'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            key: const Key('aiChatNewConversation'),
            tooltip: '新建对话',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () => unawaited(_newConversation()),
          ),
          IconButton(
            key: const Key('aiChatModelButton'),
            tooltip: '模型与供应商',
            icon: const Icon(Icons.smart_toy_outlined),
            onPressed: () => unawaited(_openModelSheet()),
          ),
          IconButton(
            key: const Key('aiChatHistoryButton'),
            tooltip: '对话记录',
            icon: const Icon(Icons.history),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
          ),
        ],
      ),
      endDrawer: Builder(
        builder: (BuildContext drawerContext) => _buildConversationDrawer(drawerContext),
      ),
      body: SafeArea(child: _buildBody(context)),
    );
  }

  Widget _buildConversationDrawer(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Drawer(
      key: const Key('aiChatConversationDrawer'),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text('对话记录', style: theme.textTheme.titleMedium),
                  ),
                  TextButton(
                    key: const Key('aiChatDrawerNew'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      unawaited(_newConversation());
                    },
                    child: const Text('新建'),
                  ),
                  IconButton(
                    key: const Key('aiChatDrawerClose'),
                    tooltip: '关闭',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _conversations.isEmpty
                  ? const EmptyState(
                      icon: Icons.chat_bubble_outline,
                      message: '还没有对话记录',
                    )
                  : ListView.builder(
                      key: const Key('aiChatConversationList'),
                      itemCount: _conversations.length,
                      itemBuilder: (BuildContext itemContext, int index) {
                        final _AiConversation conversation = _conversations[index];
                        final bool selected = conversation.id == _currentConversationId;
                        return ListTile(
                          key: Key('aiChatConversationRow-${conversation.id}'),
                          selected: selected,
                          title: Text(
                            conversation.title,
                            key: Key('aiChatConversationTitle-${conversation.id}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            _formatTimestamp(conversation.updatedAt),
                            style: theme.textTheme.bodySmall,
                          ),
                          onTap: () {
                            Navigator.of(itemContext).pop();
                            unawaited(_selectConversation(conversation.id));
                          },
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                key: Key('aiChatConversationRename-${conversation.id}'),
                                tooltip: '重命名',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: () => unawaited(_renameConversation(conversation)),
                              ),
                              IconButton(
                                key: Key('aiChatConversationDelete-${conversation.id}'),
                                tooltip: '删除',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.delete_outline, size: 20),
                                onPressed: () => unawaited(_deleteConversation(conversation)),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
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
    if (_listLoading && !_initialized) {
      return const LoadingView(label: '正在读取对话列表…');
    }
    if (_listError != null || _listErrorText.isNotEmpty) {
      return ErrorView(
        message: _listErrorText.isEmpty ? '读取对话失败' : _listErrorText,
        error: _listError,
        onRetry: () => unawaited(_loadInitial()),
      );
    }
    return _buildChat(context);
  }

  Widget _buildChat(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Column(
      children: <Widget>[
        Material(
          color: scheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _readout(),
                key: const Key('aiChatReadout'),
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
        if (_lastError.isNotEmpty)
          Container(
            width: double.infinity,
            color: scheme.errorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Text(
              _lastError,
              key: const Key('aiChatLastError'),
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onErrorContainer),
            ),
          ),
        Expanded(child: _buildMessageArea(context)),
        _buildInputBar(context),
      ],
    );
  }

  Widget _buildMessageArea(BuildContext context) {
    final String? cid = _currentConversationId;
    if (_messagesError != null || _messagesErrorText.isNotEmpty) {
      return ErrorView(
        message: _messagesErrorText.isEmpty ? '加载消息失败' : _messagesErrorText,
        error: _messagesError,
        onRetry: cid == null ? null : () => unawaited(_selectConversation(cid)),
      );
    }
    if (_messagesLoading) {
      return const LoadingView(label: '正在加载消息…');
    }
    final bool showStreaming = _sending &&
        _activeConversationId != null &&
        _activeConversationId == _currentConversationId;
    if (_selectedMessages.isEmpty && !showStreaming) {
      final String hint = _modelLabel.isEmpty
          ? '问书籍相关的问题，或让 AI 帮你梳理人物、情节。还没有可用的模型：请先到「AI 设置」添加 provider 与模型'
          : '问书籍相关的问题，或让 AI 帮你梳理人物、情节。';
      return EmptyState(icon: Icons.chat_bubble_outline, message: hint);
    }
    final List<Widget> children = <Widget>[];
    for (final _AiMessage message in _selectedMessages) {
      children.add(_buildMessage(context, message));
    }
    if (showStreaming) {
      children.add(_buildStreamingBubble(context));
    }
    return ListView(
      key: const Key('aiChatMessageList'),
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: children,
    );
  }

  Widget _buildMessage(BuildContext context, _AiMessage message) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final double maxWidth = MediaQuery.sizeOf(context).width * (message.isUser ? 0.78 : 0.92);
    if (message.isUser) {
      return Padding(
        key: Key('aiChatMessage-${message.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.all(12),
              child: SelectableText(
                message.textContent(),
                key: Key('aiChatMessageText-${message.id}'),
                style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onPrimary),
              ),
            ),
          ),
        ),
      );
    }
    final int totalBranches = _totalBranchesOf(message);
    final _AiMessage? prev = _branchNeighbor(message, -1);
    final _AiMessage? next = _branchNeighbor(message, 1);
    return Padding(
      key: Key('aiChatMessage-${message.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _buildAssistantBlocks(context, message),
              if (totalBranches > 1) _buildBranchRow(context, message, totalBranches, prev, next),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAssistantBlocks(BuildContext context, _AiMessage message) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_AiPart> parts = message.parts();
    if (parts.isEmpty) {
      return Text(
        '（无内容）',
        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    final List<_PartBlock> blocks = _groupParts(parts);
    final List<Widget> children = <Widget>[];
    for (int i = 0; i < blocks.length; i++) {
      final _PartBlock block = blocks[i];
      if (i > 0) {
        children.add(const SizedBox(height: 8));
      }
      if (block.thinking) {
        children.add(_ThinkingCard(
          key: Key('aiChatThinking-${message.id}-$i'),
          toggleKey: Key('aiChatThinkingToggle-${message.id}-$i'),
          steps: block.steps,
          durationSeconds: message.thinkingDuration,
          streaming: false,
        ));
        continue;
      }
      final _AiPart? part = block.part;
      if (part == null) {
        continue;
      }
      if (part.kind == 'text') {
        children.add(SelectableText(
          part.text,
          key: Key('aiChatMessageText-${message.id}-$i'),
          style: theme.textTheme.bodyLarge,
        ));
      } else if (part.kind == 'book') {
        children.add(_buildBookCard(context, message.id, i, part));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _buildBookCard(BuildContext context, String messageId, int index, _AiPart part) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool tappable = part.bookUrl.isNotEmpty;
    return Card(
      key: Key('aiChatBookCard-$messageId-$index'),
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: tappable
            ? () => unawaited(Navigator.of(context).pushNamed('/book', arguments: part.bookUrl))
            : null,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                part.name,
                style: theme.textTheme.titleSmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (part.author.isNotEmpty)
                Text(
                  part.author,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (part.latestChapterTitle.isNotEmpty)
                Text(
                  '最新：${part.latestChapterTitle}',
                  style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBranchRow(
    BuildContext context,
    _AiMessage message,
    int totalBranches,
    _AiMessage? prev,
    _AiMessage? next,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        IconButton(
          key: Key('aiChatBranchPrev-${message.id}'),
          tooltip: '上一分支',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_left, size: 20),
          onPressed: prev == null ? null : () => unawaited(_switchBranch(prev.id)),
        ),
        Text(
          '分支 ${message.branchIndex + 1} / $totalBranches',
          key: Key('aiChatBranch-${message.id}'),
          style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        IconButton(
          key: Key('aiChatBranchNext-${message.id}'),
          tooltip: '下一分支',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chevron_right, size: 20),
          onPressed: next == null ? null : () => unawaited(_switchBranch(next.id)),
        ),
      ],
    );
  }

  Widget _buildStreamingBubble(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<_AiPart> steps = <_AiPart>[];
    if (_streamingReasoning.isNotEmpty) {
      steps.add(_AiPart(kind: 'reasoning', text: _streamingReasoning));
    }
    for (final _StreamingTool tool in _streamingTools) {
      steps.add(_AiPart(
        kind: 'tool',
        toolCallId: tool.callId,
        toolName: tool.toolName,
        input: tool.arguments,
      ));
    }
    final double maxWidth = MediaQuery.sizeOf(context).width * 0.92;
    return Padding(
      key: const Key('aiChatStreaming'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (steps.isNotEmpty) ...<Widget>[
                _ThinkingCard(
                  steps: steps,
                  durationSeconds: 0,
                  streaming: true,
                ),
                const SizedBox(height: 8),
              ],
              if (_streamingText.isNotEmpty)
                SelectableText(
                  _streamingText,
                  key: const Key('aiChatStreamingText'),
                  style: theme.textTheme.bodyLarge,
                )
              else
                Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '正在生成…',
                      key: const Key('aiChatStreamingPending'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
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

  Widget _buildInputBar(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool canSend = !_sending && _draftText.trim().isNotEmpty;
    return Material(
      color: scheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('aiChatInput'),
                    controller: _draftController,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onChanged: (String value) {
                      setState(() {
                        _draftText = value;
                      });
                    },
                    onSubmitted: (_) {
                      if (!_sending && _draftController.text.trim().isNotEmpty) {
                        unawaited(_send());
                      }
                    },
                    decoration: InputDecoration(
                      hintText: '问点什么…',
                      isDense: true,
                      filled: true,
                      fillColor: scheme.surfaceContainerHighest,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(21),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('aiChatSend'),
                  onPressed: canSend ? () => unawaited(_send()) : null,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('发送'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                OutlinedButton(
                  key: const Key('aiChatReasoningButton'),
                  onPressed: () => unawaited(_cycleReasoningLevel()),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text('思考强度：${_reasoningDisplayName(_reasoningLevel)}'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '思考强度 $_reasoningLevel（存储值 ${_reasoningStorageValue(_reasoningLevel)}）',
                    key: const Key('aiChatReasoningLabel'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (_sending)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: <Widget>[
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '正在生成…（当前契约无 ai.chat.stop，生成中无法中止）',
                        key: const Key('aiChatNoStopHint'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ThinkingCard extends StatefulWidget {
  const _ThinkingCard({
    super.key,
    required this.steps,
    required this.durationSeconds,
    required this.streaming,
    this.toggleKey,
  });

  final List<_AiPart> steps;
  final int durationSeconds;
  final bool streaming;
  final Key? toggleKey;

  @override
  State<_ThinkingCard> createState() => _ThinkingCardState();
}

class _ThinkingCardState extends State<_ThinkingCard> {
  bool _expanded = false;

  Widget _buildStep(ThemeData theme, ColorScheme scheme, _AiPart step) {
    if (step.kind == 'tool') {
      final String name = step.toolName.isEmpty ? '未知工具' : step.toolName;
      final String body = step.output.isNotEmpty ? step.output : step.input;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '调用工具 $name（仅展示，不执行）',
            style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
          ),
          if (body.isNotEmpty)
            Text(
              body,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
        ],
      );
    }
    return Text(
      step.text,
      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool open = widget.streaming || _expanded;
    final String title = widget.streaming
        ? '思考中…'
        : (widget.durationSeconds > 0
            ? '思考了 ${widget.durationSeconds} 秒'
            : '思考过程');
    final List<Widget> steps = <Widget>[];
    for (int i = 0; i < widget.steps.length; i++) {
      if (i > 0) {
        steps.add(const SizedBox(height: 6));
      }
      steps.add(_buildStep(theme, scheme, widget.steps[i]));
    }
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (!widget.streaming)
                TextButton(
                  key: widget.toggleKey,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 28),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() {
                      _expanded = !_expanded;
                    });
                  },
                  child: Text(_expanded ? '收起' : '展开'),
                ),
            ],
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: steps,
              ),
            ),
        ],
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initialTitle});

  final String initialTitle;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialTitle,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('aiChatRenameDialog'),
      title: const Text('重命名对话'),
      content: TextField(
        key: const Key('aiChatRenameField'),
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(labelText: '对话标题'),
        onSubmitted: (String value) => Navigator.of(context).pop(value),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('aiChatRenameCancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const Key('aiChatRenameConfirm'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

class _ModelSheet extends StatefulWidget {
  const _ModelSheet();

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  bool _loading = true;
  BusException? _error;
  String _errorText = '';
  String _selectionLabel = '';
  String _selectionProviderId = '';
  String _selectionModelId = '';
  List<_ProviderItem> _providers = <_ProviderItem>[];
  int _providerTotal = 0;
  String _sheetNote = '';
  final Set<String> _expanded = <String>{};
  final Map<String, _ProviderModelsState> _models = <String, _ProviderModelsState>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _errorText = '';
    });
    try {
      final Object? rawDefault = await BusHub.instance.client.aiModelDefault();
      String label = '';
      String selectionProviderId = '';
      String selectionModelId = '';
      if (rawDefault is Map) {
        final Map<String, Object?> selection = _asMap(rawDefault);
        label = _asString(selection['label']).trim();
        final Object? rawModel = selection['model'];
        if (rawModel is Map) {
          final Map<String, Object?> model = _asMap(rawModel);
          selectionModelId = _asString(model['id']);
          selectionProviderId = _asString(model['providerId']);
        }
        final Object? rawProvider = selection['provider'];
        if (rawProvider is Map && selectionProviderId.isEmpty) {
          selectionProviderId = _asString(_asMap(rawProvider)['id']);
        }
      }
      final List<_ProviderItem> providers = <_ProviderItem>[];
      String? cursor;
      int total = 0;
      int pages = 0;
      while (true) {
        final Map<String, Object?> page = await BusHub.instance.client.aiProfileProviders(
          limit: _kAiPageLimit,
          cursor: cursor,
        );
        providers.addAll(BusClient.asMapList(page['items']).map(_ProviderItem.fromMap));
        total = _asInt(page['total']);
        pages += 1;
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null || pages >= 500) {
          break;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _selectionLabel = label;
        _selectionProviderId = selectionProviderId;
        _selectionModelId = selectionModelId;
        _providers = providers;
        _providerTotal = total;
        _sheetNote = 'ai.model.default=${label.isEmpty ? 'null' : label}'
            ' · ai.profile.providers ${providers.length}/$total 条（$pages 页；凭据字段不展示）';
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error;
        _errorText = '读取模型/供应商失败：${error.message}';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = null;
        _errorText = '读取模型/供应商失败：$error';
      });
    }
  }

  Future<void> _toggleProvider(_ProviderItem provider) async {
    final bool wasExpanded = _expanded.contains(provider.id);
    setState(() {
      if (wasExpanded) {
        _expanded.remove(provider.id);
      } else {
        _expanded.add(provider.id);
      }
    });
    if (wasExpanded) {
      return;
    }
    final _ProviderModelsState? existing = _models[provider.id];
    if (existing != null && (existing.loading || existing.loaded)) {
      return;
    }
    await _loadModels(provider.id);
  }

  Future<void> _loadModels(String providerId) async {
    setState(() {
      _models[providerId] = _ProviderModelsState(loading: true);
    });
    try {
      final List<_ModelItem> models = <_ModelItem>[];
      String? cursor;
      int total = 0;
      int pages = 0;
      while (true) {
        final Map<String, Object?> page = await BusHub.instance.client.aiProfileModels(
          providerId: providerId,
          limit: _kAiPageLimit,
          cursor: cursor,
        );
        models.addAll(BusClient.asMapList(page['items']).map(_ModelItem.fromMap));
        total = _asInt(page['total']);
        pages += 1;
        cursor = _asCursor(page['nextCursor']);
        if (cursor == null || pages >= 500) {
          break;
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _models[providerId] = _ProviderModelsState(
          loaded: true,
          models: models,
          total: total,
        );
      });
    } on BusException catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _models[providerId] = _ProviderModelsState(
          error: error,
          errorText: '读取模型失败：${error.message}',
        );
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _models[providerId] = _ProviderModelsState(
          errorText: '读取模型失败：$error',
        );
      });
    }
  }

  Widget _buildModels(BuildContext context, _ProviderItem provider) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final _ProviderModelsState? state = _models[provider.id];
    if (state == null || state.loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    if (state.errorText.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            state.errorText,
            key: Key('aiChatProviderModelsError-${provider.id}'),
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
          ),
          TextButton(
            key: Key('aiChatProviderModelsRetry-${provider.id}'),
            onPressed: () => unawaited(_loadModels(provider.id)),
            child: const Text('重试'),
          ),
        ],
      );
    }
    if (state.models.isEmpty) {
      return Text(
        '该供应商下没有模型（ai.profile.models 为空）',
        key: Key('aiChatProviderModelsEmpty-${provider.id}'),
        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
      );
    }
    final List<Widget> rows = <Widget>[];
    for (final _ModelItem model in state.models) {
      final bool isDefault = model.id == _selectionModelId;
      final String name = model.displayName.isEmpty ? model.modelId : model.displayName;
      final String meta = 'modelId=${model.modelId} · ${model.enabled ? '启用' : '停用'}'
          ' · contextWindow=${model.contextWindow} · maxOutputTokens=${model.maxOutputTokens}'
          '${model.capabilities.isEmpty ? '' : ' · 能力=${model.capabilities}'}';
      rows.add(
        Padding(
          key: Key('aiChatModelRow-${model.id}'),
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(name, style: theme.textTheme.bodyMedium),
                  ),
                  if (isDefault)
                    Chip(
                      label: const Text('当前默认'),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
              Text(
                meta,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '模型 ${state.models.length}/${state.total}',
          key: Key('aiChatProviderModelsCount-${provider.id}'),
          style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        ...rows,
      ],
    );
  }

  Widget _buildProvider(BuildContext context, _ProviderItem provider) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool expanded = _expanded.contains(provider.id);
    final bool isDefaultProvider = provider.id == _selectionProviderId;
    final String name = provider.name.isEmpty ? provider.id : provider.name;
    final String subtitle = '${provider.protocol.isEmpty ? '-' : provider.protocol}'
        ' · ${provider.enabled ? '启用' : '停用'}${isDefaultProvider ? ' · 默认模型供应商' : ''}';
    return Card(
      key: Key('aiChatProviderRow-${provider.id}'),
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ListTile(
            dense: true,
            onTap: () => unawaited(_toggleProvider(provider)),
            title: Text(name),
            subtitle: Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            trailing: Icon(expanded ? Icons.expand_less : Icons.expand_more),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: _buildModels(context, provider),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<Widget> content = <Widget>[];
    if (_loading) {
      content.add(
        const Padding(
          padding: EdgeInsets.all(24),
          child: SizedBox(
            height: 120,
            child: LoadingView(label: '正在读取模型与供应商…'),
          ),
        ),
      );
    } else if (_error != null || _errorText.isNotEmpty) {
      content.add(
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 180,
            child: ErrorView(
              message: _errorText.isEmpty ? '读取模型/供应商失败' : _errorText,
              error: _error,
              onRetry: () => unawaited(_load()),
            ),
          ),
        ),
      );
    } else {
      content.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '当前默认模型：${_selectionLabel.isEmpty ? '未配置（ai.model.default 返回 null）' : _selectionLabel}',
                key: const Key('aiChatModelSheetDefault'),
                style: theme.textTheme.bodyMedium,
              ),
              if (_sheetNote.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _sheetNote,
                    key: const Key('aiChatModelSheetReadout'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                '供应商（${_providers.length}/$_providerTotal）',
                style: theme.textTheme.titleSmall,
              ),
              if (_providers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    '还没有配置 AI 供应商（ai.profile.providers 为空）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      for (final _ProviderItem provider in _providers) {
        content.add(
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: _buildProvider(context, provider),
          ),
        );
      }
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: Column(
          key: const Key('aiChatModelSheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text('模型与供应商（只读）', style: theme.textTheme.titleMedium),
                  ),
                  IconButton(
                    key: const Key('aiChatModelSheetClose'),
                    tooltip: '关闭',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: content,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
