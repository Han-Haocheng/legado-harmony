import { ReplaceRule } from '../entities/ReplaceRule';

/**
 * 替换净化规则存储契约（上游 data/dao/ReplaceRuleDao.kt）。实现见 data/ReplaceRuleDaoImpl.ets。
 *
 * 命名对齐上游：getAll（上游是 flowAll 的同步投影）、insert、update、delete、setEnabled（上游 updateEnabled）。
 * 上游的 getByGroup / findEnabledByTitleScope / findEnabledByContentScope 属范围查询，留批 4（要落 DAO 层）。
 */
export interface ReplaceRuleDao {
  /** 全部规则，按 sort_order 升序 */
  getAll(): Promise<ReplaceRule[]>;

  /** 清空（恢复备份用） */
  deleteAll(): Promise<void>;

  /** 新增，返回 rowid */
  insert(rule: ReplaceRule): Promise<number>;

  update(rule: ReplaceRule): Promise<void>;

  delete(id: number): Promise<void>;

  setEnabled(id: number, enabled: boolean): Promise<void>;
}
