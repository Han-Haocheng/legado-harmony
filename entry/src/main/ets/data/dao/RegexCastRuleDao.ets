import { RegexCastGroup } from '../entities/RegexCastGroup';
import { RegexCastRule } from '../entities/RegexCastRule';

/**
 * RegexCastRuleDao 存储契约 —— 上游 data/dao/RegexCastRuleDao.kt（16 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface RegexCastRuleDao {
  /** 上游 Query：SELECT * FROM regex_cast_rules ORDER BY `order` ASC, id ASC；返回 List<RegexCastRule> */
  all(): Promise<RegexCastRule[]>;
  /** 上游 Query：SELECT * FROM regex_cast_rules WHERE enabled = 1 AND (scope IS NULL OR scope = '' OR scope LIKE '%' || :name || '%' OR scope LIKE '%' || :origin || '%') AND (excludeScope IS NULL OR excludeScope = '' OR (excludeScope NOT LIKE '%' || :name || '%' AND excludeScope NOT LIKE '%' || :origin || '%')) ORDER BY `order` ASC, id ASC；返回 List<RegexCastRule> */
  findEnabledForBook(name: string, origin: string): Promise<RegexCastRule[]>;
  /** 上游 Insert；返回 Long */
  insert(rule: RegexCastRule): Promise<number>;
  /** 上游 Update；返回 Unit */
  update(rule: RegexCastRule): Promise<void>;
  /** 上游 Update；返回 Unit */
  updateRules(rules: RegexCastRule[]): Promise<void>;
  /** 上游 Delete；返回 Unit */
  delete(rule: RegexCastRule): Promise<void>;
  /** 上游 Query：UPDATE regex_cast_rules SET enabled = :enabled WHERE id = :id；返回 Unit */
  setEnabled(id: number, enabled: boolean): Promise<void>;
  /** 上游 Query：SELECT * FROM regex_cast_groups ORDER BY `order` ASC, name COLLATE NOCASE；返回 List<RegexCastGroup> */
  getGroups(): Promise<RegexCastGroup[]>;
  /** 上游 Query：SELECT * FROM regex_cast_groups WHERE id = :id；返回 RegexCastGroup? */
  getGroup(id: string): Promise<RegexCastGroup | null>;
  /** 上游 Query：SELECT * FROM regex_cast_groups WHERE parentId = :parentId AND name = :name LIMIT 1；返回 RegexCastGroup? */
  getGroupByName(parentId: string, name: string): Promise<RegexCastGroup | null>;
  /** 上游 Insert；返回 Unit */
  insertGroup(group: RegexCastGroup): Promise<void>;
  /** 上游 Update；返回 Unit */
  updateGroups(groups: RegexCastGroup[]): Promise<void>;
  /** 上游 Query：UPDATE regex_cast_groups SET enabled = :enabled WHERE id = :id；返回 Unit */
  setGroupEnabled(id: string, enabled: boolean): Promise<void>;
  /** 上游 Query：DELETE FROM regex_cast_groups WHERE id = :id；返回 Unit */
  deleteGroupById(id: string): Promise<void>;
  /** 上游 Query：UPDATE regex_cast_rules SET groupId = :to WHERE groupId = :from；返回 Unit */
  moveRulesOutOfGroup(from: string, to: string): Promise<void>;
  /** 上游 Query：UPDATE regex_cast_groups SET parentId = :to WHERE parentId = :from；返回 Unit */
  moveChildGroupsOutOfGroup(from: string, to: string): Promise<void>;
}
