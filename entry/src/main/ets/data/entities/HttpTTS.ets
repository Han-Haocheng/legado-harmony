/**
 * HttpTTS — 上游 data/entities/HttpTTS.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 httpTTS；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游继承 BaseSource 的字段，本端按 Kotlin 主构造顺序平铺，保持列顺序一致。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class HttpTTS {
  id: number = Date.now();
  name: string = '';
  url: string = '';
  contentType: string | null = null;
  concurrentRate: string | null = '0';
  loginUrl: string | null = null;
  loginUi: string | null = null;
  header: string | null = null;
  jsLib: string | null = null;
  enabledCookieJar: boolean | null = false;
  loginCheckJs: string | null = null;
  speed: number | null = null;
  synthesisThreadCount: number = 1;
  lastUpdateTime: number = Date.now();
}
