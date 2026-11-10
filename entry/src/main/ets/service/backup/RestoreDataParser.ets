import { Book, ReadConfig } from '../../data/entities/Book';
import { BookType } from '../../constant/BookType';
import { Bookmark } from '../../data/entities/Bookmark';
import { BookMarking } from '../../data/entities/BookMarking';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { BookSource } from '../../data/entities/BookSource';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { BookGroup } from '../../data/entities/BookGroup';
import { TxtTocRule } from '../../data/entities/TxtTocRule';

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
    return RestoreDataParser.normalizeBookMarkings(JSON.parse(text) as BookMarking[], books);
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
   * 已知口径差异：本仓库 Android 侧的划线实体已改版为 book_marks（id / anchorJson /
   * styleJson / createdAt …），它写出的 bookMarking.json 没有 time，会在这里整批丢弃。
   * 要兼容新格式得先在本端提供 anchorJson / styleJson 的落库列（data/ 层），不在本适配层做。
   */
  static normalizeBookMarkings(raw: BookMarking[] | undefined, books: Book[]): BookMarking[] {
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
      const time: number = item.time === undefined ? 0 : item.time;
      if (time <= 0) {
        continue;
      }
      const bookName: string = item.bookName === undefined ? '' : item.bookName;
      const bookAuthor: string = item.bookAuthor === undefined ? '' : item.bookAuthor;
      let bookUrl: string = item.bookUrl === undefined ? '' : item.bookUrl;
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
      const marking = new BookMarking();
      marking.time = time;
      marking.bookName = bookName;
      marking.bookAuthor = bookAuthor;
      marking.bookUrl = bookUrl;
      marking.chapterIndex = item.chapterIndex === undefined ? 0 : item.chapterIndex;
      marking.chapterPos = item.chapterPos === undefined ? 0 : item.chapterPos;
      marking.chapterName = item.chapterName === undefined ? '' : item.chapterName;
      marking.bookText = item.bookText === undefined ? '' : item.bookText;
      marking.content = item.content === undefined ? '' : item.content;
      marking.note = item.note === undefined ? '' : item.note;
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
   * groupId 原样保留在返回值里，由调用方（pages/Index.ets）建立「备份 groupId → 本地自增 id」
   * 映射后写书；BookGroupDaoImpl.insert 不保留上游 groupId。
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
