/*
 * methods/KnowledgeMethods.ets —— 知识 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §知识（人物/事件/大纲/知识点））：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `knowledge.list` | `bookUrl:string, kind:string(knowledge/character/event), limit?,cursor?` | `{items:[按 kind 投影],total,nextCursor}` | `AppModule.bookKnowledgeRepository`：knowledge → `searchKnowledgeEntries(bookUrl,'',null,null,80)`；character → `getCharacterProfiles(bookUrl,500)`；event → `getCharacterEvents(bookUrl,null,null,80)`（同 `KnowledgeDataSource.ets` 端口代理的同一仓储） | `data/repository/BookKnowledgeRepository.kt:65-79`（searchKnowledgeEntries，limit 夹 1..80）/`:25-32`（getCharacterProfiles，1..MAX_CHARACTER_PROFILES=500）/`:41-48`（getCharacterEvents，1..80）+ `domain/gateway/BookKnowledgeGateway.kt:16-19`/`:26-31`/`:44-50` |
 *
 * 纯投影：只读知识库表，不写任何数据。kind 是 doc 列明的三值（knowledge/character/event），
 * 其它值 fail-closed 抛错（同批 1b `capsuleStyle.get` 口径）；未列出的 outline/relation 两类本轮不开放。
 * 上游仓储按各实体上限夹取（知识/事件 ≤80、人物 ≤500），本方法按该上限取全量再走统一分页信封：
 * 因此 `limit` 是分页页长（BusPage 默认 50 / 上限 200），`total` 是仓储上限内的实际行数。
 * 行投影为实体全字段：kind=knowledge → BookKnowledgeEntry；kind=character → BookCharacterProfile；
 * kind=event → BookCharacterEvent。
 *
 * ===== 批 3b 写路径 2 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `knowledge.save` | `entry:object（含 kind）` | `{saved}` | `data/repository/BookKnowledgeRepository.kt:95-117`（upsertCharacterProfile / upsertCharacterEvent / upsertCharacterRelation / upsertKnowledgeEntry / upsertOutlineNode 五实体）+ `domain/gateway/BookKnowledgeGateway.kt:59-63` + `ui/book/knowledge/BookKnowledgeDetailViewModel.kt:127-177`（title 非空 → upsertKnowledgeEntry）+ `BookCharacterDetailViewModel.kt:167-242`（name 非空 → upsertCharacterProfile）+ `BookEventDetailViewModel.kt:106-174`（content 非空 → upsertCharacterEvent）；doc 依据 `KnowledgeDataSource.ets:1-8` | `AppModule.bookKnowledgeRepository`（`BookKnowledgeRepository.ets:84-102` 五个 upsert；doc `KnowledgeDataSource.ets:48-56` 同端口） |
 * | `knowledge.delete` | `kind:string, id:string, bookUrl?:string, deleteRelations?:bool, deleteEvents?:bool` | `{removed}` | `data/repository/BookKnowledgeRepository.kt:119-136`（deleteCharacterProfile（含 relations/events 开关）/ deleteCharacterRelation / deleteKnowledgeEntry）+ `BookKnowledgeGateway.kt:64-72` + `BookKnowledgeDetailViewModel.kt:179-195` + `BookCharacterDetailViewModel.kt:244-269`；doc 依据 `KnowledgeDataSource.ets:1-8` | `AppModule.bookKnowledgeRepository.deleteKnowledgeEntry`（`BookKnowledgeRepository.ets:119-121`）/ `deleteCharacterRelation`（`:115-117`）/ `deleteCharacterProfile`（`:104-113`）+ `getCharacterProfile`（`:52-54`）；doc `kind,id` 口径外补可选 `bookUrl`（character 删除需要的键）与 `deleteRelations`/`deleteEvents`（同上游开关，缺省 false） |
 *
 * 批 3b 口径：`entry` 为整实体对象（缺字段取实体默认值，同上游 Gson 反序列化）；`kind` 五值 = knowledge / character / event / relation / outline
 * （五实体面，同上游 BookKnowledgeRepository 的五个 upsert；`knowledge.list` 只读开三值不在此扩）。`id` 缺省时生成 UUID（同上游 `Uuid.random().toString()`）。
 * 保存按上游 UI 收口值：知识标题去空白非空、人物名去空白非空、事件正文去空白非空、bookUrl 非空；`updatedAt` 恒为 now；
 * knowledge / relation 的 `removed` 恒 1（上游 gateway 删除方法返回 Unit，DAO 不回行数），character 先按 bookUrl+id 查存在性后给 0/1。
 * `kind=event` / `outline` 的删除上游 BookKnowledgeGateway 无对应方法，本片 fail-closed 抛错（见 PR 缺口）。
 */

