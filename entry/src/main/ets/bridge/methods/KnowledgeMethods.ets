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
 */

import { AppModule } from '../../di/AppModule';
import { BookKnowledgeRepository } from '../../data/repository/BookKnowledgeRepository';
import { BookCharacterEvent } from '../../data/entities/BookCharacterEvent';
import { BookCharacterProfile } from '../../data/entities/BookCharacterProfile';
import { BookKnowledgeEntry } from '../../data/entities/BookKnowledgeEntry';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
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

class KnowledgeListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runKnowledgeList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function knowledgeMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'knowledge.list', params: 'bookUrl:string, kind:string, limit:int?, cursor:string?', returns: 'object(items:BookKnowledgeEntry[],total,nextCursor)', handler: new KnowledgeListHandler() }
  ];
}
