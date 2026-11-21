import { RuleSub } from '../entities/RuleSub';

/**
 * RuleSubDao 存储契约 —— 上游 data/dao/RuleSubDao.kt（5 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface RuleSubDao {
  /** 上游 Query：select * from ruleSubs order by customOrder；返回 Flow<List<RuleSub>> */
  flowAll(): Promise<RuleSub[]>;
  /** 上游 Query：select * from ruleSubs where url = :url；返回 RuleSub? */
  findByUrl(url: string): Promise<RuleSub | null>;
  /** 上游 Insert；返回 Unit */
  insert(ruleSub: RuleSub): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(ruleSub: RuleSub): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(ruleSub: RuleSub): Promise<void>;
}
