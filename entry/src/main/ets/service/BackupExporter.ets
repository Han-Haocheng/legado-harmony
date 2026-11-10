import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { AppServices } from './AppServices';
import { Book } from '../model/Book';
import { BookGroup } from '../model/BookGroup';
import { Bookmark } from '../model/Bookmark';
import { ReadConfig } from '../model/ReadConfig';
import { ReplaceRule } from '../model/ReplaceRule';
import { TxtTocRule } from '../model/TxtTocRule';
import { Logger } from '../common/Logger';

/**
 * 包内文件名。取值逐字对照上游 help/storage/Backup.kt 的 backupFileNames，
 * 只用鸿蒙端有数据的那些（其余见 UNSUPPORTED）。
 */
const FILE_BOOKSHELF: string = 'bookshelf.json';
const FILE_BOOKMARK: string = 'bookmark.json';
const FILE_BOOK_GROUP: string = 'bookGroup.json';
const FILE_REPLACE_RULE: string = 'replaceRule.json';
const FILE_TXT_TOC_RULE: string = 'txtTocRule.json';
const FILE_READ_CONFIG: string = 'readConfig.json';

/** 暂存目录名，对应上游 Backup.backupPath 的 "backup" 目录 */
const STAGE_DIR_NAME: string = 'backup';
/** 临时 zip 名，对应上游 Backup.zipFilePath 的 tmp_backup.zip */
const TEMP_ZIP_NAME: string = 'tmp_backup.zip';

/** 上游有、鸿蒙端没有对应数据的备份项。导出时明确列出，不静默省略。 */
export class UnsupportedCategory {
  /** 上游包里的文件名 / 目录名 */
  fileName: string;
  /** 鸿蒙端没有导出它的原因 */
  reason: string;

  constructor(fileName: string, reason: string) {
    this.fileName = fileName;
    this.reason = reason;
  }
}

/** 一次导出的完整结果，供调用方展示「导出了什么、跳过了什么、缺什么」。 */
export class BackupExportResult {
  /** 保存后的文件 URI */
  uri: string = '';
  /** 保存用的文件名（backupYYYY-MM-DD.zip） */
  fileName: string = '';
  /** 实际写进 ZIP 的文件名，按上游写入顺序 */
  writtenFiles: string[] = [];
  /** 数据为空、按上游 writeListToJson 规则没有写文件的类别 */
  skippedEmptyFiles: string[] = [];
  /** 鸿蒙端没有对应数据、本次没有导出的类别 */
  unsupportedFiles: UnsupportedCategory[] = [];
}

/** 待导出的数据快照。字段对应上游 backup() 里逐个读取的 DAO 全量列表。 */
export class BackupSnapshot {
  books: Book[] = [];
  bookmarks: Bookmark[] = [];
  groups: BookGroup[] = [];
  replaceRules: ReplaceRule[] = [];
  txtTocRules: TxtTocRule[] = [];
  readConfig: ReadConfig = new ReadConfig();
}

