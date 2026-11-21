/**
 * KeyboardAssist — 上游 data/entities/KeyboardAssist.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 keyboardAssists；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class KeyboardAssist {
  type: number = 0;
  key: string = '';
  value: string = '';
  serialNo: number = 0;
}