import { util } from '@kit.ArkTS';
import { AppModule } from '../../di/AppModule';
import { BookKnowledgeRepository } from '../../data/repository/BookKnowledgeRepository';
import { BookCharacterEvent } from '../../data/entities/BookCharacterEvent';
import { BookCharacterProfile } from '../../data/entities/BookCharacterProfile';
import { BookCharacterRelation } from '../../data/entities/BookCharacterRelation';
import { BookKnowledgeEntry } from '../../data/entities/BookKnowledgeEntry';
import { BookOutlineNode } from '../../data/entities/BookOutlineNode';
import { asBusMap, arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramBool, paramInt, paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

/** 上游 repository 的两个上限（BookKnowledgeRepository.kt:31 getCharacterProfiles / :47 getCharacterEvents / :77 searchKnowledgeEntries 的 coerceIn 上界；人物上限走 MAX_CHARACTER_PROFILES=500） */
const KNOWLEDGE_LIMIT: number = 80;
const EVENT_LIMIT: number = 80;

function knowledgeEntryRow(entry: BookKnowledgeEntry): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', entry.id);
  row.set('bookUrl', entry.bookUrl);
  row.set('type', entry.type);
  row.set('title', entry.title);
  row.set('keywordsJson', entry.keywordsJson);
  row.set('content', entry.content);
  row.set('scopeStartChapter', entry.scopeStartChapter);
  row.set('scopeEndChapter', entry.scopeEndChapter);
  row.set('priority', entry.priority);
  row.set('source', entry.source);
  row.set('confidence', entry.confidence);
  row.set('evidenceJson', entry.evidenceJson);
  row.set('schemaVersion', entry.schemaVersion);
  row.set('createdAt', entry.createdAt);
  row.set('updatedAt', entry.updatedAt);
  return row;
}

function characterProfileRow(profile: BookCharacterProfile): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', profile.id);
  row.set('bookUrl', profile.bookUrl);
  row.set('name', profile.name);
  row.set('aliasesJson', profile.aliasesJson);
  row.set('avatarUri', profile.avatarUri);
  row.set('tagsJson', profile.tagsJson);
  row.set('role', profile.role);
  row.set('voiceGender', profile.voiceGender);
  row.set('voiceAgeBand', profile.voiceAgeBand);
  row.set('personality', profile.personality);
  row.set('summary', profile.summary);
  row.set('status', profile.status);
  row.set('source', profile.source);
  row.set('confidence', profile.confidence);
  row.set('schemaVersion', profile.schemaVersion);
  row.set('createdAt', profile.createdAt);
  row.set('updatedAt', profile.updatedAt);
  return row;
}

function characterEventRow(event: BookCharacterEvent): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', event.id);
  row.set('bookUrl', event.bookUrl);
  row.set('characterId', event.characterId);
  row.set('chapterIndex', event.chapterIndex);
  row.set('chapterTitle', event.chapterTitle);
  row.set('eventTimeText', event.eventTimeText);
  row.set('content', event.content);
  row.set('importance', event.importance);
  row.set('sourceTextHash', event.sourceTextHash);
  row.set('evidenceJson', event.evidenceJson);
  row.set('source', event.source);
  row.set('confidence', event.confidence);
  row.set('schemaVersion', event.schemaVersion);
  row.set('createdAt', event.createdAt);
  row.set('updatedAt', event.updatedAt);
  return row;
}

