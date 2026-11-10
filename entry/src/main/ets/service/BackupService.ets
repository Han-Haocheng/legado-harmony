import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { Book, BookReadConfig, BookType } from '../model/Book';
import { Bookmark } from '../model/Bookmark';
import { ReplaceRule } from '../model/ReplaceRule';
import { ReadConfig } from '../model/ReadConfig';
import { BookGroup } from '../model/BookGroup';
import { TxtTocRule } from '../model/TxtTocRule';
import { Logger } from '../common/Logger';
import { BackupExporter, BackupExportResult, BackupSnapshot } from './BackupExporter';

/** 旧版单文件 JSON 备份的格式版本，只用于读回历史 .json 备份 */
const BACKUP_VERSION: number = 1;
/** 单文件备份最大读取字节数，防呆 */
const MAX_BACKUP_BYTES: number = 8 * 1024 * 1024;

/** Android 端 Legado 备份包的解析结果（只取鸿蒙端有对应模型的类别） */
export class AndroidBackupData {
  /** 实际导入的数据类别 */
  files: string[] = [];
  /** 包里存在但暂不支持的类别 */
  skipped: string[] = [];
  books: Book[] = [];
  bookmarks: Bookmark[] = [];
  replaceRules: ReplaceRule[] = [];
  groups: BookGroup[] = [];
  txtTocRules: TxtTocRule[] = [];
  /**
   * 阅读排版配置；readConfig.json 缺失或为空列表时为 null。
   *
   * 用 null 而不是一份默认 ReadConfig 表示「没有」：上游可以不备份 readConfig
   * （BackupConfig.backupIgnoreReadConfig），此时若拿默认值写库，会把用户当前的排版
   * 覆盖成出厂默认。调用方据此决定要不要 saveReadConfig。
   */
  readConfig: ReadConfig | null = null;
}

/**
 * 旧版单文件 JSON 备份的内容，只用于读回历史 .json 备份。
 *
 * 导出已经改成与 Android 端一致的 ZIP（见 service/BackupExporter.ets），
 * 这里保留是因为 pages/Index.ets 的恢复路径仍按 .json 解析；
 * 结构本身与上游 bookmark.json / replaceRule.json 的键一致，回读不丢字段。
 */
export class BackupData {
  version: number = BACKUP_VERSION;
  /** 导出时间（毫秒） */
  exportedAt: number = 0;
  bookmarks: Bookmark[] = [];
  replaceRules: ReplaceRule[] = [];
  readConfig: ReadConfig = new ReadConfig();
}

/**
 * 备份与恢复：序列化 / 解析 / 文件读写。
 *
 * 导出：与 Android 端 Legado 同构的 ZIP（包内 bookshelf.json / bookmark.json /
 * bookGroup.json / replaceRule.json / txtTocRule.json / readConfig.json），
 * 具体写包逻辑在 service/BackupExporter.ets，本类只做装配与对外入口。
 *
 * 恢复：两条路都不变——
 *   - readAndroidZip：读 Android 端 ZIP（书架 / 书签 / 分组 / 替换规则 / 分章规则 / 排版）
 *   - parse + importFromFile：读鸿蒙端 v1 单文件 JSON（历史备份）
 */
export class BackupService {
  /** 组装备份数据 */
  static build(bookmarks: Bookmark[], rules: ReplaceRule[], config: ReadConfig): BackupData {
    const data = new BackupData();
    data.version = BACKUP_VERSION;
    data.exportedAt = Date.now();
    data.bookmarks = bookmarks;
    data.replaceRules = rules;
    data.readConfig = ReadConfig.copyOf(config);
    return data;
  }

  /** 序列化为 JSON 文本 */
  static serialize(data: BackupData): string {
    return JSON.stringify(data);
  }

  /** 解析备份文本；格式不对抛错 */
  static parse(text: string): BackupData {
    let raw: BackupData;
    try {
      raw = JSON.parse(text) as BackupData;
    } catch (err) {
      throw new Error('备份文件不是合法 JSON');
    }
    if (raw === null || raw === undefined) {
      throw new Error('备份内容为空');
    }
    const data = new BackupData();
    data.version = raw.version === undefined ? 0 : raw.version;
    data.exportedAt = raw.exportedAt === undefined ? 0 : raw.exportedAt;
    data.bookmarks = BackupService.normalizeBookmarks(raw.bookmarks);
    data.replaceRules = BackupService.normalizeRules(raw.replaceRules);
    data.readConfig = BackupService.normalizeConfig(raw.readConfig);
    if (data.bookmarks.length === 0 && data.replaceRules.length === 0) {
      throw new Error('备份里没有可恢复的数据');
    }
    return data;
  }

