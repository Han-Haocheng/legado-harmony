import { Book, ReadConfig } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { Bookmark } from '../../data/entities/Bookmark';
import { BookMarking } from '../../data/entities/BookMarking';
import { BookMarkingCodec, LegacyMarkingJson, UpstreamMarkingJson } from '../../data/BookMarkingCodec';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { BookSource } from '../../data/entities/BookSource';
import { RssSource } from '../../data/entities/RssSource';
import { ReadBookConfig } from '../config/ReadBookConfig';
import { BookGroup } from '../../data/entities/BookGroup';
import { TxtTocRule } from '../../data/entities/TxtTocRule';
import { ReadRecordIdentity } from '../../data/entities/readRecord/ReadRecordIdentity';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { AppModule } from '../../di/AppModule';
import { AppDatabase } from '../../data/AppDatabase';
import { Backup, BackupExporter } from './Backup';
import { BackupRestoreLock } from './BackupRestoreLock';
import { BookSourceImport, BookSourceImportResult } from '../../service/BookSourceImport';
import { BackupSupport, UnsupportedCategory } from '../../service/backup/BackupSupport';
import { dbIsNotIgnored } from './BackupConfig';
import { Logger } from '../../utils/AppLog';

/**
 * 转写上游 `help/storage/Restore.kt` 的 `restore(path)`（131-416）里的「导入清单」：
 * 类别顺序、每个文件用哪种写法落库、受哪条忽略项控制、备份里有没有这个条目。
 *
 * 边界：解压 / DocumentFile / Room 事务 / AppLog / toast / DataStore 批量写 /
 * BubblePackageManager / LauncherIconHelp 未转写（见 README §3）。
 */
export class RestoreStep {
  readonly fileName: string;
  readonly category: string;
  readonly mode: string;
  /** 备份包里有没有这个条目（上游在 fileToListT / File.exists 里就地判断） */
  readonly present: boolean;

  constructor(fileName: string, category: string, mode: string, present: boolean) {
    this.fileName = fileName;
    this.category = category;
    this.mode = mode;
    this.present = present;
  }
}

export function buildRestorePlan(
  /** 已绑定 isBackup = false 的 BackupConfig.dbIsNotIgnored */
  dbIsNotIgnored: (key: string) => boolean,
  ignoreReadConfig: boolean,
  ignoreThemeConfig: boolean,
  ignoreCoverConfig: boolean,
  presentFiles: Set<string>,
): RestoreStep[] {
  const steps: RestoreStep[] = [];
  const add = (fileName: string, category: string, mode: string): void => {
    steps.push(new RestoreStep(fileName, category, mode, presentFiles.has(fileName)));
  };

  add('bookshelf.json', 'bookshelf', 'bookPlan');
  // 书签与划线/想法笔记（book_marks）视为一体，统一受既有 bookmark 忽略项控制
  if (dbIsNotIgnored('bookmark')) {
    add('bookmark.json', 'bookmark', 'insert');
    add('bookMarking.json', 'bookmark', 'insert');
  }
  if (dbIsNotIgnored('bookGroup')) {
    add('bookGroup.json', 'bookGroup', 'replaceAll');
  }
  if (dbIsNotIgnored('bookSource')) {
    add('bookSource.json', 'bookSource', 'insert');
  }
  if (dbIsNotIgnored('rssSource')) {
    add('rssSources.json', 'rssSource', 'insert');
  }
  if (dbIsNotIgnored('rssStar')) {
    add('rssStar.json', 'rssStar', 'insert');
  }
  if (dbIsNotIgnored('replaceRule')) {
    add('replaceRule.json', 'replaceRule', 'insert');
  }
  if (dbIsNotIgnored('searchHistory')) {
    add('searchHistory.json', 'searchHistory', 'insert');
  }
  if (dbIsNotIgnored('sourceSub')) {
    add('sourceSub.json', 'sourceSub', 'insert');
  }
  if (dbIsNotIgnored('txtTocRule')) {
    add('txtTocRule.json', 'txtTocRule', 'insert');
  }
  if (dbIsNotIgnored('httpTTS')) {
    add('httpTTS.json', 'httpTTS', 'httpTts');
    add('httpTtsVoices.json', 'httpTTS', 'httpTts');
  }
  if (dbIsNotIgnored('dictRule')) {
    add('dictRule.json', 'dictRule', 'insert');
  }
  if (dbIsNotIgnored('keyboardAssists')) {
    add('keyboardAssists.json', 'keyboardAssists', 'insert');
  }
  if (dbIsNotIgnored('homepageModules')) {
    add('homepageModules.json', 'homepageModules', 'replaceAll');
  }
  if (dbIsNotIgnored('homepageCustomSets')) {
    add('homepageCustomSets.json', 'homepageCustomSets', 'replaceAll');
  }
  if (dbIsNotIgnored('highlightRule')) {
    add('highlightRule.json', 'highlightRule', 'replaceAll');
  }
  if (dbIsNotIgnored('highlightTagRule')) {
    add('highlightTagRule.json', 'highlightTagRule', 'replaceAll');
  }
  if (dbIsNotIgnored('tagGroupRule')) {
    add('tagGroupRule.json', 'tagGroupRule', 'replaceAll');
  }
  if (dbIsNotIgnored('readRecord')) {
    add('readRecord.json', 'readRecord', 'readRecord');
    add('readRecordDetail.json', 'readRecord', 'readRecord');
    add('readRecordSession.json', 'readRecord', 'readRecord');
  }
  if (dbIsNotIgnored('server')) {
    add('servers.json', 'server', 'serverEncrypted');
  }
  add('directLinkUploadRule.json', 'directLink', 'cacheText');
  // 恢复主题配置
  if (!ignoreThemeConfig) {
    add('themeConfig.json', 'themeConfig', 'fileCopy');
  }
  if (!ignoreCoverConfig) {
    add('coverRule.json', 'coverConfig', 'fileCopy');
  }
  if (!ignoreReadConfig) {
    add('readConfig.json', 'readConfig', 'fileCopy');
    add('shareReadConfig.json', 'readConfig', 'fileCopy');
  }
  // 新版备份是整棵 bubblePackages/ 目录，旧版是 bubblePackages.zip；先目录后旧包
  add('bubblePackages', 'bubblePackages', 'bubbleTree');
  add('bubblePackages.zip', 'bubblePackages', 'bubbleLegacyZip');
  add('config.xml', 'config.xml', 'configXml');
  return steps;
}

