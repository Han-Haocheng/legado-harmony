/**
 * 主题包落盘适配器（视图侧承接层）。
 *
 * 为什么在本文件：`help/config/ThemePackageManager.ets` 与 `ThemeImportExport.ets` 是**纯逻辑**
 * （路径/清单/编解码，全部无 IO；资源写入靠调用方传 `ThemeAssetSink`），数据面定稿时明确不碰文件系统。
 * 本端又没有 `ThemePackageRepository`（`data/**` 不在本批写域），所以「目录即主题」的 IO 由视图侧这一层
 * 按上游 ThemePackageManager 的目录形态实现：
 *
 *   files/saved_themes/
 *     theme_<URLEncoder(name)>/manifest.json      ← ThemePackageManifest.toJson()
 *     theme_<URLEncoder(name)>/assets/**          ← 上游 entryBase（assets/background/light.jpg …）
 *     <legacy>.json                               ← 旧版根级 JSON（只读识别，导入后删除）
 *
 * 不做的事：不复制上游的 zip 编码细节（由 ZipUtils/zlib 承担）、不新增数据键（config 只走 ThemeExportData）、
 * 不改 `help/config/**`（缺方法应回报，不能在这里补语义）。
 */
import { util } from '@kit.ArkTS';
import { ThemeExportData } from '../../../domain/model/settings/ThemeExportData';
import { ThemeExportDataJson } from '../../../help/config/ThemeExportDataJson';
import { PreparedTheme, SavedTheme, ThemeAssetSink, ThemeImportExport } from '../../../help/config/ThemeImportExport';
import { AssetSource, ThemePackageConstants, ThemePackageManager } from '../../../help/config/ThemePackageManager';
import { ThemePackageManifest } from '../../../help/config/ThemePackageManifest';
import { FileUtils } from '../../../utils/FileUtils';
import { ZipUtils } from '../../../utils/ZipUtils';
import { Logger } from '../../../utils/AppLog';

/** 一条已保存主题的视图态：解析失败也保留条目（broken=true），让用户能删得掉坏包 */
export class SavedThemeEntry {
  readonly dirName: string;
  readonly dirPath: string;
  readonly name: string;
  readonly manifest: ThemePackageManifest | null;
  readonly broken: boolean;

  constructor(dirName: string, dirPath: string, name: string,
    manifest: ThemePackageManifest | null, broken: boolean) {
    this.dirName = dirName;
    this.dirPath = dirPath;
    this.name = name;
    this.manifest = manifest;
    this.broken = broken;
  }

  /** 列表副标题：给「色板 + 引擎 + 字号 + 资源数」四个抓手 */
  summary(): string {
    if (this.manifest === null) {
      return '清单损坏：manifest.json 缺失或不是合法 JSON';
    }
    const config: ThemeExportData = this.manifest.config;
    return 'appTheme=' + config.appTheme + ' · paletteStyle=' + config.paletteStyle
      + ' · fontScale=' + config.fontScale.toString() + ' · 资源 ' + this.manifest.assets.size.toString() + ' 项';
  }
}

/** 迁移结果（视图回报用，语义与上游 LegacyThemeMigrationResult 一致，另带失败文件名） */
export class LegacyMigrationOutcome {
  migrated: number = 0;
  failed: number = 0;
  failedNames: string[] = [];
}

/** 12 个色槽：顺序 = 上游 EditThemeSheet 的 12 个输入框（亮 6 + 暗 6） */
export class ThemeSlotKeys {
  static readonly NAMES: string[] = ['themeColor', 'secondaryThemeColor', 'primaryTextColor',
    'secondaryTextColor', 'themeBackgroundColor', 'labelContainerColor',
    'themeColorNight', 'secondaryThemeColorNight', 'primaryTextColorNight',
    'secondaryTextColorNight', 'themeBackgroundColorNight', 'labelContainerColorNight'];
}

