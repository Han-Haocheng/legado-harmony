import { Book } from '../entities/Book';

/**
 * 本地书导入（防抖查询 + 迁移重绑）契约 —— 上游 app/src/main/java/io/legado/app/data/repository/
 * BookImportRepository.kt（53 行）。
 * 唯一实现：BookImportRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 3 个成员逐条对齐；形态差异（唯一允许）：Flow → Promise 一次性读取（上游 invalidationTrackerFlow
 * 的被动刷新降级为调用方轮询，见实现文件头 TODO，不造假 Flow）。
 */
export interface BookImportRepository {
  /** 上游 fun flowLocalBooks(): Flow<List<Book>>（本端一次性读取，见实现文件头 TODO） */
  flowLocalBooks(): Promise<Book[]>;

  /** 上游 suspend fun findByFileName(fileName): Book? */
  findByFileName(fileName: string): Promise<Book | null>;

  /** 上游 suspend fun findAndRebind(fileName, filePath): Book?（迁移重绑：换主键 + 章节偏移迁移 + 缓存目录迁移） */
  findAndRebind(fileName: string, filePath: string): Promise<Book | null>;
}