// ===========================================================================
// 包内 JSON 解析：原 service/backup/RestoreDataParser.ets，批 4 并入本文件（同一上游 Restore.kt）
// ===========================================================================

/**
 * 备份包内 JSON → 鸿蒙端模型（纯函数，不碰文件、不碰 RDB）。
 *
 * 从 service/BackupService.ets 原样搬出来：BackupService 只负责 picker / 解压 / 读文本 /
 * 按 RestorePlan 的步骤分派，逐字段的「缺字段回落默认值」语义留在这里。搬出来的另一个原因
 * 是这些函数不再依赖 @kit.*，可以在 Node 里拿真实备份包跑（见本次集成的冒烟记录）。
 *
 * 键名是上游 Book.kt 等实体的 Kotlin 属性名（Gson 按字段名序列化），
 * 与鸿蒙端模型的字段名逐个同名，所以是逐字段搬运而不是改名映射。
 */
export class RestoreDataParser {
  /**
   * bookshelf.json → Book[]。丢掉两类行：bookUrl 为空（上游主键，空 URL 在本地只会得到
   * 无法定位的孤儿行）、name 为空（书架没有可显示的书名）。
   */
  static books(text: string): Book[] {
    const raw: Book[] = JSON.parse(text) as Book[];
    const list: Book[] = [];
    for (const item of raw) {
      const book: Book | null = RestoreDataParser.normalizeBook(item);
      if (book !== null) {
        list.push(book);
      }
    }
    return list;
  }

  /**
   * bookmark.json → Bookmark[]。主键 time 本来就是毫秒时间戳，直接复用字段兜底；
   * bookUrl 为空的行丢弃（无书可关联）。
   */
  static bookmarks(text: string): Bookmark[] {
    return RestoreDataParser.normalizeBookmarks(JSON.parse(text) as Bookmark[]);
  }

  /** 已是对象的书签列表 → Bookmark[]；鸿蒙端 v1 单文件备份（pages/Index.ets 的 importFromFile）也走这里 */
  static normalizeBookmarks(raw: Bookmark[] | undefined): Bookmark[] {
    if (raw === undefined || raw === null) {
      return [];
    }
    const list: Bookmark[] = [];
    for (const item of raw) {
      const bm = new Bookmark();
      bm.time = item.time === undefined ? Date.now() : item.time;
      bm.bookName = item.bookName === undefined ? '' : item.bookName;
      bm.bookAuthor = item.bookAuthor === undefined ? '' : item.bookAuthor;
      bm.bookUrl = item.bookUrl === undefined ? '' : item.bookUrl;
      bm.chapterIndex = item.chapterIndex === undefined ? 0 : item.chapterIndex;
      bm.chapterPos = item.chapterPos === undefined ? 0 : item.chapterPos;
      bm.chapterName = item.chapterName === undefined ? '' : item.chapterName;
      bm.bookText = item.bookText === undefined ? '' : item.bookText;
      bm.content = item.content === undefined ? '' : item.content;
      if (bm.bookUrl.length > 0) {
        list.push(bm);
      }
    }
    return list;
  }

  /**
   * bookMarking.json → BookMarking[]。books 传本次包里已经解析出的书架
   * （RestorePlan 里 bookshelf.json 排在 bookMarking.json 之前，调用方按计划顺序分派即可）。
   */
  static bookMarkings(text: string, books: Book[]): BookMarking[] {
    const raw: Array<LegacyMarkingJson | UpstreamMarkingJson> =
      JSON.parse(text) as LegacyMarkingJson[];
    return RestoreDataParser.normalizeBookMarkings(raw, books);
  }

  /**
   * 已是对象的划线笔记列表 → BookMarking[]。
   *
   * 与书签的两处不同（都是有意为之）：
   *  1. bookUrl 可以缺失。划线实体改版前（经典格式）没有 bookUrl 列，是按 bookName +
   *     bookAuthor 关联书籍的，所以那段时期的 Android 备份里拿不到这个字段。本端按 bookUrl
   *     查询，这里用「书名 + 作者」在 books 里反查回去；反查不到的笔记丢弃 —— 落库后按
   *     bookUrl 也查不出来，只会变成永远读不到的死行。本端自己导出的包带 bookUrl，直接命中。
   *  2. time 缺失的行丢弃，而不是像书签那样补 Date.now()。time 是主键，循环里补出来的是
   *     同一个毫秒，落库用的 INSERT OR REPLACE 会把整批笔记压成一行。
   *
   * 格式兼容：上游 HEAD 的划线实体是 book_marks（id / anchorJson / styleJson / createdAt …），
   * 1.0 是本端平铺格式（time / bookText / content / chapterPos）。两套格式都认，判定与字段映射
   * 只写在 data/BookMarkingCodec.ets 一处（备份导出用的是同一个映射器的反向），这里不重复实现。
   */
  static normalizeBookMarkings(raw: Array<LegacyMarkingJson | UpstreamMarkingJson> | undefined,
    books: Book[]): BookMarking[] {
    if (raw === undefined || raw === null) {
      return [];
    }
    // 书名 → 作者 → bookUrl：上游按书名 + 作者关联，同名不同作者的书必须分清
    const byNameAndAuthor: Map<string, Map<string, string>> = new Map<string, Map<string, string>>();
    // 书名 → bookUrl，只收同名的唯一一本；重名书不进这张表，避免把笔记挂到错的书上
    const byUniqueName: Map<string, string> = new Map<string, string>();
    const duplicateNames: Set<string> = new Set<string>();
    for (const book of books) {
      let byAuthor: Map<string, string> | undefined = byNameAndAuthor.get(book.name);
      if (byAuthor === undefined) {
        byAuthor = new Map<string, string>();
        byNameAndAuthor.set(book.name, byAuthor);
      }
      byAuthor.set(book.author, book.bookUrl);
      if (duplicateNames.has(book.name)) {
        continue;
      }
      if (byUniqueName.has(book.name)) {
        byUniqueName.delete(book.name);
        duplicateNames.add(book.name);
      } else {
        byUniqueName.set(book.name, book.bookUrl);
      }
    }
    const list: BookMarking[] = [];
    for (const item of raw) {
      if (item === undefined || item === null) {
        continue;
      }
      // 两套格式都认：旧平铺（time/bookText）与上游 HEAD（id/anchorJson）。映射只在 BookMarkingCodec 里写一份
      const marking: BookMarking | null = BookMarkingCodec.fromJson(item);
      if (marking === null) {
        continue;
      }
      const bookName: string = marking.bookName;
      const bookAuthor: string = marking.bookAuthor;
      let bookUrl: string = marking.bookUrl;
      if (bookUrl.length === 0) {
        const byAuthor: Map<string, string> | undefined = byNameAndAuthor.get(bookName);
        const exact: string | undefined = byAuthor === undefined ? undefined : byAuthor.get(bookAuthor);
        if (exact !== undefined) {
          bookUrl = exact;
        } else if (!duplicateNames.has(bookName)) {
          // 作者对不上（对方改过作者、或备份里没写作者）但书名唯一：按书名兜底
          const byName: string | undefined = byUniqueName.get(bookName);
          if (byName !== undefined) {
            bookUrl = byName;
          }
        }
      }
      if (bookUrl.length === 0) {
        continue;
      }
      marking.bookUrl = bookUrl;
      // 旧包没有 bookUrl 时按书名+作者反查（上面已算），新包直接命中
      list.push(marking);
    }
    return list;
  }

