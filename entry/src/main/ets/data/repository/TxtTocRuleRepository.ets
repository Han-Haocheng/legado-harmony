import { TxtTocRuleDao } from '../dao/TxtTocRuleDao';
import { TxtTocRule } from '../entities/TxtTocRule';

/**
 * 上游 data/repository/TxtTocRuleRepository.kt（56 行）—— TXT 目录规则仓储。
 * Flow → Promise；withContext(Dispatchers.IO) → 直接 await；vararg → 数组；Collection<Long> → number[]。
 *
 * 本端 TxtTocRuleDao 只有 5 个方法（queryAll / insert / setEnabled / delete / deleteAll），
 * 上游用到的 flowSearch / update(entity) / getByIds / all 属性 / enabled 属性 / count 属性都没有对应物，
 * 按「缺依赖留 TODO、不伪造」处理（下面逐个方法注记）。
 *
 * 映射说明：
 *   - flowAll(): Flow<List<TxtTocRule>> → queryAll()：本端 DAO 只有全量查询，语义等价（上游 observeAll 只是可订阅）。
 *   - all(): List<TxtTocRule>（dao.all）→ queryAll()。
 *   - enabled()（dao.enabled）→ queryAll() 后按 enable 过滤：上游是 SQL where enable = 1，本端 DAO 无该查询，
 *     过滤结果集完全等价（规则表很小，不涉分页）。
 *   - delete(vararg rules) / deleteByIds(ids) → 逐条 dao.delete(id)：上游 @Delete 按主键删，等价。
 *   - enableByIds(ids, enable) → 逐条 dao.setEnabled(id, enable)：上游是 getByIds → copy(enable) → update，
 *     最终写入同样是「按 id 改 enable 位」，本端有现成的定点更新，不必先读后整行写。
 */
export class TxtTocRuleRepository {
  private readonly dao: TxtTocRuleDao;

  constructor(dao: TxtTocRuleDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<TxtTocRule>> */
  async flowAll(): Promise<TxtTocRule[]> {
    return this.dao.queryAll();
  }

  /*
   * TODO(缺 dao.flowSearch(key))：上游 fun flowSearch(key): Flow<List<TxtTocRule>> = dao.flowSearch(key)
   *   本端 TxtTocRuleDao 没有按关键字查询（名称/规则/示例的 like 搜索）。不在这里用 queryAll + 内存过滤代替：
   *   上游是 SQL like（大小写与通配符行为由 SQLite 决定），内存过滤会改变匹配语义。
   */

  /** 上游 suspend fun insert(vararg rules) */
  async insert(rules: TxtTocRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.insert(rules[i]);
    }
  }

  /*
   * TODO(缺 dao.update(rule))：上游 suspend fun update(vararg rules) = dao.update(*rules)
   *   本端 TxtTocRuleDao 没有整行 update（只有 setEnabled）。saveOrder 也依赖它，见下。
   */

  /** 上游 suspend fun delete(vararg rules) */
  async delete(rules: TxtTocRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.dao.delete(rules[i].id);
    }
  }

  /*
   * TODO(缺 dao.get(id: Long))：上游 suspend fun findById(id): TxtTocRule? = dao.get(id)
   *   本端没有按主键取单行的查询。
   */

  /** 上游 suspend fun deleteByIds(ids: Collection<Long>)（getByIds → @Delete；本端等价为逐条按 id 删） */
  async deleteByIds(ids: number[]): Promise<void> {
    for (let i: number = 0; i < ids.length; i++) {
      await this.dao.delete(ids[i]);
    }
  }

  /** 上游 suspend fun enableByIds(ids, enable)（getByIds → copy(enable) → update；本端等价为定点改 enable 位） */
  async enableByIds(ids: number[], enable: boolean): Promise<void> {
    for (let i: number = 0; i < ids.length; i++) {
      await this.dao.setEnabled(ids[i], enable);
    }
  }

  /*
   * TODO(缺 dao.update(rule))：上游 suspend fun saveOrder(rules) = rules.forEachIndexed{ i, r -> r.serialNumber = i + 1 };
   *   dao.update(*rules)。serialNumber 是整行 update 的一部分，本端缺 update 入口，故整方法留空。
   */

  /** 上游 fun all(): List<TxtTocRule>（dao.all） */
  async all(): Promise<TxtTocRule[]> {
    return this.dao.queryAll();
  }

  /** 上游 fun enabled(): List<TxtTocRule>（dao.enabled，SQL where enable = 1；本端按同一谓词过滤全量） */
  async enabled(): Promise<TxtTocRule[]> {
    const rows: TxtTocRule[] = await this.dao.queryAll();
    return rows.filter((rule: TxtTocRule) => rule.enable);
  }

  /*
   * TODO(缺 dao.count)：上游 fun count(): Int = dao.count（SQL COUNT(*)）。
   *   不写成 queryAll().length：那是把整表读进内存，语义（SQL 计数）与成本都不同。
   */
}
