import { AppModule } from '../../../di/AppModule';
import { AppDatabase } from '../../../data/AppDatabase';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookSource } from '../../../data/entities/BookSource';
import { WebBook } from '../../../model/webBook/WebBook';
import { BookHelp } from '../../../help/book/BookHelp';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { OtherSettings } from '../../../help/config/settings/OtherSettings';
import { Logger } from '../../../utils/AppLog';
import { ChangeSourceMigrationOptions } from '../../../domain/model/ChangeSourceMigrationOptions';
import {
  BatchChangeBookSourceResult,
  ChangeBookSourceResult,
  ChangeBookSourceUseCase,
  ChangeSourceBookDaoPort,
  ChangeSourceChapterDaoPort,
  ChangeSourceDatabasePort,
  ChangeSourceHelpPort,
  ChangeSourceLogPort,
  ChangeSourceReadBookPort,
  ChangeSourceReadRecordPort,
  ChangeSourceSettingsPort,
  ChangeSourceWebBookPort,
} from '../../../domain/usecase/ChangeBookSourceUseCase';

/**
 * 换源用例的产品装配点。上游：di/appModule.kt 的 `singleOf(::ChangeBookSourceUseCase)`。
 *
 * 为什么放在 ui/book/info/ 而不是 di/AppModule.ets：
 * 复刻 domain/usecase/ChangeSourceUseCase 的既有做法（见 ui/book/info/ChangeSourceUseCase.ets:278 的说明）——
 * AppModule 已经 import 本文件的端口实现所需的产品仓储；di 再反向 import 会把
 * AppModule ↔ ui 拉成循环导入。等 ChangeBookSourceUseCase 的端口实现在数据层落地后，这段装配可整体上移。
 *
 * 端口 → 产品实现的映射（逐条可查）：
 *  - ChangeSourceWebBookPort → model/webBook/WebBook.ets 的同名静态方法（preciseSearchAwait/getBookInfoAwait/
 *    getChapterListAwait）。上游就是 WebBook，这里不做二次抽象。
 *  - ChangeSourceBookDaoPort / ChangeSourceChapterDaoPort → AppModule.books / AppModule.chapters。
 *  - ChangeSourceHelpPort → help/book/BookHelp.ets:513 clearCache / :518 updateCacheFolder。
 *  - BookMigrationSupportPort → AppModule.bookMigrationSupport（data/repository/BookMigrationSupportImpl.ets:37，
 *    AppModule.ets:575 已装配）。
 *  - ChangeSourceSettingsPort → OtherSettings.read(AppConfigStore.preferences).replaceEnableDefault（同步读快照，
 *    与 ChangeSourceSettingsRepository.ets:32 同一口径）+ AppModule.currentReadConfig.chineseConverterType。
 *
 * 三个曾「上游有、本端没有」的端口实现，现在的状态（不许再退回静默 no-op）：
 *  1. ChangeSourceDatabasePort.withTransaction：已接真事务——AppDatabase.withTransaction
 *     （data/AppDatabase.ets:363，原语 relationalStore.RdbStore.beginTransaction/commit/rollBack :369-377，
 *     嵌套复用 :365）。换源中途失败会整体回滚，不再出现「旧书已删、新书未插入」。
 *  2. ChangeSourceReadRecordPort.reassignBookReadSessions：已实现——换源后把旧副本的阅读时段整体改挂到新书
 *     （ReadRecordRepositoryImpl.reassignBookReadSessions，逐行照抄上游 ReadRecordRepository.kt:264）。
 *     上游要求调用方已在事务中，这里正好跑在 1 的事务里。
 *  3. ChangeSourceReadBookPort.onChapterListUpdated：**显式失败**——本端没有常驻阅读器内存态
 *     （ReaderView 每次打开都从 bookChapterDao 重读目录，view/ReaderView.ets:902），通知无接收方；
 *     端口返回 false，上层记 error 并把降级写进 ChangeBookSourceResult.warnings，不再假装送达。
 */

