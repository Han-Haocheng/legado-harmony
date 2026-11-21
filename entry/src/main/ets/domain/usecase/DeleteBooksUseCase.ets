/** 待删书籍（上游 BookDomainRepository.getDeletableBooks 的元素） */
export interface DeletableBook {
  bookUrl: string;
  isLocal: boolean;
}

/** 书籍删除端口（上游 domain/repository/BookDomainRepository 的最小投影） */
export interface BookDeletionPort {
  getDeletableBooks(bookUrls: Set<string>): Promise<DeletableBook[]>;
  deleteChaptersByBook(bookUrl: string): Promise<void>;
  deleteBooks(bookUrls: Set<string>): Promise<void>;
}

/** 本地书删除端口（上游 domain/gateway/LocalBookGateway 的最小投影） */
export interface LocalBookDeletionPort {
  /** deleteOriginal 为 true 时连原文件一起删 */
  deleteBook(bookUrl: string, deleteOriginal: boolean): Promise<void>;
}

/** 书源回调端口（上游 domain/gateway/BookSourceCallbackGateway 的最小投影） */
export interface BookSourceCallbackPort {
  onDeleteFromShelf(bookUrl: string): Promise<void>;
}

/**
 * 上游 domain/usecase/DeleteBooksUseCase.kt（28 行）逐行复刻。
 *
 * 顺序照抄上游：逐本「删本地文件 或 通知书源」→ 删该本目录 → 最后一次性删书行。
 * 上游先删目录再删书行，是为了让中途失败时书架行还在、可以重试。
 */
export class DeleteBooksUseCase {
  private readonly bookRepository: BookDeletionPort;
  private readonly localBookGateway: LocalBookDeletionPort;
  private readonly bookSourceCallbackGateway: BookSourceCallbackPort;

  constructor(bookRepository: BookDeletionPort, localBookGateway: LocalBookDeletionPort,
    bookSourceCallbackGateway: BookSourceCallbackPort) {
    this.bookRepository = bookRepository;
    this.localBookGateway = localBookGateway;
    this.bookSourceCallbackGateway = bookSourceCallbackGateway;
  }

  async execute(bookUrls: Set<string>, deleteOriginal: boolean): Promise<string[]> {
    if (bookUrls.size === 0) {
      return [];
    }
    const books: DeletableBook[] = await this.bookRepository.getDeletableBooks(bookUrls);
    for (const book of books) {
      if (book.isLocal) {
        await this.localBookGateway.deleteBook(book.bookUrl, deleteOriginal);
      } else {
        await this.bookSourceCallbackGateway.onDeleteFromShelf(book.bookUrl);
      }
      await this.bookRepository.deleteChaptersByBook(book.bookUrl);
    }
    const urls: Set<string> = new Set<string>();
    const deleted: string[] = [];
    for (const book of books) {
      urls.add(book.bookUrl);
      deleted.push(book.bookUrl);
    }
    await this.bookRepository.deleteBooks(urls);
    return deleted;
  }
}
