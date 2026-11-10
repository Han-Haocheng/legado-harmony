import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { Bookmark } from '../model/Bookmark';
import { ReplaceRule } from '../model/ReplaceRule';
import { ReadConfig } from '../model/ReadConfig';
import { BookGroup } from '../model/BookGroup';
import { TxtTocRule } from '../model/TxtTocRule';
import { Logger } from '../common/Logger';

/** 备份格式版本，读取时校验 */
const BACKUP_VERSION: number = 1;
/** 单文件备份最大读取字节数，防呆 */
const MAX_BACKUP_BYTES: number = 8 * 1024 * 1024;

/** Android 端 Legado 备份包的解析结果（只取鸿蒙端目前能用的部分） */
export class AndroidBackupData {
  /** 实际导入的数据类别 */
  files: string[] = [];
  /** 包里存在但暂不支持的类别 */
  skipped: string[] = [];
  replaceRules: ReplaceRule[] = [];
  groups: BookGroup[] = [];
  txtTocRules: TxtTocRule[] = [];
}

/** 备份内容。字段名与上游 backup 里的 JSON 键保持一致，便于将来做 ZIP 兼容。 */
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
 * v1 是单文件 JSON（后缀 .json），不兼容 Android 端的 ZIP 备份包；
 * 与上游一致的字段名保留着，后续接 ZIP 时只需换容器不改内容。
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

  /** 让用户选保存位置并写入备份，返回保存路径；取消返回 null */
  static async exportToFile(context: common.UIAbilityContext, data: BackupData): Promise<string | null> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = ['legado-harmony-backup-' + BackupService.stamp() + '.json'];
    options.fileSuffixChoices = ['.json'];
    const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
    if (uris.length === 0) {
      return null;
    }
    const uri: string = uris[0];
    const file = await fileIo.open(uri, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      const buffer: ArrayBuffer = new util.TextEncoder().encodeInto(BackupService.serialize(data));
      await fileIo.write(file.fd, buffer);
      await fileIo.truncate(file.fd, buffer.byteLength);
    } finally {
      await fileIo.close(file);
    }
    Logger.info('backup exported to ' + uri);
    return uri;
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
   * 目前只取鸿蒙端能用的两类：
   *   - replaceRule.json：替换净化规则（字段与本地模型一致）
   *   - bookGroup.json：用户分组（跳过 id 为负的内置分组：在读/未读/本地等）
   * 书籍（bookshelf.json 里是 Android 路径/URL）、书源、阅读记录等暂不支持。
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
    data.replaceRules = BackupService.readRulesFrom(dir + '/replaceRule.json', data);
    data.groups = BackupService.readGroupsFrom(dir + '/bookGroup.json', data);
    data.txtTocRules = BackupService.readTxtTocRulesFrom(dir + '/txtTocRule.json', data);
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

  private static stamp(): string {
    const now = new Date();
    const y: string = now.getFullYear().toString();
    const m: string = BackupService.pad2(now.getMonth() + 1);
    const d: string = BackupService.pad2(now.getDate());
    const hh: string = BackupService.pad2(now.getHours());
    const mm: string = BackupService.pad2(now.getMinutes());
    return y + m + d + '-' + hh + mm;
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + value.toString() : value.toString();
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