/** 上游 AppDatabase.withTransaction：真事务（见文件头第 1 条）。 */
class AppDatabaseTransactionPort implements ChangeSourceDatabasePort {
  async withTransaction<T>(action: () => Promise<T>): Promise<T> {
    // 嵌套安全：已在事务里时内层直接复用外层提交/回滚点（AppDatabase.ets:365）。
    return await AppDatabase.withTransaction(action);
  }
}

/** 上游 BookDao.delete / insert */
class BookDaoPort implements ChangeSourceBookDaoPort {
  async delete(book: Book): Promise<void> {
    await AppModule.books.delete(book.bookUrl);
  }

  async insert(book: Book): Promise<void> {
    await AppModule.books.insert(book);
  }
}

/** 上游 BookChapterDao.delByBook / insert */
class ChapterDaoPort implements ChangeSourceChapterDaoPort {
  async delByBook(bookUrl: string): Promise<void> {
    await AppModule.chapters.delByBook(bookUrl);
  }

  async insert(bookUrl: string, chapters: BookChapter[]): Promise<void> {
    await AppModule.chapters.insert(bookUrl, chapters);
  }
}

/** 上游 ReadRecordRepository.reassignBookReadSessions。实现见文件头第 2 条。 */
class ReadRecordPort implements ChangeSourceReadRecordPort {
  async reassignBookReadSessions(oldBook: Book, newBook: Book): Promise<void> {
    await AppModule.readRecordRepository.reassignBookReadSessions(oldBook, newBook);
  }
}

/**
 * 上游注入的两个设置对象（otherSettings / readSettings）在用例里都只被读一个字段，
 * 本端合成一个实现、两个构造参数传同一实例：replaceEnableDefault 取 OtherSettings，
 * chineseConverterType 取 ReadBookConfig —— 与上游两个取值点一一对应，没有合并语义。
 */
class AppSettingsPort implements ChangeSourceSettingsPort {
  replaceEnableDefault(): boolean {
    // 与 data/repository/ChangeSourceSettingsRepository.ets:32 同口径：同步读已加载的设置快照
    return OtherSettings.read(AppConfigStore.preferences).replaceEnableDefault;
  }

  chineseConverterType(): number {
    return AppModule.currentReadConfig.chineseConverterType;
  }
}

/** 上游 BookHelp.clearCache / updateCacheFolder（上游同为同步函数，这里包成 Promise 以匹配端口签名） */
class HelpPort implements ChangeSourceHelpPort {
  async clearCache(book: Book): Promise<void> {
    BookHelp.clearCache(book);
  }

  async updateCacheFolder(oldBook: Book, newBook: Book): Promise<void> {
    BookHelp.updateCacheFolder(oldBook, newBook);
  }
}

/**
 * 上游 ReadBook.onChapterListUpdated。缺口见文件头第 3 条。
 *
 * 返回 false = 通知没有送达（本端没有常驻阅读器内存态，阅读页每次打开都从库重读目录）。
 * 不抛异常：换源此时已提交，抛出去只会让调用方以为换源失败；改为把降级交给结果对象。
 */
class ReadBookPort implements ChangeSourceReadBookPort {
  onChapterListUpdated(_book: Book): boolean {
    return false;
  }
}

/** 上游 WebBook：直接转调 model/webBook/WebBook.ets 的同名静态方法 */
class WebBookPort implements ChangeSourceWebBookPort {
  /**
   * 上游 preciseSearchAwait 返回 Result<Book>，调用点用 getOrNull 取空。
   * 这里按端口签名（Book | null）把失败折成 null，并留一条 warn —— 用例侧的 catch 不会命中，
   * 若这里不记，失败原因就只剩「没找到」四个字。
   */
  async preciseSearchAwait(source: BookSource, name: string, author: string): Promise<Book | null> {
    try {
      return await WebBook.preciseSearchAwait(source, name, author);
    } catch (err) {
      Logger.warn('changeSource preciseSearch failed [' + source.bookSourceName + ']: ' + (err as Error).message);
      return null;
    }
  }

