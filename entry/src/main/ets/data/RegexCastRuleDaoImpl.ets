import { relationalStore } from '@kit.ArkData';
import { RegexCastGroup } from './entities/RegexCastGroup';
import { RegexCastRule } from './entities/RegexCastRule';
import { RegexCastRuleDao } from './dao/RegexCastRuleDao';

/**
 * RegexCastRuleDao 的 RDB 实现 —— 上游 data/dao/RegexCastRuleDao.kt 的 16 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class RegexCastRuleDaoImpl implements RegexCastRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async all(): Promise<RegexCastRule[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM regex_cast_rules ORDER BY `order` ASC, id ASC", []);
    try {
      const list: RegexCastRule[] = [];
      while (rs.goToNextRow()) {
        list.push(RegexCastRuleDaoImpl.read("RegexCastRule", rs) as RegexCastRule);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async findEnabledForBook(name: string, origin: string): Promise<RegexCastRule[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM regex_cast_rules WHERE enabled = 1 AND (scope IS NULL OR scope = '' OR scope LIKE '%' || ? || '%' OR scope LIKE '%' || ? || '%') AND (excludeScope IS NULL OR excludeScope = '' OR (excludeScope NOT LIKE '%' || ? || '%' AND excludeScope NOT LIKE '%' || ? || '%')) ORDER BY `order` ASC, id ASC", [name, origin]);
    try {
      const list: RegexCastRule[] = [];
      while (rs.goToNextRow()) {
        list.push(RegexCastRuleDaoImpl.read("RegexCastRule", rs) as RegexCastRule);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  /**
   * 上游 @Insert(onConflict = OnConflictStrategy.REPLACE) + @PrimaryKey(autoGenerate = true)：
   * Room KSP 生成的插入语句把主键写成 `nullif(?, 0)`（id=0 落 NULL 由 SQLite 发号，非 0 原样落库），
   * 返回新 rowid。不能把 0 直接写进 id 列：那会固定落 id=0，后续按 id=0 再 save 就顶掉同一行。
   */
  async insert(rule: RegexCastRule): Promise<number> {
    return RegexCastRuleDaoImpl.execRowId(this.store, "INSERT OR REPLACE INTO regex_cast_rules(id, name, pattern, useRegex, poolKind, poolId, itemId, voiceEffect, groupId, enabled, `order`, scope, excludeScope, createdAt, updatedAt) VALUES(nullif(?, 0),?,?,?,?,?,?,?,?,?,?,?,?,?,?)", RegexCastRuleDaoImpl.valuesRegexCastRule(rule));
  }

  async update(rule: RegexCastRule): Promise<void> {
    await this.store.executeSql("UPDATE regex_cast_rules SET name = ?, pattern = ?, useRegex = ?, poolKind = ?, poolId = ?, itemId = ?, voiceEffect = ?, groupId = ?, enabled = ?, `order` = ?, scope = ?, excludeScope = ?, createdAt = ?, updatedAt = ? WHERE id = ?", RegexCastRuleDaoImpl.setValuesRegexCastRule(rule));
  }

  async updateRules(rules: RegexCastRule[]): Promise<void> {
    // Room 对 @Update 的集合参数按行循环执行同一条 UPDATE；这里照此逐条绑定单行值。
    for (let i: number = 0; i < rules.length; i++) {
      await this.store.executeSql("UPDATE regex_cast_rules SET name = ?, pattern = ?, useRegex = ?, poolKind = ?, poolId = ?, itemId = ?, voiceEffect = ?, groupId = ?, enabled = ?, `order` = ?, scope = ?, excludeScope = ?, createdAt = ?, updatedAt = ? WHERE id = ?", RegexCastRuleDaoImpl.setValuesRegexCastRule(rules[i]));
    }
  }

  async delete(rule: RegexCastRule): Promise<void> {
    await this.store.executeSql("DELETE FROM regex_cast_rules WHERE id = ?", RegexCastRuleDaoImpl.pkValuesRegexCastRule(rule));
  }

  async setEnabled(id: number, enabled: boolean): Promise<void> {
    await this.store.executeSql("UPDATE regex_cast_rules SET enabled = ? WHERE id = ?", [enabled, id]);
  }

  async getGroups(): Promise<RegexCastGroup[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM regex_cast_groups ORDER BY `order` ASC, name COLLATE NOCASE", []);
    try {
      const list: RegexCastGroup[] = [];
      while (rs.goToNextRow()) {
        list.push(RegexCastRuleDaoImpl.read("RegexCastGroup", rs) as RegexCastGroup);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getGroup(id: string): Promise<RegexCastGroup | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM regex_cast_groups WHERE id = ?", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RegexCastRuleDaoImpl.read("RegexCastGroup", rs) as RegexCastGroup;
    } finally {
      rs.close();
    }
  }

  async getGroupByName(parentId: string, name: string): Promise<RegexCastGroup | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM regex_cast_groups WHERE parentId = ? AND name = ? LIMIT 1", [parentId, name]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return RegexCastRuleDaoImpl.read("RegexCastGroup", rs) as RegexCastGroup;
    } finally {
      rs.close();
    }
  }

  async insertGroup(group: RegexCastGroup): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO regex_cast_groups(id, name, parentId, `order`, enabled, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?)", RegexCastRuleDaoImpl.valuesRegexCastGroup(group));
  }

  async updateGroups(groups: RegexCastGroup[]): Promise<void> {
    // Room 对 @Update 的集合参数按行循环执行同一条 UPDATE；这里照此逐条绑定单行值。
    for (let i: number = 0; i < groups.length; i++) {
      await this.store.executeSql("UPDATE regex_cast_groups SET name = ?, parentId = ?, `order` = ?, enabled = ?, createdAt = ?, updatedAt = ? WHERE id = ?", RegexCastRuleDaoImpl.setValuesRegexCastGroup(groups[i]));
    }
  }

  async setGroupEnabled(id: string, enabled: boolean): Promise<void> {
    await this.store.executeSql("UPDATE regex_cast_groups SET enabled = ? WHERE id = ?", [enabled, id]);
  }

  async deleteGroupById(id: string): Promise<void> {
    await this.store.executeSql("DELETE FROM regex_cast_groups WHERE id = ?", [id]);
  }

  async moveRulesOutOfGroup(from: string, to: string): Promise<void> {
    await this.store.executeSql("UPDATE regex_cast_rules SET groupId = ? WHERE groupId = ?", [to, from]);
  }

  async moveChildGroupsOutOfGroup(from: string, to: string): Promise<void> {
    await this.store.executeSql("UPDATE regex_cast_groups SET parentId = ? WHERE parentId = ?", [to, from]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): RegexCastRule | RegexCastGroup {
    if (entity === "RegexCastGroup") {
      const m: RegexCastGroup = new RegexCastGroup();
      const i0: number = RegexCastRuleDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getString(i0);
      }
      const i1: number = RegexCastRuleDaoImpl.idx(rs, "name");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.name = rs.getString(i1);
      }
      const i2: number = RegexCastRuleDaoImpl.idx(rs, "parentId");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.parentId = rs.getString(i2);
      }
      const i3: number = RegexCastRuleDaoImpl.idx(rs, "order");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.order = rs.getLong(i3);
      }
      const i4: number = RegexCastRuleDaoImpl.idx(rs, "enabled");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.enabled = rs.getLong(i4) !== 0;
      }
      const i5: number = RegexCastRuleDaoImpl.idx(rs, "createdAt");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.createdAt = rs.getLong(i5);
      }
      const i6: number = RegexCastRuleDaoImpl.idx(rs, "updatedAt");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.updatedAt = rs.getLong(i6);
      }
      return m;
    }
    if (entity === "RegexCastRule") {
      const m: RegexCastRule = new RegexCastRule();
      const i0: number = RegexCastRuleDaoImpl.idx(rs, "id");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.id = rs.getLong(i0);
      }
      const i1: number = RegexCastRuleDaoImpl.idx(rs, "name");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.name = rs.getString(i1);
      }
      const i2: number = RegexCastRuleDaoImpl.idx(rs, "pattern");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.pattern = rs.getString(i2);
      }
      const i3: number = RegexCastRuleDaoImpl.idx(rs, "useRegex");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.useRegex = rs.getLong(i3) !== 0;
      }
      const i4: number = RegexCastRuleDaoImpl.idx(rs, "poolKind");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.poolKind = rs.getString(i4);
      }
      const i5: number = RegexCastRuleDaoImpl.idx(rs, "poolId");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.poolId = rs.getString(i5);
      }
      const i6: number = RegexCastRuleDaoImpl.idx(rs, "itemId");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.itemId = rs.getString(i6);
      }
      const i7: number = RegexCastRuleDaoImpl.idx(rs, "voiceEffect");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.voiceEffect = rs.getString(i7);
      }
      const i8: number = RegexCastRuleDaoImpl.idx(rs, "groupId");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.groupId = rs.getString(i8);
      }
      const i9: number = RegexCastRuleDaoImpl.idx(rs, "enabled");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.enabled = rs.getLong(i9) !== 0;
      }
      const i10: number = RegexCastRuleDaoImpl.idx(rs, "order");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.order = rs.getLong(i10);
      }
      const i11: number = RegexCastRuleDaoImpl.idx(rs, "scope");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.scope = rs.getString(i11);
      }
      const i12: number = RegexCastRuleDaoImpl.idx(rs, "excludeScope");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.excludeScope = rs.getString(i12);
      }
      const i13: number = RegexCastRuleDaoImpl.idx(rs, "createdAt");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.createdAt = rs.getLong(i13);
      }
      const i14: number = RegexCastRuleDaoImpl.idx(rs, "updatedAt");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.updatedAt = rs.getLong(i14);
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** RegexCastRule → 全列绑定值（boolean 落 1/0） */
  private static valuesRegexCastRule(m: RegexCastRule): relationalStore.ValueType[] {
    return [m.id, m.name, m.pattern, m.useRegex ? 1 : 0, m.poolKind, m.poolId, m.itemId, m.voiceEffect, m.groupId, m.enabled ? 1 : 0, m.order, m.scope, m.excludeScope, m.createdAt, m.updatedAt];
  }

  /** RegexCastRule → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesRegexCastRule(m: RegexCastRule): relationalStore.ValueType[] {
    return [m.name, m.pattern, m.useRegex ? 1 : 0, m.poolKind, m.poolId, m.itemId, m.voiceEffect, m.groupId, m.enabled ? 1 : 0, m.order, m.scope, m.excludeScope, m.createdAt, m.updatedAt, m.id];
  }

  /** RegexCastRule → DELETE 的主键绑定值 */
  private static pkValuesRegexCastRule(m: RegexCastRule): relationalStore.ValueType[] {
    return [m.id];
  }

  /** RegexCastGroup → 全列绑定值（boolean 落 1/0） */
  private static valuesRegexCastGroup(m: RegexCastGroup): relationalStore.ValueType[] {
    return [m.id, m.name, m.parentId, m.order, m.enabled ? 1 : 0, m.createdAt, m.updatedAt];
  }

  /** RegexCastGroup → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValuesRegexCastGroup(m: RegexCastGroup): relationalStore.ValueType[] {
    return [m.name, m.parentId, m.order, m.enabled ? 1 : 0, m.createdAt, m.updatedAt, m.id];
  }

  /** RegexCastGroup → DELETE 的主键绑定值 */
  private static pkValuesRegexCastGroup(m: RegexCastGroup): relationalStore.ValueType[] {
    return [m.id];
  }

  /** 上游 @Insert 返回 Long 时是 rowid；被 IGNORE 时上游返回 -1。RDB 无返回 rowid 的 API，用 changes() 判定 */
  private static async execRowId(store: relationalStore.RdbStore, sql: string,
    args: relationalStore.ValueType[]): Promise<number> {
    await store.executeSql(sql, args);
    const changed: relationalStore.ResultSet = await store.querySql('SELECT changes()', []);
    let rows: number = 0;
    try {
      if (changed.goToNextRow()) {
        rows = changed.getLong(0);
      }
    } finally {
      changed.close();
    }
    if (rows === 0) {
      return -1;
    }
    const idrs: relationalStore.ResultSet = await store.querySql('SELECT last_insert_rowid()', []);
    try {
      if (!idrs.goToNextRow()) {
        return -1;
      }
      return idrs.getLong(0);
    } finally {
      idrs.close();
    }
  }
}
