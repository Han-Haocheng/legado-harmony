/**
 * 上游 data/repository/TagGroupRuleApplier.kt（18 行）—— 在当前事务里把「标签分组规则」应用到全部书籍。
 *
 * TODO(缺 help/book/applyTagGroupRules + AppDatabase 事务)：
 *   上游唯一方法是
 *     suspend fun applyInCurrentTransaction() = applyTagGroupRules(
 *         books = database.bookDao.getAll(),
 *         rules = database.tagGroupRuleDao.getAll(),
 *         groupDao = database.bookGroupDao,
 *         bookDao = database.bookDao,
 *     )
 *   两个前置都没有对应物：
 *     - help/book/applyTagGroupRules（上游是挂起函数，本端 help/book 下没有该实现）；
 *     - AppDatabase.runInTransaction / withTransaction 的等价入口（本端 RDB 层无跨 DAO 事务 API），
 *       而本方法名里的「InCurrentTransaction」正是它的调用前提（调用方在事务里调它）。
 *   因此整类留空；接入时先补事务入口与 applyTagGroupRules，再按上面一行落地（四个 dao 从 AppModule 取）。
 */
export class TagGroupRuleApplier {
}
