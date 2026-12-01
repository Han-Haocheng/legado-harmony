import { Book } from '../entities/Book';
import { TagGroupRule } from '../entities/TagGroupRule';
import { BookDao } from '../dao/BookDao';
import { BookGroupDao } from '../dao/BookGroupDao';
import { TagGroupRuleDao } from '../dao/TagGroupRuleDao';
import { applyTagGroupRules } from '../../help/book/BookExtensions';

/**
 * 上游 data/repository/TagGroupRuleApplier.kt（18 行）—— 在当前事务里把「标签分组规则」应用到全部书籍。
 *
 * 1:1 口径：类名、方法名、调用顺序与上游一致（bookDao.getAll → tagGroupRuleDao.getAll →
 * applyTagGroupRules(books, rules, groupDao, bookDao)）。
 * 唯一形态差异：上游从 AppDatabase 取 dao（database.bookDao…），本端按本仓数据层约定从构造函数注入
 * （TagGroupRuleRepository / BookGroupMutationRepository 同款），便于装配与替身。
 *
 * 事务：方法名里的 InCurrentTransaction 是调用前提——上游由 BookGroupMutationRepository 在事务内调；
 * 本端事务入口是 AppDatabase.withTransaction（可嵌套，内层复用外层）。
 * 独立触发时由调用方自己包一层，见 ui/main/bookshelf/BookshelfViewModel.applyTagGroupRules()。
 */
export class TagGroupRuleApplier {
  private readonly bookDao: BookDao;
  private readonly bookGroupDao: BookGroupDao;
  private readonly tagGroupRuleDao: TagGroupRuleDao;

  constructor(bookDao: BookDao, bookGroupDao: BookGroupDao, tagGroupRuleDao: TagGroupRuleDao) {
    this.bookDao = bookDao;
    this.bookGroupDao = bookGroupDao;
    this.tagGroupRuleDao = tagGroupRuleDao;
  }

  /** 上游 suspend fun applyInCurrentTransaction() */
  async applyInCurrentTransaction(): Promise<void> {
    const books: Book[] = await this.bookDao.getAll();
    const rules: TagGroupRule[] = await this.tagGroupRuleDao.getAll();
    await applyTagGroupRules(books, rules, this.bookGroupDao, this.bookDao);
  }
}
