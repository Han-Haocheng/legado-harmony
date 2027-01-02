// 平台装配：把 LocalBook 的 12 个边界接到鸿蒙（RDB / 文件 / 压缩包 / 无脚本引擎）。
//
// 与 .refs/import-case/README.md §5 的边界表逐项对应：
//   bookStore            → BookStoreRdb（books + chapters 表，同步事务）
//   archiveService       → ImportArchiveService（fileIo 清单 + zlib 预解压）
//   openStreamOrNull     → FileProbes.openStreamOrNull（fileIo 包装，打不开返回 null）
//   saveBookFile         → 复制解压条目到 filesDir/books，返回 file:// 沙箱路径
//   scriptRunner         → 没有 JS 引擎：返回空 Map，且 importBookFileNameRule 恒为 null
//   epubUpBookInfo       → EpubBookParser.upBookInfo（同步子集：源文件不可读→intro=书籍导入异常、name 空回填
//                          originName；作者/封面仍由 ImportService 导入后异步补，见该文件）
//   umdUpBookInfo        → lib/umd/UmdBookParser.upBookInfo（同步：写封面 + name/author/kind，失败置 intro）
//   pdfUpBookInfo        → PdfBookParser.upBookInfo（同步：真页数不可得→0 章 + intro=书籍导入异常；
//                          封面回填因首页字节是异步的，改挂解析入口 parseChapters，见该文件 issue #388 注释）
//   mobiUpBookInfo       → MobiBookParser.upBookInfo（同步：metadata → name/author/intro + 封面落点，失败置 intro=书籍导入异常）
//   deleteFile           → fileIo.unlinkSync（失败忽略）
//   onRemoveLocalUriCache→ 空实现（鸿蒙端没有 uri 缓存）
//   BookHelp sinks       → 由 di/AppModule.init 注入（本类不再注册，见构造函数的说明）：
//                          BookCacheMaintenanceRepository.clearBookCacheDir / moveBookCacheDir

import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { relationalStore } from '@kit.ArkData';
import { Constants } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { EpubBookParser } from '../../EpubBookParser';
import { PdfBookParser } from '../../PdfBookParser';
import { MobiBookParser } from '../../MobiBookParser';
import { Book } from '../../../data/entities/Book';
import { FileDoc } from './Models';
import { NoStackTraceException } from '../../../exception/NoStackTraceException';
import type { ExtractedFile } from './Models';
import { LocalBook, setAppLogSink } from '../../../model/localBook/LocalBook';
import type { CloseableLike, LocalBookDeps } from '../../../model/localBook/LocalBook';
import { RdbBookStore } from './BookStoreRdb';
import { FileProbes, pathOf, safeFileName, uriOf } from './ImportFiles';
import { ExtractedEntry, ImportArchiveService } from './ImportArchive';
import { UmdBookParser } from '../../../lib/umd/UmdBookParser';

export class ImportPlatform {
  /** 本次导入实际写过的书籍（顺序去重），ImportService 用它回读成鸿蒙 Book */
  readonly bookStore: RdbBookStore;

  private probes: FileProbes;
  private archives: ImportArchiveService;
  private booksDir: string;

  constructor(context: common.UIAbilityContext, store: relationalStore.RdbStore) {
    this.booksDir = context.filesDir + '/' + Constants.BOOK_DIR;
    if (!fileIo.accessSync(this.booksDir)) {
      fileIo.mkdirSync(this.booksDir, true);
    }
    this.probes = new FileProbes(this.booksDir);
    this.archives = new ImportArchiveService(context.cacheDir + '/import-archive');
    this.bookStore = new RdbBookStore(store);
    FileDoc.setProbes((uri: string, isDir: boolean): FileDoc => this.probes.fromUri(uri, isDir),
      (path: string): FileDoc => this.probes.fromFile(path));
    // 封面落点注入（issue #388）：与 ImportService 给 EpubBookParser/UmdBookParser 注入的是同一个
    // context.cacheDir（既有本地书封面落点 cacheDir/covers），PDF 的装配点在本类（本类持有 context）。
    PdfBookParser.setCacheRoot(context.cacheDir);
    // 不在这里注册 BookHelp 的缓存目录 sink：本类只在「导入本地书」时构造，普通用户永远走不到，
    // 原先这里注册的空 lambda 还会把组合根（di/AppModule.init）注入的真实现覆盖掉，
    // 形成「删书/换源报成功但磁盘不降」。sink 统一由 di/AppModule 在启动时注入。
    setAppLogSink((message: string, error: Error | null): void => {
      Logger.warn(message + (error === null ? '' : '\n' + error.message));
    });
  }

