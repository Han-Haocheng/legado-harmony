import { Book } from '../entities/Book';
import { Server } from '../entities/Server';
import { ServerDao } from '../dao/ServerDao';

/**
 * 上游 data/repository/RemoteBookRepository.kt（157 行）—— 远程书（WebDAV）仓储。
 *
 * 本端已能 1:1 落地的只有「服务器台账」这一组（Server / ServerDao 都已入仓）；
 * 其余方法全部压在下面这些未移植模块上，方法体保留上游签名并显式抛「未移植」：
 *   - help/AppWebDav（defaultBookWebDav / uploadBookProgress …）
 *   - model/remote/RemoteBook、RemoteBookWebDav（远端书目、下载、上传、列目录）
 *   - help/book 的 getRemoteUrl() / isLocal 扩展（本端 help/book 下无对应函数）
 *   - model/localBook/LocalBook.importFiles 已存在（可复用），但它返回的 Book 与「导入后落库」还要 BookDao
 *   - lib/webdav/Authorization、model/analyzeRule/CustomUrl（服务器属性拼装）
 *   - Room 的 invalidationTrackerFlow（flowLocalBooks 的防抖流；本端无 Flow/表失效通知）
 *
 * TODO(缺 Flow + 表失效通知)：上游 flowLocalBooks() 用 invalidationTrackerFlow("books") + debounceSkippingFirst
 *   + mapLatest { bookDao.getLocal() }。本端既无 Flow 也无 Room 的失效通知通道，整方法留空。
 * TODO(缺 getWebDav 的前置)：getWebDav(book) 先按 remoteUrl 里的 serverID 找服务器，再回落到 PreferKey.remoteServerId，
 *   最后回落到 AppWebDav.defaultBookWebDav —— 三段都依赖未移植模块。
 */
export class RemoteBookRepository {
  private readonly serverDao: ServerDao;

  constructor(serverDao: ServerDao) {
    this.serverDao = serverDao;
  }

  // ---- 服务器台账（已可落地，形状差异：Flow → Promise） --------------------------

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

  // ---- 未接入（依赖缺失） -------------------------------------------------------

  /*
   * TODO(缺 AppWebDav + RemoteBookWebDav + AnalyzeUrl.serverID + Serializer)：
   *   suspend fun getWebDav(book: Book): RemoteBookWebDav?
   *   suspend fun createWebDav(serverId: Long): RemoteBookWebDav?
   *   fun getDefaultBookWebDav(): RemoteBookWebDav?
   *
   * TODO(缺 RemoteBookWebDav + RemoteBook + LocalBook.importFiles 的落库链)：
   *   suspend fun refreshLocalBook(book): Boolean          —— 远端更新则下载、改 bookUrl/lastCheckTime
   *   suspend fun syncBookFromRemote(book): Book           —— 下载 + 导入 + 继承阅读进度/分组/顺序
   *   suspend fun uploadBook(book)                         —— 上传 + 刷新 lastCheckTime
   *   suspend fun loadBooks(webDav, path): List<RemoteBook>
   *   suspend fun downloadBook(webDav, remoteBook)
   *   suspend fun importRemoteBookToShelf(webDav, remoteBook): Book? —— 导入后把 origin 改成 webDavTag + 属性
   */
}