  async getBookInfoAwait(source: BookSource, book: Book): Promise<Book> {
    return await WebBook.getBookInfoAwait(source, book);
  }

  async getChapterListAwait(source: BookSource, book: Book): Promise<BookChapter[]> {
    return await WebBook.getChapterListAwait(source, book);
  }
}

/** 上游 constant/AppLog.put */
class AppLogPort implements ChangeSourceLogPort {
  put(message: string, error: Error | null, _toast: boolean): void {
    if (error === null) {
      Logger.info(message);
    } else {
      Logger.error(message + (error.message.length > 0 ? ': ' + error.message : ''));
    }
  }
}

/**
 * 换源的装配入口。已接两个入口：
 *  - 书架批量换源：ui/book/manage/BookshelfManageController.batchChangeSource；
 *  - 详情页单本换源：ui/book/info/BookInfoViewModel.replaceWithSource（2026-12-02 由产品版
 *    ui/book/info/ChangeSourceUseCase.changeTo 切到本类，单本从此也有真事务与阅读会话改挂）。
 *
 * 仍未接的入口：加入书架冲突（ResolveBookshelfConflictUseCase 自带一份 changeTo 端口实现）。
 * 上游「换源 / 批量换源 / 加入书架冲突共用 ChangeBookSourceUseCase」的收敛目标仍是本类。
 */
export class ChangeSourceWorkflow {
  private static useCaseInstance: ChangeBookSourceUseCase | null = null;

  static get useCase(): ChangeBookSourceUseCase {
    if (ChangeSourceWorkflow.useCaseInstance === null) {
      const settings: AppSettingsPort = new AppSettingsPort();
      ChangeSourceWorkflow.useCaseInstance = new ChangeBookSourceUseCase(
        new AppDatabaseTransactionPort(), new BookDaoPort(), new ChapterDaoPort(),
        settings, settings, new ReadRecordPort(), new HelpPort(), new ReadBookPort(),
        new WebBookPort(), AppModule.bookMigrationSupport, new AppLogPort());
    }
    return ChangeSourceWorkflow.useCaseInstance;
  }

  /**
   * 上游 ChangeBookSourceUseCase.changeTo：详情页单本换源。
   *
   * 与产品版 ui/book/info/ChangeSourceUseCase.changeTo 的差别（切换后单本才有的）：
   *   - 五条 DB 写包在 AppDatabase.withTransaction 里（失败整体回滚，不再留「旧书已删、新书未插」）；
   *   - 阅读会话改挂 reassignBookReadSessions；
   *   - 迁移走 domain BookMigration.migrateInto（补 fixedType 分支与标题净化/简繁转换）；
   *   - 返回 ChangeBookSourceResult（含 warnings），调用方必须读 warnings 并显示。
   */
  static async changeTo(oldBook: Book, newBook: Book, chapters: BookChapter[],
    options: ChangeSourceMigrationOptions): Promise<ChangeBookSourceResult> {
    return await ChangeSourceWorkflow.useCase.changeTo(oldBook, newBook, chapters, options);
  }

  /** 上游 ChangeBookSourceUseCase.applyMigration：未入架时的纯内存迁移（不落库、不开事务） */
  static async applyMigration(oldBook: Book, newBook: Book, chapters: BookChapter[],
    options: ChangeSourceMigrationOptions): Promise<Book> {
    return await ChangeSourceWorkflow.useCase.applyMigration(oldBook, newBook, chapters, options);
  }

  /** 上游 ChangeBookSourceUseCase.batchChangeTo：书架批量换源（local / 同源跳过，搜索或目录失败计 failed） */
  static async batchChangeTo(books: Book[], source: BookSource, options: ChangeSourceMigrationOptions,
    onProgress: (current: number, total: number, bookName: string) => void): Promise<BatchChangeBookSourceResult> {
    return await ChangeSourceWorkflow.useCase.batchChangeTo(books, source, options, onProgress);
  }
}
