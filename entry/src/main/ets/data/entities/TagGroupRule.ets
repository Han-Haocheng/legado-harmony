/**
 * TagGroupRule — 上游 data/entities/TagGroupRule.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 tag_group_rules；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class TagGroupRule {
  id: number = Date.now();
  pattern: string = '';
  groupName: string = '';
  order: number = 0;
}
