/**
 * HomepageModule — 上游 data/entities/HomepageModule.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 homepage_modules；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class HomepageModule {
  id: string = '';
  sourceUrl: string = '';
  moduleKey: string = '';
  type: string = '';
  title: string = '';
  args: string | null = null;
  layoutConfig: string | null = null;
  url: string | null = null;
  isEnabled: boolean = true;
  sortOrder: number = 0;
  customSetId: string | null = null;
  isUserCreated: boolean = false;
  customTitle: string | null = null;
  customSetTitle: string | null = null;
  sourceJsonHash: string | null = null;
  syncedAt: number = 0;
}
