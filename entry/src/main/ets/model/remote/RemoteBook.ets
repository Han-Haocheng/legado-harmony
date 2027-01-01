/**
 * 上游 model/remote/RemoteBook.kt（30 行）的 ArkTS 1:1 转写（model 批 M-5 / #678）。
 *
 * 对齐口径：类名 / 字段名 / 字段顺序 / 默认值逐字对齐；`isDir` 为取值器。
 * 形态差异（平台边界，B 档登记见 cases/model-remote-m5/README.md）：
 *   - 上游次构造 `RemoteBook(webDavFile: WebDavFile)` 读取 `LocalBook.isOnBookShelf(...)`。
 *     本端 `LocalBook` 是实例（非 object），且没有静态单例；因此改为静态工厂
 *     `RemoteBook.fromWebDavFile(webDavFile)` + `RemoteBookShelfPort` 注入（安装点是导入链装配，M-5 无产品消费者）。
 *     端口未注入时显式抛错，不伪造「不在书架」。
 *   - Kotlin `String.substringAfterLast('.')`（无分隔符返回原串）→ 本文件同名 helper。
 */
import { WebDavFile } from '../../help/webdav/WebDavFile';

/** 上游 LocalBook.isOnBookShelf 的端口（LocalBook.kt:isOnBookShelf，本端 LocalBook 为实例方法） */
export interface RemoteBookShelfPort {
  isOnBookShelf(fileName: string): boolean;
}

/** 上游 Kotlin `String.substringAfterLast(delimiter)`：无分隔符时返回原串。 */
function substringAfterLast(text: string, delimiter: string): string {
  const index: number = text.lastIndexOf(delimiter);
  if (index < 0) {
    return text;
  }
  return text.substring(index + delimiter.length);
}

export class RemoteBook {
  readonly filename: string;
  readonly path: string;
  readonly size: number;
  readonly lastModify: number;
  contentType: string;
  isOnBookShelf: boolean;

  private static shelfPort: RemoteBookShelfPort | null = null;

  /** 上游 LocalBook 的装配点（导入链装配；未注入时 fromWebDavFile 对非目录文件显式抛错）。 */
  static installShelfPort(port: RemoteBookShelfPort | null): void {
    RemoteBook.shelfPort = port;
  }

  constructor(filename: string, path: string, size: number, lastModify: number,
    contentType: string = 'folder', isOnBookShelf: boolean = false) {
    this.filename = filename;
    this.path = path;
    this.size = size;
    this.lastModify = lastModify;
    this.contentType = contentType;
    this.isOnBookShelf = isOnBookShelf;
  }

  /** 上游 `val isDir get() = contentType == "folder"` */
  get isDir(): boolean {
    return this.contentType === 'folder';
  }

  /**
   * 上游次构造 `constructor(webDavFile: WebDavFile)`：
   * 非目录时 contentType = 扩展名（无点则空串），isOnBookShelf 走 LocalBook.isOnBookShelf(displayName)。
   */
  static fromWebDavFile(webDavFile: WebDavFile): RemoteBook {
    const book: RemoteBook = new RemoteBook(webDavFile.displayName, webDavFile.path,
      webDavFile.size, webDavFile.lastModify);
    if (!webDavFile.isDir) {
      book.contentType = substringAfterLast(webDavFile.displayName, '.');
      const port: RemoteBookShelfPort | null = RemoteBook.shelfPort;
      if (port === null) {
        throw new Error('RemoteBook: RemoteBookShelfPort 未注入（installShelfPort 未调用）');
      }
      book.isOnBookShelf = port.isOnBookShelf(webDavFile.displayName);
    }
    return book;
  }
}
