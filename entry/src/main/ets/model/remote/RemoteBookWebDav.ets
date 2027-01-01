/**
 * 上游 model/remote/RemoteBookWebDav.kt（93 行）的 ArkTS 1:1 转写（model 批 M-5 / #678）。
 *
 * 对齐口径：类名 / 字段名 / 公开方法名 / 错误文案 / 调用顺序对齐；本文件是 CustomUrl（M-2）与
 * QueryTTF 之后的**接线点**：upload 成功后用 `CustomUrl(putUrl).putAttribute("serverID", serverID).toString()`
 * 回写 `book.origin = webDavTag + ...`。
 *
 * 平台差异（B 档，登记见 cases/model-remote-m5/README.md）：
 *   - 上游 init { runBlocking { WebDav(...).makeAsDir() } }：ArkTS 构造器不能 await，改为 `init()` /
 *     静态 `RemoteBookWebDav.create(...)`；直接 `new` 后必须 await init() 才与上游构造完成等价。
 *   - `OtherSettingsGateway`（Koin）→ `RemoteBookWebDavPlatform.defaultBookTreeUri()`；
 *     `NetworkUtils.isAvailable` → `networkAvailable()`；`LocalBook.saveBookFile(InputStream, name)` →
 *     `saveBookFile(Uint8Array, name)`（本端 WebDav.download() 返回 Uint8Array）；`book.update()` →
 *     `updateBook(book)`；`android.net.Uri` 的 isContentScheme/path/读流 → 平台端口三方法。
 *     端口未注入时显式抛错（fail-closed），不伪造网络/保存位置/落库。
 *   - 上游 `WebDav.downloadInputStream()/upload(Uri)/upload(path)` → 本端 `WebDav.download()` /
 *     `WebDav.upload(Uint8Array)` / `WebDav.uploadFile(path)`（本地 WebDav 的既有方法面）。
 *   - Kotlin `suspend fun` → `Promise`；`Uri` → string。
 */
import { Authorization } from '../../help/webdav/Authorization';
import { WebDav } from '../../help/webdav/WebDav';
import { WebDavFile } from '../../help/webdav/WebDavFile';
import { AppPattern } from '../../service/localBook/import/Models';
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import { Book } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { CustomUrl } from '../analyzeRule/CustomUrl';
import { RemoteBook } from './RemoteBook';
import { RemoteBookManager } from './RemoteBookManager';

/** 上游 Koin/Android/LocalBook 在本文件用到的边界（组合根注入；未注入即 fail-closed）。 */
export interface RemoteBookWebDavPlatform {
  /** 上游 NetworkUtils.isAvailable() */
  networkAvailable(): boolean;
  /** 上游 otherSettingsGateway.currentSettings.defaultBookTreeUri（OtherSettingsGateway.currentSettings 在本端为 Promise） */
  defaultBookTreeUri(): Promise<string | null>;
  /** 上游 LocalBook.saveBookFile(inputStream, fileName) 的 Ui 串；本端入参为一次性读出的字节 */
  saveBookFile(input: Uint8Array, fileName: string): Promise<string>;
  /** 上游 book.update()（help/book/BookExtensions.kt） */
  updateBook(book: Book): Promise<void>;
  /** 上游 android.net.Uri.isContentScheme() */
  isContentScheme(uri: string): boolean;
  /** 上游 android.net.Uri.path（缺失返回 null） */
  uriPath(uri: string): string | null;
  /** 上游 WebDav.upload(localBookUri) 的 InputStream 读取面 */
  readContentBytes(uri: string): Promise<Uint8Array>;
}

export class RemoteBookWebDav extends RemoteBookManager {
  readonly rootBookUrl: string;
  readonly authorization: Authorization;
  readonly serverID: number | null;
  private readonly platformValue: RemoteBookWebDavPlatform | null;
  private static platformPort: RemoteBookWebDavPlatform | null = null;

  /** 组合根装配（对应上游 Koin GlobalContext）；显式传入构造参数优先。 */
  static installPlatform(port: RemoteBookWebDavPlatform | null): void {
    RemoteBookWebDav.platformPort = port;
  }

  constructor(rootBookUrl: string, authorization: Authorization, serverID: number | null = null,
    platform: RemoteBookWebDavPlatform | null = null) {
    super();
    this.rootBookUrl = rootBookUrl;
    this.authorization = authorization;
    this.serverID = serverID;
    this.platformValue = platform !== null ? platform : RemoteBookWebDav.platformPort;
  }