  /**
   * bookGroup.json → BookGroup[]。
   *
   * 有意偏离上游（集成时保留的规则，见 BackupService 的 groupId 映射）：
   *   - 跳过负 id 的内置分组（在读/未读/本地…）。上游这些分组不在用户分组表里，
   *     鸿蒙端的 book_groups 也没有它们的行；搬进来只会多出一堆空分组。
   *   - 备份里没有 order 时按出现顺序补（上游 order_num 升序）。
   * groupId 原样保留在返回值里。BookGroupDaoImpl.insert 已按上游 @Insert(REPLACE) 写主键
   * （BookGroupDao.kt:48-49），所以调用方（ui/main/routes/BackupRouteScreen.ets）**不再做 id 映射**，
   * 书里的 group 位掩码也原样保留（上游 Restore.kt:133-154 同样不映射）。
   */
  static groups(text: string): BookGroup[] {
    const raw: BookGroup[] = JSON.parse(text) as BookGroup[];
    const list: BookGroup[] = [];
    for (const item of raw) {
      if (item.groupId === undefined || item.groupId < 0) {
        continue;
      }
      const group = new BookGroup();
      group.groupId = item.groupId;
      group.groupName = item.groupName === undefined ? '' : item.groupName;
      group.cover = item.cover === undefined ? null : item.cover;
      group.order = item.order === undefined ? list.length : item.order;
      group.enableRefresh = item.enableRefresh === undefined ? true : item.enableRefresh;
      group.show = item.show === undefined ? true : item.show;
      group.bookSort = item.bookSort === undefined ? -1 : item.bookSort;
      group.isPrivate = item.isPrivate === undefined ? false : item.isPrivate;
      if (group.groupName.length > 0) {
        list.push(group);
      }
    }
    return list;
  }

  /**
   * bookSource.json → BookSource[]。
   *
   * 备份里的书源是 Gson 序列化的对象数组，键名与 data/entities/BookSource.ets 的字段同名，缺字段按上游
   * 实体默认值补齐（Gson 不写 null 字段，所以真实备份里大量字段是缺失而不是 null）。
   * 丢弃 bookSourceUrl / bookSourceName 为空的行 —— 与其它类别同一口径：进不了库的行在解析期丢掉。
   * 去重（按 bookSourceUrl）不在这里做：RestorePlan 对 bookSource.json 的 mode 是 insert（REPLACE），
   * 去重与「新增 / 更新」统计由 service/BookSourceImport.importList 负责。
   */
  static bookSources(text: string): BookSource[] {
    const list: BookSource[] = BookSource.fromJsonArray(text);
    const valid: BookSource[] = [];
    for (const source of list) {
      if (source.isValid()) {
        valid.push(source);
      }
    }
    return valid;
  }

  /**
   * replaceRule.json → ReplaceRule[]。id 一律归零：本地表是自增主键，照搬上游 id 会撞车
   * （导入侧写库是 insert，见 pages/Index.ets 先 deleteAll 再逐条 insert）。
   */
  static replaceRules(text: string): ReplaceRule[] {
    return RestoreDataParser.normalizeRules(JSON.parse(text) as ReplaceRule[]);
  }

  /** 已是对象的规则列表 → ReplaceRule[]；鸿蒙端 v1 单文件备份也走这里 */
  static normalizeRules(raw: ReplaceRule[] | undefined): ReplaceRule[] {
    if (raw === undefined || raw === null) {
      return [];
    }
    const list: ReplaceRule[] = [];
    for (const item of raw) {
      const rule = new ReplaceRule({});
      rule.id = 0;
      rule.name = item.name === undefined ? '' : item.name;
      rule.group = item.group === undefined ? null : item.group;
      rule.pattern = item.pattern === undefined ? '' : item.pattern;
      rule.replacement = item.replacement === undefined ? '' : item.replacement;
      rule.scope = item.scope === undefined ? null : item.scope;
      rule.scopeTitle = item.scopeTitle === undefined ? false : item.scopeTitle;
      rule.scopeContent = item.scopeContent === undefined ? true : item.scopeContent;
      rule.excludeScope = item.excludeScope === undefined ? null : item.excludeScope;
      rule.isEnabled = item.isEnabled === undefined ? true : item.isEnabled;
      rule.isRegex = item.isRegex === undefined ? true : item.isRegex;
      rule.timeoutMillisecond = item.timeoutMillisecond === undefined ? 3000 : item.timeoutMillisecond;
      rule.order = item.order === undefined ? 0 : item.order;
      if (rule.pattern.length > 0) {
        list.push(rule);
      }
    }
    return list;
  }

  /** txtTocRule.json → TxtTocRule[]。没有 chapterRule 的行丢弃（分不出章节，写库也没用）。 */
  static txtTocRules(text: string): TxtTocRule[] {
    const raw: TxtTocRule[] = JSON.parse(text) as TxtTocRule[];
    const list: TxtTocRule[] = [];
    for (const item of raw) {
      if (item.chapterRule === undefined || item.chapterRule.length === 0) {
        continue;
      }
      const rule = new TxtTocRule();
      rule.name = item.name === undefined ? '' : item.name;
      rule.chapterRule = item.chapterRule;
      rule.volumeRule = item.volumeRule === undefined ? '' : item.volumeRule;
      rule.example = item.example === undefined ? null : item.example;
      rule.enable = item.enable === undefined ? true : item.enable;
      rule.serialNumber = item.serialNumber === undefined ? -1 : item.serialNumber;
      list.push(rule);
    }
    return list;
  }

