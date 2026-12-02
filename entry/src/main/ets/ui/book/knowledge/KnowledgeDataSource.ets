import { AppModule } from '../../../di/AppModule';
import { BookKnowledgeRepository } from '../../../data/repository/BookKnowledgeRepository';
import { BookCharacterEvent } from '../../../data/entities/BookCharacterEvent';
import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { BookCharacterRelation } from '../../../data/entities/BookCharacterRelation';
import { BookKnowledgeEntry } from '../../../data/entities/BookKnowledgeEntry';
import { BookOutlineNode } from '../../../data/entities/BookOutlineNode';
import { coerceLimit } from './KnowledgeModels';

/**
 * 知识模块的数据端口 + 实现。
 *
 * 上游这一层是 data/repository/BookKnowledgeRepository.kt（142 行）+ domain/gateway/BookKnowledgeGateway.kt（73 行）。
 * 产品已有 1:1 仓储 data/repository/BookKnowledgeRepository.ets；本文件只剩端口适配：
 *   - 读参数先 trim；
 *   - limit 按上游 repository 夹取：搜索人物 1..30、人物档案 1..500、事件/关系/知识/大纲 1..80、全书关系 1..200；
 *   - 可空过滤参数（characterId / maxChapterIndex / type / chapterIndex / nodeType）用 null 表示"不限"，
 *     与上游 gateway 的签名一致。
 *
 * 装配：di/AppModule 已提供 bookKnowledgeRepository getter（BookKnowledgeRepository，1:1 上游实现），
 * 这里只做端口适配与参数夹取，取数一律走该仓储，UI 不再直连 BookKnowledgeDao。
 *
 * 类型断言说明（3 处 as）：data/BookKnowledgeDao 把 characterId / maxChapterIndex / type / chapterIndex
 * 声明成了非空类型，而 SQL 是 "? is null or ..."（上游语义就要 null 表示不限）。下面用
 * "值 as string" / "值 as number" 把 null 传下去；断言只在类型层，运行期还是 null。
 * data 层把参数改成可空后，这三处断言可以直接删掉（行为不变）。
 */
export interface BookKnowledgeSource {
  searchCharacterProfiles(bookUrl: string, query: string, limit: number): Promise<BookCharacterProfile[]>;

  getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]>;

  getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null>;

  getCharacterEvents(bookUrl: string, characterId: string | null, maxChapterIndex: number | null,
    limit: number): Promise<BookCharacterEvent[]>;

  getCharacterRelations(bookUrl: string, characterId: string, limit: number): Promise<BookCharacterRelation[]>;

  getBookCharacterRelations(bookUrl: string, limit: number): Promise<BookCharacterRelation[]>;

  searchKnowledgeEntries(bookUrl: string, query: string, type: string | null,
    chapterIndex: number | null, limit: number): Promise<BookKnowledgeEntry[]>;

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

/** 上游 BookKnowledgeRepository.MAX_CHARACTER_PROFILES */
export const MAX_CHARACTER_PROFILES: number = 500;

export class KnowledgeDaoSource implements BookKnowledgeSource {
  private requireRepository(): BookKnowledgeRepository {
    return AppModule.bookKnowledgeRepository;
  }

  async searchCharacterProfiles(bookUrl: string, query: string, limit: number): Promise<BookCharacterProfile[]> {
    return this.requireRepository().searchCharacterProfiles(bookUrl, query.trim(), coerceLimit(limit, 1, 30));
  }

  async getCharacterProfiles(bookUrl: string, limit: number): Promise<BookCharacterProfile[]> {
    // 上游注释：上限只兜住没边界的调用方，不能把 120~500 的量砍到 80
    return this.requireRepository().getCharacterProfiles(bookUrl, coerceLimit(limit, 1, MAX_CHARACTER_PROFILES));
  }

  async getCharacterProfile(bookUrl: string, idOrName: string): Promise<BookCharacterProfile | null> {
    return this.requireRepository().getCharacterProfile(bookUrl, idOrName.trim());
  }

  async getCharacterEvents(bookUrl: string, characterId: string | null, maxChapterIndex: number | null,
    limit: number): Promise<BookCharacterEvent[]> {
    return this.requireRepository().getCharacterEvents(bookUrl, characterId as string,
      maxChapterIndex as number, coerceLimit(limit, 1, 80));
  }

  async getCharacterRelations(bookUrl: string, characterId: string,
    limit: number): Promise<BookCharacterRelation[]> {
    return this.requireRepository().getCharacterRelations(bookUrl, characterId, coerceLimit(limit, 1, 80));
  }

  async getBookCharacterRelations(bookUrl: string, limit: number): Promise<BookCharacterRelation[]> {
    return this.requireRepository().getBookCharacterRelations(bookUrl, coerceLimit(limit, 1, 200));
  }

  async searchKnowledgeEntries(bookUrl: string, query: string, type: string | null,
    chapterIndex: number | null, limit: number): Promise<BookKnowledgeEntry[]> {
    const trimmedType: string = type === null ? '' : type.trim();
    const typeArg: string | null = trimmedType.length === 0 ? null : trimmedType;
    return this.requireRepository().searchKnowledgeEntries(bookUrl, query.trim(), typeArg as string,
      chapterIndex as number, coerceLimit(limit, 1, 80));
  }

  async getOutlineNodes(bookUrl: string, chapterIndex: number | null, nodeType: string | null,
    limit: number): Promise<BookOutlineNode[]> {
    const trimmedType: string = nodeType === null ? '' : nodeType.trim();
    const typeArg: string | null = trimmedType.length === 0 ? null : trimmedType;
    return this.requireRepository().getOutlineNodes(bookUrl, chapterIndex as number, typeArg as string,
      coerceLimit(limit, 1, 80));
  }

  async upsertCharacterProfile(profile: BookCharacterProfile): Promise<void> {
    await this.requireRepository().upsertCharacterProfile(profile);
  }

  async upsertCharacterEvent(event: BookCharacterEvent): Promise<void> {
    await this.requireRepository().upsertCharacterEvent(event);
  }

  async upsertCharacterRelation(relation: BookCharacterRelation): Promise<void> {
    await this.requireRepository().upsertCharacterRelation(relation);
  }

  async upsertKnowledgeEntry(entry: BookKnowledgeEntry): Promise<void> {
    await this.requireRepository().upsertKnowledgeEntry(entry);
  }

  async upsertOutlineNode(node: BookOutlineNode): Promise<void> {
    await this.requireRepository().upsertOutlineNode(node);
  }

  async deleteCharacterProfile(bookUrl: string, characterId: string, deleteRelations: boolean,
    deleteEvents: boolean): Promise<void> {
    await this.requireRepository().deleteCharacterProfile(bookUrl, characterId, deleteRelations, deleteEvents);
  }

  async deleteCharacterRelation(relationId: string): Promise<void> {
    await this.requireRepository().deleteCharacterRelation(relationId);
  }

  async deleteKnowledgeEntry(entryId: string): Promise<void> {
    await this.requireRepository().deleteKnowledgeEntry(entryId);
  }
}
