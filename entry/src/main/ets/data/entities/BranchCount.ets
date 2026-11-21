/**
 * 分支计数投影（上游 data/dao/AiChatDao.kt 里与 DAO 同文件的 data class BranchCount）。
 *
 * AiChatDao.getBranchCounts 按 conversationId 聚合：`SELECT parentMessageId, COUNT(*) as cnt`，
 * 两个列名都不是 ai_chat_messages 的建表列名（cnt 是表达式别名），读结果集按名字取列即可；
 * 该表列名与上游一致，不存在 1.0 历史表的改名问题。
 */
export class BranchCount {
  /** 父消息 id（null 表示该消息没有父，不计入分支） */
  parentMessageId: string = '';
  /** 该父消息下的分支条数 */
  cnt: number = 0;
}
