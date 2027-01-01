import { Book } from '../../data/entities/Book';
import { BookRepository } from '../../data/repository/BookRepository';
import { BookUiItem } from '../../ui/main/bookshelf/BookshelfModels';
import { FileUtils } from '../../utils/FileUtils';

/**
 * 上游 domain/usecase/ExportBookshelfUseCase.kt（79 行）的 1:1 落地。
 *
 * 形态差异（B 档平台替身 / 内部实现差异；逐条登记在 cases/domain-b5/README.md）：
 *  - android.content.Context（contentResolver.openOutputStream / filesDir）与 java.io.OutputStream →
 *    构造注入的 BookshelfExportContext / BookshelfExportOutputStream 端口（Context、Uri、File、
 *    FileOutputStream 在鸿蒙没有同名 API，属平台替身）；
 *  - Uri → string（URI 字符串）；File → string（路径）；
 *  - Result<T> → Promise resolve/reject（本仓统一口径：失败抛错，不引入 Result 包装）；
 *  - JsonWriter/GSON 写出 → 本文件手写 Gson pretty 输出（2 空格缩进、冒号后一个空格、无 HTML 转义、
 *    serializeNulls=false：null 的 intro 键不写）；字符串转义走 JSON.stringify；
 *  - FileUtils.delete/createFileWithReplace 沿用产品 utils/FileUtils.ets（同名方法）；
 *  - 本地 BookUiItem 是扁平模型（name/author/bookUrl 直接挂在 item 上，无上游 item.book 包装），
 *    字段语义一一对应；
 *  - Book.getDisplayIntro() 产品已有（data/entities/Book.ets:711），直接调用。
 */
export interface BookshelfExportOutputStream {
  /** 上游 OutputStream/OutputStreamWriter 写出（本端一次写入完整 JSON 文本） */
  write(text: string): Promise<void>;

  /** 上游 use 块 / JsonWriter.close() 的关闭面 */
  close(): Promise<void>;
}

/** 上游 android.content.Context 在本用例用到的三项能力（contentResolver / filesDir / FileOutputStream） */
export interface BookshelfExportContext {
  /** 上游 context.contentResolver.openOutputStream(uri)：打不开返回 null */
  openOutputStream(uri: string): Promise<BookshelfExportOutputStream | null>;

  /** 上游 context.filesDir：应用私有文件目录 */
  filesDir(): string;

  /** 上游 java.io.FileOutputStream(file)：打开本地文件写出流 */
  openFileOutputStream(path: string): Promise<BookshelfExportOutputStream>;
}

interface BookshelfExportEntry {
  name: string;
  author: string;
  intro?: string;
}

export class ExportBookshelfUseCase {
  private readonly context: BookshelfExportContext;
  private readonly bookRepository: BookRepository;

  constructor(context: BookshelfExportContext, bookRepository: BookRepository) {
    this.context = context;
    this.bookRepository = bookRepository;
  }

  async exportToUri(uri: string, items: BookUiItem[]): Promise<void> {
    const out: BookshelfExportOutputStream | null = await this.context.openOutputStream(uri);
    if (out === null) {
      throw new Error('Failed to open output stream');
    }
    try {
      const text: string = await this.buildJson(items);
      await out.write(text);
    } finally {
      await out.close();
    }
  }

  async exportToFile(items: BookUiItem[]): Promise<string> {
    const path: string = this.context.filesDir() + '/books.json';
    FileUtils.delete(path);
    const file: string = FileUtils.createFileWithReplace(path);
    const out: BookshelfExportOutputStream = await this.context.openFileOutputStream(file);
    try {
      const text: string = await this.buildJson(items);
      await out.write(text);
    } finally {
      await out.close();
    }
    return file;
  }

  async exportToJson(items: BookUiItem[]): Promise<string> {
    return await this.buildJson(items);
  }

  /** 上游三路共用的「逐本组装 name/author/intro map」+ GSON 输出。 */
  private async buildJson(items: BookUiItem[]): Promise<string> {
    const entries: BookshelfExportEntry[] = [];
    for (const item of items) {
      const entry: BookshelfExportEntry = { name: item.name, author: item.author };
      const fullBook: Book | null = await this.bookRepository.getBook(item.bookUrl);
      if (fullBook !== null) {
        const intro: string | null = fullBook.getDisplayIntro();
        if (intro !== null) {
          entry.intro = intro;
        }
      }
      entries.push(entry);
    }
    return ExportBookshelfUseCase.prettyJson(entries);
  }

  /**
   * 对齐上游 GSON（GsonExtensions.kt:42：setPrettyPrinting + disableHtmlEscaping + serializeNulls 默认 false）
   * 的数组写出格式：两空格缩进、对象字段一行一个、冒号后一个空格；空数组为 []；值为 null 的键不写出。
   */
  private static prettyJson(entries: BookshelfExportEntry[]): string {
    if (entries.length === 0) {
      return '[]';
    }
    const blocks: string[] = [];
    for (const entry of entries) {
      // 字段顺序对齐上游 hashMapOf 的 Java HashMap 迭代序：author → intro → name（三键固定，顺序与数据无关）
      const fields: string[] = [];
      fields.push('    "author": ' + JSON.stringify(entry.author));
      if (entry.intro !== undefined) {
        fields.push('    "intro": ' + JSON.stringify(entry.intro));
      }
      fields.push('    "name": ' + JSON.stringify(entry.name));
      blocks.push('  {\n' + fields.join(',\n') + '\n  }');
    }
    return '[\n' + blocks.join(',\n') + '\n]';
  }
}
