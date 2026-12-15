/**
 * cases/restore-transaction-injection/stub-entities.ts —— 实体与编排类型位的最小替身（C 类）。
 *
 * Restore.apply 路径上实体只被「透传」：check.ts 直接构造与备份 JSON 同形的普通对象，
 * Restore.applyStep 逐条交给 stub DAO 捕获；实体类的方法/校验逻辑不进入本 case 路径。
 * 这里只需让被替换的 12 条实体 import 的具名绑定全部可解析（ESM 具名导入在链接期校验，
 * 缺一个即加载失败；接口名按 backup-restore-repository/stub-gateway.ts 的惯例导出同名类）。
 *
 * 失效范围：实体默认值/校验逻辑、RestoreDataParser 的实体构造段（normalizeBook 等）未被执行——
 * 若未来把解析段也纳入重放，需换成实体真身或按真身补齐字段。
 */
export class Book {
  bookUrl: string = '';
  name: string = '';
  author: string = '';
}
export class ReadConfig {}
export class Bookmark {
  time: number = 0;
  bookName: string = '';
  bookUrl: string = '';
  content: string = '';
}
export class BookMarking {}
export class ReplaceRule {}
export class BookSource {}
export class RssSource {}
export class BookGroup {
  groupId: number = 0;
  groupName: string = '';
  cover: string | null = null;
  order: number = 0;
}
export class TxtTocRule {}
export class ReadRecordIdentity {}
export class ReadBookConfig {}
export class BookMarkingCodec {}
export class LegacyMarkingJson {}
export class UpstreamMarkingJson {}
