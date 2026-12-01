/**
 * 上游 data/DatabaseMigrations.kt（901 行）的**对照清单 + 升级守卫**（不是逐段 SQL 移植）。
 *
 * 为什么不是逐段移植（结论与证据）：
 *   1) 上游 39 段 Room 迁移（10→11 … 42→43、82→83、98→99、99→100、102→103、123→124、124→125、127→128）
 *      全部是 Android 版本历史的重放：只有在用户库里存着那个老版本时才可能被触发。
 *   2) 本端 product 的 AppDatabase 永远以 SCHEMA_VERSION = 133 建库
 *      （entry/src/main/ets/data/AppDatabaseSchema.ets:33 常量 SCHEMA_VERSION = 133，
 *       67 张表的 CREATE TABLE 即该版本最终形态），不存在 10..132 任何版本的库文件。
 *   3) 交叉核对：现代段涉及的表在本端 schema 里都已按 133 版形态存在——
 *      regex_cast_groups / regex_cast_rules（127→128 新建）、highlightRules（99→100、123→124、124→125 重建）、
 *      txtTocRules（98→99）、readRecord / readRecordDetail / readRecordSession（82→83、102→103 重建）均可 grep 到；
 *      只有 epubChapters（31→32 上游已 DROP）与 sourceSubs（25→26 已改名为 ruleSubs）不在本端 schema，
 *      与上游最终形态一致。
 *
 * 3c 判定（2026-11-30 复测，实测数字）：
 *   39 段合计 134 条 execSQL；按语句类分：5 段含 ALTER TABLE ADD COLUMN、7 段含 CREATE INDEX、
 *   19 段含 CREATE TABLE（多为「minSdk 26 无 DROP COLUMN，整表重建」手法）、16 段含数据语句（UPDATE/DELETE/INSERT/DROP）。
 *   - ADD COLUMN 类：本端 AppDatabase.syncColumns 用 PRAGMA table_info 比对 schema 自动补列，已**泛化覆盖**；
 *     逐段硬编码 ALTER 反而更易腐烂（上游改列名，本端不会跟）。
 *   - CREATE TABLE / CREATE INDEX 类：本端 schema 描述（AppDatabaseSchema，SCHEMA_VERSION = 133）已是终态，
 *     重建类迁移只对「旧数据形状」有意义。
 *   - 数据修复类（16 段）：依赖旧库里真实存在的行；本端 assertUpgradeable 对 fromVersion 不在 {0, 133} 的情况
 *     fail-closed 抛错，这些语句永远没有输入。
 *   → 结论：维持「登记 + 守卫」，不逐段移植 902 行 SQL。翻案条件见下方 TODO。
 *
 * 本文件提供什么：
 *   - SEGMENTS：39 段逐段登记（上游行号区间 + 触及的表 + implemented=false），审计与将来补做时可直接定位；
 *   - assertUpgradeable(fromVersion)：fail-closed 守卫。AppDatabase 目前不看旧版本、直接把
 *     store.version 写成 133 —— 若库真是老版本，这等于静默留下「结构旧、版本号新」的库（运行期丢数据，不是编译错）。
 *     接上本守卫后，凡 fromVersion 不在 {0, 133} 的情况显式抛错，由上层决定重建库还是补迁移。
 *
 * TODO(补做条件)：只有当本端真的发布过带旧 schema 的版本（老 HAP 升级上来的库）时，才需要按段落地 SQL。
 *   届时逐段补迁移并把 implemented 改成 true；**不要把未实现段标成已实现**。
 */

/** 一段迁移的登记信息（对应上游一个 object : Migration(from, to)） */
export class DatabaseMigrationSegment {
  /** 上游 Migration(from, to) 的 from */
  readonly from: number;
  /** 上游 Migration(from, to) 的 to */
  readonly to: number;
  /** 上游 DatabaseMigrations.kt 的行号区间（36-76 形式），便于回查 */
  readonly upstreamLines: string;
  /** 该段触及的表（上游 SQL 里出现过的表名，去重后按字母序） */
  readonly tables: string[];
  /** 本端是否已落地（当前全为 false，理由见文件头） */
  readonly implemented: boolean;

  constructor(from: number, to: number, upstreamLines: string, tables: string[], implemented: boolean = false) {
    this.from = from;
    this.to = to;
    this.upstreamLines = upstreamLines;
    this.tables = tables;
    this.implemented = implemented;
  }
}