async function runKnowledgeList(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('knowledge.list 需要 bookUrl');
  }
  const kind: string = paramString(params, 'kind') ?? '';
  if (kind !== 'knowledge' && kind !== 'character' && kind !== 'event') {
    throw new Error('knowledge.list 的 kind 只支持 knowledge/character/event：' + kind);
  }
  const repo: BookKnowledgeRepository = AppModule.bookKnowledgeRepository;
  const rows: Array<Object> = [];
  if (kind === 'character') {
    const profiles: BookCharacterProfile[] =
      await repo.getCharacterProfiles(bookUrl, BookKnowledgeRepository.MAX_CHARACTER_PROFILES);
    for (let i = 0; i < profiles.length; i++) {
      rows.push(characterProfileRow(profiles[i]));
    }
  } else if (kind === 'event') {
    const events: BookCharacterEvent[] = await repo.getCharacterEvents(bookUrl, null, null, EVENT_LIMIT);
    for (let i = 0; i < events.length; i++) {
      rows.push(characterEventRow(events[i]));
    }
  } else {
    const entries: BookKnowledgeEntry[] =
      await repo.searchKnowledgeEntries(bookUrl, '', null, null, KNOWLEDGE_LIMIT);
    for (let i = 0; i < entries.length; i++) {
      rows.push(knowledgeEntryRow(entries[i]));
    }
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

// ===== 批 3b：知识写路径 2 点（见文件头契约表）=====

function boolFieldOf(entry: BusMap, key: string, fallback: boolean): boolean {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: boolean | null = paramBool(entry, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要布尔值');
  }
  return value;
}

function intFieldOf(entry: BusMap, key: string, fallback: number): number {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: number | null = paramInt(entry, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return value;
}

function numberFieldOf(entry: BusMap, key: string, fallback: number): number {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: Object | null | undefined = entry.get(key);
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'number') {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  const parsed: number = value as number;
  if (!Number.isFinite(parsed)) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return parsed;
}

function stringFieldOf(entry: BusMap, key: string, fallback: string): string {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: string | null = paramString(entry, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要字符串');
  }
  return value;
}

function nullableIntFieldOf(entry: BusMap, key: string, fallback: number | null): number | null {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: Object | null | undefined = entry.get(key);
  if (value === undefined || value === null) {
    return null;
  }
  const parsed: number = Number(value);
  if (!Number.isFinite(parsed)) {
    throw new Error('字段 ' + key + ' 需要数字或 null');
  }
  return Math.trunc(parsed);
}

function nullableStringFieldOf(entry: BusMap, key: string, fallback: string | null): string | null {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: Object | null | undefined = entry.get(key);
  if (value === undefined) {
    return fallback;
  }
  if (value === null) {
    return null;
  }
  if (typeof value !== 'string') {
    throw new Error('字段 ' + key + ' 需要字符串或 null');
  }
  return value as string;
}

function knowledgeEntryOf(entry: BusMap, now: number): BookKnowledgeEntry {
  const row: BookKnowledgeEntry = new BookKnowledgeEntry();
  const id: string = stringFieldOf(entry, 'id', '');
  row.id = id.length > 0 ? id : util.generateRandomUUID(true);
  row.bookUrl = stringFieldOf(entry, 'bookUrl', row.bookUrl);
  row.type = stringFieldOf(entry, 'type', row.type);
  row.title = stringFieldOf(entry, 'title', row.title).trim();
  row.keywordsJson = stringFieldOf(entry, 'keywordsJson', row.keywordsJson);
  row.content = stringFieldOf(entry, 'content', row.content).trim();
  row.scopeStartChapter = nullableIntFieldOf(entry, 'scopeStartChapter', row.scopeStartChapter);
  row.scopeEndChapter = nullableIntFieldOf(entry, 'scopeEndChapter', row.scopeEndChapter);
  row.priority = intFieldOf(entry, 'priority', row.priority);
  row.source = stringFieldOf(entry, 'source', row.source);
  row.confidence = numberFieldOf(entry, 'confidence', row.confidence);
  row.evidenceJson = stringFieldOf(entry, 'evidenceJson', row.evidenceJson);
  row.schemaVersion = intFieldOf(entry, 'schemaVersion', row.schemaVersion);
  row.createdAt = intFieldOf(entry, 'createdAt', row.createdAt);
  row.updatedAt = now;
  if (row.bookUrl.trim().length === 0) {
    throw new Error('knowledge.save 需要 bookUrl');
  }
  if (row.title.length === 0) {
    throw new Error('知识条目标题不能为空');
  }
  return row;
}

function characterProfileOf(entry: BusMap, now: number): BookCharacterProfile {
  const row: BookCharacterProfile = new BookCharacterProfile();
  const id: string = stringFieldOf(entry, 'id', '');
  row.id = id.length > 0 ? id : util.generateRandomUUID(true);
  row.bookUrl = stringFieldOf(entry, 'bookUrl', row.bookUrl);
  row.name = stringFieldOf(entry, 'name', row.name).trim();
  row.aliasesJson = stringFieldOf(entry, 'aliasesJson', row.aliasesJson);
  const avatarRaw: string | null = nullableStringFieldOf(entry, 'avatarUri', row.avatarUri);
  row.avatarUri = avatarRaw === null || avatarRaw.trim().length === 0 ? null : avatarRaw.trim();
  row.tagsJson = stringFieldOf(entry, 'tagsJson', row.tagsJson);
  row.role = stringFieldOf(entry, 'role', row.role);
  row.voiceGender = stringFieldOf(entry, 'voiceGender', row.voiceGender);
  row.voiceAgeBand = stringFieldOf(entry, 'voiceAgeBand', row.voiceAgeBand);
  row.personality = stringFieldOf(entry, 'personality', row.personality).trim();
  row.summary = stringFieldOf(entry, 'summary', row.summary).trim();
  row.status = intFieldOf(entry, 'status', row.status);
  row.source = stringFieldOf(entry, 'source', row.source);
  row.confidence = numberFieldOf(entry, 'confidence', row.confidence);
  row.schemaVersion = intFieldOf(entry, 'schemaVersion', row.schemaVersion);
  row.createdAt = intFieldOf(entry, 'createdAt', row.createdAt);
  row.updatedAt = now;
  if (row.bookUrl.trim().length === 0) {
    throw new Error('knowledge.save 需要 bookUrl');
  }
  if (row.name.length === 0) {
    throw new Error('人物名称不能为空');
  }
  return row;
}

function characterEventOf(entry: BusMap, now: number): BookCharacterEvent {
  const row: BookCharacterEvent = new BookCharacterEvent();
  const id: string = stringFieldOf(entry, 'id', '');
  row.id = id.length > 0 ? id : util.generateRandomUUID(true);
  row.bookUrl = stringFieldOf(entry, 'bookUrl', row.bookUrl);
  row.characterId = stringFieldOf(entry, 'characterId', row.characterId);
  row.chapterIndex = nullableIntFieldOf(entry, 'chapterIndex', row.chapterIndex);
  row.chapterTitle = stringFieldOf(entry, 'chapterTitle', row.chapterTitle).trim();
  row.eventTimeText = stringFieldOf(entry, 'eventTimeText', row.eventTimeText).trim();
  row.content = stringFieldOf(entry, 'content', row.content).trim();
  row.importance = intFieldOf(entry, 'importance', row.importance);
  row.sourceTextHash = nullableStringFieldOf(entry, 'sourceTextHash', row.sourceTextHash);
  row.evidenceJson = stringFieldOf(entry, 'evidenceJson', row.evidenceJson);
  row.source = stringFieldOf(entry, 'source', row.source);
  row.confidence = numberFieldOf(entry, 'confidence', row.confidence);
  row.schemaVersion = intFieldOf(entry, 'schemaVersion', row.schemaVersion);
  row.createdAt = intFieldOf(entry, 'createdAt', row.createdAt);
  row.updatedAt = now;
  if (row.bookUrl.trim().length === 0) {
    throw new Error('knowledge.save 需要 bookUrl');
  }
  if (row.content.length === 0) {
    throw new Error('事件内容不能为空');
  }
  return row;
}

function characterRelationOf(entry: BusMap, now: number): BookCharacterRelation {
  const row: BookCharacterRelation = new BookCharacterRelation();
  const id: string = stringFieldOf(entry, 'id', '');
  row.id = id.length > 0 ? id : util.generateRandomUUID(true);
  row.bookUrl = stringFieldOf(entry, 'bookUrl', row.bookUrl);
  row.fromCharacterId = stringFieldOf(entry, 'fromCharacterId', row.fromCharacterId);
  row.toCharacterId = stringFieldOf(entry, 'toCharacterId', row.toCharacterId);
  row.relationType = stringFieldOf(entry, 'relationType', row.relationType);
  row.summary = stringFieldOf(entry, 'summary', row.summary);
  row.attitude = stringFieldOf(entry, 'attitude', row.attitude);
  row.evidenceJson = stringFieldOf(entry, 'evidenceJson', row.evidenceJson);
  row.chapterIndex = nullableIntFieldOf(entry, 'chapterIndex', row.chapterIndex);
  row.status = intFieldOf(entry, 'status', row.status);
  row.source = stringFieldOf(entry, 'source', row.source);
  row.confidence = numberFieldOf(entry, 'confidence', row.confidence);
  row.schemaVersion = intFieldOf(entry, 'schemaVersion', row.schemaVersion);
  row.createdAt = intFieldOf(entry, 'createdAt', row.createdAt);
  row.updatedAt = now;
  if (row.bookUrl.trim().length === 0) {
    throw new Error('knowledge.save 需要 bookUrl');
  }
  return row;
}

function outlineNodeOf(entry: BusMap, now: number): BookOutlineNode {
  const row: BookOutlineNode = new BookOutlineNode();
  const id: string = stringFieldOf(entry, 'id', '');
  row.id = id.length > 0 ? id : util.generateRandomUUID(true);
  row.bookUrl = stringFieldOf(entry, 'bookUrl', row.bookUrl);
  row.parentId = nullableStringFieldOf(entry, 'parentId', row.parentId);
  row.nodeType = stringFieldOf(entry, 'nodeType', row.nodeType);
  row.title = stringFieldOf(entry, 'title', row.title);
  row.summary = stringFieldOf(entry, 'summary', row.summary);
  row.startChapterIndex = nullableIntFieldOf(entry, 'startChapterIndex', row.startChapterIndex);
  row.endChapterIndex = nullableIntFieldOf(entry, 'endChapterIndex', row.endChapterIndex);
  row.order = intFieldOf(entry, 'order', row.order);
  row.source = stringFieldOf(entry, 'source', row.source);
  row.confidence = numberFieldOf(entry, 'confidence', row.confidence);
  row.schemaVersion = intFieldOf(entry, 'schemaVersion', row.schemaVersion);
  row.createdAt = intFieldOf(entry, 'createdAt', row.createdAt);
  row.updatedAt = now;
  if (row.bookUrl.trim().length === 0) {
    throw new Error('knowledge.save 需要 bookUrl');
  }
  return row;
}

/** knowledge.save（上游 BookKnowledgeRepository.kt:95-117 五 upsert；本端 AppModule.bookKnowledgeRepository 同五方法） */
async function runKnowledgeSave(params: BusMap): Promise<BusMap> {
  const entry: BusMap | null = asBusMap(params.get('entry'));
  if (entry === null) {
    throw new Error('knowledge.save 需要 entry 为 Map');
  }
  if (!entry.has('kind')) {
    throw new Error('knowledge.save 需要 entry.kind');
  }
  const kind: string = stringFieldOf(entry, 'kind', '');
  const repo: BookKnowledgeRepository = AppModule.bookKnowledgeRepository;
  const now: number = Date.now();
  if (kind === 'knowledge') {
    await repo.upsertKnowledgeEntry(knowledgeEntryOf(entry, now));
  } else if (kind === 'character') {
    await repo.upsertCharacterProfile(characterProfileOf(entry, now));
  } else if (kind === 'event') {
    await repo.upsertCharacterEvent(characterEventOf(entry, now));
  } else if (kind === 'relation') {
    await repo.upsertCharacterRelation(characterRelationOf(entry, now));
  } else if (kind === 'outline') {
    await repo.upsertOutlineNode(outlineNodeOf(entry, now));
  } else {
    throw new Error('knowledge.save 不支持的 kind：' + kind + '（应为 knowledge/character/event/relation/outline）');
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('saved', true);
  return payload;
}

/** knowledge.delete（上游 BookKnowledgeRepository.kt:119-136；event/outline 上游无删除方法 → fail-closed） */
async function runKnowledgeDelete(params: BusMap): Promise<BusMap> {
  const kind: string = paramString(params, 'kind') ?? '';
  const id: string = paramString(params, 'id') ?? '';
  if (kind === '') {
    throw new Error('knowledge.delete 需要 kind');
  }
  if (id === '') {
    throw new Error('knowledge.delete 需要 id');
  }
  const repo: BookKnowledgeRepository = AppModule.bookKnowledgeRepository;
  const payload: BusMap = new Map<string, Object | null>();
  if (kind === 'knowledge') {
    await repo.deleteKnowledgeEntry(id);
    payload.set('removed', 1);
    return payload;
  }
  if (kind === 'relation') {
    await repo.deleteCharacterRelation(id);
    payload.set('removed', 1);
    return payload;
  }
  if (kind === 'character') {
    const bookUrl: string = paramString(params, 'bookUrl') ?? '';
    if (bookUrl === '') {
      throw new Error('knowledge.delete（character）需要 bookUrl');
    }
    const existing: BookCharacterProfile | null = await repo.getCharacterProfile(bookUrl, id);
    if (existing === null) {
      payload.set('removed', 0);
      return payload;
    }
    const deleteRelations: boolean = paramBool(params, 'deleteRelations') ?? false;
    const deleteEvents: boolean = paramBool(params, 'deleteEvents') ?? false;
    await repo.deleteCharacterProfile(bookUrl, existing.id, deleteRelations, deleteEvents);
    payload.set('removed', 1);
    return payload;
  }
  throw new Error('knowledge.delete 不支持的 kind：' + kind
    + '（上游 BookKnowledgeGateway 仅提供 knowledge/character/relation 删除）');
}

class KnowledgeListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runKnowledgeList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** knowledge.save handler：entry 非 Map 走 BUS_BAD_REQUEST */
class KnowledgeSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('entry')) === null) {
      err('BUS_BAD_REQUEST', 'knowledge.save 需要 entry 为 Map', null);
      return;
    }
    runKnowledgeSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class KnowledgeDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runKnowledgeDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function knowledgeMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'knowledge.list', params: 'bookUrl:string, kind:string, limit:int?, cursor:string?', returns: 'object(items:BookKnowledgeEntry[],total,nextCursor)', handler: new KnowledgeListHandler() },
    { name: 'knowledge.save', params: 'entry:object', returns: 'object(saved)', handler: new KnowledgeSaveHandler() },
    { name: 'knowledge.delete', params: 'kind:string, id:string, bookUrl:string?, deleteRelations:bool?, deleteEvents:bool?', returns: 'object(removed)', handler: new KnowledgeDeleteHandler() }
  ];
}