  /** 上游 init 的等价入口：WebDav(rootBookUrl, authorization).makeAsDir()（构造期 runBlocking）。 */
  async init(): Promise<void> {
    await new WebDav(this.rootBookUrl, this.authorization).makeAsDir();
  }

  /** 上游 `RemoteBookWebDav(...)` 构造完成（含 init）的等价静态入口。 */
  static async create(rootBookUrl: string, authorization: Authorization, serverID: number | null = null,
    platform: RemoteBookWebDavPlatform | null = null): Promise<RemoteBookWebDav> {
    const manager: RemoteBookWebDav = new RemoteBookWebDav(rootBookUrl, authorization, serverID, platform);
    await manager.init();
    return manager;
  }

  private requirePlatform(): RemoteBookWebDavPlatform {
    const port: RemoteBookWebDavPlatform | null = this.platformValue;
    if (port === null) {
      throw new Error('RemoteBookWebDav: RemoteBookWebDavPlatform 未注入（installPlatform 未调用）');
    }
    return port;
  }

  /** 上游 `if (!NetworkUtils.isAvailable()) throw NoStackTraceException("网络不可用")` */
  private checkNetwork(platform: RemoteBookWebDavPlatform): void {
    if (!platform.networkAvailable()) {
      throw new NoStackTraceException('网络不可用');
    }
  }

  async getRemoteBookList(path: string): Promise<RemoteBook[]> {
    const platform: RemoteBookWebDavPlatform = this.requirePlatform();
    this.checkNetwork(platform);
    const remoteBooks: RemoteBook[] = [];
    // 读取文件列表
    const remoteWebDavFileList: WebDavFile[] = await new WebDav(path, this.authorization).listFiles();
    for (let i = 0; i < remoteWebDavFileList.length; i++) {
      const webDavFile: WebDavFile = remoteWebDavFileList[i];
      if (webDavFile.isDir
        || AppPattern.bookFileRegex.test(webDavFile.displayName)
        || AppPattern.archiveFileRegex.test(webDavFile.displayName)) {
        // 扩展名符合阅读的格式则认为是书籍
        remoteBooks.push(RemoteBook.fromWebDavFile(webDavFile));
      }
    }
    return remoteBooks;
  }

  async getRemoteBook(path: string): Promise<RemoteBook | null> {
    const platform: RemoteBookWebDavPlatform = this.requirePlatform();
    this.checkNetwork(platform);
    const webDavFile: WebDavFile | null = await new WebDav(path, this.authorization).getWebDavFile();
    if (webDavFile === null) {
      return null;
    }
    return RemoteBook.fromWebDavFile(webDavFile);
  }

  async downloadRemoteBook(remoteBook: RemoteBook): Promise<string> {
    const platform: RemoteBookWebDavPlatform = this.requirePlatform();
    // 上游：先查保存位置，再查网络（顺序与文案逐字对齐）
    const bookTreeUri: string | null = await platform.defaultBookTreeUri();
    if (bookTreeUri === null) {
      throw new NoStackTraceException('没有设置书籍保存位置!');
    }
    this.checkNetwork(platform);
    const webdav: WebDav = new WebDav(remoteBook.path, this.authorization);
    const inputStream: Uint8Array = await webdav.download();
    return await platform.saveBookFile(inputStream, remoteBook.filename);
  }

  async upload(book: Book): Promise<void> {
    const platform: RemoteBookWebDavPlatform = this.requirePlatform();
    this.checkNetwork(platform);
    const localBookUri: string = book.bookUrl;
    const putUrl: string = this.rootBookUrl + book.originName;
    const webDav: WebDav = new WebDav(putUrl, this.authorization);
    if (platform.isContentScheme(localBookUri)) {
      const bytes: Uint8Array = await platform.readContentBytes(localBookUri);
      await webDav.upload(bytes);
    } else {
      const localPath: string | null = platform.uriPath(localBookUri);
      if (localPath === null) {
        throw new Error('RemoteBookWebDav: 本地书 URI 无路径: ' + localBookUri);
      }
      await webDav.uploadFile(localPath);
    }
    book.origin = BookType.webDavTag + new CustomUrl(putUrl)
      .putAttribute('serverID', this.serverID)
      .toString();
    await platform.updateBook(book);
  }

  async delete(remoteBookUrl: string): Promise<void> {
    const platform: RemoteBookWebDavPlatform = this.requirePlatform();
    this.checkNetwork(platform);
    await new WebDav(remoteBookUrl, this.authorization).delete();
  }
}
