import { BookCharacterEvent } from '../entities/BookCharacterEvent';
import { BookCharacterProfile } from '../entities/BookCharacterProfile';
import { BookCharacterRelation } from '../entities/BookCharacterRelation';
import { BookKnowledgeEntry } from '../entities/BookKnowledgeEntry';
import { BookOutlineNode } from '../entities/BookOutlineNode';

/**
 * BookKnowledgeDao 存储契约 —— 上游 data/dao/BookKnowledgeDao.kt（18 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface BookKnowledgeDao {
  /** 上游 Query： select * from book_character_profiles where bookUrl = :bookUrl and status != ${BookCharacterProfile.STATUS_DELETED} and (:query = '' or name like '%' || :query || '%' or aliasesJson like '%' || :query || '%' or summary like '%' || :query || '%') order by updatedAt desc limit :limit ；返回 List<BookCharacterProfile> */
  searchCharacterProfiles(bookUrl: string, query: string, limit: number): Promise<BookCharacterProfile[]>;
  /** 上游 Query： select * from book_character_profiles where bookUrl = :bookUrl and status != ${BookCharacterProfile.STATUS_DELETED} order by updatedAt desc limit :limit ；返回 List<BookCharacterProfile> */
  getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]>;
  /** 上游 Query： select * from book_character_profiles where bookUrl = :bookUrl and status != ${BookCharacterProfile.STATUS_DELETED} and (id = :idOrName or name = :idOrName or aliasesJson like '%' || :idOrName || '%') order by updatedAt desc limit 1 ；返回 BookCharacterProfile? */
  getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null>;
  /** 上游 Query： select * from book_character_events where bookUrl = :bookUrl and (:characterId is null or characterId = :characterId) and (:maxChapterIndex is null or chapterIndex is null or chapterIndex <= :maxChapterIndex) order by coalesce(chapterIndex, 2147483647), importance desc, updatedAt desc limit :limit ；返回 List<BookCharacterEvent> */
  getCharacterEvents(bookUrl: string, characterId: string, maxChapterIndex: number, limit: number): Promise<BookCharacterEvent[]>;
  /** 上游 Query： select * from book_character_relations where bookUrl = :bookUrl and status != ${BookCharacterProfile.STATUS_DELETED} and (fromCharacterId = :characterId or toCharacterId = :characterId) order by updatedAt desc limit :limit ；返回 List<BookCharacterRelation> */
  getCharacterRelations(bookUrl: string, characterId: string, limit: number): Promise<BookCharacterRelation[]>;
  /** 上游 Query： select * from book_character_relations where bookUrl = :bookUrl and status != ${BookCharacterProfile.STATUS_DELETED} order by updatedAt desc limit :limit ；返回 List<BookCharacterRelation> */
  getBookCharacterRelations(bookUrl: string, limit: number): Promise<BookCharacterRelation[]>;
  /** 上游 Query： select * from book_knowledge_entries where bookUrl = :bookUrl and (:type is null or type = :type) and (:chapterIndex is null or (scopeStartChapter is null or scopeStartChapter <= :chapterIndex) and (scopeEndChapter is null or scopeEndChapter >= :chapterIndex)) and (:query = '' or title like '%' || :query || '%' or keywordsJson like '%' || :query || '%' or content like '%' || :query || '%') order by priority desc, updatedAt desc limit :limit ；返回 List<BookKnowledgeEntry> */
  searchKnowledgeEntries(bookUrl: string, query: string, type: string, chapterIndex: number, limit: number): Promise<BookKnowledgeEntry[]>;
  /** 上游 Query： select * from book_outline_nodes where bookUrl = :bookUrl and (:nodeType is null or nodeType = :nodeType) and (:chapterIndex is null or (startChapterIndex is null or startChapterIndex <= :chapterIndex) and (endChapterIndex is null or endChapterIndex >= :chapterIndex)) order by coalesce(startChapterIndex, -1), `order`, updatedAt desc limit :limit ；返回 List<BookOutlineNode> */
  getOutlineNodes(bookUrl: string, chapterIndex: number, nodeType: string, limit: number): Promise<BookOutlineNode[]>;
  /** 上游 Insert；返回 Unit */
  upsertCharacterProfile(profile: BookCharacterProfile): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertCharacterEvent(event: BookCharacterEvent): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertCharacterRelation(relation: BookCharacterRelation): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertKnowledgeEntry(entry: BookKnowledgeEntry): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertOutlineNode(node: BookOutlineNode): Promise<void>;
  /** 上游 Query：delete from book_character_profiles where bookUrl = :bookUrl and id = :characterId；返回 Unit */
  deleteCharacterProfile(bookUrl: string, characterId: string): Promise<void>;
  /** 上游 Query：update book_character_relations set status = ${BookCharacterProfile.STATUS_DELETED} where fromCharacterId = :characterId or toCharacterId = :characterId；返回 Unit */
  deleteRelationsForCharacter(characterId: string): Promise<void>;
  /** 上游 Query：delete from book_character_events where bookUrl = :bookUrl and characterId = :characterId；返回 Unit */
  deleteEventsForCharacter(bookUrl: string, characterId: string): Promise<void>;
  /** 上游 Query：delete from book_character_relations where id = :relationId；返回 Unit */
  deleteCharacterRelation(relationId: string): Promise<void>;
  /** 上游 Query：delete from book_knowledge_entries where id = :entryId；返回 Unit */
  deleteKnowledgeEntry(entryId: string): Promise<void>;
}