/** ThemeAssetSink 的目录实现：把 base64 解码后的字节写进主题目录的 assets 子目录，并记「资源 key → 相对路径」 */
class ThemeDirAssetSink implements ThemeAssetSink {
  readonly dirPath: string;
  readonly entries: Map<string, string> = new Map<string, string>();

  constructor(dirPath: string) {
    this.dirPath = dirPath;
  }

  writeAsset(key: string, bytes: Uint8Array): string {
    const safeKey: string = key.replace(new RegExp('[^A-Za-z0-9._-]', 'g'), '-');
    const extension: string = key === ThemePackageConstants.ASSET_FONT ? 'ttf' : 'img';
    const relative: string = 'assets/legacy/' + safeKey + '.' + extension;
    const absolute: string = this.dirPath + '/' + relative;
    FileUtils.createFolderIfNotExist(FileUtils.getPath(this.dirPath, ['assets/legacy']));
    if (!FileUtils.writeBytes(absolute, bytes)) {
      throw new Error('写主题资源失败：' + relative);
    }
    this.entries.set(key, relative);
    return absolute;
  }
}

export class ThemePackageStore {
  private readonly filesDir: string;

  constructor(filesDir: string) {
    this.filesDir = filesDir;
  }

  /** files/saved_themes（上游 ThemePackageConstants.SAVED_THEME_DIR） */
  rootDir(): string {
    return FileUtils.getPath(this.filesDir, [ThemePackageConstants.SAVED_THEME_DIR]);
  }

  private absDir(dirName: string): string {
    return this.rootDir() + '/' + dirName;
  }

  ensureRoot(): void {
    FileUtils.createFolderIfNotExist(this.rootDir());
  }

  exists(dirName: string): boolean {
    return FileUtils.exist(this.absDir(dirName));
  }

  /** 目录名撞车时取唯一显示名（上游 ThemePackageManager.uniqueSavedThemeName） */
  uniqueName(displayName: string): string {
    const wanted: string = displayName.trim().length === 0 ? '未命名主题' : displayName.trim();
    return ThemePackageManager.uniqueSavedThemeName(wanted, (dirName: string): boolean => this.exists(dirName));
  }

  private readManifestText(dirPath: string): string | null {
    const file: string = dirPath + '/' + ThemePackageConstants.MANIFEST_PATH;
    if (!FileUtils.exist(file)) {
      return null;
    }
    try {
      return FileUtils.readText(file);
    } catch (error) {
      Logger.error('ThemePackageStore.readManifestText: ' + (error as Error).message);
      return null;
    }
  }

  manifestOf(dirName: string): ThemePackageManifest | null {
    const text: string | null = this.readManifestText(this.absDir(dirName));
    if (text === null) {
      return null;
    }
    try {
      return ThemePackageManifest.fromJson(text);
    } catch (error) {
      Logger.error('ThemePackageStore.manifestOf(' + dirName + '): ' + (error as Error).message);
      return null;
    }
  }

  /** 已保存主题列表：只读根目录下一级目录（旧版 .json 不算主题） */
  list(): SavedThemeEntry[] {
    this.ensureRoot();
    const out: SavedThemeEntry[] = [];
    const dirs: string[] = FileUtils.listDirs(this.rootDir());
    for (let i: number = 0; i < dirs.length; i++) {
      const dirPath: string = dirs[i];
      const dirName: string = FileUtils.getName(dirPath);
      const manifest: ThemePackageManifest | null = this.manifestOf(dirName);
      const displayName: string = manifest !== null && manifest.name !== null && manifest.name.trim().length > 0
        ? manifest.name : dirName;
      out.push(new SavedThemeEntry(dirName, dirPath, displayName, manifest, manifest === null));
    }
    return out;
  }

