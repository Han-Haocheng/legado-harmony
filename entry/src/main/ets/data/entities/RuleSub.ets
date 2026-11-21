/**
 * RuleSub — 上游 data/entities/RuleSub.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 ruleSubs；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class RuleSub {
  id: number = Date.now();
  name: string = '';
  url: string = '';
  /** 上游 RuleSubType.BOOK_SOURCE */
  type: number = 0    // 书源;
  customOrder: number = 0;
  autoUpdate: boolean = false;
  update: number = Date.now();
}
