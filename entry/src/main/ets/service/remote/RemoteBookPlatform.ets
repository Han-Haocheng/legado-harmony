/**
 * 远程书（WebDAV）平台端口实现（issue #796）。
 *
 * 对应上游 Koin / Android / LocalBook 的边界（实现 model/remote/RemoteBookWebDav.ets 的
 * RemoteBookWebDavPlatform 7 方法与 model/remote/RemoteBook.ets 的 RemoteBookShelfPort 1 方法）：
 *   - RemoteBookWebDavPlatform：networkAvailable / defaultBookTreeUri / saveBookFile / updateBook /
 *     isContentScheme / uriPath / readContentBytes；
 *   - RemoteBookShelfPort：isOnBookShelf（复用 RdbBookStore.hasFile 同步 RDB 查询）。
 *
 * 存储口径 = C 类平台替身（docs/known-deviations.md「远程书导入平台端口（issue #796…）」）：
 *   - defaultBookTreeUri：读 OtherSettings.defaultBookTreeUri；空/空白回落 file://<filesDir>/books；
 *   - saveBookFile：写 <filesDir>/books/<safeFileName(fileName)>（与本地导入 ImportPlatform 同目录、
 *     同 safeFileName 规则），返回 file:// uri；不按 defaultBookTreeUri 的 scheme 分路（无 SAF 写入）；
 *   - content:// 不读不写：readContentBytes 对 content:// 显式抛错，uriPath 对 content:// 返回 null。
 */
import { relationalStore } from '@kit.ArkData';
import { Book } from '../../data/entities/Book';
import { Constants } from '../../common/Constants';
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { FileUtils } from '../../utils/FileUtils';
import { isAvailable } from '../../utils/NetworkUtils';
import { isContentScheme as stringIsContentScheme } from '../../utils/StringExtensions';
import { safeFileName, pathOf, uriOf } from '../localBook/import/ImportFiles';
import { RdbBookStore } from '../localBook/import/BookStoreRdb';
import { RemoteBookWebDavPlatform } from '../../model/remote/RemoteBookWebDav';
import { RemoteBookShelfPort } from '../../model/remote/RemoteBook';

export class RemoteBookWebDavPlatformImpl implements RemoteBookWebDavPlatform {
  private readonly booksDir: string;
  private readonly updateBookCallback: (book: Book) => Promise<void>;

  constructor(filesDir: string, updateBook: (book: Book) => Promise<void>) {
    this.booksDir = filesDir + '/' + Constants.BOOK_DIR;
    this.updateBookCallback = updateBook;
  }

  /** 上游 NetworkUtils.isAvailable()：复用 utils/NetworkUtils 唯一实现 */
  networkAvailable(): boolean {
    return isAvailable();
  }

  /**
   * 上游 otherSettingsGateway.currentSettings.defaultBookTreeUri。
   * 替身：未配置（null/空白）时回落应用沙箱 books 目录，使 downloadRemoteBook 的
   * 「保存位置非空」检查可通过；配置了非空值时原样返回（saveBookFile 不按该值写）。
   */
  async defaultBookTreeUri(): Promise<string | null> {
    const uri: string | null = SettingsGateways.other.currentSettings.defaultBookTreeUri;
    if (uri !== null && uri.trim().length > 0) {
      return uri;
    }
    return uriOf(this.booksDir);
  }

  /**
   * 上游 LocalBook.saveBookFile(inputStream, fileName) 的平台替身：
   * 写 <filesDir>/books/<safeFileName>（与本地导入落盘同口径），返回 file:// uri。
   */
  async saveBookFile(input: Uint8Array, fileName: string): Promise<string> {
    const destPath: string = this.booksDir + '/' + safeFileName(fileName);
    if (!FileUtils.writeBytes(destPath, input)) {
      throw new NoStackTraceException('保存书籍文件失败: ' + destPath);
    }
    return uriOf(destPath);
  }

  /** 上游 book.update()：由组合根注入（AppModule.books.update） */
  async updateBook(book: Book): Promise<void> {
    await this.updateBookCallback(book);
  }

  /** 上游 android.net.Uri.isContentScheme()：复用 utils/StringExtensions 唯一实现 */
  isContentScheme(uri: string): boolean {
    return stringIsContentScheme(uri);
  }

  /** 上游 android.net.Uri.path：file:// 去前缀取路径；content:// 无 SAF 路径映射返回 null */
  uriPath(uri: string): string | null {
    if (stringIsContentScheme(uri)) {
      return null;
    }
    const path: string = pathOf(uri);
    return path.length > 0 ? path : null;
  }

  /** 上游 WebDav.upload(localBookUri) 的 InputStream 读取面：读本地文件字节；content:// 显式抛错 */
  async readContentBytes(uri: string): Promise<Uint8Array> {
    if (stringIsContentScheme(uri)) {
      throw new NoStackTraceException('RemoteBookWebDavPlatform: 不支持读取 content:// URI（无 SAF 权限面）: ' + uri);
    }
    const path: string = pathOf(uri);
    const bytes: Uint8Array | null = FileUtils.readBytes(path);
    if (bytes === null) {
      throw new NoStackTraceException('RemoteBookWebDavPlatform: 读取本地文件失败: ' + path);
    }
    return bytes;
  }
}

/** 上游 LocalBook.isOnBookShelf(fileName) = appDb.bookDao.hasFile(fileName)；本端同步 RDB 查询 */
export class RemoteBookShelfPortImpl implements RemoteBookShelfPort {
  private readonly bookStore: RdbBookStore;

  constructor(store: relationalStore.RdbStore) {
    this.bookStore = new RdbBookStore(store);
  }

  isOnBookShelf(fileName: string): boolean {
    return this.bookStore.hasFile(fileName);
  }
}
