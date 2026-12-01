import { relationalStore } from '@kit.ArkData';
import { HighlightRule } from './entities/HighlightRule';
import { HighlightRuleDao } from './dao/HighlightRuleDao';

/** 全部 36 列（顺序与 AppDatabaseSchema.ets 里 highlightRules 的 createSql 一致） */
const COLUMNS: string = 'id, name, pattern, sampleText, targetScope, enabled, position, textColor, bgColor, underlineMode, underlineColor, underlineWidth, underlineOffset, underlineSvgPath, bgImage, bgImageFit, bgImageScale, configName, fontPath, fontWeight, isItalic, fontSizeOffset, npLeft, npRight, npTop, npBottom, manualNineSlice, letterSpacingBefore, letterSpacingAfter, lineSpacingTop, lineSpacingBottom, bgLengthOffsetLeft, bgLengthOffsetRight, borderColor, borderWidth, borderRadius';

/** highlightRules 表的 RDB 实现 —— 上游 data/dao/HighlightRuleDao.kt（50 行，10 个成员）逐项对位。
 *
 * 形态差异（沿用本端数据层约定）：Room 同步 -> Promise；@Transaction 的 replaceAll / replaceGlobal
 * 在本端没有跨语句事务入口（AppDatabase 不提供 withTransaction），按上游语句顺序串行执行，
 * 失败时不会回滚已删的行 —— 见各方法注释，调用方需容忍或先备份。
 */
