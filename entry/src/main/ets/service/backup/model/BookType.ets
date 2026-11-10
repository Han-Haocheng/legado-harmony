/**
 * 取自上游 `constant/BookType.kt`，数值逐字一致。
 */
export class BookType {
  static readonly video: number = 0b100;
  static readonly text: number = 0b1000;
  static readonly audio: number = 0b100000;
  static readonly image: number = 0b1000000;
  static readonly webFile: number = 0b10000000;
  static readonly local: number = 0b100000000;
  static readonly notShelf: number = 0b100_0000_0000;
  static readonly allBookType: number = BookType.text | BookType.image | BookType.audio
    | BookType.video | BookType.webFile;
  static readonly localTag: string = 'loc_book';
  static readonly webDavTag: string = 'webDav::';
}
