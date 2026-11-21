/**
 * RegexCastRule — 上游 data/entities/RegexCastRule.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 regex_cast_rules；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class RegexCastRule {
  id: number = 0;
  name: string = '';
  pattern: string = '';
  useRegex: boolean = true;
  /** 上游 POOL_ROLE */
  poolKind: string = 'role';
  poolId: string = '';
  itemId: string = '';
  voiceEffect: string = '';
  groupId: string = '';
  enabled: boolean = true;
  order: number = 0;
  scope: string | null = null;
  excludeScope: string | null = null;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