/** 上游 39 段迁移的完整登记（按上游文件出现顺序） */
export const SEGMENTS: DatabaseMigrationSegment[] = [
  new DatabaseMigrationSegment(127, 128, '36-76', ['regex_cast_groups', 'regex_cast_rules'], false),
  new DatabaseMigrationSegment(10, 11, '77-87', ['txtTocRules'], false),
  new DatabaseMigrationSegment(11, 12, '88-93', ['rssSources'], false),
  new DatabaseMigrationSegment(12, 13, '94-99', ['rssSources'], false),
  new DatabaseMigrationSegment(13, 14, '100-117', ['books'], false),
  new DatabaseMigrationSegment(14, 15, '118-123', ['bookmarks'], false),
  new DatabaseMigrationSegment(15, 17, '124-129', ['readRecord'], false),
  new DatabaseMigrationSegment(17, 18, '130-135', ['httpTTS'], false),
  new DatabaseMigrationSegment(18, 19, '136-146', ['readRecord'], false),
  new DatabaseMigrationSegment(19, 20, '147-152', ['book_sources'], false),
  new DatabaseMigrationSegment(20, 21, '153-158', ['book_groups'], false),
  new DatabaseMigrationSegment(21, 22, '159-182', ['books'], false),
  new DatabaseMigrationSegment(22, 23, '183-188', ['chapters'], false),
  new DatabaseMigrationSegment(23, 24, '189-195', ['caches'], false),
  new DatabaseMigrationSegment(24, 25, '196-205', ['sourceSubs'], false),
  new DatabaseMigrationSegment(25, 26, '206-216', ['ruleSubs', 'sourceSubs'], false),
  new DatabaseMigrationSegment(26, 27, '217-235', ['bookmarks', 'rssSources'], false),
  new DatabaseMigrationSegment(27, 28, '236-242', ['rssArticles', 'rssStars'], false),
  new DatabaseMigrationSegment(28, 29, '243-248', ['rssSources'], false),
  new DatabaseMigrationSegment(29, 30, '249-264', ['chapters', 'epubChapters'], false),
  new DatabaseMigrationSegment(30, 31, '265-276', ['readRecord'], false),
  new DatabaseMigrationSegment(31, 32, '277-282', ['epubChapters'], false),
  new DatabaseMigrationSegment(32, 33, '283-309', ['bookmarks'], false),
  new DatabaseMigrationSegment(33, 34, '310-315', ['book_groups'], false),
  new DatabaseMigrationSegment(34, 35, '316-321', ['book_sources'], false),
  new DatabaseMigrationSegment(35, 36, '322-328', ['book_sources'], false),
  new DatabaseMigrationSegment(36, 37, '329-336', ['rssSources'], false),
  new DatabaseMigrationSegment(37, 38, '337-342', ['book_sources'], false),
  new DatabaseMigrationSegment(38, 39, '343-348', ['rssSources'], false),
  new DatabaseMigrationSegment(39, 40, '349-355', ['chapters'], false),
  new DatabaseMigrationSegment(40, 41, '356-365', ['httpTTS'], false),
  new DatabaseMigrationSegment(41, 42, '366-371', [], false),
  new DatabaseMigrationSegment(42, 43, '372-377', ['chapters'], false),
  new DatabaseMigrationSegment(82, 83, '378-565', ['readRecord', 'readRecordDetail', 'readRecordSession'], false),
  new DatabaseMigrationSegment(98, 99, '566-598', ['highlightRules', 'txtTocRules'], false),
  new DatabaseMigrationSegment(99, 100, '599-610', ['highlightRules'], false),
  new DatabaseMigrationSegment(102, 103, '611-729', ['books', 'readRecord', 'readRecordDetail', 'readRecordSession'], false),
  new DatabaseMigrationSegment(123, 124, '730-819', ['highlightRules'], false),
  new DatabaseMigrationSegment(124, 125, '820-901', ['highlightRules'], false),
];

/** 本端建库即到此版本（AppDatabaseSchema.SCHEMA_VERSION） */
export const CURRENT_SCHEMA_VERSION: number = 133;

/**
 * 校验「从 fromVersion 升级到 CURRENT_SCHEMA_VERSION」是否有路径。
 *
 * 当前口径：本端只认识 133（新建库）与 0（刚建好表）。其它版本没有可用迁移实现，直接抛错——
 * 宁可升级失败让上层走重建库，也不要把 version 悄悄写成 133 留下结构与版本号不一致的库。
 */
export function assertUpgradeable(fromVersion: number): void {
  if (fromVersion === CURRENT_SCHEMA_VERSION || fromVersion === 0) {
    return;
  }
  const missing: string[] = [];
  for (let i: number = 0; i < SEGMENTS.length; i++) {
    if (!SEGMENTS[i].implemented) {
      missing.push(SEGMENTS[i].from + '→' + SEGMENTS[i].to);
    }
  }
  throw new Error('DatabaseMigrations.assertUpgradeable: 库版本 ' + fromVersion
    + ' 无法升级到 ' + CURRENT_SCHEMA_VERSION + '（上游 39 段迁移全部未实现：' + missing.join(', ')
    + '）；请重建库或补齐对应迁移段');
}

/** 查询某一段是否已实现（审计用；当前恒为 false） */
export function isSegmentImplemented(from: number, to: number): boolean {
  for (let i: number = 0; i < SEGMENTS.length; i++) {
    if (SEGMENTS[i].from === from && SEGMENTS[i].to === to) {
      return SEGMENTS[i].implemented;
    }
  }
  return false;
}

/** 统计：已实现段数 / 总段数（一行摘要） */
export function migrationCoverage(): string {
  let implemented: number = 0;
  for (let i: number = 0; i < SEGMENTS.length; i++) {
    if (SEGMENTS[i].implemented) {
      implemented += 1;
    }
  }
  return implemented + '/' + SEGMENTS.length;
}