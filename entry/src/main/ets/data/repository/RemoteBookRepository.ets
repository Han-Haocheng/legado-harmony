/**
 * 上游 data/repository/RemoteBookRepository.kt（157 行）—— 远程书（WebDAV）仓储 1:1 落地。
 *
 * 方法面对齐：getWebDav / refreshLocalBook / syncBookFromRemote / uploadBook / createWebDav /
 * getDefaultBookWebDav / loadBooks / downloadBook / importRemoteBookToShelf / flowServers /
 * getServer / saveServer / deleteServer。
 *
 * 平台边界（B 类，装配见 di/AppModule；未注入端口不在本文件伪造）：
 *  - 上游 appDb.serverDao -> 构造参数 serverDao（既有）。
 *  - 上游 AppWebDav.defaultBookWebDav -> 构造参数 appWebDav（AppWebDav.of(...)）。
 *  - 上游 AppConfigStore.getLong(PreferKey.remoteServerId) -> 构造参数 remoteServerId（缺省 null）。
 *  - 上游 LocalBook.importFiles(uri) -> 构造参数 importFiles（异步落库桥端口；#796 由 RemoteBookImportBridge 装配）。
 *  - 上游 Book.save() -> 构造参数 saveBook（AppModule 注入 AppModule.books.update；
 *    applyTagGroupRulesForBook 标签规则副作用未接，见 README/known-deviations）。
 *  - 上游 suspend fun -> Promise；Flow<List<Server>> -> Promise<Server[]>（沿用既有）。
 *
 * TODO(缺 Flow + 表失效通知)：上游 flowLocalBooks()（RemoteBookRepository.kt:133-139）用
 *   appDb.invalidationTrackerFlow("books") + debounceSkippingFirst + mapLatest { bookDao.getLocal() }。
 *   本端既无 Flow 也无 Room 的失效通知通道，整方法留空，不宣称已覆盖。
 */
import { Book } from '../entities/Book';
import { Server } from '../entities/Server';
import { ServerDao } from '../dao/ServerDao';
import { AppWebDav } from '../../help/AppWebDav';
import { Authorization } from '../../help/webdav/Authorization';
import { RemoteBook } from '../../model/remote/RemoteBook';
import { RemoteBookWebDav } from '../../model/remote/RemoteBookWebDav';
import { AnalyzeUrl } from '../../model/analyzeRule/AnalyzeUrl';
import { CustomUrl } from '../../model/analyzeRule/CustomUrl';
import { AppConst } from '../../constant/AppConst';
import { BookType } from '../../constant/BookType';
import { getRemoteUrl, isLocal } from '../../help/book/BookExtensions';
import { isContentScheme } from '../../utils/StringExtensions';
import { pathOf } from '../../service/localBook/import/ImportFiles';
import { NoStackTraceException } from '../../exception/NoStackTraceException';

/** 组合根注入的端口（对应上游 AppWebDav/AppConfigStore/LocalBook/Book.save 四处全局访问）。 */
export interface RemoteBookRepositoryDeps {
  serverDao: ServerDao;
  /** 上游 AppWebDav.defaultBookWebDav（AppWebDav 实例） */
  appWebDav: AppWebDav;
  /** 上游 AppConfigStore.getLong(PreferKey.remoteServerId)：缺键/不可转换返回 null */
  remoteServerId: () => number | null;
  /** 上游 LocalBook.importFiles(uri)（落库桥端口；#796 由 RemoteBookImportBridge 装配，prepare 需异步） */
  importFiles: (uri: string) => Promise<Book[]>;
  /** 上游 Book.save()（落库/更新） */
  saveBook: (book: Book) => Promise<void>;
}

export class RemoteBookRepository {
  private readonly serverDao: ServerDao;
  private readonly appWebDav: AppWebDav;
  private readonly remoteServerIdValue: () => number | null;
  private readonly importFilesValue: (uri: string) => Promise<Book[]>;
  private readonly saveBookValue: (book: Book) => Promise<void>;

  constructor(deps: RemoteBookRepositoryDeps) {
    this.serverDao = deps.serverDao;
    this.appWebDav = deps.appWebDav;
    this.remoteServerIdValue = deps.remoteServerId;
    this.importFilesValue = deps.importFiles;
    this.saveBookValue = deps.saveBook;
  }

  // ---- 远程书（WebDAV）链 --------------------------------------------------------

  /**
   * 上游 suspend fun getWebDav(book: Book): RemoteBookWebDav?（RemoteBookRepository.kt:33-52）。
   * 三段回落：remoteUrl 里的 serverID -> 选中的 remoteServerId -> AppWebDav.defaultBookWebDav。
   */
  async getWebDav(book: Book): Promise<RemoteBookWebDav | null> {
    const remoteUrl: string | null = getRemoteUrl(book);
    const serverId: number | null = remoteUrl === null ? null : AnalyzeUrl.create(remoteUrl).serverID;
    if (serverId !== null && serverId !== AppConst.DEFAULT_WEBDAV_ID) {
      const server: Server | null = await this.serverDao.get(serverId);
      const config = server === null ? null : server.getWebDavConfig();
      if (config !== null) {
        return await RemoteBookWebDav.create(config.url,
          new Authorization(config.username, config.password), serverId);
      }
    }
    const currentServerId: number = this.remoteServerIdValue() ?? AppConst.DEFAULT_WEBDAV_ID;
    if (currentServerId !== AppConst.DEFAULT_WEBDAV_ID) {
      const server: Server | null = await this.serverDao.get(currentServerId);
      const config = server === null ? null : server.getWebDavConfig();
      if (config !== null) {
        return await RemoteBookWebDav.create(config.url,
          new Authorization(config.username, config.password), currentServerId);
      }
    }
    return this.appWebDav.defaultBookWebDav;
  }

