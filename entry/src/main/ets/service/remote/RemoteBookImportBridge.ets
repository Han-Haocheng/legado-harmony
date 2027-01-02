/**
 * 远程书导入落库桥（issue #796）。
 *
 * 上游 RemoteBookRepository.importRemoteBookToShelf / syncBookFromRemote 调 LocalBook.importFiles(uri)。
 * 本端把该边界做成最小桥：
 *   1. ImportPlatform.prepare([uri])（压缩包先 zlib 预解压；普通文件跳过）；
 *   2. ImportPlatform.createLocalBook().importFiles(uri)（规划 + 落库，同步）；
 *   3. 按 bookUrl 用 BookRepository.getBook 回读持久行（保留 add_time 等 DB 列，避免随后
 *      saveBook=AppModule.books.update(book) 把 add_time 覆盖成内存默认值 0）。
 *
 * 差异（登记见 docs/known-deviations.md「远程书导入平台端口（issue #796…）」）：
 *   - 返回回读后的持久行（不是上游同一次调用里的 in-memory 实例）；
 *   - 必须 await prepare，故桥为异步；prepare 只对压缩包做异步预解压，普通文件无额外副作用；
 *   - 不触发 ImportService 的 EPUB 异步 enrich / 章节后台解析（只做 LocalBook.importFiles 同语义）。
 */
import { common } from '@kit.AbilityKit';
import { AppDatabase } from '../../data/AppDatabase';
import { Book } from '../../data/entities/Book';
import { BookRepository } from '../../data/repository/BookRepository';
import { ImportPlatform } from '../localBook/import/ImportPlatform';

export class RemoteBookImportBridge {
  private readonly context: common.UIAbilityContext;
  private readonly bookRepository: BookRepository;

  constructor(context: common.UIAbilityContext, bookRepository: BookRepository) {
    this.context = context;
    this.bookRepository = bookRepository;
  }

  async importFiles(uri: string): Promise<Book[]> {
    const platform: ImportPlatform = new ImportPlatform(this.context, AppDatabase.getStore());
    await platform.prepare([uri]);
    const imported: Book[] = platform.createLocalBook().importFiles(uri);
    const books: Book[] = [];
    for (let i = 0; i < imported.length; i++) {
      const stored: Book | null = await this.bookRepository.getBook(imported[i].bookUrl);
      books.push(stored !== null ? stored : imported[i]);
    }
    return books;
  }
}
