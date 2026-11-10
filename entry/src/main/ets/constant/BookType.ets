/**
 * 上游 constant/BookType.kt 的位标记常量（批 1 收敛：合并前有 4 份独立声明——
 * data/entities/Book.ets、constant/BookType.ets、service/search/data/entities/Book.ets、
 * service/localBook/import/Models.ets）。数值逐字对齐上游，取四份声明的并集。
 */
export class BookType {
  /** 4 视频 */
  static readonly video: number = 0b100;
  /** 8 文本 */
  static readonly text: number = 0b1000;
  /** 16 更新失败 */
  static readonly updateError: number = 0b10000;
  /** 32 音频 */
  static readonly audio: number = 0b100000;
  /** 64 图片（漫画） */
  static readonly image: number = 0b1000000;
  /** 128 只提供下载服务的网站 */
  static readonly webFile: number = 0b10000000;
  /** 256 本地书籍 */
  static readonly local: number = 0b100000000;
  /** 512 从压缩包解压而来 */
  static readonly archive: number = 0b1000000000;
  /** 1024 未正式加入书架的临时阅读书籍 */
  static readonly notShelf: number = 0b100_0000_0000;
  /** 上游 allBookType = text | image | audio | video | webFile */
  static readonly allBookType: number = BookType.text | BookType.image | BookType.audio
    | BookType.video | BookType.webFile;
  /** 本地书籍的书源标志（origin 列的默认值） */
  static readonly localTag: string = 'loc_book';
  /** WebDAV 书源前缀 */
  static readonly webDavTag: string = 'webDav::';
}