  /**
   * rssSources.json → RssSource[]。
   *
   * 备份里的 RSS 源是 Gson 序列化的对象数组，键名与 data/entities/RssSource.ets 字段同名
   * （上游 RssSource.kt 主构造 45 字段逐个同名），缺字段按上游实体默认值补齐
   * （Gson 不写 null 字段，真实备份里大量字段是缺失而不是 null）。
   * 丢弃 sourceUrl 为空的行 —— 与 bookshelf / bookSource 同一口径：主键为空进不了库，
   * 进不了库的行在解析期丢掉。去重不做：RestorePlan 对 rssSources.json 的 mode 是
   * insert（RssSourceDaoImpl.insert 为 INSERT OR REPLACE），重复 URL 后写覆盖先写。
   */
  static rssSources(text: string): RssSource[] {
    const raw: RssSource[] = JSON.parse(text) as RssSource[];
    const list: RssSource[] = [];
    for (const item of raw) {
      if (item === undefined || item === null || item.sourceUrl === undefined
        || item.sourceUrl === null || item.sourceUrl.length === 0) {
        continue;
      }
      const source = new RssSource();
      source.sourceUrl = item.sourceUrl;
      source.sourceName = item.sourceName === undefined ? '' : item.sourceName;
      source.sourceIcon = item.sourceIcon === undefined ? '' : item.sourceIcon;
      source.sourceGroup = item.sourceGroup === undefined ? null : item.sourceGroup;
      source.sourceComment = item.sourceComment === undefined ? null : item.sourceComment;
      source.enabled = item.enabled === undefined ? true : item.enabled;
      source.variableComment = item.variableComment === undefined ? null : item.variableComment;
      source.jsLib = item.jsLib === undefined ? null : item.jsLib;
      source.enabledCookieJar = item.enabledCookieJar === undefined ? true : item.enabledCookieJar;
      source.concurrentRate = item.concurrentRate === undefined ? null : item.concurrentRate;
      source.header = item.header === undefined ? null : item.header;
      source.loginUrl = item.loginUrl === undefined ? null : item.loginUrl;
      source.loginUi = item.loginUi === undefined ? null : item.loginUi;
      source.loginCheckJs = item.loginCheckJs === undefined ? null : item.loginCheckJs;
      source.coverDecodeJs = item.coverDecodeJs === undefined ? null : item.coverDecodeJs;
      source.sortUrl = item.sortUrl === undefined ? null : item.sortUrl;
      source.singleUrl = item.singleUrl === undefined ? false : item.singleUrl;
      source.articleStyle = item.articleStyle === undefined ? 0 : item.articleStyle;
      source.ruleArticles = item.ruleArticles === undefined ? null : item.ruleArticles;
      source.ruleNextPage = item.ruleNextPage === undefined ? null : item.ruleNextPage;
      source.ruleTitle = item.ruleTitle === undefined ? null : item.ruleTitle;
      source.rulePubDate = item.rulePubDate === undefined ? null : item.rulePubDate;
      source.ruleDescription = item.ruleDescription === undefined ? null : item.ruleDescription;
      source.ruleImage = item.ruleImage === undefined ? null : item.ruleImage;
      source.ruleLink = item.ruleLink === undefined ? null : item.ruleLink;
      source.ruleContent = item.ruleContent === undefined ? null : item.ruleContent;
      source.contentWhitelist = item.contentWhitelist === undefined ? null : item.contentWhitelist;
      source.contentBlacklist = item.contentBlacklist === undefined ? null : item.contentBlacklist;
      source.shouldOverrideUrlLoading =
        item.shouldOverrideUrlLoading === undefined ? null : item.shouldOverrideUrlLoading;
      source.style = item.style === undefined ? null : item.style;
      source.enableJs = item.enableJs === undefined ? true : item.enableJs;
      source.loadWithBaseUrl = item.loadWithBaseUrl === undefined ? true : item.loadWithBaseUrl;
      source.injectJs = item.injectJs === undefined ? null : item.injectJs;
      source.preloadJs = item.preloadJs === undefined ? null : item.preloadJs;
      source.startHtml = item.startHtml === undefined ? null : item.startHtml;
      source.startStyle = item.startStyle === undefined ? null : item.startStyle;
      source.startJs = item.startJs === undefined ? null : item.startJs;
      source.showWebLog = item.showWebLog === undefined ? false : item.showWebLog;
      source.lastUpdateTime = item.lastUpdateTime === undefined ? 0 : item.lastUpdateTime;
      source.customOrder = item.customOrder === undefined ? 0 : item.customOrder;
      source.type = item.type === undefined ? 0 : item.type;
      source.preload = item.preload === undefined ? false : item.preload;
      source.cacheFirst = item.cacheFirst === undefined ? false : item.cacheFirst;
      source.searchUrl = item.searchUrl === undefined ? null : item.searchUrl;
      source.redirectPolicy =
        item.redirectPolicy === undefined ? 'ASK_CROSS_ORIGIN' : item.redirectPolicy;
      list.push(source);
    }
    return list;
  }

  /**
   * readConfig.json → ReadBookConfig | null。上游写的是排版配置列表（前 5 份是内置预设，
   * 后面是自建样式），鸿蒙端只有一份 ReadBookConfig，取第一份。
   *
   * 注意这份「第一份」是列表里的第一项，不一定是用户在 Android 上当前选中的样式：
   * 当前样式由 styleSelect 决定，只存在于 config.xml 里（鸿蒙端不解析 XML）。
   *
   * 返回 null（空列表）表示「备份里没有排版」，调用方不能拿默认值写库 —— 那会把用户当前
   * 排版覆盖成出厂默认。与 RestoreStep.present=false（文件缺失）语义一致。
   */
  static readConfig(text: string): ReadBookConfig | null {
    const raw: ReadBookConfig[] = JSON.parse(text) as ReadBookConfig[];
    if (raw.length === 0) {
      return null;
    }
    return ReadBookConfig.normalize(raw[0]);
  }

