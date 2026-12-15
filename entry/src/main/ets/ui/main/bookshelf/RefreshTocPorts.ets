import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookSource } from '../../../data/entities/BookSource';
import { ReplaceRule } from '../../../data/entities/ReplaceRule';
import { TagGroupRule } from '../../../data/entities/TagGroupRule';
import { WebBook } from '../../../model/webBook/WebBook';
import { BookHelp } from '../../../help/book/BookHelp';
import { applyTagGroupRules } from '../../../help/book/BookExtensions';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { AppModule } from '../../../di/AppModule';
import { Logger } from '../../../utils/AppLog';
import {
  RefreshTocBookRepositoryPort,
  RefreshTocBookSourcePort,
  RefreshTocWebBookPort,
  RefreshTocBookSyncPort,
  RefreshTocHelpPort,
  RefreshTocTagGroupPort,
  RefreshTocReadBookPort,
  RefreshTocLogPort,
  RefreshTocUseCase
} from '../../../domain/usecase/RefreshTocUseCase';

/**
 * RefreshTocUseCase 的产品装配（上游没有同名文件：上游直接 singleOf(::RefreshTocUseCase) 注入
 * BookRepository / BookSourceRepository，其余对象是全局单例或实体扩展函数）。
 *
 * 与 ui/book/info/ChangeSourcePorts.ets 同口径：端口在 domain 声明、实现在产品侧注入；
 * 这里全部走产品树已有真实现（AppModule / WebBook / BookHelp / applyTagGroupRules），不造替身：
 *   getBook/update/insertChapters -> AppModule.books（data/BookRepositoryImpl）
 *   replace                       -> AppModule.book.replace（data/dao/BookDao 的 @Transaction 实现）
 *   deleteChaptersByBook          -> AppModule.chapters.delByBook（data/BookChapterDaoImpl）
 *   getBookSource                 -> AppModule.bookSources（data/BookSourceRepositoryImpl）
 *   WebBook 三入口                -> model/webBook/WebBook 的静态 await 入口
 *   sync                          -> 上游 BookExtensions.kt:550 的逐行落地（见下）
 *   updateCacheFolder             -> BookHelp.updateCacheFolder（sink 已由 di 注入平台实现）
 *   applyTagGroupRulesForBook     -> help/book/BookExtensions.ets 的 applyTagGroupRules（单书入参）
 *   onChapterListUpdated          -> 显式失败（本端没有常驻阅读器内存态）
 *   log                           -> utils/AppLog 的 Logger（上游 AppLog.put 只多一个落库面）
 */

/** 上游 data/repository/BookRepository（本用例用到的 5 个成员） */
export class RefreshTocBookRepositoryAdapter implements RefreshTocBookRepositoryPort {
  async getBook(bookUrl: string): Promise<Book | null> {
    return await AppModule.books.getBook(bookUrl);
  }

  async update(book: Book): Promise<void> {
    await AppModule.books.update(book);
  }

  /** 上游 BookDao.replace(oldBook, newBook)（BookDao.kt:875 @Transaction） */
  async replace(oldBook: Book, newBook: Book): Promise<void> {
    await AppModule.book.replace(oldBook, newBook);
  }

  async deleteChaptersByBook(bookUrl: string): Promise<void> {
    await AppModule.chapters.delByBook(bookUrl);
  }

  async insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void> {
    await AppModule.books.insertChapters(bookUrl, chapters);
  }
}

/** 上游 data/repository/BookSourceRepository.getBookSource(key) */
export class RefreshTocBookSourceAdapter implements RefreshTocBookSourcePort {
  async getBookSource(key: string): Promise<BookSource | null> {
    return await AppModule.bookSources.getBookSource(key);
  }
}

/** 上游 model/webBook/WebBook 的三个 await 入口 */
export class RefreshTocWebBookAdapter implements RefreshTocWebBookPort {
  async getBookInfoAwait(bookSource: BookSource, book: Book): Promise<Book> {
    return await WebBook.getBookInfoAwait(bookSource, book);
  }

  async runPreUpdateJs(bookSource: BookSource, book: Book): Promise<void> {
    await WebBook.runPreUpdateJs(bookSource, book);
  }

  async getChapterListAwait(bookSource: BookSource, book: Book): Promise<BookChapter[]> {
    return await WebBook.getChapterListAwait(bookSource, book);
  }
}

