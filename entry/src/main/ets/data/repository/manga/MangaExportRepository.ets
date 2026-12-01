import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookDao } from '../../dao/BookDao';
import { BookChapterDao } from '../../dao/BookChapterDao';
import { isImage, isLocal } from '../../../help/book/BookExtensions';
import { MangaExportGateway } from '../../../domain/gateway/MangaExportGateway';
import { MangaExportFormat } from '../../../domain/model/manga/MangaExportFormat';
import { NoStackTraceException } from '../../../service/localBook/import/Models';
import { MangaExportNaming } from '../../../utils/MangaExportNaming';
import { MangaExportPage, MangaExportPageException, MangaExportWriter,
  PreparedMangaExportPage } from './MangaExportWriter';

/**
 * MangaExportRepository —— 上游 data/repository/manga/MangaExportRepository.kt（135 行）逐项复刻。
 *
 * ## C 类偏差（SAF → 沙箱路径，口径见 data/repository/manga/PORTING.md §7）
 *
 * | 项 | 上游 | 本端 | 可证性 |
 * |---|---|---|---|
 * | 目标目录 | `FileDoc.fromDir(destination)`（SAF 树 URI） | 沙箱内绝对路径字符串 | 可证：目录列举 + 写入字节。失效：SAF 的 URI 授权（其他 App 目录里选的目标不可处理） |
 * | 新建文件 | `DocumentFile.createFile(mime, name)` | `fs.openSync(path, CREATE\|READ_WRITE\|TRUNC)` | 可证：同名重名规则一致（uniqueName 1:1） |
 * | 目标名冲突 | `directory.list()` 后 uniqueName | `fs.listFileSync(dir)` 后同一 uniqueName | 可证 |
 *
 * ## 依赖缺口（本文件内已留 seam，不静默改语义）
 *
 * 1. TODO(#6)：`book.isLocal` 分支需要 `LocalMangaLoader`（拆包/目录漫画），尚未移植。
 * 2. TODO(BookHelp)：`flowImages(chapter, content)` 与 `openCachedImage(book, chapter, url)` 在本端不存在，
 *    网络漫画的取图链路缺这两块。
 * 3. TODO(BookHelp)：`book.getExportFileName(\"cbz\", fileNameTemplate)` 的模板展开在本端不存在。
 *
 * 三处 seam 都显式抛 NoStackTraceException（消息里带缺口编号），**不返回空结果假装成功**。
 */
export class MangaExportRepository implements MangaExportGateway {
  private static readonly TEMP_PREFIX: string = 'manga-export-';

  private readonly context: common.UIAbilityContext;
  private readonly bookDao: BookDao;
  private readonly bookChapterDao: BookChapterDao;

  constructor(context: common.UIAbilityContext, bookDao: BookDao, bookChapterDao: BookChapterDao) {
    this.context = context;
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
  }

