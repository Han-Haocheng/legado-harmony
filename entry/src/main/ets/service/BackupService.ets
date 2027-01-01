import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { Book } from '../data/entities/Book';
import { Bookmark } from '../data/entities/Bookmark';
import { BookMarking } from '../data/entities/BookMarking';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { ReadBookConfig } from '../help/config/ReadBookConfig';
import { BookGroup } from '../data/entities/BookGroup';
import { TxtTocRule } from '../data/entities/TxtTocRule';
import { BookSource } from '../data/entities/BookSource';
import { RssSource } from '../data/entities/RssSource';
import { Logger } from '../utils/AppLog';
import { BackupExporter, BackupExportResult, BackupSnapshot } from '../help/storage/Backup';
import { RestoreStep, RestoreDataParser, buildRestorePlan } from '../help/storage/Restore';
import { dbIsNotIgnored } from '../help/storage/BackupConfig';
import { BackupSupport, UnsupportedCategory } from './backup/BackupSupport';
import { ZipUtils } from '../utils/ZipUtils';

/** 旧版单文件 JSON 备份的格式版本，只用于读回历史 .json 备份 */
const BACKUP_VERSION: number = 1;
/** 单文件备份最大读取字节数，防呆 */
const MAX_BACKUP_BYTES: number = 8 * 1024 * 1024;

/** 包内文件名，取值逐字对照上游 Backup.kt 的 backupFileNames（与 BackupExporter 同一套值） */
const FILE_BOOKSHELF: string = 'bookshelf.json';
const FILE_BOOKMARK: string = 'bookmark.json';
const FILE_BOOK_MARKING: string = 'bookMarking.json';
const FILE_BOOK_GROUP: string = 'bookGroup.json';
const FILE_BOOK_SOURCE: string = 'bookSource.json';
const FILE_RSS_SOURCES: string = 'rssSources.json';
const FILE_REPLACE_RULE: string = 'replaceRule.json';
const FILE_TXT_TOC_RULE: string = 'txtTocRule.json';
const FILE_READ_CONFIG: string = 'readConfig.json';

/**
 * 鸿蒙端有对应数据表、能把包里的数据交给调用方落库的九类。
 * 与 applyStep 的分支一一对应；不在名单里的步骤记 unsupportedFiles（不静默少文件）。
 */
const SUPPORTED_IMPORT_FILES: string[] = [
  FILE_BOOKSHELF, FILE_BOOKMARK, FILE_BOOK_MARKING, FILE_BOOK_GROUP,
  FILE_BOOK_SOURCE, FILE_RSS_SOURCES, FILE_REPLACE_RULE, FILE_TXT_TOC_RULE, FILE_READ_CONFIG
];

/** Android 端 Legado 备份包的解析结果（只取鸿蒙端有对应模型的类别） */
export class AndroidBackupData {
  /** 实际解析到的数据类别，按 RestorePlan 的步骤顺序 */
  files: string[] = [];
  /** 计划里有、但备份包中缺失或解析失败的条目（含原因） */
  skipped: string[] = [];
  /** 计划里有、鸿蒙端没有对应表的类别（含原因，见 service/backup/BackupSupport.ets） */
  unsupportedFiles: UnsupportedCategory[] = [];
  books: Book[] = [];
  bookmarks: Bookmark[] = [];
  markings: BookMarking[] = [];
  replaceRules: ReplaceRule[] = [];
  groups: BookGroup[] = [];
  /** 书源；bookSource.json 缺失时为 []（不清空库里已有书源，见 pages/Index.ets 的导入顺序） */
  bookSources: BookSource[] = [];
  /** RSS 源；rssSources.json 缺失时为 []（恢复落库与书源同一 REPLACE 语义，重复导入整行覆盖） */
  rssSources: RssSource[] = [];
  txtTocRules: TxtTocRule[] = [];
  /**
   * 阅读排版配置；readConfig.json 缺失或为空列表时为 null。
   *
   * 用 null 而不是一份默认 ReadBookConfig 表示「没有」：上游可以不备份 readConfig
   * （BackupConfig.backupIgnoreReadConfig），此时若拿默认值写库，会把用户当前的排版
   * 覆盖成出厂默认。调用方据此决定要不要 saveReadConfig。
   */
  readConfig: ReadBookConfig | null = null;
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
  readConfig: ReadBookConfig = new ReadBookConfig();
}

/**
 * 备份与恢复：序列化 / 解析 / 文件读写。
 *
 * 导出：与 Android 端 Legado 同构的 ZIP。写包清单（哪些文件、什么顺序、空数据怎么处理）
 * 由 help/storage/Backup.ets 的 BackupPlan 决定，具体写盘在 service/BackupExporter.ets。
 *
 * 恢复：读 Android 端 ZIP 的清单由 help/storage/Restore.ets 的 RestorePlan 决定
 * （上游 restore() 的 32 步，每步带 present），本类只做解压 / 读文本 / 按步骤分派，
 * 逐字段的兜底语义在 service/backup/RestoreDataParser.ets。
 * 落库仍在调用方（pages/Index.ets 的 doImportAndroid）：八类的写库顺序与写法未变；
 * 书源按 bookSourceUrl 去重走 service/BookSourceImport.importList（已存在则更新）。
 */
