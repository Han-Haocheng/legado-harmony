import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookGroup } from '../../data/entities/BookGroup';
import { BookSource } from '../../data/entities/BookSource';
import { Bookmark } from '../../data/entities/Bookmark';
import { BookMarking } from '../../data/entities/BookMarking';
import { BookMarkingCodec } from '../../data/BookMarkingCodec';
import { ReadBookConfig } from '../config/ReadBookConfig';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { RssSource } from '../../data/entities/RssSource';
import { TxtTocRule } from '../../data/entities/TxtTocRule';
import { Logger } from '../../utils/AppLog';
import { dbIsNotIgnored } from './BackupConfig';
import { BackupSupport, UnsupportedCategory } from '../../service/backup/BackupSupport';

/**
 * 转写上游 `help/storage/Backup.kt` 的 `backup()`（152-367）里「写包清单」部分：
 * 哪些文件、按什么顺序、受哪条忽略项控制。分支顺序即 ZIP 内条目顺序。
 *
 * 边界：writeListToJson / writeText / zip / copyBackup / GSON / AES / WebDAV 未转写（见 README §3）。
 */
export class BackupStep {
  readonly fileName: string;
  readonly category: string;
  readonly writer: string;

  constructor(fileName: string, category: string, writer: string) {
    this.fileName = fileName;
    this.category = category;
    this.writer = writer;
  }
}

export class BackupPlan {
  readonly steps: BackupStep[];
  /** 上游 `appDb.bookDao.all.filterNot { backupIgnoreLocalBook && it.isLocal }` */
  readonly filterLocalBooks: boolean;

  constructor(steps: BackupStep[], filterLocalBooks: boolean) {
    this.steps = steps;
    this.filterLocalBooks = filterLocalBooks;
  }
}

/** 上游 `backupFileNames` 里跨模块的四个文件名常量（值逐字一致） */
export class BackupFileNames {
  static readonly DIRECT_LINK_RULE: string = 'directLinkUploadRule.json';
  static readonly READ_CONFIG: string = 'readConfig.json';
  static readonly SHARE_READ_CONFIG: string = 'shareReadConfig.json';
  static readonly THEME_CONFIG: string = 'themeConfig.json';
  static readonly COVER_RULE: string = 'coverRule.json';
  static readonly CONFIG_XML: string = 'config.xml';
  static readonly BUBBLE_PACKAGES_DIR: string = 'bubblePackages';
}