  /**
   * bookshelf.json 的一行 → Book；bookUrl 或 name 为空返回 null。
   *
   * Gson 默认不写 null 字段，所以上游备份里大量字段是缺失的，缺字段一律回落到
   * Book 的默认值（与上游实体默认值一致）。type 是位标记（BookType.text | local 等），
   * 原样搬运：拆位会丢掉上游新增的位，合并会改变书源语义。
   */
  private static normalizeBook(item: Book): Book | null {
    if (item === undefined || item === null) {
      return null;
    }
    const bookUrl: string = item.bookUrl === undefined ? '' : item.bookUrl;
    const name: string = item.name === undefined ? '' : item.name;
    if (bookUrl.length === 0 || name.length === 0) {
      return null;
    }
    const book = new Book();
    book.bookUrl = bookUrl;
    book.tocUrl = item.tocUrl === undefined ? '' : item.tocUrl;
    // origin 是字符串：书源 URL；本地书固定为 BookType.localTag（loc_book）
    book.origin = item.origin === undefined || item.origin.length === 0 ? BookType.localTag : item.origin;
    book.originName = item.originName === undefined ? '' : item.originName;
    book.name = name;
    book.author = item.author === undefined ? '' : item.author;
    book.kind = item.kind === undefined ? null : item.kind;
    book.customTag = item.customTag === undefined ? null : item.customTag;
    book.coverUrl = item.coverUrl === undefined ? null : item.coverUrl;
    book.customCoverUrl = item.customCoverUrl === undefined ? null : item.customCoverUrl;
    book.intro = item.intro === undefined ? null : item.intro;
    book.customIntro = item.customIntro === undefined ? null : item.customIntro;
    book.remark = item.remark === undefined ? null : item.remark;
    book.charset = item.charset === undefined ? null : item.charset;
    book.type = item.type === undefined ? BookType.text : item.type;
    book.group = item.group === undefined ? 0 : item.group;
    book.isPrivate = item.isPrivate === undefined ? false : item.isPrivate;
    book.latestChapterTitle = item.latestChapterTitle === undefined ? null : item.latestChapterTitle;
    book.latestChapterTime = item.latestChapterTime === undefined ? Date.now() : item.latestChapterTime;
    book.lastCheckTime = item.lastCheckTime === undefined ? Date.now() : item.lastCheckTime;
    book.lastCheckCount = item.lastCheckCount === undefined ? 0 : item.lastCheckCount;
    book.totalChapterNum = item.totalChapterNum === undefined ? 0 : item.totalChapterNum;
    book.durChapterTitle = item.durChapterTitle === undefined ? null : item.durChapterTitle;
    book.durChapterIndex = item.durChapterIndex === undefined ? 0 : item.durChapterIndex;
    // 上游是「章内首行字符索引」(Int)，本地列是 REAL；阅读器目前还没读这个字段，
    // 先原样搬，等阅读器对齐上游语义时再统一。
    book.durChapterPos = item.durChapterPos === undefined ? 0 : item.durChapterPos;
    book.durChapterTime = item.durChapterTime === undefined ? Date.now() : item.durChapterTime;
    book.wordCount = item.wordCount === undefined ? null : item.wordCount;
    book.canUpdate = item.canUpdate === undefined ? true : item.canUpdate;
    book.disableReadRecord = item.disableReadRecord === undefined ? false : item.disableReadRecord;
    book.order = item.order === undefined ? 0 : item.order;
    book.originOrder = item.originOrder === undefined ? 0 : item.originOrder;
    book.variable = item.variable === undefined ? null : item.variable;
    book.readConfig = RestoreDataParser.normalizeBookReadConfig(item.readConfig);
    book.syncTime = item.syncTime === undefined ? 0 : item.syncTime;
    book.listIntro = item.listIntro === undefined ? null : item.listIntro;
    // addTime / readTime 是鸿蒙端本地列，上游备份里没有（缺字段按 0 兜底，不伪造加入时间）；
    // 鸿蒙端自己导出的 ZIP 会带这两个字段，回读时保留，书架「按添加时间」排序与阅读时长才不丢。
    book.addTime = item.addTime === undefined ? 0 : item.addTime;
    book.readTime = item.readTime === undefined ? 0 : item.readTime;
    // 本地行号 id 不搬：books 的主键由本地自增分配，照搬会撞上别的书。
    // originType / coverPath 是兼容 1.0 的派生字段，读库时由 Book.localFormat / displayCover 重算。
    return book;
  }

  /**
   * 书级阅读配置。上游 books.readConfig 列在库里是 TypeConverter 存的 JSON 串，
   * 但 bookshelf.json 是 Gson 直接序列化 Book 对象，所以包里是嵌套对象而不是字符串；
   * 少数第三方/旧版备份会把它写成字符串，两种形态都收。
   */
  private static normalizeBookReadConfig(
    raw: ReadConfig | string | null | undefined
  ): ReadConfig | null {
    if (raw === undefined || raw === null) {
      return null;
    }
    if (typeof raw === 'string') {
      return ReadConfig.fromJson(raw);
    }
    // 还原成文本再走 fromJson，复用同一套「缺字段回默认值」的兜底
    return ReadConfig.fromJson(JSON.stringify(raw));
  }
}

// ===========================================================================
// 阅读记录合并：原 service/backup/ReadRecordMerge.ets，批 4 并入本文件（上游 Restore.kt 498-591）
// ===========================================================================

/**
 * 转写上游 `Restore.kt` 498-591 的阅读记录恢复策略（纯函数）：取 max / minPositive / 去重口径逐行保留。
 * 边界：DAO 查询与 `ReadRecordRepository.mergeIndependentReadRecordsInto`（Room + 仓储）见 README §3。
 */
export const LOCAL_READ_RECORD_DEVICE_ID: string = '';

export interface ReadRecordPatch {
  deviceId?: string;
  bookName?: string;
  bookAuthor?: string;
  readTime?: number;
  lastRead?: number;
}

export class ReadRecord {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  readTime: number;
  lastRead: number;

  constructor(
    deviceId: string = '',
    bookName: string = '',
    bookAuthor: string = '',
    readTime: number = 0,
    lastRead: number = 0,
  ) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.readTime = readTime;
    this.lastRead = lastRead;
  }

  copy(patch: ReadRecordPatch): ReadRecord {
    return new ReadRecord(
      patch.deviceId === undefined ? this.deviceId : patch.deviceId,
      patch.bookName === undefined ? this.bookName : patch.bookName,
      patch.bookAuthor === undefined ? this.bookAuthor : patch.bookAuthor,
      patch.readTime === undefined ? this.readTime : patch.readTime,
      patch.lastRead === undefined ? this.lastRead : patch.lastRead,
    );
  }

  /** 上游 restoreReadRecord 的 readRecord.copy(deviceId = "", bookName/author 规范化) */
  localize(): ReadRecord {
    return this.copy({
      deviceId: LOCAL_READ_RECORD_DEVICE_ID,
      bookName: ReadRecordIdentity.bookName(this.bookName),
      bookAuthor: ReadRecordIdentity.author(this.bookAuthor),
    });
  }

  /** 取已有与导入两者中的较大时长，保证重复导入幂等 */
  mergedWith(existing: ReadRecord): ReadRecord {
    return existing.copy({
      readTime: Math.max(existing.readTime, this.readTime),
      lastRead: Math.max(existing.lastRead, this.lastRead),
    });
  }
}