  /**
   * 导出 ZIP 备份，返回保存后的路径；用户取消返回 null。
   *
   * 名字沿用 exportToFile（pages/Index.ets 的调用点不动），但现在写的是 ZIP：
   * 包内布局与 Android 端 Legado 一致，Android 可以直接恢复。
   */
  static async exportToFile(context: common.UIAbilityContext, data: BackupData): Promise<string | null> {
    const result: BackupExportResult | null = await BackupService.exportZipBackup(context, data);
    return result === null ? null : result.uri;
  }

  /**
   * 导出 ZIP 备份，返回完整结果：写了哪些文件、哪些类别因数据为空跳过、
   * 哪些上游类别鸿蒙端还没有数据（未支持清单）。
   *
   * 传进来的 BackupData 只提供书签 / 净化规则 / 阅读配置三类（调用方导出前刚查过），
   * 书架、分组、分章规则由 BackupExporter 从仓储读全量，与上游 backup() 每次全量读取一致。
   */
  static async exportZipBackup(
    context: common.UIAbilityContext,
    data: BackupData
  ): Promise<BackupExportResult | null> {
    const snapshot: BackupSnapshot =
      await BackupExporter.collect(data.bookmarks, data.replaceRules, data.readConfig);
    const result: BackupExportResult | null = await BackupExporter.exportZip(context, snapshot);
    if (result !== null) {
      Logger.info('backup zip 导出完成 files=[' + result.writtenFiles.join(', ') + '] empty=['
        + result.skippedEmptyFiles.join(', ') + '] 未支持 ' + result.unsupportedFiles.length.toString() + ' 项');
    }
    return result;
  }