  /** 上游 suspend fun export(bookUrl, destination, format, fileNameTemplate, onProgress): String */
  async export(bookUrl: string, destination: string, format: string, fileNameTemplate: string | null,
    onProgress: (completed: number, total: number) => void): Promise<string> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null || !isImage(book)) {
      // 上游：application.getString(R.string.no_book)
      throw new NoStackTraceException('没有找到该书籍');
    }
    // An export owns its local archive extraction, independently of the reader's lifetime.
    const localCache: string = this.context.cacheDir + '/' + MangaExportRepository.TEMP_PREFIX
      + MangaExportRepository.uuid();
    try {
      const chapters: BookChapter[] = await this.resolveChapters(book);
      if (chapters.length === 0) {
        throw new NoStackTraceException('没有可导出的内容');
      }
      const pages: MangaExportPage[] = await this.collectPages(book, chapters);
      if (pages.length === 0) {
        throw new NoStackTraceException('没有可导出的内容');
      }
      try {
        // No destination is created until every requested page has passed preflight.
        const prepared: PreparedMangaExportPage[] = await MangaExportWriter.prepare(pages);
        const base: string = MangaExportNaming.safeName(this.exportFileName(book, fileNameTemplate));
        const target: string = this.createTarget(destination, base, format);
        try {
          onProgress(0, prepared.length);
          if (format === MangaExportFormat.Cbz) {
            await MangaExportWriter.writeCbz(prepared, target, localCache + '-cbz',
              onProgress);
          } else {
            await MangaExportWriter.writeFolder(prepared, target, onProgress);
          }
        } catch (err) {
          // Only remove this export's newly created target, including on cancellation.
          MangaExportRepository.deleteTreeQuietly(target);
          throw err as Error;
        }
        return MangaExportRepository.baseNameOf(target);
      } catch (err) {
        if (err instanceof MangaExportPageException) {
          const pageError: MangaExportPageException = err;
          // 上游：feature_manga_export_page_missing(%1$s, %2$d)
          throw new NoStackTraceException('导出第 ' + pageError.page.chapterTitle + ' 章第 '
            + pageError.page.pageNumber + ' 页时取不到图片');
        }
        throw err as Error;
      }
    } finally {
      // 导出自己持有解包缓存，与阅读器生命周期无关；成功失败都删
      MangaExportRepository.deleteTreeQuietly(localCache);
    }
  }

  /** 上游：本地书用 LocalMangaLoader.chapters，网络书用 bookChapterDao 按 index 排序 */
  private async resolveChapters(book: Book): Promise<BookChapter[]> {
    if (isLocal(book)) {
      // TODO(#6)：LocalMangaLoader 未移植。上游此时会先 local.supports(book) 再 local.chapters(book)。
      throw new NoStackTraceException('本地漫画导出依赖 LocalMangaLoader（尚未移植，#6）');
    }
    const list: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
    return list.sort((a: BookChapter, b: BookChapter) => a.index - b.index);
  }

  /** 上游 chapters.flatMap { ... urls.mapIndexed { MangaExportPage(chapter.index + 1, title, i + 1) } } */
  private async collectPages(book: Book, chapters: BookChapter[]): Promise<MangaExportPage[]> {
    const pages: MangaExportPage[] = [];
    for (const chapter of chapters) {
      if (isLocal(book)) {
        // TODO(#6)：local.load(book, chapter).pages
        throw new NoStackTraceException('本地漫画导出依赖 LocalMangaLoader（尚未移植，#6）');
      }
      // TODO(BookHelp)：上游 BookHelp.getContent(book, chapter) + flowImages(chapter, content)
      const urls: string[] = await this.chapterImageUrls(book, chapter);
      if (urls.length === 0 && !chapter.isVolume) {
        throw new NoStackTraceException('第 ' + chapter.title + ' 章取不到图片');
      }
      for (let index = 0; index < urls.length; index++) {
        pages.push(new MangaExportPage(chapter.index + 1, chapter.title, index + 1,
          this.cachedImagePath(book, chapter, urls[index])));
      }
    }
    return pages;
  }

  /** TODO(BookHelp)：上游 BookHelp.getContent + flowImages；本端两块都没有 */
  private async chapterImageUrls(book: Book, chapter: BookChapter): Promise<string[]> {
    throw new NoStackTraceException('漫画取图依赖 BookHelp.getContent/flowImages（尚未移植）');
  }

  /** TODO(BookHelp)：上游 BookHelp.openCachedImage(book, chapter, url) 拿流；本端先按缓存路径约定拼 */
  private cachedImagePath(book: Book, chapter: BookChapter, url: string): string {
    throw new NoStackTraceException('漫画取图依赖 BookHelp.openCachedImage（尚未移植）');
  }

  /** TODO(BookHelp)：上游 book.getExportFileName("cbz", template).removeSuffix(".cbz") */
  private exportFileName(book: Book, fileNameTemplate: string | null): string {
    return book.name;
  }

  /**
   * 上游 private fun createTarget(directory, base, format): FileDoc
   * 本端：directory 是沙箱绝对路径；同名重名规则与上游一致（uniqueName，大小写不敏感）。
   */
  private createTarget(directory: string, base: string, format: string): string {
    const suffix: string = format === MangaExportFormat.Cbz ? '.cbz' : '';
    const existing: Set<string> = new Set<string>();
    if (fs.accessSync(directory)) {
      const names: string[] = fs.listFileSync(directory);
      for (const name of names) existing.add(name);
    } else {
      fs.mkdirSync(directory, true);
    }
    const name: string = MangaExportNaming.uniqueName(base, suffix, existing);
    const target: string = directory + '/' + name;
    if (format === MangaExportFormat.Cbz) {
      // Create a new document, never reuse a pre-existing document returned by a lookup.
      // OpenMode 必须 CREATE|READ_WRITE|TRUNC 三合一（PORTING.md §7）
      const file = fs.openSync(target,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.closeSync(file);
    } else {
      fs.mkdirSync(target, true);
    }
    return target;
  }

  private static baseNameOf(path: string): string {
    const slash: number = path.lastIndexOf('/');
    return slash < 0 ? path : path.substring(slash + 1);
  }

  private static uuid(): string {
    return Math.random().toString(36).substring(2) + Date.now().toString(36);
  }

  private static deleteTreeQuietly(path: string): void {
    try {
      if (!fs.accessSync(path)) return;
      const stat = fs.statSync(path);
      if (stat.isDirectory()) {
        const names: string[] = fs.listFileSync(path);
        for (const name of names) {
          MangaExportRepository.deleteTreeQuietly(path + '/' + name);
        }
      }
      fs.rmdirSync(path);
    } catch (err) {
      // 清理失败不掩盖主流程异常
    }
  }
}