export function buildBackupPlan(
  /** 已绑定 isBackup = true 的 BackupConfig.dbIsNotIgnored */
  dbIsNotIgnored: (key: string) => boolean,
  backupIgnoreReadConfig: boolean,
  backupIgnoreThemeConfig: boolean,
  backupIgnoreCoverConfig: boolean,
  backupIgnoreLocalBook: boolean,
  hasDirectLinkConfig: boolean,
  hasCoverConfig: boolean,
  hasBubblePackages: boolean,
): BackupPlan {
  const steps: BackupStep[] = [];
  // 书架不受 dbIsNotIgnored 控制：上游无条件写，只按 backupIgnoreLocalBook 过滤本地书
  steps.push(new BackupStep('bookshelf.json', 'bookshelf', 'list'));
  // 书签与划线/想法笔记（book_marks）视为一体，统一受既有 bookmark 忽略项控制
  if (dbIsNotIgnored('bookmark')) {
    steps.push(new BackupStep('bookmark.json', 'bookmark', 'list'));
    steps.push(new BackupStep('bookMarking.json', 'bookmark', 'list'));
  }
  if (dbIsNotIgnored('bookGroup')) {
    steps.push(new BackupStep('bookGroup.json', 'bookGroup', 'list'));
  }
  if (dbIsNotIgnored('bookSource')) {
    steps.push(new BackupStep('bookSource.json', 'bookSource', 'list'));
  }
  if (dbIsNotIgnored('rssSource')) {
    steps.push(new BackupStep('rssSources.json', 'rssSource', 'list'));
  }
  if (dbIsNotIgnored('rssStar')) {
    steps.push(new BackupStep('rssStar.json', 'rssStar', 'list'));
  }
  if (dbIsNotIgnored('replaceRule')) {
    steps.push(new BackupStep('replaceRule.json', 'replaceRule', 'list'));
  }
  if (dbIsNotIgnored('readRecord')) {
    steps.push(new BackupStep('readRecord.json', 'readRecord', 'list'));
    steps.push(new BackupStep('readRecordDetail.json', 'readRecord', 'list'));
    steps.push(new BackupStep('readRecordSession.json', 'readRecord', 'list'));
  }
  if (dbIsNotIgnored('searchHistory')) {
    steps.push(new BackupStep('searchHistory.json', 'searchHistory', 'list'));
  }
  if (dbIsNotIgnored('sourceSub')) {
    steps.push(new BackupStep('sourceSub.json', 'sourceSub', 'list'));
  }
  if (dbIsNotIgnored('txtTocRule')) {
    steps.push(new BackupStep('txtTocRule.json', 'txtTocRule', 'list'));
  }
  if (dbIsNotIgnored('httpTTS')) {
    steps.push(new BackupStep('httpTTS.json', 'httpTTS', 'list'));
    // 空数组也要写出，用来区分旧备份未保存音色与确实没有音色。
    steps.push(new BackupStep('httpTtsVoices.json', 'httpTTS', 'text'));
  }
  if (dbIsNotIgnored('keyboardAssists')) {
    steps.push(new BackupStep('keyboardAssists.json', 'keyboardAssists', 'list'));
  }
  if (dbIsNotIgnored('dictRule')) {
    steps.push(new BackupStep('dictRule.json', 'dictRule', 'list'));
  }
  if (dbIsNotIgnored('homepageModules')) {
    steps.push(new BackupStep('homepageModules.json', 'homepageModules', 'list'));
  }
  if (dbIsNotIgnored('homepageCustomSets')) {
    steps.push(new BackupStep('homepageCustomSets.json', 'homepageCustomSets', 'list'));
  }
  if (dbIsNotIgnored('highlightRule')) {
    steps.push(new BackupStep('highlightRule.json', 'highlightRule', 'list'));
  }
  if (dbIsNotIgnored('highlightTagRule')) {
    steps.push(new BackupStep('highlightTagRule.json', 'highlightTagRule', 'list'));
  }
  if (dbIsNotIgnored('tagGroupRule')) {
    steps.push(new BackupStep('tagGroupRule.json', 'tagGroupRule', 'list'));
  }
  if (dbIsNotIgnored('server')) {
    steps.push(new BackupStep('servers.json', 'server', 'encryptedText'));
  }
  if (!backupIgnoreReadConfig) {
    steps.push(new BackupStep(BackupFileNames.READ_CONFIG, 'readConfig', 'text'));
    steps.push(new BackupStep(BackupFileNames.SHARE_READ_CONFIG, 'readConfig', 'text'));
  }
  if (!backupIgnoreThemeConfig) {
    steps.push(new BackupStep(BackupFileNames.THEME_CONFIG, 'themeConfig', 'text'));
  }
  if (hasDirectLinkConfig) {
    steps.push(new BackupStep(BackupFileNames.DIRECT_LINK_RULE, 'directLink', 'text'));
  }
  if (!backupIgnoreCoverConfig && hasCoverConfig) {
    steps.push(new BackupStep(BackupFileNames.COVER_RULE, 'coverConfig', 'text'));
  }
  steps.push(new BackupStep(BackupFileNames.CONFIG_XML, 'config.xml', 'xml'));
  if (hasBubblePackages) {
    steps.push(new BackupStep(BackupFileNames.BUBBLE_PACKAGES_DIR, 'bubblePackages', 'dir'));
  }
  return new BackupPlan(steps, backupIgnoreLocalBook);
}

