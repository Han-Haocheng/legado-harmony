/**
 * 书籍实体。与 Android 侧 Book 保持语义一致的最小集合，
 * 只保留鸿蒙端 MVP 需要的字段。
 */
export class Book {
  id: number = 0;
  /** 书名 */
  name: string = '';
  /** 作者 */
  author: string = '';
  /** 唯一标识：本地书为 file:// 绝对路径 */
  bookUrl: string = '';
  /** 来源类型，见 BookOrigin */
  originType: number = 0;
  /** 封面文件绝对路径，空串表示无封面 */
  coverPath: string = '';
  /** 最新章节标题 */
  latestChapterTitle: string = '';
  /** 章节总数 */
  totalChapterNum: number = 0;
  /** 当前阅读章节下标 */
  durChapterIndex: number = 0;
  /** 当前章节内滚动比例 0..1 */
  durChapterPos: number = 0;
  /** 最后阅读时间（毫秒） */
  durChapterTime: number = 0;
  /** 加入书架时间（毫秒） */
  addTime: number = 0;
  /** 分组 id，0 为默认分组 */
  groupId: number = 0;
  /** 排序权重 */
  orderNum: number = 0;
  /** 累计阅读时长（毫秒） */
  readTime: number = 0;

  static copyOf(other: Book): Book {
    const book = new Book();
    book.id = other.id;
    book.name = other.name;
    book.author = other.author;
    book.bookUrl = other.bookUrl;
    book.originType = other.originType;
    book.coverPath = other.coverPath;
    book.latestChapterTitle = other.latestChapterTitle;
    book.totalChapterNum = other.totalChapterNum;
    book.durChapterIndex = other.durChapterIndex;
    book.durChapterPos = other.durChapterPos;
    book.durChapterTime = other.durChapterTime;
    book.addTime = other.addTime;
    book.groupId = other.groupId;
    book.orderNum = other.orderNum;
    book.readTime = other.readTime;
    return book;
  }
}
