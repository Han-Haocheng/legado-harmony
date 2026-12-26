import { BookGroup } from '../entities/BookGroup';
import { TagGroupRule } from '../entities/TagGroupRule';
import { BookDao } from '../dao/BookDao';
import { BookGroupDao } from '../dao/BookGroupDao';
import { TagGroupRuleDao } from '../dao/TagGroupRuleDao';
import { AppDatabase } from '../AppDatabase';
import { BookGroupMutationGateway } from '../../domain/gateway/BookGroupMutationGateway';
import { BookGroupUpdate, NewBookGroup, TagGroupRuleUpdate } from '../../domain/model/BookGroupMutation';
import { TagGroupRuleApplier } from './TagGroupRuleApplier';
import { BookGroupMutationRepository } from './BookGroupMutationRepository';

/**
 * BookGroupMutationRepositoryImpl —— 上游 data/repository/BookGroupMutationRepository.kt（123 行）的产品落地。
 * 契约：BookGroupMutationRepository.ets；DAO 面：BookDao + BookGroupDao + TagGroupRuleDao + TagGroupRuleApplier。
 *
 * 1:1 口径：5 个契约方法的校验顺序、DAO 调用顺序与条件分支逐条对齐（含「建组前先清同号历史位」、
 * 「等价规则存在则 update、否则 insert」、「删组时先删同名规则再迁移书再删组」）。
 * 校验：上游用 `Regex(pattern)` 触发非法正则异常 → 本端 `new RegExp(pattern)`（同样的抛出语义）。
 *
 * 事务：5 个方法体走 AppDatabase.withTransaction（本仓唯一事务入口；语义对齐上游 Room withTransaction：
 *   正常返回 commit、抛错 rollBack 后重抛、嵌套复用外层）。正则校验保留在事务外（上游同位）。
 * 分组重算：addGroup（有 pattern）/ saveGroup / saveTagGroupRule / deleteTagGroupRule 在事务内调
 *   tagGroupRuleApplier.applyInCurrentTransaction()（与上游同位；上游 deleteGroup 不调，本端同）。
 */
export class BookGroupMutationRepositoryImpl implements BookGroupMutationRepository, BookGroupMutationGateway {
  private readonly bookDao: BookDao;
  private readonly bookGroupDao: BookGroupDao;
  private readonly tagGroupRuleDao: TagGroupRuleDao;
  private readonly tagGroupRuleApplier: TagGroupRuleApplier;

  constructor(bookDao: BookDao, bookGroupDao: BookGroupDao,
              tagGroupRuleDao: TagGroupRuleDao, tagGroupRuleApplier: TagGroupRuleApplier) {
    this.bookDao = bookDao;
    this.bookGroupDao = bookGroupDao;
    this.tagGroupRuleDao = tagGroupRuleDao;
    this.tagGroupRuleApplier = tagGroupRuleApplier;
  }

  /** 上游 override suspend fun addGroup(group: NewBookGroup)：正则校验在事务外，写入与规则应用在事务内 */
  async addGroup(group: NewBookGroup): Promise<void> {
    const pattern: string | null = group.pattern;
    if (pattern !== null && pattern !== undefined && pattern.trim().length > 0) {
      new RegExp(pattern); // 非法正则即抛，与上游 Regex(...) 等价
    }
    await AppDatabase.withTransaction(async (): Promise<void> => {
      const groupId: number = await this.bookGroupDao.getUnusedId();
      const bookGroup = new BookGroup();
      bookGroup.groupId = groupId;
      bookGroup.groupName = group.groupName;
      bookGroup.cover = group.cover;
      bookGroup.bookSort = group.bookSort;
      bookGroup.enableRefresh = group.enableRefresh;
      bookGroup.isPrivate = group.isPrivate;
      bookGroup.order = (await this.bookGroupDao.maxOrder()) + 1;

      if ((await this.bookGroupDao.getByID(groupId)) === null) {
        await this.bookDao.removeGroup(groupId);
      }
      await this.bookGroupDao.insert(bookGroup);

      if (pattern !== null && pattern !== undefined && pattern.trim().length > 0) {
        const rule = new TagGroupRule();
        rule.groupName = group.groupName;
        rule.pattern = pattern;
        rule.order = await this.tagGroupRuleDao.maxOrder();
        await this.tagGroupRuleDao.insert([rule]);
        await this.tagGroupRuleApplier.applyInCurrentTransaction();
      }
    });
  }

