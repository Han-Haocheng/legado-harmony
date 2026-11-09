export class Constants {
  static readonly DB_NAME: string = 'legado.db';
  static readonly DB_VERSION: number = 1;
  static readonly PREF_NAME: string = 'legado_settings';
  static readonly BOOK_DIR: string = 'books';
  static readonly DEFAULT_FONT_SIZE: number = 18;
  static readonly DEFAULT_LINE_HEIGHT: number = 1.6;
  static readonly DEFAULT_PAGE_PADDING: number = 20;
}

export enum BookOrigin {
  LOCAL_TXT = 0,
  LOCAL_EPUB = 1
}

export enum ReadTheme {
  LIGHT = 0,
  DARK = 1,
  EYE = 2
}
