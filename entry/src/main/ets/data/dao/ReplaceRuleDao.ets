import { ReplaceRule } from '../entities/ReplaceRule';

/**
 * 替换净化规则存储契约。实现见 data/ReplaceRuleRepositoryImpl.ets。
 */
export interface ReplaceRuleRepository {
  /** 全部规则，按 sort_order 升序 */
  queryAll(): Promise<ReplaceRule[]>;

  /** 清空（恢复备份用） */
  deleteAll(): Promise<void>;

  /** 新增，返回 rowid */
  insert(rule: ReplaceRule): Promise<number>;

  update(rule: ReplaceRule): Promise<void>;

  delete(id: number): Promise<void>;

  setEnabled(id: number, enabled: boolean): Promise<void>;
}
