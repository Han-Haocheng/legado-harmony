/**
 * 分组书目计数（上游 data/dao/BookDao.kt 里与 DAO 同文件的 data class）。
 * 
 * BookDao.flowSystemGroupCounts 是一条 UNION ALL 查询：第一段给列起名
 * `AS groupId` / `AS count`，后续各段只有表达式（SQLite 取第一段的列名），所以读结果集时
 * 这两个名字是别名而不是 books 的列。
 */
export class GroupBookCount {
  /** 上游 BookGroup.Id* 之一（系统分组的负数 id 或用户分组 id） */
  groupId: number = 0;
  count: number = 0;
}
