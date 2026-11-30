import { MangaExportFormat } from '../model/manga/MangaExportFormat';

/**
 * MangaExportGateway —— 上游 domain/gateway/MangaExportGateway.kt（14 行，1 个方法）逐项复刻。
 *
 * 上游注释（语义要保留）：只导出已缓存的原始图片；返回创建出来的文件/目录名。
 * 形态差异：MangaExportFormat 在本端是「类 + 静态常量」，参数类型因此是 string
 * （取值 'folder' / 'cbz'，见 domain/model/manga/MangaExportFormat.ets）；
 * 回调参数 (completed: Int, total: Int) -> Unit 用 ArkTS 函数类型表达。
 */
export interface MangaExportGateway {
  /** 上游 suspend fun export(bookUrl, destination, format: MangaExportFormat, fileNameTemplate: String?, onProgress): String */
  export(bookUrl: string, destination: string, format: string, fileNameTemplate: string | null,
    onProgress: (completed: number, total: number) => void): Promise<string>;
}