  /** 上游 suspend fun refreshLocalBook(book: Book): Boolean（RemoteBookRepository.kt:54-70） */
  async refreshLocalBook(book: Book): Promise<boolean> {
    if (!isLocal(book)) return false;
    const remoteUrl: string | null = getRemoteUrl(book);
    if (remoteUrl === null) return false;
    const webDav: RemoteBookWebDav | null = await this.getWebDav(book);
    if (webDav === null) throw new NoStackTraceException('webDav没有配置');
    const remoteBook: RemoteBook | null = await webDav.getRemoteBook(remoteUrl);
    if (remoteBook === null) {
      book.origin = BookType.localTag;
      return true;
    }
    if (remoteBook.lastModify > book.lastCheckTime) {
      const uri: string = await webDav.downloadRemoteBook(remoteBook);
      book.bookUrl = isContentScheme(uri) ? uri : pathOf(uri);
      book.lastCheckTime = remoteBook.lastModify;
      return true;
    }
    return false;
  }

  /** 上游 suspend fun syncBookFromRemote(book: Book): Book（RemoteBookRepository.kt:72-85） */
  async syncBookFromRemote(book: Book): Promise<Book> {
    const remoteUrl: string | null = getRemoteUrl(book);
    if (remoteUrl === null) throw new NoStackTraceException('不是远程书籍');
    const webDav: RemoteBookWebDav | null = await this.getWebDav(book);
    if (webDav === null) throw new NoStackTraceException('webDav没有配置');
    const remoteBook: RemoteBook | null = await webDav.getRemoteBook(remoteUrl);
    if (remoteBook === null) throw new NoStackTraceException('远程文件不存在');
    const downloadBookUri: string = await webDav.downloadRemoteBook(remoteBook);
    const importedBooks: Book[] = await this.importFilesValue(downloadBookUri);
    if (importedBooks.length === 0) throw new NoStackTraceException('导入失败');
    const newBook: Book = importedBooks[0];
    newBook.durChapterIndex = book.durChapterIndex;
    newBook.durChapterPos = book.durChapterPos;
    newBook.order = book.order;
    newBook.group = book.group;
    return newBook;
  }

  /** 上游 suspend fun uploadBook(book: Book)（RemoteBookRepository.kt:87-91） */
  async uploadBook(book: Book): Promise<void> {
    const webDav: RemoteBookWebDav | null = await this.getWebDav(book);
    if (webDav === null) throw new NoStackTraceException('未配置webDav');
    await webDav.upload(book);
    book.lastCheckTime = Date.now();
  }

  /** 上游 suspend fun createWebDav(serverId: Long): RemoteBookWebDav?（RemoteBookRepository.kt:93-100） */
  async createWebDav(serverId: number): Promise<RemoteBookWebDav | null> {
    const server: Server | null = await this.serverDao.get(serverId);
    const config = server === null ? null : server.getWebDavConfig();
    if (config === null) return null;
    const authorization = new Authorization(config.username, config.password);
    return await RemoteBookWebDav.create(config.url, authorization, serverId);
  }

  /** 上游 fun getDefaultBookWebDav(): RemoteBookWebDav?（RemoteBookRepository.kt:102-104） */
  getDefaultBookWebDav(): RemoteBookWebDav | null {
    return this.appWebDav.defaultBookWebDav;
  }

  /** 上游 suspend fun loadBooks(webDav, path: String?): List<RemoteBook>（RemoteBookRepository.kt:106-112） */
  async loadBooks(webDav: RemoteBookWebDav, path: string | null): Promise<RemoteBook[]> {
    const url: string = path === null ? webDav.rootBookUrl : path;
    return await webDav.getRemoteBookList(url);
  }

  /** 上游 suspend fun downloadBook(webDav, remoteBook)（RemoteBookRepository.kt:114-117） */
  async downloadBook(webDav: RemoteBookWebDav, remoteBook: RemoteBook): Promise<string> {
    return await webDav.downloadRemoteBook(remoteBook);
  }

  /**
   * 上游 suspend fun importRemoteBookToShelf(webDav, remoteBook): Book?（RemoteBookRepository.kt:119-130）
   * 导入后把 origin 改成 webDavTag + CustomUrl(remoteBook.path).putAttribute("serverID", serverID) 并落库。
   */
  async importRemoteBookToShelf(webDav: RemoteBookWebDav, remoteBook: RemoteBook): Promise<Book | null> {
    const downloadBookUri: string = await this.downloadBook(webDav, remoteBook);
    const books: Book[] = await this.importFilesValue(downloadBookUri);
    const book: Book | null = books.length > 0 ? books[0] : null;
    if (book !== null) {
      book.origin = BookType.webDavTag + new CustomUrl(remoteBook.path)
        .putAttribute('serverID', webDav.serverID)
        .toString();
      await this.saveBookValue(book);
    }
    return book;
  }

  // ---- 服务器台账（既有形状差异：Flow → Promise） --------------------------------

  /** 上游 fun flowServers(): Flow<List<Server>>（serverDao.observeAll()） */
  async flowServers(): Promise<Server[]> {
    return this.serverDao.observeAll();
  }

  /** 上游 suspend fun getServer(id: Long): Server? */
  async getServer(id: number): Promise<Server | null> {
    return this.serverDao.get(id);
  }

  /** 上游 suspend fun saveServer(server)（serverDao.insert） */
  async saveServer(server: Server): Promise<void> {
    await this.serverDao.insert(server);
  }

  /** 上游 suspend fun deleteServer(server)（serverDao.delete） */
  async deleteServer(server: Server): Promise<void> {
    await this.serverDao.delete(server);
  }
}