export interface ReadRecordDetailPatch {
  deviceId?: string;
  bookName?: string;
  bookAuthor?: string;
  date?: string;
  readTime?: number;
  readWords?: number;
  firstReadTime?: number;
  lastReadTime?: number;
}

export class ReadRecordDetail {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  date: string;
  readTime: number;
  readWords: number;
  firstReadTime: number;
  lastReadTime: number;

  constructor(
    deviceId: string = '',
    bookName: string = '',
    bookAuthor: string = '',
    date: string = '',
    readTime: number = 0,
    readWords: number = 0,
    firstReadTime: number = 0,
    lastReadTime: number = 0,
  ) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.date = date;
    this.readTime = readTime;
    this.readWords = readWords;
    this.firstReadTime = firstReadTime;
    this.lastReadTime = lastReadTime;
  }

  copy(patch: ReadRecordDetailPatch): ReadRecordDetail {
    return new ReadRecordDetail(
      patch.deviceId === undefined ? this.deviceId : patch.deviceId,
      patch.bookName === undefined ? this.bookName : patch.bookName,
      patch.bookAuthor === undefined ? this.bookAuthor : patch.bookAuthor,
      patch.date === undefined ? this.date : patch.date,
      patch.readTime === undefined ? this.readTime : patch.readTime,
      patch.readWords === undefined ? this.readWords : patch.readWords,
      patch.firstReadTime === undefined ? this.firstReadTime : patch.firstReadTime,
      patch.lastReadTime === undefined ? this.lastReadTime : patch.lastReadTime,
    );
  }

  localize(): ReadRecordDetail {
    return this.copy({
      deviceId: LOCAL_READ_RECORD_DEVICE_ID,
      bookName: ReadRecordIdentity.bookName(this.bookName),
      bookAuthor: ReadRecordIdentity.author(this.bookAuthor),
    });
  }

  mergedWith(existing: ReadRecordDetail): ReadRecordDetail {
    return existing.copy({
      readTime: Math.max(existing.readTime, this.readTime),
      readWords: Math.max(existing.readWords, this.readWords),
      firstReadTime: minPositive(existing.firstReadTime, this.firstReadTime),
      lastReadTime: Math.max(existing.lastReadTime, this.lastReadTime),
    });
  }
}

export interface ReadRecordSessionPatch {
  deviceId?: string;
  bookName?: string;
  bookAuthor?: string;
  bookUrl?: string;
  startTime?: number;
  endTime?: number;
  words?: number;
}

export class ReadRecordSession {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  bookUrl: string;
  startTime: number;
  endTime: number;
  words: number;

  constructor(
    deviceId: string = '',
    bookName: string = '',
    bookAuthor: string = '',
    bookUrl: string = '',
    startTime: number = 0,
    endTime: number = 0,
    words: number = 0,
  ) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.bookUrl = bookUrl;
    this.startTime = startTime;
    this.endTime = endTime;
    this.words = words;
  }

  copy(patch: ReadRecordSessionPatch): ReadRecordSession {
    return new ReadRecordSession(
      patch.deviceId === undefined ? this.deviceId : patch.deviceId,
      patch.bookName === undefined ? this.bookName : patch.bookName,
      patch.bookAuthor === undefined ? this.bookAuthor : patch.bookAuthor,
      patch.bookUrl === undefined ? this.bookUrl : patch.bookUrl,
      patch.startTime === undefined ? this.startTime : patch.startTime,
      patch.endTime === undefined ? this.endTime : patch.endTime,
      patch.words === undefined ? this.words : patch.words,
    );
  }

  localize(): ReadRecordSession {
    return this.copy({
      deviceId: LOCAL_READ_RECORD_DEVICE_ID,
      bookName: ReadRecordIdentity.bookName(this.bookName),
      bookAuthor: ReadRecordIdentity.author(this.bookAuthor),
    });
  }
}

/** 上游 minPositive：0 或负数视为「没有」，否则取较小值 */
export function minPositive(left: number, right: number): number {
  if (left <= 0) {
    return right;
  }
  if (right <= 0) {
    return left;
  }
  return Math.min(left, right);
}

/** 上游 reconcileReadRecordAliases：作者唯一时返回规范作者，否则 null（上游 return@forEach） */
export function reconcileReadRecordAuthor(authorsOfSameName: string[]): string | null {
  const authors: string[] = [];
  for (const raw of authorsOfSameName) {
    const trimmed = trimSpace(raw);
    if (trimmed.length === 0) {
      continue;
    }
    if (authors.indexOf(trimmed) < 0) {
      authors.push(trimmed);
    }
  }
  return authors.length === 1 ? authors[0] : null;
}

/** Kotlin `String.trim()`：去掉首尾 <= ' ' 的字符 */
function trimSpace(value: string): string {
  let start = 0;
  let end = value.length;
  while (start < end && value.charCodeAt(start) <= 0x20) {
    start++;
  }
  while (end > start && value.charCodeAt(end - 1) <= 0x20) {
    end--;
  }
  return value.substring(start, end);
}

// ===========================================================================
// 上游 Restore.kt 的执行面（restoreUnzipped / restore(path) 的落库段）
// ===========================================================================

/** 上游 restore(path)（Restore.kt:131-416）的落库结果，供调用方决定提示与后续刷新。 */
export class RestoreResult {
  /** 实际落库的包内文件名，按计划顺序 */
  files: string[] = [];
  /** 计划里有、包内缺失或解析失败的条目（含原因） */
  skipped: string[] = [];
  /** 计划里有、鸿蒙端没有对应表的类别（含原因，见 service/backup/BackupSupport.ets） */
  unsupported: UnsupportedCategory[] = [];
  books: number = 0;
  bookmarks: number = 0;
  markings: number = 0;
  groups: number = 0;
  bookSources: number = 0;
  rssSources: number = 0;
  replaceRules: number = 0;
  txtTocRules: number = 0;
  /** readConfig.json 缺失或为空列表时为 false（不拿默认值覆盖用户当前排版） */
  readConfigApplied: boolean = false;
  /** bookSource.json 落库时的逐条结果（书源按 url 覆盖 / 失败计数，供调用方提示）；未落库时为 null */
  bookSourceResult: BookSourceImportResult | null = null;
}