  /** 上游 override suspend fun saveGroup(bookGroup, ruleToSave, ruleIdToDelete) */
  async saveGroup(bookGroup: BookGroupUpdate, ruleToSave: TagGroupRuleUpdate | null,
                  ruleIdToDelete: number | null): Promise<void> {
    if (ruleToSave !== null) {
      new RegExp(ruleToSave.pattern);
    }
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.bookGroupDao.update(BookGroupMutationRepositoryImpl.toBookGroup(bookGroup));
      if (ruleToSave !== null) {
        await this.upsertTagGroupRule(ruleToSave);
      }
      if (ruleIdToDelete !== null) {
        const existing: TagGroupRule | null = await this.tagGroupRuleDao.getById(ruleIdToDelete);
        if (existing !== null) await this.tagGroupRuleDao.delete([existing]);
      }
      if (ruleToSave !== null || ruleIdToDelete !== null) {
        await this.tagGroupRuleApplier.applyInCurrentTransaction();
      }
    });
  }

  /** 上游 override suspend fun saveTagGroupRule(rule: TagGroupRuleUpdate) */
  async saveTagGroupRule(rule: TagGroupRuleUpdate): Promise<void> {
    new RegExp(rule.pattern);
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.upsertTagGroupRule(rule);
      await this.tagGroupRuleApplier.applyInCurrentTransaction();
    });
  }

  /** 上游 override suspend fun deleteTagGroupRule(ruleId: Long) */
  async deleteTagGroupRule(ruleId: number): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      const existing: TagGroupRule | null = await this.tagGroupRuleDao.getById(ruleId);
      if (existing !== null) await this.tagGroupRuleDao.delete([existing]);
      await this.tagGroupRuleApplier.applyInCurrentTransaction();
    });
  }

  /** 上游 override suspend fun deleteGroup(groupId: Long)：组不存在时事务内提前返回（仍 commit）；上游不调 applier */
  async deleteGroup(groupId: number): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      const group: BookGroup | null = await this.bookGroupDao.getByID(groupId);
      if (group === null) return;
      const rule: TagGroupRule | null = await this.tagGroupRuleDao.getByGroupName(group.groupName);
      if (rule !== null) await this.tagGroupRuleDao.delete([rule]);
      await this.bookDao.removeGroup(groupId);
      await this.bookGroupDao.delete(groupId);
    });
  }

  /** 上游 private suspend fun upsertTagGroupRule(rule: TagGroupRuleUpdate) */
  private async upsertTagGroupRule(rule: TagGroupRuleUpdate): Promise<void> {
    const existing: TagGroupRule | null = await this.tagGroupRuleDao.getByGroupName(rule.groupName);
    if (existing !== null) {
      await this.tagGroupRuleDao.update([BookGroupMutationRepositoryImpl.toTagGroupRule(rule, existing.id)]);
    } else {
      await this.tagGroupRuleDao.insert([BookGroupMutationRepositoryImpl.toTagGroupRule(rule, rule.id)]);
    }
  }

  /** 上游 private fun BookGroupUpdate.toEntity() */
  private static toBookGroup(update: BookGroupUpdate): BookGroup {
    const group = new BookGroup();
    group.groupId = update.groupId;
    group.groupName = update.groupName;
    group.cover = update.cover;
    group.order = update.order;
    group.enableRefresh = update.enableRefresh;
    group.show = update.show;
    group.bookSort = update.bookSort;
    group.isPrivate = update.isPrivate;
    return group;
  }

  /** 上游 private fun TagGroupRuleUpdate.toEntity(id: Long = this.id) */
  private static toTagGroupRule(update: TagGroupRuleUpdate, id: number): TagGroupRule {
    const rule = new TagGroupRule();
    rule.id = id;
    rule.pattern = update.pattern;
    rule.groupName = update.groupName;
    rule.order = update.order;
    return rule;
  }
}