  /** manifest.assets（key → 包内相对路径）解析成 key → 绝对路径，跳过不存在的文件 */
  resolveAssets(dirName: string, manifest: ThemePackageManifest): Map<string, string> {
    const resolved: Map<string, string> = new Map<string, string>();
    const root: string = this.absDir(dirName);
    manifest.assets.forEach((relative: string, key: string) => {
      if (relative.trim().length === 0) {
        return;
      }
      const absolute: string = ThemePackageManager.resolvePackageFile(root, relative);
      if (FileUtils.exist(absolute)) {
        resolved.set(key, absolute);
      }
    });
    return resolved;
  }

  /** 上游 readSavedThemeFolder → SavedTheme（apply / 导出单个的前置） */
  savedTheme(dirName: string): SavedTheme | null {
    const manifest: ThemePackageManifest | null = this.manifestOf(dirName);
    if (manifest === null) {
      return null;
    }
    const dirPath: string = this.absDir(dirName);
    return ThemePackageManager.savedThemeFromFolder(dirName, dirPath, manifest, this.resolveAssets(dirName, manifest));
  }

  private writeManifest(dirName: string, manifest: ThemePackageManifest): void {
    const dirPath: string = this.absDir(dirName);
    FileUtils.createFolderIfNotExist(dirPath);
    FileUtils.writeTextAtomic(FileUtils.getPath(dirPath, [ThemePackageConstants.MANIFEST_PATH]), manifest.toJson());
  }

  /**
   * 保存当前主题（上游 ThemeManageViewModel.saveCurrentTheme → ThemePackageManager.saveTheme）：
   * config 走 toSavedConfig（剥离图片/图标路径但保留图集选择），资源按 assetSources 复制进 assets/**，
   * manifest.assets 记「key → 相对路径」，重启后靠 savedThemeData 回填绝对路径。
   */
  saveCurrent(displayName: string, data: ThemeExportData): SavedThemeEntry {
    const unique: string = this.uniqueName(displayName);
    const dirName: string = ThemePackageManager.savedThemeDirName(unique);
    const dirPath: string = this.absDir(dirName);
    if (this.exists(dirName)) {
      throw new Error('同名主题已存在：' + unique);
    }
    FileUtils.createFolderIfNotExist(dirPath);
    const manifest: ThemePackageManifest = new ThemePackageManifest();
    manifest.formatVersion = ThemePackageConstants.FORMAT_VERSION;
    manifest.name = unique;
    manifest.config = ThemePackageManager.toSavedConfig(data);
    const sources: AssetSource[] = ThemePackageManager.assetSources(data);
    for (let i: number = 0; i < sources.length; i++) {
      const source: AssetSource = sources[i];
      const path: string | null = source.sourcePath;
      if (path === null || path.trim().length === 0 || !FileUtils.exist(path)) {
        continue;
      }
      const relative: string = source.entryBase + '.'
        + ThemePackageManager.sourceExtension(path, source.key);
      const target: string = ThemePackageManager.resolvePackageFile(dirPath, relative);
      FileUtils.createFolderIfNotExist(target.substring(0, target.lastIndexOf('/')));
      FileUtils.copyFileAtomic(path, target);
      manifest.assets.set(source.key, relative);
    }
    this.writeManifest(dirName, manifest);
    return new SavedThemeEntry(dirName, dirPath, unique, manifest, false);
  }

  /** 编辑 12 色槽（上游 EditThemeSheet 的 12 个输入框 → manifest.config 同名字段） */
  updateSlots(dirName: string, slots: number[]): void {
    const manifest: ThemePackageManifest | null = this.manifestOf(dirName);
    if (manifest === null) {
      throw new Error('主题清单损坏，无法编辑');
    }
    if (slots.length !== ThemeSlotKeys.NAMES.length) {
      throw new Error('色槽数量应为 12');
    }
    const config: ThemeExportData = manifest.config;
    for (let i: number = 0; i < slots.length; i++) {
      const value: number = Math.trunc(slots[i]);
      switch (i) {
        case 0: config.themeColor = value; break;
        case 1: config.secondaryThemeColor = value; break;
        case 2: config.primaryTextColor = value; break;
        case 3: config.secondaryTextColor = value; break;
        case 4: config.themeBackgroundColor = value; break;
        case 5: config.labelContainerColor = value; break;
        case 6: config.themeColorNight = value; break;
        case 7: config.secondaryThemeColorNight = value; break;
        case 8: config.primaryTextColorNight = value; break;
        case 9: config.secondaryTextColorNight = value; break;
        case 10: config.themeBackgroundColorNight = value; break;
        default: config.labelContainerColorNight = value; break;
      }
    }
    this.writeManifest(dirName, manifest);
  }

