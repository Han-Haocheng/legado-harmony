/*
 * methods/AiMethods.ets —— AI 聊天 7 点（issue #571 批 1b，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §AI 聊天）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `ai.conversation.list` | `limit?,cursor?` | `{items:[AiChatConversation],total,nextCursor}` | `AppModule.aiChatPortOrNull.listConversations()`（`data/repository/ai/AiChatRepositoryPort.ets:30` → `AiChatRepository.observeConversations`） | `data/repository/AiChatRepository.kt:18`（`aiChatDao.observeConversations`）+ `data/dao/AiChatDao.kt:20`（ORDER BY updatedAt DESC）+ `domain/gateway/AiChatGateway.kt:9` |
 * | `ai.conversation.get` | `id:string` | `AiChatConversation|null` | `AppModule.aiChatPortOrNull.getConversation(id)`（AiChatRepositoryPort.ets:34） | `AiChatRepository.kt:26` + `AiChatDao.kt:54` + `AiChatGateway.kt:12` |
 * | `ai.message.list` | `conversationId:string, limit?,cursor?` | `{items:[AiChatMessage],total,nextCursor}` | `AppModule.aiChatPortOrNull.listMessages(conversationId)`（AiChatRepositoryPort.ets:54 → `observeMessages`） | `AiChatRepository.kt:20-21` + `AiChatDao.kt:23`（ORDER BY createdAt ASC）+ `AiChatGateway.kt:10` |
 * | `ai.branch.count` | `parentMessageId:string` | `object(count)` | `AppModule.aiChatPortOrNull.countBranches(parentMessageId)`（AiChatRepositoryPort.ets:71 → `getBranches().length`） | `data/dao/AiChatDao.kt:31`（countBranches）+ `:35`（getBranches）+ `AiChatGateway.kt:30` |
 * | `ai.profile.providers` | `limit?,cursor?` | `{items:[AiProviderProfile],total,nextCursor}` | `AppModule.aiProfileRepository.observeProviders()`（`data/repository/AiProfileRepository.ets:104`，同 `AiProfilePort.listProviders`） | `data/repository/AiProfileRepository.kt:36` + `data/dao/AiProfileDao.kt:18` + `domain/gateway/AiProfileGateway.kt:14` |
 * | `ai.profile.models` | `providerId:string, limit?,cursor?` | `{items:[AiModelProfile],total,nextCursor}` | `AppModule.aiProfile.getModelsByProvider(providerId)`（同 `ui/config/ai/AiProviderEditScreen.ets:82`，同 `AiProfilePort.listModels`） | `data/dao/AiProfileDao.kt:33`（getModelsByProvider） |
 * | `ai.model.default` | 无 | `AiModelSelection|null` | `AppModule.aiProfileRepository.getTaskPreset(AiTaskType.CHAT)` → `AiModelSelection` | `data/repository/AiProfileRepository.kt:56`（getTaskPreset）+ `domain/gateway/AiProfileGateway.kt:20` + `ui/ai/chat/AiChatViewModel.kt:164-165` |
 *
 * 纯投影：只读既有端口 / 仓储 / DAO，不写任何数据。列表类统一 `{items,total,nextCursor}`（见 ../BusPage.ets）。
 * `ai.conversation.list` 与 `ai.conversation.get` 共用 `conversationRow`；`ai.profile.providers` / `ai.profile.models` /
 * `ai.model.default` 共用 `providerRow` / `modelRow`。`ai.model.default` 未配置（无 CHAT 预设或预设模型/供应商不可用）返回 null。
 */
import { AppModule } from '../../di/AppModule';
import { AiChatConversation } from '../../data/entities/AiChatConversation';
import { AiChatMessage } from '../../data/entities/AiChatMessage';
import { AiProviderProfile } from '../../data/entities/AiProviderProfile';
import { AiModelProfile } from '../../data/entities/AiModelProfile';
import { AiChatPort, AiModelSelection } from '../../domain/gateway/ai/AiChatPorts';
import { AiTaskPresetConfig, AiTaskType } from '../../domain/model/AiModels';
import { BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn, arktsCodeOf, errorMessageOf,
  paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function conversationRow(item: AiChatConversation): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', item.id);
  row.set('title', item.title);
  row.set('reasoningLevel', item.reasoningLevel);
  row.set('modelProfileId', item.modelProfileId);
  row.set('createdAt', item.createdAt);
  row.set('updatedAt', item.updatedAt);
  return row;
}

function messageRow(item: AiChatMessage): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', item.id);
  row.set('conversationId', item.conversationId);
  row.set('role', item.role);
  row.set('partsJson', item.partsJson);
  row.set('createdAt', item.createdAt);
  row.set('branchIndex', item.branchIndex);
  row.set('isSelected', item.isSelected);
  row.set('parentMessageId', item.parentMessageId);
  row.set('thinkingDuration', item.thinkingDuration);
  return row;
}

function providerRow(item: AiProviderProfile): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', item.id);
  row.set('name', item.name);
  row.set('protocol', item.protocol);
  row.set('baseUrl', item.baseUrl);
  row.set('modelsUrl', item.modelsUrl);
  row.set('apiKey', item.apiKey);
  row.set('authType', item.authType);
  row.set('secretRef', item.secretRef);
  row.set('headersJson', item.headersJson);
  row.set('chatPath', item.chatPath);
  row.set('responsesPath', item.responsesPath);
  row.set('messagesPath', item.messagesPath);
  row.set('modelsPath', item.modelsPath);
  row.set('customHeadersJson', item.customHeadersJson);
  row.set('enabled', item.enabled);
  row.set('createdAt', item.createdAt);
  row.set('updatedAt', item.updatedAt);
  return row;
}