/**
 * 一次恢复的输入：上游 restore(path) 从解压目录逐文件读到的九类，加上「包内有哪些条目」。
 *
 * 两条入口都归一到它：restoreUnzipped(path) 现场读盘；UI 走 BackupService 解析后再 apply。
 * presentFiles 必须来自真实读盘（解压目录 / BackupService 的 present 判定），
 * 决定 replaceAll 类目标是「整表替换」还是「保持原样」——缺了它会把备份里没有的类别清空。
 */
export class RestorePayload {
  books: Book[] = [];
  bookmarks: Bookmark[] = [];
  markings: BookMarking[] = [];
  groups: BookGroup[] = [];
  bookSources: BookSource[] = [];
  rssSources: RssSource[] = [];
  replaceRules: ReplaceRule[] = [];
  txtTocRules: TxtTocRule[] = [];
  readConfig: ReadBookConfig | null = null;
  presentFiles: Set<string> = new Set<string>();
}

/** 鸿蒙端有对应数据表、能落库的九类（与 Restore.applyStep 的分支一一对应） */
const SUPPORTED_RESTORE_FILES: string[] = [
  'bookshelf.json', 'bookmark.json', 'bookMarking.json', 'bookGroup.json',
  'bookSource.json', 'rssSources.json', 'replaceRule.json', 'txtTocRule.json', 'readConfig.json'
];

/**
 * 上游 object Restore（Restore.kt:87-681）的执行面。
 *
 * 已具备：解压目录读取（RestoreDataParser）、计划顺序（buildRestorePlan）、九类落库。
 * 未具备（显式记 unsupported，不静默少写）：阅读记录三表、servers.json、主题/封面/直链配置、
 * config.xml、气泡包、书源订阅等——原因见 service/backup/BackupSupport.ets。
 *
 * 与上游的差异（登记 docs/known-deviations.md）：
 *  1. bookshelf.json 不走 planBookRestore，改为逐条 insert(REPLACE)（与既有 UI 恢复路径一致；
 *     BookRestorePlanner 需要的 LocalPathAdapter / localBookLocationStatus 本端未落地），
 *     同时不上游的 book.upType() 迁移；
 *  2. 没有 AES 解密（servers.json 本端不支持）与 DataStore 批量写；
 *  3. 失败直接抛出（不吞），由调用方决定提示。
 */
export class Restore {
  /**
   * 上游 suspend fun restore(context: Context, uri: Uri)（Restore.kt:94-119）：
   *   BackupRestoreLock.withLock {
   *     FileUtils.delete(Backup.backupPath)
   *     uri.isContentScheme() ? DocumentFile.fromSingleUri(context, uri).openInputStream() 直接灌 unZipToPath
   *                           : ZipUtils.unZipToPath(File(uri.path!!), Backup.backupPath)
   *     restoreUnzipped(Backup.backupPath); LocalConfig.lastBackup = System.currentTimeMillis()
   *   }
   *
   * 本端唯一调用方：data/repository/BackupRestoreRepository.restoreLocal(uri)（上游从 Koin 取仓储）。
   *
   * 与上游的差异（登记 docs/known-deviations.md）：
   *  1. context 显式传参：ArkTS 无全局 appCtx（与 Backup.backupLocked / AppWebDav.restoreWebDav 同一平台边界）；
   *  2. uri 的两支（content scheme / 普通 file）合并成「先整包落成 Backup.zipFilePath(context) 再解压」，见 stageZipFromUri；
   *  3. 失败不再 runCatching 吞掉：解压或落库任一步抛错都直接透出（与 #383 AppWebDav.restoreWebDav 同口径）——
   *     上游只在 onFailure 里记日志 / 弹 toast，调用方拿不到「恢复没成立」。
   */
  static async restore(context: common.UIAbilityContext, uri: string): Promise<void> {
    await BackupRestoreLock.withLock(async (): Promise<void> => {
      Logger.info('restore: 开始恢复备份 uri:' + uri);
      const backupPath: string = Backup.backupPath(context);
      const zipFilePath: string = Backup.zipFilePath(context);
      BackupExporter.removeDir(backupPath);
      await Restore.stageZipFromUri(uri, zipFilePath);
      try {
        await Restore.restoreUnzipped(backupPath);
        await Backup.writeLastBackup(Date.now());
      } finally {
        BackupExporter.removeFile(zipFilePath);
      }
    });
  }

