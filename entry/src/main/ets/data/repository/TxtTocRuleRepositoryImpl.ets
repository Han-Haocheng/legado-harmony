import { TxtTocRuleDao } from '../dao/TxtTocRuleDao';
import { TxtTocRule } from '../entities/TxtTocRule';
import { TxtTocRuleRepository } from './TxtTocRuleRepository';

/**
 * TxtTocRuleRepositoryImpl —— 上游 data/repository/TxtTocRuleRepository.kt（56 行）的产品落地。
 * 契约：TxtTocRuleRepository.ets；DAO 面：data/dao/TxtTocRuleDao.ets（2026-12-12 补 flowSearch/get/update/count）。
 *
 * 1:1 口径：12 个方法名/参数顺序与上游逐条对齐；此前 5 个 TODO（flowSearch/update/findById/
 * saveOrder/count）随 DAO 补面全部收口。
 * 形态差异（唯一允许）：Flow → Promise；vararg → 数组；Collection<Long> → number[]。
 */
export class TxtTocRuleRepositoryImpl implements TxtTocRuleRepository {
  private readonly dao: TxtTocRuleDao;

  constructor(dao: TxtTocRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<TxtTocRule>>（dao.observeAll） */
  async flowAll(): Promise<TxtTocRule[]> {
    return await this.dao.flowAll();
  }

  /** 上游 fun flowSearch(key): Flow<List<TxtTocRule>> */
  async flowSearch(key: string): Promise<TxtTocRule[]> {
    return await this.dao.flowSearch(key);
  }

  /** 上游 suspend fun insert(vararg rules)：vararg → 逐条 */
  async insert(rules: TxtTocRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.insert(rules[i]);
    }
  }

  /** 上游 suspend fun update(vararg rules)：vararg → 逐条整行 update */
  async update(rules: TxtTocRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.update(rules[i]);
    }
  }

  /** 上游 suspend fun delete(vararg rules)：@Delete 按主键删 → 逐条 dao.delete(id) */
  async delete(rules: TxtTocRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.delete(rules[i].id);
    }
  }

  /** 上游 suspend fun findById(id): TxtTocRule? */
  async findById(id: number): Promise<TxtTocRule | null> {
    return await this.dao.get(id);
  }

  /** 上游 suspend fun deleteByIds(ids: Collection<Long>)（getByIds → @Delete；本端等价逐条按 id 删） */
  async deleteByIds(ids: number[]): Promise<void> {
    for (let i: number = 0; i < ids.length; i++) {
      await this.dao.delete(ids[i]);
    }
  }

  /** 上游 suspend fun enableByIds(ids, enable)（getByIds → copy(enable) → update；本端等价定点改 enable 位） */
  async enableByIds(ids: number[], enable: boolean): Promise<void> {
    for (let i: number = 0; i < ids.length; i++) {
      await this.dao.setEnabled(ids[i], enable);
    }
  }

  /** 上游 suspend fun saveOrder(rules)：serialNumber = 下标 + 1 后整批 update（会改动入参，与上游一致） */
  async saveOrder(rules: TxtTocRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      rules[i].serialNumber = i + 1;
    }
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.update(rules[i]);
    }
  }

  /** 上游 fun all(): List<TxtTocRule>（dao.all） */
  async all(): Promise<TxtTocRule[]> {
    return await this.dao.flowAll();
  }

  /** 上游 fun enabled(): List<TxtTocRule>（dao.enabled；本端按同一谓词过滤全量，结果集等价） */
  async enabled(): Promise<TxtTocRule[]> {
    const rows: TxtTocRule[] = await this.dao.flowAll();
    return rows.filter((rule: TxtTocRule) => rule.enable);
  }

  /** 上游 fun count(): Int（dao.count，SQL COUNT(*)） */
  async count(): Promise<number> {
    return await this.dao.count();
  }
}
