import { TxtTocRule } from '../entities/TxtTocRule';

/**
 * TXT 分章规则存储契约 —— 上游 data/dao/TxtTocRuleDao.kt 的方法面（按本仓消费方法收敛）。
 * 实现：data/TxtTocRuleDaoImpl.ets。
 */
export interface TxtTocRuleDao {
  /** 上游 observeAll() / all：全部规则，按 serialNumber 升序 */
  flowAll(): Promise<TxtTocRule[]>;

  /** 上游 flowSearch(key)：名称 like '%key%'，按 serialNumber 升序 */
  flowSearch(key: string): Promise<TxtTocRule[]>;

  /** 上游 get(id)：按主键取单行，miss 返回 null */
  get(id: number): Promise<TxtTocRule | null>;

  /** 上游 insert(vararg rule)（本端单条，调用方自行循环） */
  insert(rule: TxtTocRule): Promise<void>;

  /** 上游 update(vararg rule)：整行 update（saveOrder 依赖它写 serialNumber） */
  update(rule: TxtTocRule): Promise<void>;

  /** 上游 count：SQL COUNT(*) */
  count(): Promise<number>;

  /** 只切开关，避免整行重写（上游 enableByIds 的等价定点更新） */
  setEnabled(id: number, enable: boolean): Promise<void>;

  /** 上游 delete(vararg rule)：按主键删 */
  delete(id: number): Promise<void>;

  /** 清空（备份恢复用） */
  deleteAll(): Promise<void>;
}
