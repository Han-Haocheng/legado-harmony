import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { Logger } from '../utils/AppLog';
import { Book } from '../data/entities/Book';
import { BookType } from '../constant/BookType';
import { BookRepository } from '../data/repository/BookRepository';
import { BookChapterDao } from '../data/dao/BookChapterDao';
import { AppConfigStoreDao } from '../data/dao/AppConfigStoreDao';
import { ReplaceRuleDao } from '../data/dao/ReplaceRuleDao';
import { BookmarkDao } from '../data/dao/BookmarkDao';
import { BookMarkingDao } from '../data/dao/BookMarkingDao';
import { BookGroupDao } from '../data/dao/BookGroupDao';
import { TxtTocRuleDao } from '../data/dao/TxtTocRuleDao';
import { BookSourceRepository } from '../data/repository/BookSourceRepository';
import { BookParser } from '../service/BookParser';
import { AppDatabase } from '../data/AppDatabase';
import { BookRepositoryImpl } from '../data/BookRepositoryImpl';
import { BookChapterDaoImpl } from '../data/BookChapterDaoImpl';
import { AppConfigStoreDaoImpl } from '../data/AppConfigStoreDaoImpl';
import { ReplaceRuleDaoImpl } from '../data/ReplaceRuleDaoImpl';
import { BookmarkDaoImpl } from '../data/BookmarkDaoImpl';
import { BookMarkingDaoImpl } from '../data/BookMarkingDaoImpl';
import { BookGroupDaoImpl } from '../data/BookGroupDaoImpl';
import { TxtTocRuleDaoImpl } from '../data/TxtTocRuleDaoImpl';
import { BookSourceRepositoryImpl } from '../data/BookSourceRepositoryImpl';
import { TxtBookParser } from '../service/TxtBookParser';
import { EpubBookParser } from '../service/EpubBookParser';
import { OnlineBookParser } from '../service/OnlineBookParser';
import { ImportService } from '../service/ImportService';

/**
 * 应用级服务装配点（上游 di/appModule.kt 的鸿蒙对应物）。UI 只依赖这里暴露的接口，不直接 new 实现。
 * 由 EntryAbility.onCreate 调用 init 完成初始化。
 */
