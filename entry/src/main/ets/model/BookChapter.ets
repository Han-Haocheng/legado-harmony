/**
 * 章节实体。TXT 用字节偏移定位正文，EPUB 用包内相对路径定位。
 */
export class BookChapter {
  bookUrl: string = '';
  /** 章节序号，从 0 开始 */
  index: number = 0;
  title: string = '';
  /** TXT：正文起始字节偏移；EPUB：包内 xhtml 相对路径 */
  url: string = '';
  /** TXT 用：正文结束字节偏移 */
  endPos: number = 0;
}
