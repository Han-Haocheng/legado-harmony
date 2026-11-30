import { MangaExportFormat } from '../manga/MangaExportFormat';

/**
 * BookExportSettings —— 上游 domain/model/settings/BookExportSettings.kt（17 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类。
 * 形态差异：上游 mangaExportFormat: MangaExportFormat（枚举）；本端 MangaExportFormat 是
 * 「类 + 静态常量」（见 domain/model/manga/MangaExportFormat.ets），字段类型因此是 string，
 * 取值集合不变（'folder' / 'cbz'），默认 'cbz' 与上游 MangaExportFormat.Cbz 一致。
 */
export class BookExportSettings {
  readonly bookExportFileName: string | null;
  readonly episodeExportFileName: string;
  readonly exportCharset: string;
  readonly exportUseReplace: boolean;
  readonly exportToWebDav: boolean;
  readonly exportNoChapterName: boolean;
  readonly enableCustomExport: boolean;
  readonly exportType: number;
  readonly exportPictureFile: boolean;
  readonly parallelExportBook: boolean;
  /** 上游 mangaExportFormat: MangaExportFormat = MangaExportFormat.Cbz */
  readonly mangaExportFormat: string;

  constructor(bookExportFileName: string | null = null, episodeExportFileName: string = '',
    exportCharset: string = 'UTF-8', exportUseReplace: boolean = true, exportToWebDav: boolean = false,
    exportNoChapterName: boolean = false, enableCustomExport: boolean = false, exportType: number = 0,
    exportPictureFile: boolean = false, parallelExportBook: boolean = false,
    mangaExportFormat: string = MangaExportFormat.Cbz) {
    this.bookExportFileName = bookExportFileName;
    this.episodeExportFileName = episodeExportFileName;
    this.exportCharset = exportCharset;
    this.exportUseReplace = exportUseReplace;
    this.exportToWebDav = exportToWebDav;
    this.exportNoChapterName = exportNoChapterName;
    this.enableCustomExport = enableCustomExport;
    this.exportType = exportType;
    this.exportPictureFile = exportPictureFile;
    this.parallelExportBook = parallelExportBook;
    this.mangaExportFormat = mangaExportFormat;
  }
}
