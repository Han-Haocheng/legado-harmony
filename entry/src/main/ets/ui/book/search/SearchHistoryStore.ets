/**
 * 搜索历史：上游 `SearchViewModel` 里 saveSearchKeyword / observeQueryHistory 的落库部分。
 *
 * 上游实现：data/dao/SearchKeywordDao.kt（search_keywords 表，word 主键 / usage / lastUseTime），
 * 仓储每次搜索前 saveSearchKeyword(keyword)：已存在则 usage+1、lastUseTime=now，否则插入。
 *
 * 本端直接用 data/SearchKeywordDaoImpl（同一张表、同一组 SQL）；DAO 由宿主注入，
 * 未注入时退化为进程内存储（和 1.0 时代的 SearchHistoryStore 一样只活在本次运行里），
 * 保证 UI 在没有数据库的离线场景（探针/预览）也能跑。
 */
import { SearchKeyword } from '../../../data/entities/SearchKeyword';
import { SearchKeywordDao } from '../../../data/dao/SearchKeywordDao';
import { Logger } from '../../../utils/AppLog';

/** 历史上限：上游没有条数上限（表会一直长），本端按 UI 可读性截断到 30 条 */
const HISTORY_LIMIT: number = 30;

export class SearchHistoryStore {
  private readonly dao: SearchKeywordDao | null;
  private memory: SearchKeyword[] = [];

  constructor(dao: SearchKeywordDao | null) {
    this.dao = dao;
  }

  /** 上游 flowByTime：按 lastUseTime 倒序；数据库不可用时退回内存列表 */
  async all(): Promise<SearchKeyword[]> {
    if (this.dao === null) {
      return this.memory.slice(0, HISTORY_LIMIT);
    }
    try {
      const list: SearchKeyword[] = await this.dao.flowByTime();
      return list.slice(0, HISTORY_LIMIT);
    } catch (err) {
      Logger.warn('搜索历史读取失败，暂用内存：' + String(err));
      return this.memory.slice(0, HISTORY_LIMIT);
    }
  }

  /** 上游 saveSearchKeyword：存在则 usage+1 + lastUseTime，否则插入 */
  async save(keyword: string): Promise<SearchKeyword[]> {
    const word: string = keyword.trim();
    if (word.length === 0) {
      return this.all();
    }
    if (this.dao === null) {
      this.memory = SearchHistoryStore.pushMemory(this.memory, word);
      return this.memory.slice();
    }
    try {
      const existing: SearchKeyword | null = await this.dao.get(word);
      if (existing === null) {
        const item = new SearchKeyword();
        item.word = word;
        item.usage = 1;
        item.lastUseTime = Date.now();
        await this.dao.insert(item);
      } else {
        existing.usage = existing.usage + 1;
        existing.lastUseTime = Date.now();
        await this.dao.update(existing);
      }
      return await this.all();
    } catch (err) {
      Logger.warn('搜索历史写入失败，暂用内存：' + String(err));
      this.memory = SearchHistoryStore.pushMemory(this.memory, word);
      return this.memory.slice();
    }
  }

  async remove(item: SearchKeyword): Promise<SearchKeyword[]> {
    if (this.dao === null) {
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
      await this.dao.delete(item);
      return await this.all();
    } catch (err) {
      Logger.warn('搜索历史删除失败：' + String(err));
      return await this.all();
    }
  }

  async clear(): Promise<void> {
    if (this.dao === null) {
      this.memory = [];
      return;
    }
    try {
      await this.dao.deleteAll();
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