  /**
   * 预检：先把选择器 uri 落成沙箱副本（文件）／解析清单并解压压缩包。
   *
   * 单个 uri 失败不在这里抛：错误记在 FileProbes / ImportArchiveService 里，等规划阶段
   * 的 importFile 再抛，这样分块事务的「单本失败计数」与上游一致。
   */
  async prepare(uris: string[]): Promise<void> {
    for (let i = 0; i < uris.length; i++) {
      const uri: string = uris[i];
      let doc: FileDoc | null = null;
      try {
        doc = this.probes.fromUri(uri, false);
      } catch (err) {
        continue;
      }
      if (doc.isDir) {
        continue;
      }
      if (!this.archives.isArchive(doc.name)) {
        continue;
      }
      await this.archives.prepare(doc);
    }
  }

  createLocalBook(): LocalBook {
    const deps: LocalBookDeps = {
      bookStore: this.bookStore,
      archiveService: this.archives,
      openStreamOrNull: (path: string): CloseableLike | null => this.probes.openStreamOrNull(path),
      saveBookFile: (file: ExtractedFile, fileName: string): string => this.saveBookFile(file, fileName),
      scriptRunner: (_js: string, _tempFileName: string): Map<string, string> => new Map<string, string>(),
      epubUpBookInfo: (book: Book): void => EpubBookParser.upBookInfo(book),
      // UMD 的 upBookInfo 是同步的（上游 UmdFile.upBookInfo 也只读文件 + 写封面/元数据），
      // 直接接在规划阶段，不需要像 EPUB 那样挪到事务之后
      umdUpBookInfo: (book: Book): void => UmdBookParser.upBookInfo(book),
      // PDF 平台替身（本端事实，非上游语义）：2026-12-14（issue #270）起 pdfUpBookInfo 已接
      // @kit.PDFKit 的 pdfService 真页数——upBookInfo → PdfBookParser.pageCount(:118-128) →
      // PdfPageCount.pageCountFromPath(:36-67)（loadDocument → PARSE_SUCCESS → getPageCount）；
      // 页位图字节走 PdfBookParser.readImageBytes(:135-157) → PdfPageCount.pageBytesFromPath(:74-118)
      // （getPage(index).getPagePixelMap() → ImagePacker image/jpeg），承载正文 <img src=N>。
      // 编译期：SDK 26.0.1 的 hms 树声明该 kit，本工程 runtimeOS=HarmonyOS（build-profile.json5:6-9），
      // 已随 scripts/build.sh 编译打包通过（读数见 docs/facts/pdf-pipeline.md §2）；运行期设备可用性
      // 未验证（无设备读数，见同页 §4）。替身可证/失效范围登记在 docs/known-deviations.md「产品树」节 PDF 行。
      // 封面回填（上游 upBookCover 等价位）2026-12-15 起由 PdfBookParser.upBookCover 承载，落盘挂在
      // PdfBookParser.parseChapters 的 await 点（本钩子是同步 void）；未接入：kit 的内嵌 PdfView 组件。
      // 语义现状：upBookInfo 只做真页数判定与错误路径（0 章 + intro=书籍导入异常）。
      pdfUpBookInfo: (book: Book): void => PdfBookParser.upBookInfo(book),
      // MOBI 的 upBookInfo 是同步的（上游 MobiFile.upBookInfo 读 metadata + 写封面落点）
      mobiUpBookInfo: (book: Book): void => MobiBookParser.upBookInfo(book),
      deleteFile: (path: string): void => this.deleteFile(path),
      onRemoveLocalUriCache: (_book: Book): void => {
      },
      importBookFileNameRule: (): string | null => null,
    };
    return new LocalBook(deps);
  }

  /** 上游 saveBookFile 落盘：把解压条目复制进 filesDir/books，返回的 uri 即 bookUrl 的来源 */
  private saveBookFile(file: ExtractedFile, fileName: string): string {
    if (!(file instanceof ExtractedEntry)) {
      throw new NoStackTraceException('压缩包条目缺少解压路径: ' + file.name);
    }
    const entry: ExtractedEntry = file as ExtractedEntry;
    const destPath: string = this.booksDir + '/' + safeFileName(fileName);
    this.copyInto(entry.path, destPath);
    return uriOf(destPath);
  }

  /** 上游 FileUtils.delete：封面/文件删除失败不影响导入 */
  private deleteFile(path: string): void {
    try {
      const target: string = pathOf(path);
      if (fileIo.accessSync(target)) {
        fileIo.unlinkSync(target);
      }
    } catch (err) {
      // ignore
    }
  }

  private copyInto(source: string, dest: string): void {
    if (fileIo.accessSync(dest)) {
      try {
        fileIo.unlinkSync(dest);
      } catch (err) {
        // 交给 copyFile 覆盖
      }
    }
    fileIo.copyFileSync(source, dest);
  }
}
