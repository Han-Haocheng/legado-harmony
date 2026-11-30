import { BookCharacterEvent } from '../../data/entities/BookCharacterEvent';
import { BookCharacterProfile } from '../../data/entities/BookCharacterProfile';
import { BookCharacterRelation } from '../../data/entities/BookCharacterRelation';
import { BookKnowledgeEntry } from '../../data/entities/BookKnowledgeEntry';
import { BookOutlineNode } from '../../data/entities/BookOutlineNode';

/**
 * BookKnowledgeGateway —— 上游 domain/gateway/BookKnowledgeGateway.kt（73 行）的产品接口。
 *
 * 上游是 suspend 接口，本端统一 Promise（与 data/dao/BookKnowledgeDao 一致）。
 * 可空参数沿用上游语义：null = 「不限」（SQL 里是 `? is null or ...`）。
 * 实现：data/repository/BookKnowledgeRepository.ets（1:1 上游 data/repository/BookKnowledgeRepository.kt）。
 */
export interface BookKnowledgeGateway {
  searchCharacterProfiles(bookUrl: string, query: string, limit: number): Promise<BookCharacterProfile[]>;

  getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]>;

  getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null>;

  getCharacterEvents(bookUrl: string, characterId: string | null, maxChapterIndex: number | null,
    limit: number): Promise<BookCharacterEvent[]>;

  getCharacterRelations(bookUrl: string, characterId: string, limit: number): Promise<BookCharacterRelation[]>;

  getBookCharacterRelations(bookUrl: string, limit: number): Promise<BookCharacterRelation[]>;

  searchKnowledgeEntries(bookUrl: string, query: string, type: string | null, chapterIndex: number | null,
    limit: number): Promise<BookKnowledgeEntry[]>;

  getOutlineNodes(bookUrl: string, chapterIndex: number | null, nodeType: string | null,
    limit: number): Promise<BookOutlineNode[]>;

  upsertCharacterProfile(profile: BookCharacterProfile): Promise<void>;

  upsertCharacterEvent(event: BookCharacterEvent): Promise<void>;

  upsertCharacterRelation(relation: BookCharacterRelation): Promise<void>;

  upsertKnowledgeEntry(entry: BookKnowledgeEntry): Promise<void>;

  upsertOutlineNode(node: BookOutlineNode): Promise<void>;

  deleteCharacterProfile(bookUrl: string, characterId: string, deleteRelations: boolean,
    deleteEvents: boolean): Promise<void>;

  deleteCharacterRelation(relationId: string): Promise<void>;

  deleteKnowledgeEntry(entryId: string): Promise<void>;
}
