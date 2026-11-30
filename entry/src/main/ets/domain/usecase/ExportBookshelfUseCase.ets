import { Book } from '../../data/entities/Book';

/**
 * 上游 domain/usecase/ExportBookshelfUseCase.kt（79 行）的 1:1 落地。
 *
 * 三个出口（uri / 应用文件 / 纯 JSON 字符串）导出的都是 `[{name, author, intro}]`，
 * 每个条目的 intro 取**库里那本完整书**的 getDisplayIntro()，不是列表项里的投影。
 *
 * TODO(接入) 两处：
 *  1. 上游 `ui/main/bookshelf/BookUiItem`（产品有同名 UI 类型，但本批未核对字段）→ 这里用最小投影
 *     `BookshelfExportItem { book: Book }`，接入时改成 import 即可；
 *  2. 上游 Android 的 Context/Uri/JsonWriter/FileUtils（contentResolver.openOutputStream、
 *     filesDir、setIndent("  ")）产品无对应物 → 收成 ExportStoragePort；
 *     `getDisplayIntro()` 也还没有产品实现，收进 BookIntroPort。
 *  另外上游用 GSON 写 map（null 键省略），本端用 JSON.stringify，null 键会保留 —— 待统一序列化层。
 */
export interface BookshelfExportItem {
  book: Book;
}

export class BookshelfExportRow {
  name: string;
  author: string;
  intro: string | null;

  constructor(name: string, author: string, intro: string | null) {
    this.name = name;
    this.author = author;
    this.intro = intro;
  }
}

export interface BookRepositoryPort {
  getBook(bookUrl: string): Promise<Book | null>;
}

/** 上游 `Book.getDisplayIntro()`（help/book 扩展） */
export interface BookIntroPort {
  getDisplayIntro(book: Book): string | null;
}

export interface ExportStoragePort {
  /** 上游 context.contentResolver.openOutputStream(uri) */
  writeToUri(uri: string, content: string): Promise<void>;

  /** 上游 `${context.filesDir}/books.json`：返回落地路径 */
  writeToCacheFile(fileName: string, content: string): Promise<string>;
}

export class ExportBookshelfUseCase {
  private readonly bookRepository: BookRepositoryPort;
  private readonly bookIntro: BookIntroPort;
  private readonly storage: ExportStoragePort;

  constructor(bookRepository: BookRepositoryPort, bookIntro: BookIntroPort, storage: ExportStoragePort) {
    this.bookRepository = bookRepository;
    this.bookIntro = bookIntro;
    this.storage = storage;
  }

  async exportToUri(uri: string, items: BookshelfExportItem[]): Promise<void> {
    const rows: BookshelfExportRow[] = await this.buildRows(items);
    await this.storage.writeToUri(uri, JSON.stringify(rows, null, 2));
  }

  /** 上游返回 Result<File>：ArkTS 无 Result，失败抛错，成功返回落地路径。 */
  async exportToFile(items: BookshelfExportItem[]): Promise<string> {
    const rows: BookshelfExportRow[] = await this.buildRows(items);
    return this.storage.writeToCacheFile('books.json', JSON.stringify(rows, null, 2));
  }

  async exportToJson(items: BookshelfExportItem[]): Promise<string> {
    const rows: BookshelfExportRow[] = await this.buildRows(items);
    return JSON.stringify(rows);
  }

  private async buildRows(items: BookshelfExportItem[]): Promise<BookshelfExportRow[]> {
    const rows: BookshelfExportRow[] = [];
    for (const item of items) {
      const fullBook: Book | null = await this.bookRepository.getBook(item.book.bookUrl);
      rows.push(new BookshelfExportRow(item.book.name, item.book.author,
        fullBook === null ? null : this.bookIntro.getDisplayIntro(fullBook)));
    }
    return rows;
  }
}
