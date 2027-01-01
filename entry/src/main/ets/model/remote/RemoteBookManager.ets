/**
 * 上游 model/remote/RemoteBookManager.kt（37 行）的 ArkTS 1:1 转写（model 批 M-5 / #678）。
 *
 * 对齐口径：抽象方法名 / 参数 / 返回语义对齐。平台差异：
 *   - `android.net.Uri`（downloadRemoteBook 的返回值）→ `string`（本仓 URI 统一为 string；
 *     RemoteBookWebDav.downloadRemoteBook 返回 LocalBook.saveBookFile 的 uri 串）。
 *   - Kotlin `suspend fun` → `Promise<...>`。
 *   - `MutableList<RemoteBook>` → `RemoteBook[]`。
 */
import { Book } from '../../data/entities/Book';
import { RemoteBook } from './RemoteBook';

export abstract class RemoteBookManager {
  /** 获取书籍列表（上游 getRemoteBookList(path: String): MutableList<RemoteBook>） */
  abstract getRemoteBookList(path: string): Promise<RemoteBook[]>;

  /** 根据书籍地址获取书籍信息（上游 getRemoteBook(path: String): RemoteBook?） */
  abstract getRemoteBook(path: string): Promise<RemoteBook | null>;

  /** 下载到本地的路径（上游返回 Uri，本端返回 uri 串） */
  abstract downloadRemoteBook(remoteBook: RemoteBook): Promise<string>;

  /** 上传书籍 */
  abstract upload(book: Book): Promise<void>;

  /** 删除书籍 */
  abstract delete(remoteBookUrl: string): Promise<void>;
}