/**
 * 备份导出：把鸿蒙端已有数据写成与 Android 端 Legado 兼容的 ZIP 备份包。
 *
 * 对照上游 app/src/main/java/io/legado/app/help/storage/Backup.kt：
 *   Backup.backup()          -> BackupExporter.exportZip()
 *   Backup.writeListToJson() -> BackupExporter.writeList()
 *   Backup.getNowZipFileName()-> BackupExporter.nowZipFileName()
 *   Backup.copyBackup(uri)   -> BackupExporter.saveToPicker()
 *   ZipUtils.zipFiles()      -> zlib.compressFile()
 *
 * 包内布局与上游一致：所有 JSON 直接落在 ZIP 根目录，没有外层目录；
 * 每个文件都是 JSON 数组；空列表不写文件（上游 writeListToJson 的规则，不是本实现的简化）。
 *
 * 与上游的差异（数据面不同，或为跨端兼容做的有意调整）：
 *   1. 没有 BackupConfig 的忽略项（backupIgnore.json / backupDbIgnore.json 那套 UI）。
 *      等价于所有 key 都「不忽略」：每次导出都写全量类别。上游未配置时行为相同。
 *   2. 没有 WebDAV 设备名，所以文件名固定为 backupYYYY-MM-DD.zip（上游无设备名时同名）。
 *   3. 没有 onlyLatestBackup（只留最新一份）和 WebDAV 上传，这两件事在 Android 侧属于
 *      backupSettingsGateway 的存储策略，与包内容无关。
 *   4. readConfig.json 只含一份配置：上游存的是排版配置列表（5 份预设 + 共享排版），
 *      鸿蒙端只有一份 ReadConfig。字段名逐个对齐，但 Android 端读到的列表长度不足
 *      READ_STYLE_PRESET_COUNT 时会回落到自己的默认排版（见 ReadStyleConfigStore.configAt）。
 *   5. replaceRule.json / txtTocRule.json 的 id 换成「时间戳基数 + 序号」，有意偏离上游的
 *      「原样写 DAO 的 id」：上游 id 本身就是 System.currentTimeMillis()，而鸿蒙端这两张表
 *      是自增 1..N，原样导出会让 Android 端恢复时按 id 覆盖掉对方的规则。见
 *      exportReplaceRules / exportTxtTocRules 的注释。
 */
export class BackupExporter {
  /**
   * 上游 backupFileNames 里鸿蒙端没有数据的项。顺序与上游一致。
   * 列在这里是为了让「没导出什么」是可见的，而不是静默少几个文件。
   */
  static readonly UNSUPPORTED: UnsupportedCategory[] = [
    new UnsupportedCategory('bookMarking.json', '划线/想法笔记（上游 book_marks 表），鸿蒙端无该表'),
    new UnsupportedCategory('bookSource.json', '书源，鸿蒙端尚未接入书源'),
    new UnsupportedCategory('rssSources.json', 'RSS 源，鸿蒙端未接入 RSS'),
    new UnsupportedCategory('rssStar.json', 'RSS 收藏，鸿蒙端未接入 RSS'),
    new UnsupportedCategory('readRecord.json', '阅读记录汇总（上游 readRecord 表），鸿蒙端只有 books.read_time 累计时长'),
    new UnsupportedCategory('readRecordDetail.json', '阅读记录明细，鸿蒙端无会话表'),
    new UnsupportedCategory('readRecordSession.json', '阅读会话，鸿蒙端无会话表'),
    new UnsupportedCategory('searchHistory.json', '搜索历史，鸿蒙端未持久化搜索词'),
    new UnsupportedCategory('sourceSub.json', '书源订阅，鸿蒙端无书源订阅'),
    new UnsupportedCategory('httpTTS.json', '朗读引擎，鸿蒙端未接入 HTTP TTS'),
    new UnsupportedCategory('httpTtsVoices.json', '朗读音色，鸿蒙端未接入 HTTP TTS'),
    new UnsupportedCategory('keyboardAssists.json', '键盘辅助，鸿蒙端无该功能'),
    new UnsupportedCategory('dictRule.json', '字典规则，鸿蒙端未接入查词'),
    new UnsupportedCategory('homepageModules.json', '首页模块，鸿蒙端无首页模块表'),
    new UnsupportedCategory('homepageCustomSets.json', '首页自定义合集，鸿蒙端无该表'),
    new UnsupportedCategory('highlightRule.json', '高亮规则表；鸿蒙端高亮规则内嵌在 ReadConfig.highlightRules，随 readConfig.json 走'),
    new UnsupportedCategory('highlightTagRule.json', '高亮标签规则，鸿蒙端无该表'),
    new UnsupportedCategory('tagGroupRule.json', '标签分组规则，鸿蒙端无该表'),
    new UnsupportedCategory('servers.json', 'Web 服务配置，鸿蒙端无内置 Web 服务'),
    new UnsupportedCategory('directLinkUploadRule.json', '直链上传规则，鸿蒙端无直链上传'),
    new UnsupportedCategory('shareReadConfig.json', '共享排版，鸿蒙端只有一份 ReadConfig'),
    new UnsupportedCategory('themeConfig.json', '主题配置，鸿蒙端无主题包存储'),
    new UnsupportedCategory('coverRule.json', '封面生成规则，鸿蒙端无封面规则'),
    new UnsupportedCategory('config.xml', '应用偏好 XML；鸿蒙端除 ReadConfig 外没有独立偏好项（SettingsRepositoryImpl 的旧键都是 ReadConfig 镜像）'),
    new UnsupportedCategory('bubblePackages/', '段评气泡包，鸿蒙端无段评')
  ];