// ===========================================================================
// 导出执行器：原 service/BackupExporter.ets，批 4 并入本文件（同一上游 Backup.kt）
// ===========================================================================

/**
 * 包内文件名。取值逐字对照上游 help/storage/Backup.kt 的 backupFileNames，
 * 只用鸿蒙端有数据的那些（其余类别由计划逐个跳过并记入 unsupportedFiles）。
 */
const FILE_BOOKSHELF: string = 'bookshelf.json';
const FILE_BOOKMARK: string = 'bookmark.json';
const FILE_BOOK_MARKING: string = 'bookMarking.json';
const FILE_BOOK_GROUP: string = 'bookGroup.json';
const FILE_BOOK_SOURCE: string = 'bookSource.json';
const FILE_RSS_SOURCES: string = 'rssSources.json';
const FILE_REPLACE_RULE: string = 'replaceRule.json';
const FILE_TXT_TOC_RULE: string = 'txtTocRule.json';
const FILE_READ_CONFIG: string = 'readConfig.json';

/** 暂存目录名，对应上游 Backup.backupPath 的 "backup" 目录 */
const STAGE_DIR_NAME: string = 'backup';
/** 临时 zip 名，对应上游 Backup.zipFilePath 的 tmp_backup.zip */
const TEMP_ZIP_NAME: string = 'tmp_backup.zip';

/** 一次导出的完整结果，供调用方展示「导出了什么、跳过了什么、缺什么」。 */
export class BackupExportResult {
  /** 保存后的文件 URI */
  uri: string = '';
  /** 保存用的文件名（backupYYYY-MM-DD.zip） */
  fileName: string = '';
  /** 实际写进 ZIP 的文件名，按上游写入顺序（即 BackupPlan.steps 的顺序） */
  writtenFiles: string[] = [];
  /** 数据为空、按上游 writeListToJson 规则没有写文件的类别 */
  skippedEmptyFiles: string[] = [];
  /** 鸿蒙端没有对应数据、本次没有导出的类别（见 service/backup/BackupSupport.ets） */
  unsupportedFiles: UnsupportedCategory[] = [];
}

/** 待导出的数据快照。字段对应上游 backup() 里逐个读取的 DAO 全量列表。 */
export class BackupSnapshot {
  books: Book[] = [];
  bookmarks: Bookmark[] = [];
  markings: BookMarking[] = [];
  groups: BookGroup[] = [];
  sources: BookSource[] = [];
  rssSources: RssSource[] = [];
  replaceRules: ReplaceRule[] = [];
  txtTocRules: TxtTocRule[] = [];
  readConfig: ReadBookConfig = new ReadBookConfig();
}

