import { AppModule } from '../../../di/AppModule';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookSource } from '../../../data/entities/BookSource';
import { WebBook } from '../../../model/webBook/WebBook';
import { BookHelp } from '../../../help/book/BookHelp';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { OtherSettings } from '../../../help/config/settings/OtherSettings';
import { Logger } from '../../../utils/AppLog';
import { ChangeSourceMigrationOptions } from './BookInfoContract';
import {
  BatchChangeBookSourceResult,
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
 * 三个「上游有、本端没有」的端口实现，一律不静默成功，全部就地写明：
 *  1. ChangeSourceDatabasePort.withTransaction：本端 RDB 没有跨 DAO 事务入口（与
 *     data/repository/BookGroupMutationRepository.ets:17、TagGroupRuleApplier.ets:14 同一缺口），按上游块内顺序串行执行；
 *     中途失败会留下「旧书已删、新书未插入」的中间态——上游事务能回滚，这里不能。
 *  2. ChangeSourceReadRecordPort.reassignBookReadSessions：data/repository/ReadRecordRepository.ets:132 只有
 *     TODO 注释，方法本体不存在 —— 换源后阅读时长会话不会改挂到新书。跳过，不伪造。
 *  3. ChangeSourceReadBookPort.onChapterListUpdated：ui/book/read 尚未移植，没有订阅者 —— 跳过。
 */

/** 上游 AppDatabase.withTransaction。缺口见文件头第 1 条。 */
class SequentialDatabasePort implements ChangeSourceDatabasePort {
  async withTransaction<T>(action: () => Promise<T>): Promise<T> {
    // TODO(依赖缺口): 本端无跨 DAO 事务 API，按上游块内语句顺序串行执行，不做回滚。
    return await action();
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

/** 上游 ReadRecordRepository.reassignBookReadSessions。缺口见文件头第 2 条。 */
class ReadRecordPort implements ChangeSourceReadRecordPort {
  async reassignBookReadSessions(_oldBook: Book, _newBook: Book): Promise<void> {
    // TODO(依赖缺口): ReadRecordRepository.reassignBookReadSessions 未落地（只有 TODO 注释，见 :132）。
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

/** 上游 ReadBook.onChapterListUpdated。缺口见文件头第 3 条。 */
class ReadBookPort implements ChangeSourceReadBookPort {
  onChapterListUpdated(_book: Book): void {
    // TODO(依赖缺口): ui/book/read 尚未移植，暂无 onChapterListUpdated 订阅者。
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
 * 批量换源的装配入口。**当前只接了书架批量换源一个入口**（ui/book/manage/BookshelfManageController）。
 *
 * 单本换源（详情页）仍走产品版 ui/book/info/ChangeSourceUseCase.ets：那条链已接通且有真机路径，
 * 本轮不做替换 —— 两套实现并存属已知债务，登记在后，合并另立卡。
 * 上游「换源 / 批量换源 / 加入书架冲突共用 ChangeBookSourceUseCase」的收敛目标仍是本类。
 */
export class ChangeSourceWorkflow {
  private static useCaseInstance: ChangeBookSourceUseCase | null = null;

  static get useCase(): ChangeBookSourceUseCase {
    if (ChangeSourceWorkflow.useCaseInstance === null) {
      const settings: AppSettingsPort = new AppSettingsPort();
      ChangeSourceWorkflow.useCaseInstance = new ChangeBookSourceUseCase(
        new SequentialDatabasePort(), new BookDaoPort(), new ChapterDaoPort(),
        settings, settings, new ReadRecordPort(), new HelpPort(), new ReadBookPort(),
        new WebBookPort(), AppModule.bookMigrationSupport, new AppLogPort());
    }
    return ChangeSourceWorkflow.useCaseInstance;
  }

  /** 上游 ChangeBookSourceUseCase.batchChangeTo：书架批量换源（local / 同源跳过，搜索或目录失败计 failed） */
  static async batchChangeTo(books: Book[], source: BookSource, options: ChangeSourceMigrationOptions,
    onProgress: (current: number, total: number, bookName: string) => void): Promise<BatchChangeBookSourceResult> {
    return await ChangeSourceWorkflow.useCase.batchChangeTo(books, source, options, onProgress);
  }
}