export class BackupService {
  /** 组装备份数据 */
  static build(bookmarks: Bookmark[], rules: ReplaceRule[], config: ReadBookConfig): BackupData {
    const data = new BackupData();
    data.version = BACKUP_VERSION;
    data.exportedAt = Date.now();
    data.bookmarks = bookmarks;
    data.replaceRules = rules;
    data.readConfig = ReadBookConfig.copyOf(config);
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
    data.bookmarks = RestoreDataParser.normalizeBookmarks(raw.bookmarks);
    data.replaceRules = RestoreDataParser.normalizeRules(raw.replaceRules);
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

  /**
   * 统一备份文件选择（backup.import 入口）：旧版 .json 单文件备份与 Android 端 .zip 备份同一 picker。
   * 取消返回 null；按扩展名分派在调用方（bridge 的 backup.import 做 json/zip 分派）。
   */
  static async pickBackupFile(context: common.UIAbilityContext): Promise<string | null> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['备份文件 (.json, .zip)|.json,.zip'];
    const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
    return uris.length === 0 ? null : uris[0];
  }

  /**
   * 让用户选备份文件并读回文本；取消返回 null。
   * uri 已给（既有 picker URI / 路径，如 backup.import 统一分派已选文件）时不再弹 picker，直接读该 uri。
   */
  static async importFromFile(context: common.UIAbilityContext, uri?: string): Promise<string | null> {
    let target: string = uri === undefined ? '' : uri;
    if (target.length === 0) {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['备份文件 (.json)|.json'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return null;
      }
      target = uris[0];
    }
    const file = await fileIo.open(target, fileIo.OpenMode.READ_ONLY);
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
   * 流程对齐上游 Restore.restore(path)：解压后先列出包里的条目，再用 RestorePlan
   * 拿到「32 步导入清单 + 每步 present」，按计划顺序逐条分派。鸿蒙端有对应表的九类
   * （bookshelf / bookmark / bookMarking / bookGroup / bookSource / replaceRule /
   * replaceRule / txtTocRule / readConfig）交给 RestoreDataParser；其余类别（阅读记录等）记进
   * unsupportedFiles，不静默少文件。
   * uri 已给（既有 picker URI / 路径，如 backup.import 统一分派已选文件）时不再弹 picker，直接解该 uri。
   */
  static async readAndroidZip(context: common.UIAbilityContext, uri?: string): Promise<AndroidBackupData | null> {
    let target: string = uri === undefined ? '' : uri;
    if (target.length === 0) {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['备份文件 (.zip)|.zip'];
      const uris: string[] = await new picker.DocumentViewPicker(context).select(options);
      if (uris.length === 0) {
        return null;
      }
      target = uris[0];
    }
    const dir: string = context.cacheDir + '/android_backup';
    const zipPath: string = context.cacheDir + '/android_backup.zip';
    BackupService.removeDir(dir);
    // 解压出口（ZipUtils.unzipToDir）要求目标目录已存在，否则平台报 900002（destination path is not an existing directory）；
    // 这里先建好，保持与归并前同一行为（unzipToDir 内部的 createFolderIfNotExist 此时是空操作）。
    fileIo.mkdirSync(dir, true);
    const src = await fileIo.open(target, fileIo.OpenMode.READ_ONLY);
    try {
      await fileIo.copyFile(src.fd, zipPath);
    } finally {
      await fileIo.close(src);
    }
    try {
      await ZipUtils.unzipToDir(zipPath, dir);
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
    const steps: RestoreStep[] = BackupService.buildRestoreSteps(BackupService.presentFiles(dir));
    for (const step of steps) {
      BackupService.importStep(dir, step, data);
    }
    Logger.info('restore: 计划 ' + steps.length.toString() + ' 步，解析 ' + data.files.length.toString()
      + ' 类，缺失/失败 ' + data.skipped.length.toString() + ' 项，未支持 '
      + data.unsupportedFiles.length.toString() + ' 项');
    BackupService.removeDir(dir);
    return data;
  }

  /**
   * 组出上游 restore() 的导入清单。
   *
   * 鸿蒙端没有「恢复时忽略 readConfig / 主题 / 封面」那套开关，三个 ignore 全 false；
   * dbIsNotIgnored 用空表绑定（缺键 = 不忽略），与导出侧同一口径。
   */
  private static buildRestoreSteps(presentFiles: Set<string>): RestoreStep[] {
    const noDbIgnore: Map<string, boolean> = new Map<string, boolean>();
    const dbNotIgnored = (key: string): boolean => dbIsNotIgnored(key, false, noDbIgnore, noDbIgnore);
    return buildRestorePlan(dbNotIgnored, false, false, false, presentFiles);
  }

  /**
   * 解压目录里实际存在的条目，用来喂 RestorePlan 的 present。
   *
   * 用「先按清单取文件名、再逐个 accessSync」而不是列举目录：解压目录的布局
   * （条目是否落在根）由解压出口（utils/ZipUtils.ets#unzipToDir）决定，而旧实现本来就直接按
   * dir + '/' + fileName 读，这里保持同一组路径假设，避免多引入一条平台未知行为。
   */
  private static presentFiles(dir: string): Set<string> {
    const names = new Set<string>();
    // present 全 false 时计划依然给出完整的文件名清单（计划只按 present 标记，不按它过滤）
    const steps: RestoreStep[] = BackupService.buildRestoreSteps(new Set<string>());
    for (const step of steps) {
      if (fileIo.accessSync(dir + '/' + step.fileName)) {
        names.add(step.fileName);
      }
    }
    return names;
  }

  /** 处理计划里的一步：不支持 → unsupportedFiles；包内没有 → skipped；其余读文本交给 applyStep */
  private static importStep(dir: string, step: RestoreStep, data: AndroidBackupData): void {
    if (SUPPORTED_IMPORT_FILES.indexOf(step.fileName) < 0) {
      data.unsupportedFiles.push(BackupSupport.unsupported(step.fileName));
      return;
    }
    if (!step.present) {
      data.skipped.push(step.fileName + '（不存在）');
      return;
    }
    try {
      const text: string = fileIo.readTextSync(dir + '/' + step.fileName);
      BackupService.applyStep(step.fileName, text, data);
    } catch (err) {
      Logger.error('restore ' + step.fileName + ' failed: ' + (err as Error).message);
      data.skipped.push(step.fileName + '（解析失败）');
    }
  }

  /**
   * 九类包内 JSON 的分派。字段级兜底在 RestoreDataParser，写库仍在调用方。
   *
   * groupId（2026-12-01 起**不再映射**）：groups 保留备份里的 groupId（负 id 内置分组已被
   * parser 跳过，order 落到本地列 sort_order）；BookGroupDaoImpl.insert 按上游 @Insert(REPLACE)
   * 原样写主键（BookGroupDao.kt:48-49），所以调用方 ui/main/routes/BackupRouteScreen.ets
   * 直接按备份行写书、书里的 group 位掩码原样保留（整值映射会把多组书 group=3 抹成 0）。
   *
   * 顺序依赖：bookMarking.json 排在 bookshelf.json 之后（RestorePlan 的顺序），所以解析
   * 划线时 data.books 已经是本包里的书架 —— 上游经典备份的划线没有 bookUrl，得靠书架反查
   * 书名 + 作者。若包里的 bookshelf.json 缺失，划线会因为关联不到书而全部丢弃。
   */
  private static applyStep(fileName: string, text: string, data: AndroidBackupData): void {
    if (fileName === FILE_BOOKSHELF) {
      data.books = RestoreDataParser.books(text);
    } else if (fileName === FILE_BOOKMARK) {
      data.bookmarks = RestoreDataParser.bookmarks(text);
    } else if (fileName === FILE_BOOK_MARKING) {
      data.markings = RestoreDataParser.bookMarkings(text, data.books);
      if (data.markings.length === 0) {
        // 有文件但一条都留不下（缺 time 的行 / 关联不到书的行，或上游改版后的新格式）：
        // 记进 skipped，别让调用方以为「解析成功、就是 0 条」
        data.skipped.push(fileName + '（无可落库的划线：缺 time 或关联不到书）');
        return;
      }
    } else if (fileName === FILE_BOOK_GROUP) {
      data.groups = RestoreDataParser.groups(text);
    } else if (fileName === FILE_BOOK_SOURCE) {
      data.bookSources = RestoreDataParser.bookSources(text);
    } else if (fileName === FILE_RSS_SOURCES) {
      data.rssSources = RestoreDataParser.rssSources(text);
    } else if (fileName === FILE_REPLACE_RULE) {
      data.replaceRules = RestoreDataParser.replaceRules(text);
    } else if (fileName === FILE_TXT_TOC_RULE) {
      data.txtTocRules = RestoreDataParser.txtTocRules(text);
    } else {
      // 只剩 readConfig.json：空列表 = 备份里没有排版，保持 null 并记 skipped，
      // 调用方据此不写库（不要写默认 ReadBookConfig 覆盖用户当前排版）
      const config: ReadBookConfig | null = RestoreDataParser.readConfig(text);
      if (config === null) {
        data.skipped.push(fileName + '（空列表）');
        return;
      }
      data.readConfig = config;
    }
    data.files.push(fileName);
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

  /** 旧版单文件 JSON 备份的排版兜底（与 ZIP 路径的 RestoreDataParser.readConfig 无关） */
  private static normalizeConfig(raw: ReadBookConfig | undefined): ReadBookConfig {
    const config = new ReadBookConfig();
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