/**
 * 备份导出：把鸿蒙端已有数据写成与 Android 端 Legado 兼容的 ZIP 备份包。
 *
 * 写包清单不再手写：由 help/storage/Backup.ets 的 buildBackupPlan()（上游
 * Backup.backup() 152-367 的转写）给出「写哪些文件、什么顺序、用哪种 writer」，
 * 本类只做两件事：
 *   1. 按计划里的 writer 决定空数据怎么处理（list → 空列表不写文件；text → 无条件写）；
 *   2. 计划里本端做不了的类别跳过，并把原因记进 unsupportedFiles（不静默少文件）。
 * ZIP 打包、picker 保存、暂存目录清理是平台边界，留在本类。
 *
 * 与上游的差异（数据面不同，或为跨端兼容做的有意调整）：
 *   1. 没有 BackupConfig 的忽略项（backupIgnore.json / backupDbIgnore.json 那套 UI）：
 *      dbIsNotIgnored 恒 true、IgnoreFlags 全关，等价于「每次导出都写全量类别」。
 *      计划里的 backupIgnoreLocalBook 因此恒 false，本地书不做过滤。
 *   2. 没有 WebDAV 设备名，所以文件名固定为 backupYYYY-MM-DD.zip（上游无设备名时同名）。
 *   3. 没有 onlyLatestBackup（只留最新一份）和 WebDAV 上传，这两件事在 Android 侧属于
 *      backupSettingsGateway 的存储策略，与包内容无关。
 *   4. readConfig.json 只含一份配置：上游存的是排版配置列表（5 份预设 + 共享排版），
 *      鸿蒙端只有一份 ReadBookConfig。字段名逐个对齐，但 Android 端读到的列表长度不足
 *      READ_STYLE_PRESET_COUNT 时会回落到自己的默认排版（见 ReadStyleConfigStore.configAt）。
 *   5. replaceRule.json / txtTocRule.json 的 id 换成「时间戳基数 + 序号」，有意偏离上游的
 *      「原样写 DAO 的 id」：上游 id 本身就是 System.currentTimeMillis()，而鸿蒙端这两张表
 *      是自增 1..N，原样导出会让 Android 端恢复时按 id 覆盖掉对方的规则。见
 *      exportReplaceRules / exportTxtTocRules 的注释。
 *   6. 分组导出沿用本端 BookGroup 的字段（order ↔ 列 sort_order、books.group ↔ 列 group_id
 *      的映射在 data/ 层），负 id 的内置分组不会进到本端库，导出时自然不存在。
 *   7. bookMarking.json 写出上游 HEAD 的 book_marks 形状（id / anchorJson / styleJson /
 *      createdAt …，12 列），映射在 data/BookMarkingCodec.ets 一处；读入侧同一映射器反向解析，
 *      旧平铺格式（time / bookText / content）与新格式都认。划线笔记已从 1.0 的 book_markings
 *      迁到 book_marks（见 data/BookMarkingMigration.ets），本文件不再区分两套列名。
 */
export class BackupExporter {
  /**
   * 读全待导出的数据。
   *
   * bookmarks / replaceRules / readConfig 由调用方传入（调用方导出前刚查过，避免重复查询），
   * 其余类别从仓储读全量，与上游 backup() 每次都取 appDb.*Dao.all 一致。
   * 划线笔记（bookMarking.json）见 collectMarkings：仓储只有按书查，这里按书遍历。
   */
  static async collect(
    bookmarks: Bookmark[],
    replaceRules: ReplaceRule[],
    readConfig: ReadBookConfig
  ): Promise<BackupSnapshot> {
    const snapshot = new BackupSnapshot();
    snapshot.bookmarks = bookmarks;
    snapshot.replaceRules = replaceRules;
    snapshot.readConfig = ReadBookConfig.copyOf(readConfig);
    snapshot.books = await AppModule.books.getAll();
    snapshot.markings = await BackupExporter.collectMarkings(snapshot.books);
    snapshot.groups = await AppModule.bookGroups.queryAll();
    snapshot.sources = await AppModule.bookSources.getAll();
    snapshot.rssSources = await AppModule.rssSources.flowAll();
    snapshot.txtTocRules = await AppModule.txtTocRules.flowAll();
    return snapshot;
  }

  /**
   * 读全量划线笔记。
   *
   * BookMarkingDao 目前只有「按书 / 按章查」没有 queryAll（划线是阅读页按书读的，
   * 备份是第一个需要全量的调用方），所以在不动 data/ 层契约的前提下按书架逐本查：表上有
   * (book_url, chapter_index) 索引，导出是一次性动作，几百本书的量级可以接受。
   *
   * 已知代价：book_url 不在书架里的孤儿划线不会被导出（删书目前只清章节、不清划线，与
   * 书签的处理一致）。data 层补上 queryAll 后这里应换成一次全表查询。
   */
  private static async collectMarkings(books: Book[]): Promise<BookMarking[]> {
    const list: BookMarking[] = [];
    for (const book of books) {
      const markings: BookMarking[] = await AppModule.markings.getByBook(book.name, book.author, null);
      for (const marking of markings) {
        list.push(marking);
      }
    }
    return list;
  }