function modelRow(item: AiModelProfile): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', item.id);
  row.set('providerId', item.providerId);
  row.set('displayName', item.displayName);
  row.set('modelId', item.modelId);
  row.set('contextWindow', item.contextWindow);
  row.set('maxOutputTokens', item.maxOutputTokens);
  row.set('capabilities', item.capabilities);
  row.set('defaultParamsJson', item.defaultParamsJson);
  row.set('enabled', item.enabled);
  row.set('sortNumber', item.sortNumber);
  row.set('createdAt', item.createdAt);
  row.set('updatedAt', item.updatedAt);
  return row;
}

function modelSelectionRow(selection: AiModelSelection): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('provider', providerRow(selection.provider));
  row.set('model', modelRow(selection.model));
  row.set('label', selection.label);
  return row;
}

/** AI 对话端口（AiChatModel 同一个取用口）；未装配时显式报错，不返回空表冒充「没有会话」。 */
function requireChatPort(): AiChatPort {
  const port: AiChatPort | null = AppModule.aiChatPortOrNull;
  if (port === null) {
    throw new Error('AI 数据层未就绪：AppModule.aiChatPortOrNull 为 null');
  }
  return port;
}

async function runConversationList(params: BusMap): Promise<BusMap> {
  const port: AiChatPort = requireChatPort();
  const conversations: AiChatConversation[] = await port.listConversations();
  const rows: Array<Object> = [];
  for (let i = 0; i < conversations.length; i++) {
    rows.push(conversationRow(conversations[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runConversationGet(params: BusMap): Promise<BusMap | null> {
  const id: string = paramString(params, 'id') ?? '';
  if (id === '') {
    throw new Error('ai.conversation.get 需要 id');
  }
  const port: AiChatPort = requireChatPort();
  const conversation: AiChatConversation | null = await port.getConversation(id);
  return conversation === null ? null : conversationRow(conversation);
}

async function runMessageList(params: BusMap): Promise<BusMap> {
  const conversationId: string = paramString(params, 'conversationId') ?? '';
  if (conversationId === '') {
    throw new Error('ai.message.list 需要 conversationId');
  }
  const port: AiChatPort = requireChatPort();
  const messages: AiChatMessage[] = await port.listMessages(conversationId);
  const rows: Array<Object> = [];
  for (let i = 0; i < messages.length; i++) {
    rows.push(messageRow(messages[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runBranchCount(params: BusMap): Promise<BusMap> {
  const parentMessageId: string = paramString(params, 'parentMessageId') ?? '';
  if (parentMessageId === '') {
    throw new Error('ai.branch.count 需要 parentMessageId');
  }
  const port: AiChatPort = requireChatPort();
  const count: number = await port.countBranches(parentMessageId);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('count', count);
  return payload;
}

async function runProviderList(params: BusMap): Promise<BusMap> {
  const providers: AiProviderProfile[] = await AppModule.aiProfileRepository.observeProviders();
  const rows: Array<Object> = [];
  for (let i = 0; i < providers.length; i++) {
    rows.push(providerRow(providers[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runModelList(params: BusMap): Promise<BusMap> {
  const providerId: string = paramString(params, 'providerId') ?? '';
  if (providerId === '') {
    throw new Error('ai.profile.models 需要 providerId');
  }
  const models: AiModelProfile[] = await AppModule.aiProfile.getModelsByProvider(providerId);
  const rows: Array<Object> = [];
  for (let i = 0; i < models.length; i++) {
    rows.push(modelRow(models[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

/** 默认对话模型（同 AiChatPorts.defaultModel 注释：上游 getTaskPreset(CHAT).model；未配置返回 null）。 */
async function runModelDefault(): Promise<BusMap | null> {
  const preset: AiTaskPresetConfig | null =
    await AppModule.aiProfileRepository.getTaskPreset(AiTaskType.CHAT);
  if (preset === null) {
    return null;
  }
  const model: AiModelProfile | null = await AppModule.aiProfile.getModel(preset.model.id);
  if (model === null) {
    return null;
  }
  const provider: AiProviderProfile | null = await AppModule.aiProfile.getProvider(model.providerId);
  if (provider === null) {
    return null;
  }
  return modelSelectionRow(new AiModelSelection(provider, model));
}

class ConversationListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runConversationList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ConversationGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runConversationGet(params).then((payload: BusMap | null): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class MessageListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runMessageList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class BranchCountHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBranchCount(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ProviderListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runProviderList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ModelListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runModelList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ModelDefaultHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runModelDefault().then((payload: BusMap | null): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function aiMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'ai.conversation.list', params: 'limit:int?, cursor:string?', returns: 'object(items:AiChatConversation[],total,nextCursor)', handler: new ConversationListHandler() },
    { name: 'ai.conversation.get', params: 'id:string', returns: 'AiChatConversation|null', handler: new ConversationGetHandler() },
    { name: 'ai.message.list', params: 'conversationId:string, limit:int?, cursor:string?', returns: 'object(items:AiChatMessage[],total,nextCursor)', handler: new MessageListHandler() },
    { name: 'ai.branch.count', params: 'parentMessageId:string', returns: 'object(count)', handler: new BranchCountHandler() },
    { name: 'ai.profile.providers', params: 'limit:int?, cursor:string?', returns: 'object(items:AiProviderProfile[],total,nextCursor)', handler: new ProviderListHandler() },
    { name: 'ai.profile.models', params: 'providerId:string, limit:int?, cursor:string?', returns: 'object(items:AiModelProfile[],total,nextCursor)', handler: new ModelListHandler() },
    { name: 'ai.model.default', params: '', returns: 'AiModelSelection|null', handler: new ModelDefaultHandler() }
  ];
}