  /** 让用户选备份文件并读回文本；取消返回 null */
  static async importFromFile(context: common.UIAbilityContext): Promise<string | null> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['备份文件 (.json)|.json'];
    const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return null;
    }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const size: number = await fileIo.stat(file.fd).then((stat) => stat.size);
      if (size <= 0 || size > MAX_BACKUP_BYTES) {
        throw new Error('备份文件大小异常：' + size.toString());
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
      const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    } finally {
      await fileIo.close(file);
    }
  }

  /**
   * 读取 Android 端 Legado 的 ZIP 备份（备份文件名形如 backupYYYY-MM-DD.zip）。
   *
   * 读取鸿蒙端有对应模型的六类，顺序与上游 Backup.backup() 写包顺序一致：
   *   - bookshelf.json：书架（Book；origin 是书源 URL 字符串，本地书是 loc_book）
   *   - bookmark.json：书签（Bookmark；主键 time 本来就是毫秒时间戳）
   *   - bookGroup.json：用户分组（跳过 id 为负的内置分组：在读/未读/本地等）
   *   - replaceRule.json：替换净化规则
   *   - txtTocRule.json：TXT 分章规则
   *   - readConfig.json：阅读排版（上游是 Config 列表，取第一份）
   * 书源、RSS、阅读记录、划线等类别仍不支持，见 BackupExporter.UNSUPPORTED。
   */
  static async readAndroidZip(context: common.UIAbilityContext): Promise<AndroidBackupData | null> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['备份文件 (.zip)|.zip'];
    const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) {
      return null;
    }
    const dir: string = context.cacheDir + '/android_backup';
    const zipPath: string = context.cacheDir + '/android_backup.zip';
    BackupService.removeDir(dir);
    const src = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      await fileIo.copyFile(src.fd, zipPath);
    } finally {
      await fileIo.close(src);
    }
    try {
      await zlib.decompressFile(zipPath, dir);
    } finally {
      if (fileIo.accessSync(zipPath)) {
        try {
          fileIo.unlinkSync(zipPath);
        } catch (err) {
          Logger.warn('临时 zip 清理失败');
        }
      }
    }
    const data = new AndroidBackupData();
    data.books = BackupService.readBooksFrom(dir + '/bookshelf.json', data);
    data.bookmarks = BackupService.readBookmarksFrom(dir + '/bookmark.json', data);
    data.groups = BackupService.readGroupsFrom(dir + '/bookGroup.json', data);
    data.replaceRules = BackupService.readRulesFrom(dir + '/replaceRule.json', data);
    data.txtTocRules = BackupService.readTxtTocRulesFrom(dir + '/txtTocRule.json', data);
    data.readConfig = BackupService.readReadConfigFrom(dir + '/readConfig.json', data);
    BackupService.removeDir(dir);
    return data;
  }

  private static readRulesFrom(path: string, data: AndroidBackupData): ReplaceRule[] {
    if (!fileIo.accessSync(path)) {
      data.skipped.push('replaceRule.json（不存在）');
      return [];
    }
    try {
      const text: string = fileIo.readTextSync(path);
      const raw: ReplaceRule[] = JSON.parse(text) as ReplaceRule[];
      const list: ReplaceRule[] = BackupService.normalizeRules(raw);
      data.files.push('replaceRule.json');
      return list;
    } catch (err) {
      Logger.error('readRulesFrom failed: ' + (err as Error).message);
      data.skipped.push('replaceRule.json（解析失败）');
      return [];
    }
  }

  private static readGroupsFrom(path: string, data: AndroidBackupData): BookGroup[] {
    if (!fileIo.accessSync(path)) {
      data.skipped.push('bookGroup.json（不存在）');
      return [];
    }
    try {
      const text: string = fileIo.readTextSync(path);
      const raw: BookGroup[] = JSON.parse(text) as BookGroup[];
      const list: BookGroup[] = [];
      for (const item of raw) {
        // 负 id 是上游内置分组（在读/未读/本地…），不进用户分组表
        if (item.groupId === undefined || item.groupId < 0) {
          continue;
        }
        const group = new BookGroup();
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
      data.files.push('bookGroup.json');
      return list;
    } catch (err) {
      Logger.error('readGroupsFrom failed: ' + (err as Error).message);
      data.skipped.push('bookGroup.json（解析失败）');
      return [];
    }
  }

  private static readTxtTocRulesFrom(path: string, data: AndroidBackupData): TxtTocRule[] {
    if (!fileIo.accessSync(path)) {
      data.skipped.push('txtTocRule.json（不存在）');
      return [];
    }
    try {
      const text: string = fileIo.readTextSync(path);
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
      data.files.push('txtTocRule.json');
      return list;
    } catch (err) {
      Logger.error('readTxtTocRulesFrom failed: ' + (err as Error).message);
      data.skipped.push('txtTocRule.json（解析失败）');
      return [];
    }
  }

  /**
   * 读 bookshelf.json。键名是上游 Book.kt 的 Kotlin 属性名（Gson 按字段名序列化），
   * 与本地 Book 的字段名逐个同名，所以是逐字段搬运而不是改名映射。
   *
   * 丢掉两类行：bookUrl 为空（上游主键，空 URL 在本地只会得到无法定位的孤儿行）、
   * name 为空（书架没有可显示的书名）。
   */
  private static readBooksFrom(path: string, data: AndroidBackupData): Book[] {
    if (!fileIo.accessSync(path)) {
      data.skipped.push('bookshelf.json（不存在）');
      return [];
    }
    try {
      const text: string = fileIo.readTextSync(path);
      const raw: Book[] = JSON.parse(text) as Book[];
      const list: Book[] = [];
      for (const item of raw) {
        const book: Book | null = BackupService.normalizeBook(item);
        if (book !== null) {
          list.push(book);
        }
      }
      data.files.push('bookshelf.json');
      return list;
    } catch (err) {
      Logger.error('readBooksFrom failed: ' + (err as Error).message);
      data.skipped.push('bookshelf.json（解析失败）');
      return [];
    }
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
    // 先原样搬，等阅读器对齐上游语义时再统一（见交付说明里的字段风险）。
    book.durChapterPos = item.durChapterPos === undefined ? 0 : item.durChapterPos;
    book.durChapterTime = item.durChapterTime === undefined ? Date.now() : item.durChapterTime;
    book.wordCount = item.wordCount === undefined ? null : item.wordCount;
    book.canUpdate = item.canUpdate === undefined ? true : item.canUpdate;
    book.disableReadRecord = item.disableReadRecord === undefined ? false : item.disableReadRecord;
    book.order = item.order === undefined ? 0 : item.order;
    book.originOrder = item.originOrder === undefined ? 0 : item.originOrder;
    book.variable = item.variable === undefined ? null : item.variable;
    book.readConfig = BackupService.normalizeBookReadConfig(item.readConfig);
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
    raw: BookReadConfig | string | null | undefined
  ): BookReadConfig | null {
    if (raw === undefined || raw === null) {
      return null;
    }
    if (typeof raw === 'string') {
      return BookReadConfig.fromJson(raw);
    }
    // 还原成文本再走 fromJson，复用同一套「缺字段回默认值」的兜底
    return BookReadConfig.fromJson(JSON.stringify(raw));
  }

  /**
   * 读 bookmark.json。键名与本地 Bookmark 逐项同名（time 主键也是毫秒时间戳），
   * 直接复用单文件备份的 normalizeBookmarks（它会丢掉 bookUrl 为空的行）。
   */
  private static readBookmarksFrom(path: string, data: AndroidBackupData): Bookmark[] {
    if (!fileIo.accessSync(path)) {
      data.skipped.push('bookmark.json（不存在）');
      return [];
    }
    try {
      const text: string = fileIo.readTextSync(path);
      const raw: Bookmark[] = JSON.parse(text) as Bookmark[];
      const list: Bookmark[] = BackupService.normalizeBookmarks(raw);
      data.files.push('bookmark.json');
      return list;
    } catch (err) {
      Logger.error('readBookmarksFrom failed: ' + (err as Error).message);
      data.skipped.push('bookmark.json（解析失败）');
      return [];
    }
  }

  /**
   * 读 readConfig.json。上游写的是排版配置列表（ReadStyleGateway.exportConfigsJson，
   * 前 5 份是内置预设，后面是自建样式），鸿蒙端只有一份 ReadConfig，取第一份。
   *
   * 注意这份「第一份」是列表里的第一项，不一定是用户在 Android 上当前选中的样式：
   * 当前样式由 styleSelect 决定，只存在于 config.xml 里（鸿蒙端不解析 XML）。
   * 缺失 / 空列表返回 null，交给调用方决定不写库。
   */
  private static readReadConfigFrom(path: string, data: AndroidBackupData): ReadConfig | null {
    if (!fileIo.accessSync(path)) {
      data.skipped.push('readConfig.json（不存在）');
      return null;
    }
    try {
      const text: string = fileIo.readTextSync(path);
      const raw: ReadConfig[] = JSON.parse(text) as ReadConfig[];
      if (raw.length === 0) {
        data.skipped.push('readConfig.json（空列表）');
        return null;
      }
      data.files.push('readConfig.json');
      return ReadConfig.normalize(raw[0]);
    } catch (err) {
      Logger.error('readReadConfigFrom failed: ' + (err as Error).message);
      data.skipped.push('readConfig.json（解析失败）');
      return null;
    }
  }

  private static removeDir(path: string): void {
    if (!fileIo.accessSync(path)) {
      return;
    }
    try {
      fileIo.rmdirSync(path);
    } catch (err) {
      Logger.warn('清理临时目录失败: ' + path);
    }
  }

  private static normalizeBookmarks(raw: Bookmark[] | undefined): Bookmark[] {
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

  private static normalizeRules(raw: ReplaceRule[] | undefined): ReplaceRule[] {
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

  private static normalizeConfig(raw: ReadConfig | undefined): ReadConfig {
    const config = new ReadConfig();
    if (raw === undefined || raw === null) {
      return config;
    }
    config.fontSize = raw.fontSize === undefined ? config.fontSize : raw.fontSize;
    config.lineHeight = raw.lineHeight === undefined ? config.lineHeight : raw.lineHeight;
    config.pagePadding = raw.pagePadding === undefined ? config.pagePadding : raw.pagePadding;
    config.theme = raw.theme === undefined ? config.theme : raw.theme;
    config.showChapterTitle = raw.showChapterTitle === undefined ? config.showChapterTitle : raw.showChapterTitle;
    return config;
  }
}
