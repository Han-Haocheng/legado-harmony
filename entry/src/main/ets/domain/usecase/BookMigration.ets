import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { BookType } from '../../constant/BookType';
import { ChangeSourceMigrationOptions } from '../../domain/model/ChangeSourceMigrationOptions';
import { removeType } from './ResolveBookshelfConflictUseCase';

/**
 * 上游 domain/usecase/BookMigration.kt（117 行）的落地。
 *
 * 换源、批量换源、加入书架迁移共用同一份实现，保证同一组开关在三个入口下含义一致。
 * 本文件只落 `migrateInto`（换源方向）；`copyMigratableFieldsTo`（共存方向）已在
 * ResolveBookshelfConflictUseCase.ets 里以模块函数形式存在，等两边合并到本文件后删掉那份
 * （名字与签名一致，合并时注意不要留两份实现）。
 *
 * 三处上游辅助能力在上游是分散的（BookHelp object / ContentProcessor 按书缓存 / 实体实例方法），
 * 本端收成端口；产品实现见 data/repository/BookMigrationSupportImpl.ets（四成员全部真实现，无 TODO）：
 *  BookHelp.getDurChapter（按标题在旧/新目录间找同一章）→ help/book/BookHelp.ets:533、
 *  ContentProcessor.get(...).getTitleReplaceRules() → data/dao/ReplaceRuleDao.ets findEnabledByTitleScope、
 *  BookChapter.getDisplayTitle(...) 与 Book.getUseReplaceRule(...) → 两个实体方法直接委派。
 */
export interface BookMigrationSupportPort {
  /** 上游 BookHelp.getDurChapter(durChapterIndex, durChapterTitle, chapters, totalChapterNum) */
  getDurChapter(durChapterIndex: number, durChapterTitle: string | null, chapters: BookChapter[],
    totalChapterNum: number): number;

  /**
   * 上游 `ContentProcessor.get(bookName, bookOrigin).getTitleReplaceRules()`（ContentProcessor.kt:132，
   * 由 :112-116 用 replaceRuleDao.findEnabledByTitleScope 填充）。
   *
   * 返回 Promise 只因本端关系型存储只有异步 API（上游 Room 的 findEnabledByTitleScope 是同步 getter）；
   * 返回 ReplaceRule[] 而不是字符串数组：上游接着把这些规则对象交给 getDisplayTitle，
   * isRegex / replacement / pattern 都是净化必需的——只给字符串会静默丢掉规则语义。
   */
  getTitleReplaceRules(bookName: string, origin: string): Promise<ReplaceRule[]>;

  getDisplayTitle(chapter: BookChapter, rules: ReplaceRule[], useReplaceRule: boolean,
    chineseConverterType: number): string;

  getUseReplaceRule(book: Book, defaultReplaceEnabled: boolean): boolean;
}

/**
 * 把 source 携带的数据搬到 target（换源方向）。只搬 options 勾选的部分，
 * 未勾选字段保留 target 自己（通常是新源刚解析出来的值）。
 *
 * @param chapters 目标书籍的目录，用于按章节重算阅读进度
 */
export async function migrateInto(source: Book, target: Book, chapters: BookChapter[],
  options: ChangeSourceMigrationOptions, defaultReplaceEnabled: boolean, chineseConverterType: number,
  support: BookMigrationSupportPort): Promise<void> {
  target.totalChapterNum = chapters.length;
  // 上游在两个分支里各调一次 ContentProcessor.get(target.name, target.origin).getTitleReplaceRules()，
  // 两次入参相同、结果同值；这里在分支前取一次（少一次读表），取值点与上游一致：target 的 name/origin
  // 在本次迁移内不会被改写，故两处等价。
  const titleRules: ReplaceRule[] = await support.getTitleReplaceRules(target.name, target.origin);
  const useReplaceRule: boolean = support.getUseReplaceRule(source, defaultReplaceEnabled);
  if (options.migrateReadingProgress && chapters.length > 0) {
    const located: number = support.getDurChapter(source.durChapterIndex, source.durChapterTitle,
      chapters, source.totalChapterNum);
    target.durChapterIndex = Math.min(Math.max(located, 0), chapters.length - 1);
    target.durChapterTitle = support.getDisplayTitle(chapters[target.durChapterIndex], titleRules,
      useReplaceRule, chineseConverterType);
    target.durChapterPos = source.durChapterPos;
    target.durChapterTime = source.durChapterTime;
  } else {
    target.durChapterIndex = 0;
    target.durChapterTitle = chapters.length > 0
      ? support.getDisplayTitle(chapters[0], titleRules, useReplaceRule, chineseConverterType) : null;
    target.durChapterPos = 0;
    target.durChapterTime = Date.now();
  }
  if (options.migrateGroup) {
    target.group = source.group;
    target.order = source.order;
  }
  if (options.migrateCover) {
    target.customCoverUrl = source.customCoverUrl;
  }
  if (options.migrateCategory) {
    target.customTag = source.customTag;
  }
  if (options.migrateRemark) {
    target.customIntro = source.customIntro;
    target.remark = source.remark;
  }
  if (options.migrateAuthor) {
    target.author = source.author;
  }
  target.canUpdate = source.canUpdate;
  target.disableReadRecord = source.disableReadRecord;
  if (source.readConfig !== null && source.readConfig.fixedType) {
    target.type = source.type;
  }
  if (options.migrateReadConfig) {
    target.readConfig = source.readConfig;
  }
  if (target.wordCount === null || target.wordCount.trim().length === 0) {
    target.wordCount = source.wordCount;
  }
  removeType(target, BookType.updateError);
}