export class AppModule {
  private static initialized: boolean = false;
  private static bookRepo: BookRepository | null = null;
  private static chapterRepo: BookChapterDao | null = null;
  private static settingsRepo: AppConfigStoreDao | null = null;
  private static replaceRuleRepo: ReplaceRuleDao | null = null;
  private static bookmarkRepo: BookmarkDao | null = null;
  private static markingRepo: BookMarkingDao | null = null;
  private static bookGroupRepo: BookGroupDao | null = null;
  private static txtTocRuleRepo: TxtTocRuleDao | null = null;
  private static bookSourceRepo: BookSourceRepository | null = null;
  private static importSvc: ImportService | null = null;
  private static txtParser: BookParser | null = null;
  private static epubParser: BookParser | null = null;
  /** 在线书解析器：首次取用时按需创建（依赖的三个仓储在 init 里一起就绪） */
  private static onlineParser: BookParser | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (AppModule.initialized) {
      return;
    }
    try {
      await AppDatabase.init(context);
      const store: relationalStore.RdbStore = AppDatabase.getStore();
      AppModule.bookRepo = new BookRepositoryImpl(store);
      AppModule.chapterRepo = new BookChapterDaoImpl(store);
      AppModule.settingsRepo = new AppConfigStoreDaoImpl(context);
      AppModule.replaceRuleRepo = new ReplaceRuleDaoImpl(store);
      AppModule.bookmarkRepo = new BookmarkDaoImpl(store);
      AppModule.markingRepo = new BookMarkingDaoImpl(store);
      AppModule.bookGroupRepo = new BookGroupDaoImpl(store);
      AppModule.txtTocRuleRepo = new TxtTocRuleDaoImpl(store);
      AppModule.bookSourceRepo = new BookSourceRepositoryImpl(store);
      AppModule.txtParser = new TxtBookParser();
      AppModule.epubParser = new EpubBookParser();
      AppModule.importSvc = new ImportService(AppModule.bookRepo, AppModule.chapterRepo, context);
      AppModule.initialized = true;
      Logger.info('AppModule initialized');
    } catch (err) {
      Logger.error('AppModule init failed: ' + JSON.stringify(err));
      throw err as Error;
    }
  }

  static get books(): BookRepository {
    if (AppModule.bookRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookRepo;
  }

  static get chapters(): BookChapterDao {
    if (AppModule.chapterRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.chapterRepo;
  }

  static get settings(): AppConfigStoreDao {
    if (AppModule.settingsRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.settingsRepo;
  }

  static get replaceRules(): ReplaceRuleDao {
    if (AppModule.replaceRuleRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.replaceRuleRepo;
  }

  static get bookmarks(): BookmarkDao {
    if (AppModule.bookmarkRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookmarkRepo;
  }

  static get markings(): BookMarkingDao {
    if (AppModule.markingRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.markingRepo;
  }

  static get bookGroups(): BookGroupDao {
    if (AppModule.bookGroupRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookGroupRepo;
  }

  static get txtTocRules(): TxtTocRuleDao {
    if (AppModule.txtTocRuleRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.txtTocRuleRepo;
  }

  static get bookSources(): BookSourceRepository {
    if (AppModule.bookSourceRepo === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.bookSourceRepo;
  }

  static get importer(): ImportService {
    if (AppModule.importSvc === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.importSvc;
  }

  /**
   * 按上游语义选解析器：先分「本地 / 在线」，本地书再按文件名后缀分 txt / epub。
   *
   * 本地 / 在线的判据只有一个：origin 是 loc_book（或 WebDAV 前缀）或 type 带 local 位就是本地书；
   * 否则是在线书，origin 存的是书源主键 bookSourceUrl（见 SourceSearchView.addToShelf），
   * 目录 / 正文都要过书源规则，走 OnlineBookParser。
   *
   * 不再用 1.0 兼容字段 originType 判断：ReaderView 传进来的 book 经 @Prop 深拷贝后已丢掉类原型，
   * 这里只依赖真实字段（origin / type / originName / bookUrl）。
   * originName 现在是导入时带扩展名的完整文件名（见 ImportService.importOne），主判定看它的后缀；
   * bookUrl 去掉 query/fragment 后取最后一段只是为了兜住修复前入库的旧行（那些行的 originName 曾去掉扩展名），
   * 与 Book.localFormat / Book.isEpub 的判定保持一致。
   */
  static parserOf(book: Book): BookParser {
    if (!AppModule.isLocalBook(book)) {
      if (AppModule.onlineParser === null) {
        AppModule.onlineParser =
          new OnlineBookParser(AppModule.bookSources, AppModule.chapters, AppModule.books);
      }
      return AppModule.onlineParser;
    }
    if (AppModule.isLocalEpub(book)) {
      if (AppModule.epubParser === null) {
        throw new Error('AppModule not initialized');
      }
      return AppModule.epubParser;
    }
    if (AppModule.txtParser === null) {
      throw new Error('AppModule not initialized');
    }
    return AppModule.txtParser;
  }

  /**
   * 是否本地书，与 Book.isLocal 同一判据（这里显式展开是因为 @Prop 深拷贝后静态方法仍可用，
   * 但 origin/type 才是真实来源，不再看 1.0 的 originType）。
   * 除了 parserOf，详情页补目录也要用它区分「本地书补解析」与「在线书拉目录」。
   */
  static isLocalBook(book: Book): boolean {
    return book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag) ||
      (book.type & BookType.local) > 0;
  }

  /** 对应上游 Book.isEpub：本地书 + 文件名后缀 .epub */
  private static isLocalEpub(book: Book): boolean {
    if (!AppModule.isLocalBook(book)) {
      return false;
    }
    return Book.endsWithIgnoreCase(book.originName, '.epub') ||
      Book.endsWithIgnoreCase(Book.baseName(book.bookUrl), '.epub');
  }
}