  /**
   * 读全待导出的数据。
   *
   * bookmarks / replaceRules / readConfig 由调用方传入（调用方导出前刚查过，避免重复查询），
   * 其余三类从仓储读全量，与上游 backup() 每次都取 appDb.*Dao.all 一致。
   */
  static async collect(
    bookmarks: Bookmark[],
    replaceRules: ReplaceRule[],
    readConfig: ReadConfig
  ): Promise<BackupSnapshot> {
    const snapshot = new BackupSnapshot();
    snapshot.bookmarks = bookmarks;
    snapshot.replaceRules = replaceRules;
    snapshot.readConfig = ReadConfig.copyOf(readConfig);
    snapshot.books = await AppServices.books.queryAll();
    snapshot.groups = await AppServices.bookGroups.queryAll();
    snapshot.txtTocRules = await AppServices.txtTocRules.queryAll();
    return snapshot;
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
    const result = new BackupExportResult();
    result.unsupportedFiles = BackupExporter.UNSUPPORTED.slice();
    const stageDir: string = context.filesDir + '/' + STAGE_DIR_NAME;
    const zipPath: string = context.cacheDir + '/' + TEMP_ZIP_NAME;
    BackupExporter.removeDir(stageDir);
    fileIo.mkdirSync(stageDir);
    try {
      // 写入顺序与上游 backup() 一致
      BackupExporter.writeList(stageDir, FILE_BOOKSHELF, snapshot.books, result);
      BackupExporter.writeList(stageDir, FILE_BOOKMARK, snapshot.bookmarks, result);
      BackupExporter.writeList(stageDir, FILE_BOOK_GROUP, snapshot.groups, result);
      // 这两个类别的 id 要换成时间戳基数再写，理由见 exportReplaceRules
      BackupExporter.writeList(stageDir, FILE_REPLACE_RULE,
        BackupExporter.exportReplaceRules(snapshot.replaceRules), result);
      BackupExporter.writeList(stageDir, FILE_TXT_TOC_RULE,
        BackupExporter.exportTxtTocRules(snapshot.txtTocRules), result);
      // 上游 readConfig.json 不受空数据规则约束，无条件写出；内容是一份排版配置列表，
      // 鸿蒙端只有一份配置，所以数组里就一个元素。
      const configs: ReadConfig[] = [snapshot.readConfig];
      BackupExporter.writeText(stageDir, FILE_READ_CONFIG, JSON.stringify(configs), result);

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

  /**
   * 对应上游 writeListToJson：列表为空就不写文件（Android 端 Restore 对缺失文件是「不处理」，
   * 与「空数组」等价，但少一个文件更接近上游行为）。
   */
  private static writeList<T>(
    dir: string,
    fileName: string,
    list: T[],
    result: BackupExportResult
  ): void {
    if (list.length === 0) {
      result.skippedEmptyFiles.push(fileName);
      Logger.info('backup: ' + fileName + ' 列表为空，跳过');
      return;
    }
    BackupExporter.writeText(dir, fileName, JSON.stringify(list), result);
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
