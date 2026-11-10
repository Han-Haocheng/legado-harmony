import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';
import { Logger } from '../common/Logger';
import { Book, BookType } from '../model/Book';
import { BookRepository } from '../data/BookRepository';
import { ChapterRepository } from '../data/ChapterRepository';
import { SettingsRepository } from '../data/SettingsRepository';
import { ReplaceRuleRepository } from '../data/ReplaceRuleRepository';
import { BookmarkRepository } from '../data/BookmarkRepository';
import { BookMarkingRepository } from '../data/BookMarkingRepository';
import { BookGroupRepository } from '../data/BookGroupRepository';
import { TxtTocRuleRepository } from '../data/TxtTocRuleRepository';
import { BookSourceRepository } from '../data/BookSourceRepository';
import { BookParser } from './BookParser';
import { DbHelper } from '../data/DbHelper';
import { BookRepositoryImpl } from '../data/BookRepositoryImpl';
import { ChapterRepositoryImpl } from '../data/ChapterRepositoryImpl';
import { SettingsRepositoryImpl } from '../data/SettingsRepositoryImpl';
import { ReplaceRuleRepositoryImpl } from '../data/ReplaceRuleRepositoryImpl';
import { BookmarkRepositoryImpl } from '../data/BookmarkRepositoryImpl';
import { BookMarkingRepositoryImpl } from '../data/BookMarkingRepositoryImpl';
import { BookGroupRepositoryImpl } from '../data/BookGroupRepositoryImpl';
import { TxtTocRuleRepositoryImpl } from '../data/TxtTocRuleRepositoryImpl';
import { BookSourceRepositoryImpl } from '../data/BookSourceRepositoryImpl';
import { TxtBookParser } from './TxtBookParser';
import { EpubBookParser } from './EpubBookParser';
import { ImportService } from './ImportService';

/**
 * 应用级服务装配点。UI 只依赖这里暴露的接口，不直接 new 实现。
 * 由 EntryAbility.onCreate 调用 init 完成初始化。
 */
export class AppServices {
  private static initialized: boolean = false;
  private static bookRepo: BookRepository | null = null;
  private static chapterRepo: ChapterRepository | null = null;
  private static settingsRepo: SettingsRepository | null = null;
  private static replaceRuleRepo: ReplaceRuleRepository | null = null;
  private static bookmarkRepo: BookmarkRepository | null = null;
  private static markingRepo: BookMarkingRepository | null = null;
  private static bookGroupRepo: BookGroupRepository | null = null;
  private static txtTocRuleRepo: TxtTocRuleRepository | null = null;
  private static bookSourceRepo: BookSourceRepository | null = null;
  private static importSvc: ImportService | null = null;
  private static txtParser: BookParser | null = null;
  private static epubParser: BookParser | null = null;

  static async init(context: common.UIAbilityContext): Promise<void> {
    if (AppServices.initialized) {
      return;
    }
    try {
      await DbHelper.init(context);
      const store: relationalStore.RdbStore = DbHelper.getStore();
      AppServices.bookRepo = new BookRepositoryImpl(store);
      AppServices.chapterRepo = new ChapterRepositoryImpl(store);
      AppServices.settingsRepo = new SettingsRepositoryImpl(context);
      AppServices.replaceRuleRepo = new ReplaceRuleRepositoryImpl(store);
      AppServices.bookmarkRepo = new BookmarkRepositoryImpl(store);
      AppServices.markingRepo = new BookMarkingRepositoryImpl(store);
      AppServices.bookGroupRepo = new BookGroupRepositoryImpl(store);
      AppServices.txtTocRuleRepo = new TxtTocRuleRepositoryImpl(store);
      AppServices.bookSourceRepo = new BookSourceRepositoryImpl(store);
      AppServices.txtParser = new TxtBookParser();
      AppServices.epubParser = new EpubBookParser();
      AppServices.importSvc = new ImportService(AppServices.bookRepo, AppServices.chapterRepo, context);
      AppServices.initialized = true;
      Logger.info('AppServices initialized');
    } catch (err) {
      Logger.error('AppServices init failed: ' + JSON.stringify(err));
      throw err as Error;
    }
  }

  static get books(): BookRepository {
    if (AppServices.bookRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.bookRepo;
  }

  static get chapters(): ChapterRepository {
    if (AppServices.chapterRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.chapterRepo;
  }

  static get settings(): SettingsRepository {
    if (AppServices.settingsRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.settingsRepo;
  }

  static get replaceRules(): ReplaceRuleRepository {
    if (AppServices.replaceRuleRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.replaceRuleRepo;
  }

  static get bookmarks(): BookmarkRepository {
    if (AppServices.bookmarkRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.bookmarkRepo;
  }

  static get markings(): BookMarkingRepository {
    if (AppServices.markingRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.markingRepo;
  }

  static get bookGroups(): BookGroupRepository {
    if (AppServices.bookGroupRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.bookGroupRepo;
  }

  static get txtTocRules(): TxtTocRuleRepository {
    if (AppServices.txtTocRuleRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.txtTocRuleRepo;
  }

  static get bookSources(): BookSourceRepository {
    if (AppServices.bookSourceRepo === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.bookSourceRepo;
  }

  static get importer(): ImportService {
    if (AppServices.importSvc === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.importSvc;
  }

  /**
   * 按上游语义选解析器：本地书（origin 为 loc_book / WebDAV，或 type 带 local 位）+ 文件名后缀 .epub。
   *
   * 不再用 1.0 兼容字段 originType 判断：ReaderView 传进来的 book 经 @Prop 深拷贝后已丢掉类原型，
   * 这里只依赖真实字段（origin / type / originName / bookUrl）。
   * originName 现在是导入时带扩展名的完整文件名（见 ImportService.importOne），主判定看它的后缀；
   * bookUrl 去掉 query/fragment 后取最后一段只是为了兜住修复前入库的旧行（那些行的 originName 曾去掉扩展名），
   * 与 Book.localFormat / Book.isEpub 的判定保持一致。
   */
  static parserOf(book: Book): BookParser {
    if (AppServices.isLocalEpub(book)) {
      if (AppServices.epubParser === null) {
        throw new Error('AppServices not initialized');
      }
      return AppServices.epubParser;
    }
    if (AppServices.txtParser === null) {
      throw new Error('AppServices not initialized');
    }
    return AppServices.txtParser;
  }

  /** 对应上游 Book.isEpub：本地书 + 文件名后缀 .epub */
  private static isLocalEpub(book: Book): boolean {
    const local: boolean = book.origin === BookType.localTag || book.origin.startsWith(BookType.webDavTag) ||
      (book.type & BookType.local) > 0;
    if (!local) {
      return false;
    }
    return Book.endsWithIgnoreCase(book.originName, '.epub') ||
      Book.endsWithIgnoreCase(Book.baseName(book.bookUrl), '.epub');
  }
}