export class HighlightRuleDaoImpl implements HighlightRuleDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 上游 SELECT * FROM highlightRules ORDER BY position ASC */
  async getAll(): Promise<HighlightRule[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM highlightRules ORDER BY position ASC');
    const list: HighlightRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(HighlightRuleDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游 SELECT * FROM highlightRules WHERE enabled = 1 AND pattern != '' ORDER BY position ASC */
  async getEnabled(): Promise<HighlightRule[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(
      'SELECT ' + COLUMNS + ' FROM highlightRules WHERE enabled = 1 AND pattern != \'\' ORDER BY position ASC');
    const list: HighlightRule[] = [];
    try {
      while (rs.goToNextRow()) {
        list.push(HighlightRuleDaoImpl.readRow(rs));
      }
    } finally {
      rs.close();
    }
    return list;
  }

  /** 上游 @Insert(onConflict = REPLACE) fun insertAll(rules)：逐条 REPLACE，主键冲突即覆盖 */
  async insertAll(rules: HighlightRule[]): Promise<void> {
    for (let i: number = 0; i < rules.length; i++) {
      await this.store.executeSql(
        'INSERT OR REPLACE INTO highlightRules(' + COLUMNS + ') VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        HighlightRuleDaoImpl.toValues(rules[i]));
    }
  }

  /** 上游 @Update fun update(rule)：整行按主键覆盖 */
  async update(rule: HighlightRule): Promise<void> {
    const sets: string[] = [];
    const columnList: string[] = COLUMNS.split(', ');
    for (let i: number = 0; i < columnList.length; i++) {
      if (columnList[i] !== 'id') {
        sets.push(columnList[i] + '=?');
      }
    }
    const values: Array<relationalStore.ValueType> = HighlightRuleDaoImpl.toValues(rule);
    // id 在 VALUES 里排第一，UPDATE 的 WHERE 需要它，故把 id 挪到参数末尾
    const idValue: relationalStore.ValueType = values[0];
    const rest: Array<relationalStore.ValueType> = values.slice(1);
    rest.push(idValue);
    await this.store.executeSql(
      'UPDATE highlightRules SET ' + sets.join(', ') + ' WHERE id=?', rest);
  }

  /** 上游 @Delete fun delete(rule) */
  async delete(rule: HighlightRule): Promise<void> {
    await this.store.executeSql('DELETE FROM highlightRules WHERE id=?', [rule.id]);
  }

  /** 上游 DELETE FROM highlightRules */
  async deleteAll(): Promise<void> {
    await this.store.executeSql('DELETE FROM highlightRules');
  }

  /** 上游 DELETE FROM highlightRules WHERE configName IS NULL（只删全局规则，不动某个排版名下的） */
  async deleteGlobal(): Promise<void> {
    await this.store.executeSql('DELETE FROM highlightRules WHERE configName IS NULL');
  }

  /** 上游 SELECT COUNT(*) FROM highlightRules */
  async count(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql('SELECT COUNT(*) AS c FROM highlightRules');
    let total: number = 0;
    try {
      if (rs.goToFirstRow()) {
        total = rs.getLong(rs.getColumnIndex('c'));
      }
    } finally {
      rs.close();
    }
    return total;
  }

  /** 上游 @Transaction fun replaceAll(rules)：deleteAll(); insertAll(rules)。无事务入口，串行执行 */
  async replaceAll(rules: HighlightRule[]): Promise<void> {
    await this.deleteAll();
    await this.insertAll(rules);
  }

  /** 上游 @Transaction fun replaceGlobal(rules)：deleteGlobal(); insertAll(rules) */
  async replaceGlobal(rules: HighlightRule[]): Promise<void> {
    await this.deleteGlobal();
    await this.insertAll(rules);
  }

  /** 结果集一行 -> 实体（可空列先判 isColumnNull，避免把 NULL 读成 0/空串） */
  private static readRow(rs: relationalStore.ResultSet): HighlightRule {
    const rule: HighlightRule = new HighlightRule();
    rule.id = rs.getString(rs.getColumnIndex('id'));
    rule.name = rs.getString(rs.getColumnIndex('name'));
    rule.pattern = rs.getString(rs.getColumnIndex('pattern'));
    rule.sampleText = rs.getString(rs.getColumnIndex('sampleText'));
    rule.targetScope = rs.getLong(rs.getColumnIndex('targetScope'));
    rule.enabled = rs.getLong(rs.getColumnIndex('enabled')) === 1;
    rule.position = rs.getLong(rs.getColumnIndex('position'));
    rule.textColor = HighlightRuleDaoImpl.readNullableInt(rs, 'textColor');
    rule.bgColor = HighlightRuleDaoImpl.readNullableInt(rs, 'bgColor');
    rule.underlineMode = rs.getLong(rs.getColumnIndex('underlineMode'));
    rule.underlineColor = HighlightRuleDaoImpl.readNullableInt(rs, 'underlineColor');
    rule.underlineWidth = rs.getDouble(rs.getColumnIndex('underlineWidth'));
    rule.underlineOffset = rs.getDouble(rs.getColumnIndex('underlineOffset'));
    rule.underlineSvgPath = HighlightRuleDaoImpl.readNullableText(rs, 'underlineSvgPath');
    rule.bgImage = HighlightRuleDaoImpl.readNullableText(rs, 'bgImage');
    rule.bgImageFit = rs.getLong(rs.getColumnIndex('bgImageFit'));
    rule.bgImageScale = rs.getDouble(rs.getColumnIndex('bgImageScale'));
    rule.configName = HighlightRuleDaoImpl.readNullableText(rs, 'configName');
    rule.fontPath = HighlightRuleDaoImpl.readNullableText(rs, 'fontPath');
    rule.fontWeight = rs.getLong(rs.getColumnIndex('fontWeight'));
    rule.isItalic = rs.getLong(rs.getColumnIndex('isItalic')) === 1;
    rule.fontSizeOffset = rs.getLong(rs.getColumnIndex('fontSizeOffset'));
    rule.npLeft = rs.getDouble(rs.getColumnIndex('npLeft'));
    rule.npRight = rs.getDouble(rs.getColumnIndex('npRight'));
    rule.npTop = rs.getDouble(rs.getColumnIndex('npTop'));
    rule.npBottom = rs.getDouble(rs.getColumnIndex('npBottom'));
    rule.manualNineSlice = rs.getLong(rs.getColumnIndex('manualNineSlice')) === 1;
    rule.letterSpacingBefore = rs.getDouble(rs.getColumnIndex('letterSpacingBefore'));
    rule.letterSpacingAfter = rs.getDouble(rs.getColumnIndex('letterSpacingAfter'));
    rule.lineSpacingTop = rs.getDouble(rs.getColumnIndex('lineSpacingTop'));
    rule.lineSpacingBottom = rs.getDouble(rs.getColumnIndex('lineSpacingBottom'));
    rule.bgLengthOffsetLeft = rs.getDouble(rs.getColumnIndex('bgLengthOffsetLeft'));
    rule.bgLengthOffsetRight = rs.getDouble(rs.getColumnIndex('bgLengthOffsetRight'));
    rule.borderColor = HighlightRuleDaoImpl.readNullableInt(rs, 'borderColor');
    rule.borderWidth = rs.getDouble(rs.getColumnIndex('borderWidth'));
    rule.borderRadius = rs.getDouble(rs.getColumnIndex('borderRadius'));
    return rule;
  }

  /** 实体 -> 36 个绑定值（顺序同 COLUMNS；布尔转 0/1，可空列保留 null） */
  private static toValues(rule: HighlightRule): Array<relationalStore.ValueType> {
    return [rule.id, rule.name, rule.pattern, rule.sampleText, rule.targetScope,
      rule.enabled ? 1 : 0, rule.position, rule.textColor, rule.bgColor, rule.underlineMode,
      rule.underlineColor, rule.underlineWidth, rule.underlineOffset, rule.underlineSvgPath,
      rule.bgImage, rule.bgImageFit, rule.bgImageScale, rule.configName, rule.fontPath,
      rule.fontWeight, rule.isItalic ? 1 : 0, rule.fontSizeOffset, rule.npLeft, rule.npRight,
      rule.npTop, rule.npBottom, rule.manualNineSlice ? 1 : 0, rule.letterSpacingBefore,
      rule.letterSpacingAfter, rule.lineSpacingTop, rule.lineSpacingBottom,
      rule.bgLengthOffsetLeft, rule.bgLengthOffsetRight, rule.borderColor, rule.borderWidth,
      rule.borderRadius];
  }

  private static readNullableInt(rs: relationalStore.ResultSet, column: string): number | null {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? null : rs.getLong(index);
  }

  private static readNullableText(rs: relationalStore.ResultSet, column: string): string | null {
    const index: number = rs.getColumnIndex(column);
    return rs.isColumnNull(index) ? null : rs.getString(index);
  }
}