  /**
   * 写出 ZIP 备份并让用户选保存位置。
   *
   * 返回 null 表示用户取消了保存框；写出失败直接抛错（不吞异常、不留半套文件）。
   */
  static async exportZip(
    context: common.UIAbilityContext,
    snapshot: BackupSnapshot
  ): Promise<BackupExportResult | null> {
    const plan: BackupPlan = BackupExporter.buildPlan();
    const result = new BackupExportResult();
    const stageDir: string = context.filesDir + '/' + STAGE_DIR_NAME;
    const zipPath: string = context.cacheDir + '/' + TEMP_ZIP_NAME;
    BackupExporter.removeDir(stageDir);
    fileIo.mkdirSync(stageDir);
    try {
      // 条目内容、顺序、空数据规则全部由计划决定（顺序即 ZIP 内条目顺序）
      for (const step of plan.steps) {
        BackupExporter.writeStep(stageDir, step, snapshot, result);
      }
      // 上游这三项受「本端有没有该配置」控制（hasDirectLinkConfig / hasCoverConfig /
      // hasBubblePackages），鸿蒙端都没有，计划里已被 gate 掉。单独记账，保证未支持清单
      // 不会因为「计划里没有这一步」而少报。
      result.unsupportedFiles.push(BackupSupport.unsupported('directLinkUploadRule.json'));
      result.unsupportedFiles.push(BackupSupport.unsupported('coverRule.json'));
      result.unsupportedFiles.push(BackupSupport.unsupported('bubblePackages'));

      // 条目落在 ZIP 根目录：keepTopLevelFolder=false 与上游 ZipUtils.zipFiles 的布局一致，
      // Android 端 Restore 也是按根目录 File(path, "bookshelf.json") 取的。
      BackupExporter.removeFile(zipPath);
      const zipOptions: zlib.Options = {
        level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
        keepTopLevelFolder: false
      };
      await zlib.compressFile(stageDir, zipPath, zipOptions);

      result.fileName = BackupExporter.nowZipFileName();
      const uri: string | null = await BackupExporter.saveToPicker(context, zipPath, result.fileName);
      if (uri === null) {
        return null;
      }
      result.uri = uri;
      Logger.info('backup zip: ' + result.writtenFiles.length.toString() + ' 个文件 -> ' + uri);
      return result;
    } finally {
      BackupExporter.removeDir(stageDir);
      BackupExporter.removeFile(zipPath);
    }
  }

  /**
   * 按上游 Backup.backup() 的顺序组出写包清单。
   *
   * 鸿蒙端没有 backupIgnore.json / backupDbIgnore.json 那套忽略项配置，所以：
   *   - dbIsNotIgnored 用空表的 BackupConfig.dbIsNotIgnored 绑定（缺键 = 不忽略）；
   *   - 三个 ignore 开关全 false（readConfig / 主题 / 封面）；
   *   - backupIgnoreLocalBook = false：本端没有「备份时忽略本地书」开关，与上游未开时一致。
   * 三个 has* 参数是「本端此刻有没有这项配置要备份」，鸿蒙端都没有。
   */
  private static buildPlan(): BackupPlan {
    const noDbIgnore: Map<string, boolean> = new Map<string, boolean>();
    const dbNotIgnored = (key: string): boolean => dbIsNotIgnored(key, true, noDbIgnore, noDbIgnore);
    return buildBackupPlan(dbNotIgnored, false, false, false, false, false, false, false);
  }

  /**
   * 写计划里的一步。
   *
   * writer 的语义来自上游：list（writeListToJson，空列表不写文件）与 text（无条件写）。
   * 计划里的类别本端做不了（返回 null）时记 unsupportedFiles —— 由适配层过滤，不改计划。
   */
  private static writeStep(
    dir: string,
    step: BackupStep,
    snapshot: BackupSnapshot,
    result: BackupExportResult
  ): void {
    const payload: string | null = BackupExporter.payloadOf(step.fileName, snapshot);
    if (payload === null) {
      result.unsupportedFiles.push(BackupSupport.unsupported(step.fileName));
      return;
    }
    // JSON.stringify([]) 恒为 '[]'：list writer 下这就是上游「列表为空、不写文件」的判定
    if (step.writer === 'list' && payload === '[]') {
      result.skippedEmptyFiles.push(step.fileName);
      Logger.info('backup: ' + step.fileName + ' 列表为空，跳过');
      return;
    }
    BackupExporter.writeText(dir, step.fileName, payload, result);
  }

