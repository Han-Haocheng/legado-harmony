import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { ReplaceRule } from '../entities/ReplaceRule';
import { ReplaceRuleDao } from '../dao/ReplaceRuleDao';
import { BookHelp } from '../../help/book/BookHelp';
import { BookMigrationSupportPort } from '../../domain/usecase/BookMigration';

/**
 * BookMigrationSupportPort 的产品实现（上游没有同名文件：这四项能力在上游分散在
 * BookHelp object / ContentProcessor 按书缓存实例 / Book 与 BookChapter 的实例方法里）。
 *
 * 为什么落在 data/ 而不是 domain/：四个方法里只有 getTitleReplaceRules 需要查表
 * （replace_rules），其余三个是实体/工具层的纯计算。领域层（domain/usecase/BookMigration.ets）
 * 只声明端口，由本文件持 DAO 并委派——产品树的分层惯例是「端口在 domain、实现在 data」，
 * 与其它 *Gateway 实现（PrivateAccessRepositoryImpl 等）同口径。
 *
 * ## 逐成员的上游依据（缺一个都不许造替身）
 *
 * | 端口成员 | 上游实现位置 | 本端委派 |
 * |---|---|---|
 * | getDurChapter(durChapterIndex, durChapterTitle, chapters, totalChapterNum) | help/book/BookHelp.kt:1036-1083（重载 :1085-1092） | help/book/BookHelp.ets:533 BookHelp.getDurChapter（上游签名的 List<BookChapter> 在这里换成 title 数组，因为上游方法体只读 .title 与 .size） |
 * | getTitleReplaceRules(bookName, origin) | help/book/ContentProcessor.kt:112-116 loadReplaceRules → appDb.replaceRuleDao.findEnabledByTitleScope(bookName, bookOrigin)，取值口 ContentProcessor.kt:132 | data/dao/ReplaceRuleDao.ets findEnabledByTitleScope（SQL 逐字照 ReplaceRuleDao.kt:116-122） |
 * | getDisplayTitle(chapter, rules, useReplaceRule, chineseConverterType) | data/entities/BookChapter.kt:103-146 | data/entities/BookChapter.ets:135 getDisplayTitle（chineseConvert 保留上游默认 true，与调用点 ContentProcessor 的具名实参一致） |
 * | getUseReplaceRule(book, defaultReplaceEnabled) | data/entities/Book.kt:254-264 | data/entities/Book.ets:550 getUseReplaceRule |
 *
 * ## 形态差异（不是语义差异）
 *
 * | 项 | 上游 | 本端 | 理由 |
 * |---|---|---|---|
 * | 规则读取 | Room DAO 同步 getter（ContentProcessor 构造时 loadReplaceRules 一次、upReplaceRules 时重载） | Promise（RDB 异步） | ArkTS 关系型存储只有异步 API；AGENTS.md 允许「协程→async」的内部实现差异。上游的 WeakReference 缓存不复制：本端每次迁移按 name/origin 现查，结果与上游同一时刻的缓存一致，且不存在「缓存未刷新」的偏差 |
 * | 规则类型 | List<ReplaceRule> | ReplaceRule[] | 同一对象；端口原先写成 string[] 会丢掉 isRegex / replacement / timeout，getDisplayTitle 无法按上游净化，故端口一并收正 |
 * | 章节定位入参 | List<BookChapter> | BookChapter[]（方法内取 title 数组） | 上游方法体只读 title 与 size，取数组不改语义；端口签名保留 BookChapter[] 以免调用方各写一遍适配 |
 *
 * 本文件没有 TODO：四项能力在上游用到的依赖（替换规则表、BookHelp 定位、两个实体方法）在产品树都已有真实现。
 * 因此这里不抛「能力缺失」错误，也不返回占位值。
 */
export class BookMigrationSupportImpl implements BookMigrationSupportPort {
  private readonly replaceRuleDao: ReplaceRuleDao;

  constructor(replaceRuleDao: ReplaceRuleDao) {
    this.replaceRuleDao = replaceRuleDao;
  }

  /** 上游 BookHelp.getDurChapter（BookHelp.kt:1036）；上游重载 :1085 只是从 Book 取四个入参，由调用方展开 */
  getDurChapter(durChapterIndex: number, durChapterTitle: string | null, chapters: BookChapter[],
    totalChapterNum: number): number {
    const titles: string[] = [];
    for (let index: number = 0; index < chapters.length; index++) {
      titles.push(chapters[index].title);
    }
    return BookHelp.getDurChapter(durChapterIndex, durChapterTitle, titles, totalChapterNum);
  }

  /** 上游 ContentProcessor.get(bookName, bookOrigin).getTitleReplaceRules()（ContentProcessor.kt:132 / :112-116） */
  async getTitleReplaceRules(bookName: string, origin: string): Promise<ReplaceRule[]> {
    return await this.replaceRuleDao.findEnabledByTitleScope(bookName, origin);
  }

  /** 上游 BookChapter.getDisplayTitle(rules, useReplace, chineseConvert = true, chineseConverterType) */
  getDisplayTitle(chapter: BookChapter, rules: ReplaceRule[], useReplaceRule: boolean,
    chineseConverterType: number): string {
    return chapter.getDisplayTitle(rules, useReplaceRule, true, chineseConverterType);
  }

  /** 上游 Book.getUseReplaceRule(defaultReplaceEnabled)（Book.kt:254） */
  getUseReplaceRule(book: Book, defaultReplaceEnabled: boolean): boolean {
    return book.getUseReplaceRule(defaultReplaceEnabled);
  }
}
