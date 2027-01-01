/**
 * 书源列表规则（上游 data/entities/rule/BookListRule.kt，pin 2e2c63c3）。
 * 搜索 / 发现结果的 10 个公共字段（interface，无实现）。
 */
export interface BookListRule {
  bookList: string | null;
  name: string | null;
  author: string | null;
  intro: string | null;
  kind: string | null;
  lastChapter: string | null;
  updateTime: string | null;
  bookUrl: string | null;
  coverUrl: string | null;
  wordCount: string | null;
}