  /** 计划里某一步要写的内容；返回 null 表示鸿蒙端没有这个类别的数据 */
  private static payloadOf(fileName: string, snapshot: BackupSnapshot): string | null {
    if (fileName === FILE_BOOKSHELF) {
      return JSON.stringify(snapshot.books);
    }
    if (fileName === FILE_BOOKMARK) {
      return JSON.stringify(snapshot.bookmarks);
    }
    if (fileName === FILE_BOOK_MARKING) {
      // 写出上游 HEAD 的 book_marks 形状（12 列，含 anchorJson/styleJson/createdAt）。
      // 字段映射只走 BookMarkingCodec.toJson 一处：读入侧（Restore）用的是同一个映射器的反向，
      // 两端不会各自漂移。Android 端能从这份文件里读到非空 id 与 anchorJson。
      return JSON.stringify(snapshot.markings.map((marking: BookMarking) => BookMarkingCodec.toJson(marking)));
    }
    if (fileName === FILE_BOOK_GROUP) {
      return JSON.stringify(snapshot.groups);
    }
    if (fileName === FILE_BOOK_SOURCE) {
      // 上游 bookSource.json 是 Gson 序列化的书源数组：规则子实体是嵌套对象，null 字段不写。
      // BookSource.toJsonArray 按同一口径输出（键名 / 字段顺序与 BookSource.kt 主构造一致），
      // 规则实体在鸿蒙端库里存的是 JSON 字符串，这里由模型层还原成嵌套对象。
      return BookSource.toJsonArray(snapshot.sources);
    }
    if (fileName === FILE_RSS_SOURCES) {
      // 上游 rssSources.json 是 Gson 序列化的源数组；RssSource 字段全平铺（无嵌套规则实体），
      // 直接序列化即可与 Android 端互导（Android Restore 按 Gson 字段名读回）。
      return JSON.stringify(snapshot.rssSources);
    }
    if (fileName === FILE_REPLACE_RULE) {
      // 这类别的 id 要换成时间戳基数再写，理由见 exportReplaceRules
      return JSON.stringify(BackupExporter.exportReplaceRules(snapshot.replaceRules));
    }
    if (fileName === FILE_TXT_TOC_RULE) {
      return JSON.stringify(BackupExporter.exportTxtTocRules(snapshot.txtTocRules));
    }
    if (fileName === FILE_READ_CONFIG) {
      // 上游 readConfig.json 不受空数据规则约束（writer = text），无条件写出；
      // 内容是一份排版配置列表，鸿蒙端只有一份配置，所以数组里就一个元素。
      const configs: ReadBookConfig[] = [snapshot.readConfig];
      return JSON.stringify(configs);
    }
    return null;
  }

