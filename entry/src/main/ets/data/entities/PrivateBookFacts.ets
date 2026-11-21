/**
 * 一本书的私密事实（上游 domain/model/PrivateAccess.kt 的 PrivateBookFacts）。
 * 
 * 中心 gate 只拿得到一个 bookUrl，需要「是否私密」与「分组位掩码」两项才能复用分组授权语义，
 * BookDao.privateFacts 用一条 SQL 同时算出：isPrivate 是 CASE 表达式，groupMask 是
 * `COALESCE((SELECT `group` ...), 0)` 的别名。
 */
export class PrivateBookFacts {
  isPrivate: boolean = false;
  /** books.group 的位掩码（上游列名 group，本端 1.0 历史表列名 group_id） */
  groupMask: number = 0;
}