  /** 改名：目录随名字重算（上游 ThemeManageViewModel.rename 的语义），manifest.name 同步 */
  rename(dirName: string, newName: string): string {
    const manifest: ThemePackageManifest | null = this.manifestOf(dirName);
    if (manifest === null) {
      throw new Error('主题清单损坏，无法改名');
    }
    const unique: string = this.uniqueName(newName);
    const targetDirName: string = ThemePackageManager.savedThemeDirName(unique);
    manifest.name = unique;
    const source: string = this.absDir(dirName);
    const target: string = this.absDir(targetDirName);
    this.writeManifest(dirName, manifest);
    if (targetDirName === dirName) {
      return dirName;
    }
    if (!FileUtils.move(source, target)) {
      throw new Error('改名失败：目录移动被拒绝');
    }
    return targetDirName;
  }

  remove(dirName: string): boolean {
    return FileUtils.delete(this.absDir(dirName), true);
  }

  /** 导出单个主题为 zip（字节；上游 exportTheme）：目录内文件 → zip，manifest.json 在根 */
  async exportZip(dirName: string): Promise<Uint8Array> {
    const dirPath: string = this.absDir(dirName);
    const files: string[] = ZipUtils.listFilesRecursive(dirPath);
    if (files.length === 0) {
      throw new Error('主题目录为空：' + dirName);
    }
    const zipPath: string = FileUtils.getPath(this.rootDir(), ['.tmp-' + dirName + '.zip']);
    FileUtils.delete(zipPath, true);
    try {
      const ok: boolean = await ZipUtils.zipFiles(files, zipPath, null);
      if (!ok) {
        throw new Error('打包失败：' + dirName);
      }
      const bytes: Uint8Array | null = FileUtils.readBytes(zipPath);
      if (bytes === null) {
        throw new Error('读取导出包失败：' + dirName);
      }
      return bytes;
    } finally {
      FileUtils.delete(zipPath, true);
    }
  }

  /** 导入 zip 主题包（上游 importTheme）：解到暂存目录 → manifest.json 必须有 → 改名到 saved_themes */
  async importZip(bytes: Uint8Array): Promise<SavedThemeEntry> {
    this.ensureRoot();
    const staging: string = FileUtils.getPath(this.rootDir(), ['.import-' + Date.now().toString()]);
    FileUtils.delete(staging, true);
    FileUtils.createFolderIfNotExist(staging);
    const zipPath: string = staging + '.zip';
    try {
      if (!FileUtils.writeBytes(zipPath, bytes)) {
        throw new Error('写入临时包失败');
      }
      const names: string[] = await ZipUtils.unZipToPath(zipPath, staging);
      if (names.length > ThemePackageConstants.MAX_ENTRY_COUNT) {
        throw new Error('主题包条目过多：' + names.length.toString());
      }
      const manifestText: string | null = this.readManifestText(staging);
      if (manifestText === null) {
        throw new Error('主题包缺少 manifest.json');
      }
      const manifest: ThemePackageManifest = ThemePackageManifest.fromJson(manifestText);
      const rawName: string = manifest.name !== null && manifest.name.trim().length > 0 ? manifest.name : '导入主题';
      const unique: string = this.uniqueName(rawName);
      const dirName: string = ThemePackageManager.savedThemeDirName(unique);
      manifest.name = unique;
      manifest.config = ThemePackageManager.toSavedConfig(manifest.config);
      FileUtils.writeTextAtomic(FileUtils.getPath(staging, [ThemePackageConstants.MANIFEST_PATH]), manifest.toJson());
      if (!FileUtils.move(staging, this.absDir(dirName))) {
        throw new Error('落位失败：' + dirName);
      }
      return new SavedThemeEntry(dirName, this.absDir(dirName), unique, manifest, false);
    } finally {
      FileUtils.delete(staging, true);
      FileUtils.delete(zipPath, true);
    }
  }