/**
 * 上游 Book.sync(oldBook)（help/book/BookExtensions.kt:550-567）的逐行落地。
 *
 * 为什么在 UI 侧而不在 help/：help/book/BookExtensions.ets 目前没有 sync（该文件不在本卡写域），
 * 而 sync 要读当前库行（AppDb）+ 替换规则（ContentProcessor），落在产品装配层最省事且不造第二份。
 * TODO(归位)：help/book/BookExtensions.ets 补 sync 实体扩展后，把本方法搬过去、这里只留一行委派。
 */
export class RefreshTocBookSyncAdapter implements RefreshTocBookSyncPort {
  async sync(book: Book, oldBook: Book): Promise<void> {
    // 上游 appDb.bookDao.getBook(oldBook.bookUrl)!!：当前行缺失即抛（本端用显式抛错等价，不静默返回）
    const curBook: Book | null = await AppModule.book.getBook(oldBook.bookUrl);
    if (curBook === null) {
      throw new Error('Book.sync: 当前库行缺失 ' + oldBook.bookUrl);
    }
    book.durChapterTime = curBook.durChapterTime;
    book.durChapterPos = curBook.durChapterPos;
    if (book.durChapterIndex !== curBook.durChapterIndex) {
      book.durChapterIndex = curBook.durChapterIndex;
      // 上游 ContentProcessor.get(this).getTitleReplaceRules() 与 BookChapter.getDisplayTitle(...)
      const rules: ReplaceRule[] = await AppModule.bookMigrationSupport.getTitleReplaceRules(book.name, book.origin);
      const chapter: BookChapter | null = await AppModule.chapters.getChapter(book.bookUrl, book.durChapterIndex);
      if (chapter !== null) {
        book.durChapterTitle = AppModule.bookMigrationSupport.getDisplayTitle(chapter, rules,
          AppModule.bookMigrationSupport.getUseReplaceRule(book, SettingsGateways.other.currentSettings.replaceEnableDefault),
          SettingsGateways.read.currentSettings.chineseConverterType);
      }
    }
    book.canUpdate = curBook.canUpdate;
    book.readConfig = curBook.readConfig;
  }
}

/** 上游 BookHelp.updateCacheFolder(oldBook, newBook)（BookHelp.kt:135-157；本端 sink 由 di 注入） */
export class RefreshTocHelpAdapter implements RefreshTocHelpPort {
  async updateCacheFolder(oldBook: Book, newBook: Book): Promise<void> {
    BookHelp.updateCacheFolder(oldBook, newBook);
  }
}

/** 上游 help/book/BookExtensions.kt:508 applyTagGroupRulesForBook(book)（单书、轻量入口） */
export class RefreshTocTagGroupAdapter implements RefreshTocTagGroupPort {
  async applyTagGroupRulesForBook(book: Book): Promise<void> {
    const rules: TagGroupRule[] = await AppModule.tagGroupRule.getAll();
    if (rules.length === 0) {
      return;
    }
    await applyTagGroupRules([book], rules, AppModule.bookGroups, AppModule.book);
  }
}

/** 上游 ReadBook.onChapterListUpdated(book)：本端没有常驻阅读器内存态（与 ChangeSourcePorts 同口径） */
export class RefreshTocReadBookAdapter implements RefreshTocReadBookPort {
  onChapterListUpdated(_book: Book): boolean {
    return false;
  }
}

/** 上游 AppLog.put 的日志面（本端 utils/AppLog 只有 hilog 门面，无落库面） */
export class RefreshTocLogAdapter implements RefreshTocLogPort {
  put(message: string, error: Error | null, _toast: boolean): void {
    Logger.error(error === null ? message : message + ' | ' + error.message);
  }
}

let instance: RefreshTocUseCase | null = null;

/** 进程内单实例（与其它 UseCase 装配点同口径，避免每次点「检查更新」重造端口对象） */
export function refreshTocUseCase(): RefreshTocUseCase {
  if (instance === null) {
    instance = new RefreshTocUseCase(
      new RefreshTocBookRepositoryAdapter(),
      new RefreshTocBookSourceAdapter(),
      new RefreshTocWebBookAdapter(),
      new RefreshTocBookSyncAdapter(),
      new RefreshTocHelpAdapter(),
      new RefreshTocTagGroupAdapter(),
      new RefreshTocReadBookAdapter(),
      new RefreshTocLogAdapter());
  }
  return instance;
}