  /**
   * 平台替身（C 类）：把「用户选的 zip」落成本地文件路径。
   *
   * 上游按 uri 形态分两支：content scheme 用 DocumentFile.fromSingleUri(context, uri).openInputStream()
   * 直接灌进 ZipUtils.unZipToPath(InputStream, path)；普通 file uri 用 File(uri.path!!)。
   * 鸿蒙 zlib.decompressFile 只吃本地文件路径（utils/ZipUtils.ets:51），且 picker 返回的 uri 与普通路径
   * 统一由 fileIo.open(uri) 打开（与 BackupExporter.saveToPicker 的写方向同一口径），故两支合并成
   * 「整包拷到 destPath 再解压」。读不到 / 拷不动都抛错（不返回假成功）。
   */
  private static async stageZipFromUri(uri: string, destPath: string): Promise<void> {
    BackupExporter.removeFile(destPath);
    const src = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
    let out: fileIo.File | null = null;
    try {
      out = await fileIo.open(destPath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      await fileIo.copyFile(src.fd, out.fd);
    } catch (err) {
      throw new Error('Restore.restore: 读取备份包失败 ' + uri + ': ' + (err as Error).message);
    } finally {
      if (out !== null) {
        await fileIo.close(out);
      }
      await fileIo.close(src);
    }
  }

  /** 上游 suspend fun restoreUnzipped(path)（Restore.kt:127-129）→ restore(path)（:131-416） */
  static async restoreUnzipped(path: string): Promise<RestoreResult> {
    return Restore.apply(Restore.readFromDir(path));
  }

  /** 读解压目录（上游 restore(path) 里逐文件 fileToListT / File.exists 那一段） */
  static readFromDir(path: string): RestorePayload {
    const payload = new RestorePayload();
    const present = new Set<string>();
    const probes: RestoreStep[] = Restore.buildSteps(present);
    for (const step of probes) {
      if (fileIo.accessSync(path + '/' + step.fileName)) {
        present.add(step.fileName);
      }
    }
    payload.presentFiles = present;
    // 顺序依赖：bookMarking.json 排在 bookshelf.json 之后（RestorePlan 的顺序），划线解析需要
    // 本包的书架做书名 + 作者反查（经典备份的划线没有 bookUrl）。
    if (present.has('bookshelf.json')) {
      payload.books = RestoreDataParser.books(Restore.readText(path, 'bookshelf.json'));
    }
    if (present.has('bookmark.json')) {
      payload.bookmarks = RestoreDataParser.bookmarks(Restore.readText(path, 'bookmark.json'));
    }
    if (present.has('bookMarking.json')) {
      payload.markings = RestoreDataParser.bookMarkings(
        Restore.readText(path, 'bookMarking.json'), payload.books);
    }
    if (present.has('bookGroup.json')) {
      payload.groups = RestoreDataParser.groups(Restore.readText(path, 'bookGroup.json'));
    }
    if (present.has('bookSource.json')) {
      payload.bookSources = RestoreDataParser.bookSources(Restore.readText(path, 'bookSource.json'));
    }
    if (present.has('rssSources.json')) {
      payload.rssSources = RestoreDataParser.rssSources(Restore.readText(path, 'rssSources.json'));
    }
    if (present.has('replaceRule.json')) {
      payload.replaceRules = RestoreDataParser.replaceRules(Restore.readText(path, 'replaceRule.json'));
    }
    if (present.has('txtTocRule.json')) {
      payload.txtTocRules = RestoreDataParser.txtTocRules(Restore.readText(path, 'txtTocRule.json'));
    }
    if (present.has('readConfig.json')) {
      payload.readConfig = RestoreDataParser.readConfig(Restore.readText(path, 'readConfig.json'));
    }
    return payload;
  }

  /**
   * 落库（上游 restore(path) 里 appDb.*Dao 的那一段），按计划顺序逐条分派。
   * 上游把写库段包在事务里（pin 2e2c63c3 Restore.kt:146 appDb.runInTransaction，:287 appDb.withTransaction），
   * 本端对齐为 AppDatabase.withTransaction（语义见 AppDatabase.ets:344-381：任一步抛错整体回滚并原样透出，
   * 嵌套时复用外层事务），不再留下「分组已清空、书已写」的半成品（#29）。
   */
  static async apply(payload: RestorePayload): Promise<RestoreResult> {
    const result = new RestoreResult();
    const steps: RestoreStep[] = Restore.buildSteps(payload.presentFiles);
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (const step of steps) {
        await Restore.applyStep(step, payload, result);
      }
    });
    Logger.info('restore: 落库 ' + result.files.length.toString() + ' 类，缺失/失败 '
      + result.skipped.length.toString() + ' 项，未支持 '
      + result.unsupported.length.toString() + ' 项');
    return result;
  }

  /** 组出上游 restore() 的导入清单（恢复侧 ignore 开关本端没有，三个 ignore 全 false） */
  private static buildSteps(presentFiles: Set<string>): RestoreStep[] {
    const noDbIgnore: Map<string, boolean> = new Map<string, boolean>();
    const dbNotIgnored = (key: string): boolean => dbIsNotIgnored(key, false, noDbIgnore, noDbIgnore);
    return buildRestorePlan(dbNotIgnored, false, false, false, presentFiles);
  }

  private static readText(path: string, fileName: string): string {
    return fileIo.readTextSync(path + '/' + fileName);
  }

  private static isSupported(fileName: string): boolean {
    return SUPPORTED_RESTORE_FILES.indexOf(fileName) >= 0;
  }

  /** 处理计划里的一步：不支持 → unsupported；包内没有 → skipped；其余按 fileName 落库 */
  private static async applyStep(
    step: RestoreStep,
    payload: RestorePayload,
    result: RestoreResult
  ): Promise<void> {
    const fileName: string = step.fileName;
    if (!Restore.isSupported(fileName)) {
      result.unsupported.push(BackupSupport.unsupported(fileName));
      return;
    }
    if (!step.present) {
      result.skipped.push(fileName + '（不存在）');
      return;
    }
    if (fileName === 'bookshelf.json') {
      for (const book of payload.books) {
        await AppModule.books.insert(book);
      }
      result.books = payload.books.length;
    } else if (fileName === 'bookmark.json') {
      for (const bookmark of payload.bookmarks) {
        await AppModule.bookmarks.insert(bookmark);
      }
      result.bookmarks = payload.bookmarks.length;
    } else if (fileName === 'bookMarking.json') {
      if (payload.markings.length === 0) {
        result.skipped.push(fileName + '（无可落库的划线：缺 time 或关联不到书）');
        return;
      }
      for (const marking of payload.markings) {
        await AppModule.markings.insert(marking);
      }
      result.markings = payload.markings.length;
    } else if (fileName === 'bookGroup.json') {
      // 上游 replaceAll = BookGroupDao 的 deleteAll() + insert(*groups)：整表替换，
      // 否则恢复后成了「本地 ∪ 备份」
      await AppModule.bookGroups.deleteEverything();
      for (const group of payload.groups) {
        await AppModule.bookGroups.insert(group);
      }
      result.groups = payload.groups.length;
    } else if (fileName === 'bookSource.json') {
      // 书源按 bookSourceUrl 去重：已有则整行覆盖；不 deleteAll（备份里没有的源必须保留）
      result.bookSourceResult =
        await BookSourceImport.importList(payload.bookSources, AppModule.bookSources);
      result.bookSources = payload.bookSources.length;
    } else if (fileName === 'rssSources.json') {
      if (payload.rssSources.length > 0) {
        await AppModule.rssSources.insertSources(payload.rssSources);
      }
      result.rssSources = payload.rssSources.length;
    } else if (fileName === 'replaceRule.json') {
      await AppModule.replaceRules.deleteAll();
      for (const rule of payload.replaceRules) {
        await AppModule.replaceRules.insert(rule);
      }
      result.replaceRules = payload.replaceRules.length;
    } else if (fileName === 'txtTocRule.json') {
      await AppModule.txtTocRules.deleteAll();
      for (const rule of payload.txtTocRules) {
        await AppModule.txtTocRules.insert(rule);
      }
      result.txtTocRules = payload.txtTocRules.length;
    } else {
      // 只剩 readConfig.json：空列表 = 备份里没有排版，保持 null 并记 skipped，
      // 调用方据此不写库（不要写默认 ReadBookConfig 覆盖用户当前排版）
      const config: ReadBookConfig | null = payload.readConfig;
      if (config === null) {
        result.skipped.push(fileName + '（空列表）');
        return;
      }
      await AppModule.settings.saveReadConfig(config);
      result.readConfigApplied = true;
    }
    result.files.push(fileName);
  }
}
