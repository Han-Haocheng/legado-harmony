/**
 * MangaExportFormat —— 上游 domain/model/manga/MangaExportFormat.kt（10 行）逐项复刻。
 *
 * 形态差异：同 model/MatchMode.ets——上游是「带 value 的 enum + companion fromValue()」，
 * ArkTS enum 不能挂方法，改用类 + 静态常量，常量值即上游的 value 字符串。
 */
export class MangaExportFormat {
  static readonly Folder: string = 'folder';
  static readonly Cbz: string = 'cbz';

  /** 上游 companion object { fun fromValue(value: String?): MangaExportFormat = entries.firstOrNull { it.value == value } ?: Cbz } */
  static fromValue(value: string | null): string {
    if (value === MangaExportFormat.Folder) {
      return MangaExportFormat.Folder;
    }
    return MangaExportFormat.Cbz;
  }
}