  /** 旧版根级 .json（上游 hasLegacySavedThemes：saved_themes 根下的 .json） */
  legacyFiles(): string[] {
    this.ensureRoot();
    const out: string[] = [];
    const files: string[] = FileUtils.listFiles(this.rootDir(), ['json']);
    for (let i: number = 0; i < files.length; i++) {
      if (FileUtils.getName(files[i]) === ThemePackageConstants.MANIFEST_PATH) {
        continue;
      }
      out.push(files[i]);
    }
    return out;
  }

  /** 导入一份旧版 JSON（上游 importLegacyTheme）：内嵌 base64 资源 → assets 子目录，配置 → manifest.config */
  importLegacy(filePath: string): SavedThemeEntry {
    const text: string = FileUtils.readText(filePath);
    const baseName: string = FileUtils.getName(filePath);
    const dot: number = baseName.lastIndexOf('.');
    const displayName: string = dot > 0 ? baseName.substring(0, dot) : baseName;
    const unique: string = this.uniqueName(displayName);
    const dirName: string = ThemePackageManager.savedThemeDirName(unique);
    const dirPath: string = this.absDir(dirName);
    FileUtils.delete(dirPath, true);
    FileUtils.createFolderIfNotExist(dirPath);
    const sink: ThemeDirAssetSink = new ThemeDirAssetSink(dirPath);
    const decode: (base64: string) => Uint8Array = (base64: string): Uint8Array => {
      return new util.Base64Helper().decodeSync(base64);
    };
    const prepared: PreparedTheme | null = ThemeImportExport.prepareLegacyJson(text, decode, sink);
    if (prepared === null) {
      FileUtils.delete(dirPath, true);
      throw new Error('不是有效的旧版主题 JSON：' + baseName);
    }
    const manifest: ThemePackageManifest = new ThemePackageManifest();
    manifest.formatVersion = ThemePackageConstants.FORMAT_VERSION;
    manifest.name = unique;
    manifest.config = ThemePackageManager.toSavedConfig(prepared.data);
    sink.entries.forEach((relative: string, key: string) => {
      manifest.assets.set(key, relative);
    });
    this.writeManifest(dirName, manifest);
    return new SavedThemeEntry(dirName, dirPath, unique, manifest, false);
  }

  /** 旧版迁移（上游 migrateLegacyThemes）：逐份导入，成功的删掉旧文件，失败的留名回报 */
  migrateLegacy(): LegacyMigrationOutcome {
    const outcome: LegacyMigrationOutcome = new LegacyMigrationOutcome();
    const files: string[] = this.legacyFiles();
    for (let i: number = 0; i < files.length; i++) {
      const file: string = files[i];
      try {
        this.importLegacy(file);
        FileUtils.delete(file, false);
        outcome.migrated++;
      } catch (error) {
        outcome.failed++;
        outcome.failedNames.push(FileUtils.getName(file));
        Logger.error('ThemePackageStore.migrateLegacy(' + file + '): ' + (error as Error).message);
      }
    }
    return outcome;
  }

  /** 当前主题快照（导出/保存都用它）：仓库 exportCurrent 的 114 键 */
  static cloneForSave(data: ThemeExportData): ThemeExportData {
    return ThemeExportDataJson.clone(data);
  }
}
