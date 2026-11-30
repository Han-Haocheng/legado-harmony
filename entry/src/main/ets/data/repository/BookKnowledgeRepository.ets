import { BookKnowledgeDao } from '../dao/BookKnowledgeDao';
import { BookCharacterEvent } from '../entities/BookCharacterEvent';
import { BookCharacterProfile } from '../entities/BookCharacterProfile';
import { BookCharacterRelation } from '../entities/BookCharacterRelation';
import { BookKnowledgeEntry } from '../entities/BookKnowledgeEntry';
import { BookOutlineNode } from '../entities/BookOutlineNode';
import { BookKnowledgeGateway } from '../../domain/gateway/BookKnowledgeGateway';

/**
 * BookKnowledgeRepository —— 上游 data/repository/BookKnowledgeRepository.kt（143 行）的 1:1 落地。
 *
 * 语义只有两件：读参数先 trim、limit 按上游夹取（人物搜索 1..30、人物档案 1..500、
 * 事件/关系/知识/大纲 1..80、全书关系 1..200）；其余是薄转发。
 * 上游每个方法都包 withContext(Dispatchers.IO)；鸿蒙侧 DAO 本身是 Promise，不再套一层。
 *
 * 类型断言说明（3 处 as）：data/dao/BookKnowledgeDao 把 characterId / maxChapterIndex /
 * type / chapterIndex / nodeType 声明成了非空类型，而上游语义是 null 表示「不限」
 * （SQL 里就是 `? is null or ...`）。这里按现存 DAO 契约传参，断言只在类型层、运行期仍是 null；
 * data 层把参数改成可空之后这三处断言可以直接删掉（行为不变）。
 */
function coerceIn(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

/** 上游 `type?.trim()?.takeIf { it.isNotBlank() }` */
function nonBlankOrNull(value: string | null): string | null {
  if (value === null) {
    return null;
  }
  const trimmed: string = value.trim();
  return trimmed.length === 0 ? null : trimmed;
}

export class BookKnowledgeRepository implements BookKnowledgeGateway {
  /** 一本书的人物档案读取上限：与上游 `getCharacterProfiles(bookUrl, 500)` 那批调用方同一口径。 */
  static readonly MAX_CHARACTER_PROFILES: number = 500;

  private readonly dao: BookKnowledgeDao;

  constructor(dao: BookKnowledgeDao) {
    this.dao = dao;
  }

  async searchCharacterProfiles(bookUrl: string, query: string, limit: number): Promise<BookCharacterProfile[]> {
    return this.dao.searchCharacterProfiles(bookUrl, query.trim(), coerceIn(limit, 1, 30));
  }

  async getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]> {
    return this.dao.getCharacterProfiles(bookUrl, coerceIn(limit, 1, BookKnowledgeRepository.MAX_CHARACTER_PROFILES));
  }

  async getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null> {
    return this.dao.getCharacterProfile(bookUrl, idOrName.trim());
  }

  async getCharacterEvents(bookUrl: string, characterId: string | null, maxChapterIndex: number | null,
    limit: number): Promise<BookCharacterEvent[]> {
    // 断言只为对齐现存 DAO 的非空签名；null 在 SQL 层仍是「不限」。
    return this.dao.getCharacterEvents(bookUrl, characterId as string, maxChapterIndex as number,
      coerceIn(limit, 1, 80));
  }

  async getCharacterRelations(bookUrl: string, characterId: string,
    limit: number): Promise<BookCharacterRelation[]> {
    return this.dao.getCharacterRelations(bookUrl, characterId, coerceIn(limit, 1, 80));
  }

  async getBookCharacterRelations(bookUrl: string, limit: number): Promise<BookCharacterRelation[]> {
    return this.dao.getBookCharacterRelations(bookUrl, coerceIn(limit, 1, 200));
  }

  async searchKnowledgeEntries(bookUrl: string, query: string, type: string | null,
    chapterIndex: number | null, limit: number): Promise<BookKnowledgeEntry[]> {
    return this.dao.searchKnowledgeEntries(bookUrl, query.trim(), nonBlankOrNull(type) as string,
      chapterIndex as number, coerceIn(limit, 1, 80));
  }

  async getOutlineNodes(bookUrl: string, chapterIndex: number | null, nodeType: string | null,
    limit: number): Promise<BookOutlineNode[]> {
    return this.dao.getOutlineNodes(bookUrl, chapterIndex as number, nonBlankOrNull(nodeType) as string,
      coerceIn(limit, 1, 80));
  }

  async upsertCharacterProfile(profile: BookCharacterProfile): Promise<void> {
    await this.dao.upsertCharacterProfile(profile);
  }

  async upsertCharacterEvent(event: BookCharacterEvent): Promise<void> {
    await this.dao.upsertCharacterEvent(event);
  }

  async upsertCharacterRelation(relation: BookCharacterRelation): Promise<void> {
    await this.dao.upsertCharacterRelation(relation);
  }

  async upsertKnowledgeEntry(entry: BookKnowledgeEntry): Promise<void> {
    await this.dao.upsertKnowledgeEntry(entry);
  }

  async upsertOutlineNode(node: BookOutlineNode): Promise<void> {
    await this.dao.upsertOutlineNode(node);
  }

  async deleteCharacterProfile(bookUrl: string, characterId: string, deleteRelations: boolean,
    deleteEvents: boolean): Promise<void> {
    await this.dao.deleteCharacterProfile(bookUrl, characterId);
    if (deleteRelations) {
      await this.dao.deleteRelationsForCharacter(characterId);
    }
    if (deleteEvents) {
      await this.dao.deleteEventsForCharacter(bookUrl, characterId);
    }
  }

  async deleteCharacterRelation(relationId: string): Promise<void> {
    await this.dao.deleteCharacterRelation(relationId);
  }

  async deleteKnowledgeEntry(entryId: string): Promise<void> {
    await this.dao.deleteKnowledgeEntry(entryId);
  }
}