  /**
   * 导出 replaceRule.json 前把 id 重映射成「时间戳基数 + 序号」。
   *
   * 这是有意偏离上游 Backup.backup() 的兼容处理（上游原样写 DAO 里的 id）：
   *   - Android 侧 ReplaceRule.id 是 @PrimaryKey(autoGenerate = true)，默认值
   *     System.currentTimeMillis()，所以对方库里的 id 是十几位的时间戳；
   *   - 鸿蒙端 replace_rules.id 是 SQLite 自增，只有 1..N。
   * 原样导出后，Android 恢复时 replaceRuleDao.insert(...) 走 OnConflictStrategy.REPLACE，
   * 一旦对方存在 id 相同的规则（导入过的规则包、其它 Legado 变体的备份里都有 1..N 这种小 id），
   * 就会把对方整行覆盖掉。换成与上游同量级的 id，两侧都不会互相踩。
   *
   * 只改导出副本，不动本地库里的自增 id。代价是同一批规则导出两次会得到不同的时间戳基数，
   * Android 端重复导入会各插一份（上游因为 id 稳定而幂等）；这里优先保证不覆盖对方已有规则。
   */
  private static exportReplaceRules(list: ReplaceRule[]): ReplaceRule[] {
    const base: number = Date.now();
    const result: ReplaceRule[] = [];
    for (let i = 0; i < list.length; i++) {
      const item: ReplaceRule = list[i];
      result.push(new ReplaceRule({
        id: base + i,
        name: item.name,
        group: item.group,
        pattern: item.pattern,
        replacement: item.replacement,
        scope: item.scope,
        scopeTitle: item.scopeTitle,
        scopeContent: item.scopeContent,
        excludeScope: item.excludeScope,
        isEnabled: item.isEnabled,
        isRegex: item.isRegex,
        timeoutMillisecond: item.timeoutMillisecond,
        order: item.order
      }));
    }
    return result;
  }

  /**
   * 导出 txtTocRule.json 前把 id 重映射成「时间戳基数 + 序号」，理由同 exportReplaceRules：
   * 上游 TxtTocRule.id 默认值也是 System.currentTimeMillis()，且它是普通 @PrimaryKey
   * （不是 autoGenerate），Android 恢复用 insert 的默认 ABORT 策略，id 撞车会抛异常，
   * 一次撞车就会让整批分章规则恢复失败。
   */
  private static exportTxtTocRules(list: TxtTocRule[]): TxtTocRule[] {
    const base: number = Date.now();
    const result: TxtTocRule[] = [];
    for (let i = 0; i < list.length; i++) {
      const rule: TxtTocRule = TxtTocRule.copyOf(list[i]);
      rule.id = base + i;
      result.push(rule);
    }
    return result;
  }

  private static writeText(dir: string, fileName: string, text: string, result: BackupExportResult): void {
    const path: string = dir + '/' + fileName;
    const file = fileIo.openSync(
      path, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, text);
    } finally {
      fileIo.closeSync(file);
    }
    result.writtenFiles.push(fileName);
    Logger.info('backup: 写入 ' + fileName + '，' + text.length.toString() + ' 字符');
  }

  /**
   * 对应上游 copyBackup(context, uri, fileName)：让用户选位置，再把临时 zip 拷过去。
   * 返回 null 表示用户取消。
   */
  private static async saveToPicker(
    context: common.UIAbilityContext,
    zipPath: string,
    fileName: string
  ): Promise<string | null> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = ['.zip'];
    const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
    if (uris.length === 0) {
      return null;
    }
    const dest = await fileIo.open(
      uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      const src = await fileIo.open(zipPath, fileIo.OpenMode.READ_ONLY);
      try {
        await fileIo.copyFile(src.fd, dest.fd);
      } finally {
        await fileIo.close(src);
      }
    } finally {
      await fileIo.close(dest);
    }
    return uris[0];
  }

  /** 对应上游 getNowZipFileName()：backup + yyyy-MM-dd + .zip（鸿蒙端无 WebDAV 设备名后缀） */
  private static nowZipFileName(): string {
    const now = new Date();
    const date: string = now.getFullYear().toString() + '-' +
      BackupExporter.pad2(now.getMonth() + 1) + '-' + BackupExporter.pad2(now.getDate());
    return 'backup' + date + '.zip';
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
  }

  private static removeDir(path: string): void {
    if (!fileIo.accessSync(path)) {
      return;
    }
    try {
      fileIo.rmdirSync(path);
    } catch (err) {
      Logger.warn('backup: 清理暂存目录失败 ' + path + ': ' + (err as Error).message);
    }
  }

  private static removeFile(path: string): void {
    if (!fileIo.accessSync(path)) {
      return;
    }
    try {
      fileIo.unlinkSync(path);
    } catch (err) {
      Logger.warn('backup: 清理临时文件失败 ' + path + ': ' + (err as Error).message);
    }
  }
}
