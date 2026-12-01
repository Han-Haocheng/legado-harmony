/**
 * 搜索历史：上游 `SearchViewModel` 里 saveSearchKeyword / observeQueryHistory 的落库部分。
 *
 * 上游实现：data/dao/SearchKeywordDao.kt（search_keywords 表，word 主键 / usage / lastUseTime），
 * 但对外只经 data/repository/SearchRepository.kt 的 searchHistory / saveSearchKeyword /
 * deleteSearchKeyword / clearSearchKeywords（与 SearchViewModel 同一条链路）；本端同样只走仓储，不直连 DAO。
 *
 * 仓储不可用（探针/无数据库）时退化为进程内存储（和 1.0 时代的 SearchHistoryStore 一样只活在本次运行里），
 * 保证 UI 在离线场景也能跑。
 */
import { SearchKeyword } from '../../../data/entities/SearchKeyword';
import { SearchRepository } from '../../../data/repository/SearchRepository';
import { Logger } from '../../../utils/AppLog';

/** 历史上限：上游没有条数上限（表会一直长），本端按 UI 可读性截断到 30 条 */
const HISTORY_LIMIT: number = 30;

export class SearchHistoryStore {
  private readonly repository: SearchRepository | null;
  private memory: SearchKeyword[] = [];

  constructor(repository: SearchRepository | null) {
    this.repository = repository;
  }

  /** 上游 flowByTime：按 lastUseTime 倒序；仓储不可用时退回内存列表 */
  async all(): Promise<SearchKeyword[]> {
    if (this.repository === null) {
      return this.memory.slice(0, HISTORY_LIMIT);
    }
    try {
      const list: SearchKeyword[] = await this.repository.searchHistory('');
      return list.slice(0, HISTORY_LIMIT);
    } catch (err) {
      Logger.warn('搜索历史读取失败，暂用内存：' + String(err));
      return this.memory.slice(0, HISTORY_LIMIT);
    }
  }

  /** 上游 saveSearchKeyword：存在则 usage+1 + lastUseTime，否则插入（仓储内 upsert，同一张表） */
  async save(keyword: string): Promise<SearchKeyword[]> {
    const word: string = keyword.trim();
    if (word.length === 0) {
      return this.all();
    }
    if (this.repository === null) {
      this.memory = SearchHistoryStore.pushMemory(this.memory, word);
      return this.memory.slice();
    }
    try {
      await this.repository.saveSearchKeyword(word);
      return await this.all();
    } catch (err) {
      Logger.warn('搜索历史写入失败，暂用内存：' + String(err));
      this.memory = SearchHistoryStore.pushMemory(this.memory, word);
      return this.memory.slice();
    }
  }

  /** 上游 deleteSearchKeyword（按 word 主键删） */
  async remove(item: SearchKeyword): Promise<SearchKeyword[]> {
    if (this.repository === null) {
      const next: SearchKeyword[] = [];
      for (const entry of this.memory) {
        if (entry.word !== item.word) {
          next.push(entry);
        }
      }
      this.memory = next;
      return this.memory.slice();
    }
    try {
      await this.repository.deleteSearchKeyword(item);
      return await this.all();
    } catch (err) {
      Logger.warn('搜索历史删除失败：' + String(err));
      return await this.all();
    }
  }

  /** 上游 clearSearchKeywords（deleteAll） */
  async clear(): Promise<void> {
    if (this.repository === null) {
      this.memory = [];
      return;
    }
    try {
      await this.repository.clearSearchKeywords();
    } catch (err) {
      Logger.warn('搜索历史清空失败：' + String(err));
    }
    this.memory = [];
  }

  private static pushMemory(items: SearchKeyword[], word: string): SearchKeyword[] {
    const next: SearchKeyword[] = [];
    const item = new SearchKeyword();
    item.word = word;
    item.usage = 1;
    item.lastUseTime = Date.now();
    next.push(item);
    for (const entry of items) {
      if (entry.word !== word && next.length < HISTORY_LIMIT) {
        next.push(entry);
      }
    }
    return next;
  }
}
