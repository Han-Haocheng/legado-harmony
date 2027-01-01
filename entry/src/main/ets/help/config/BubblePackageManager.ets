import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AppModule } from '../../di/AppModule';
import { normalizeFileName } from '../../utils/StringExtensions';
import { crc32 } from '../http/Zlib';
import {
  AtomicTextFileStore,
} from './AtomicTextFileStore';
import { BubbleDirectoryTransaction } from './BubbleDirectoryTransaction';
import { BubblePackageArchive, ExtractedBubblePackage } from './BubblePackageArchive';
import { BubbleSettings } from './BubbleSettings';
import { PackageResource, PackageResourcePolicy } from './PackageResource';
import { BubbleSvgPolicy } from './BubbleSvgPolicy';

/**
 * 上游：app/src/main/java/io/legado/app/help/config/BubblePackageManager.kt（513 行，object）
 *
 * 1:1：常量名与取值、Config/Entry 字段名与顺序、Source 枚举值、方法名与参数顺序、与 upBookInfo 一致的
 * 错误消息文本；StateTransfer：目录契约 bubblePackages/<dirName>/bubble.json。
 *
 * C 类（平台替身，详见 cases/help-bubble-package-manager/README.md）：
 *  - kotlinx.coroutines（withContext(IO) / Mutex / suspend）→ async + Promise 串行锁；
 *  - android.net.Uri + contentResolver → 只接受沙箱内文件路径 string（content:// 无对应物，见失效范围）；
 *  - splitties.init.appCtx.externalFiles → AppModule.context.filesDir（显式 ctx，与 BookCacheMaintenanceRepository 同口径）；
 *  - GSON → JSON.stringify/parse（字段顺序与默认值按 Config 定义逐项保持）；
 *  - ZipUtils.zipFile（DEFLATE）→ 本文件内的 STORE-only zip 写入（本端无 deflate 实现，产物仍可被标准解压器读出）；
 *  - File/IOException → 路径 string / Error；File.canonicalFile → 规范化路径（无符号链接解析）。
 */
export enum BubblePackageSource {
  BUILTIN = 0,
  LOCAL = 1,
}

export class BubblePackageConfig {
  name: string;
  dirName: string = '';
  svgTemplate: string = '';
  sizeScale: number = 1;
  dayNormalColor: string | null = null;
  dayEmphasisColor: string | null = null;
  nightNormalColor: string | null = null;
  nightEmphasisColor: string | null = null;
  updatedAt: number = Date.now();
  formatVersion: number = 1;
  resources: PackageResource[] = [];

  constructor(name: string) {
    this.name = name;
  }
}

export class BubblePackageEntry {
  config: BubblePackageConfig;
  source: BubblePackageSource;
  dirName: string;
  localDir: string | null = null;

  constructor(config: BubblePackageConfig, source: BubblePackageSource, dirName: string, localDir: string | null = null) {
    this.config = config;
    this.source = source;
    this.dirName = dirName;
    this.localDir = localDir;
  }
}

/** bubble.json 里 resources[] 的序列化形态（与 PackageResource 三个字段一一对应） */
interface BubblePackageResourceJson {
  alias: string;
  path: string;
  type: string;
}

/** bubble.json 的序列化形态（字段顺序与上游 Config 声明顺序一致） */
interface BubblePackageConfigJson {
  name: string;
  dirName: string;
  svgTemplate: string;
  sizeScale: number;
  dayNormalColor: string | null;
  dayEmphasisColor: string | null;
  nightNormalColor: string | null;
  nightEmphasisColor: string | null;
  updatedAt: number;
  formatVersion: number;
  resources: BubblePackageResourceJson[];
}

export class BubblePackageManager {
  static readonly BUILTIN_DIR_NAME: string = 'builtin_default';
  static readonly DEFAULT_EMPHASIS_COLOR: string = '#FF0000';
  static readonly DEFAULT_NORMAL_COLOR: string = '#808080';
  static readonly DEFAULT_COLOR: string = BubblePackageManager.DEFAULT_EMPHASIS_COLOR;
  static readonly MIN_SIZE_SCALE: number = 0.5;
  static readonly MAX_SIZE_SCALE: number = 1.5;
  private static readonly PACKAGE_FILE_NAME: string = 'bubble.json';
  private static readonly DEFAULT_BUBBLE_PATH: string =
    'M44 48 Q48 48 48 44 L48 20 Q48 16 44 16 L20 16 Q16 16 16 20 L16 24 S16 28 10 30 Q6 32 10 34 Q16 36 16 38 L16 44 Q16 48 20 48 Z';

  private static cachedEntry: BubblePackageEntry | null = null;
  private static cachedDirName: string | null = null;
  private static importLock: Promise<void> = Promise.resolve();
  private static filesDir: string = '';

  /** C 类：splitties.appCtx → 显式注入文件根（AppModule.context.filesDir）。 */
  static configure(filesDir: string): void {
    BubblePackageManager.filesDir = filesDir;
  }

  static rootDir(): string {
    return BubblePackageManager.contextFiles() + '/bubblePackages';
  }

  private static tempDir(): string {
    const dir: string = BubblePackageManager.rootDir() + '/temp';
    BubblePackageManager.mkdirs(dir);
    return dir;
  }

  static importCacheDir(): string {
    return BubblePackageManager.contextFiles() + '/bubbleImports';
  }

  private static contextFiles(): string {
    if (BubblePackageManager.filesDir.length > 0) return BubblePackageManager.filesDir;
    try {
      return AppModule.context.filesDir;
    } catch (error) {
      throw new Error('bubble package manager is not configured');
    }
  }

  static builtinConfig(): BubblePackageConfig {
    const config: BubblePackageConfig = new BubblePackageConfig('内置段评气泡');
    config.dirName = BubblePackageManager.BUILTIN_DIR_NAME;
    config.svgTemplate = BubblePackageManager.defaultSvgTemplate();
    config.sizeScale = 1;
    config.dayNormalColor = BubblePackageManager.DEFAULT_NORMAL_COLOR;
    config.dayEmphasisColor = BubblePackageManager.DEFAULT_EMPHASIS_COLOR;
    config.nightNormalColor = BubblePackageManager.DEFAULT_NORMAL_COLOR;
    config.nightEmphasisColor = BubblePackageManager.DEFAULT_EMPHASIS_COLOR;
    config.updatedAt = 0;
    return config;
  }

  static builtinEntry(): BubblePackageEntry {
    return new BubblePackageEntry(BubblePackageManager.builtinConfig(), BubblePackageSource.BUILTIN,
      BubblePackageManager.BUILTIN_DIR_NAME, null);
  }

  static activeDirName(): string {
    return BubbleSettings.activeDirName;
  }

  static async apply(entry: BubblePackageEntry): Promise<void> {
    await BubbleSettings.setActiveDirName(entry.dirName);
    BubblePackageManager.invalidateCurrentEntry();
  }

  static currentEntry(): BubblePackageEntry {
    const dirName: string = BubblePackageManager.activeDirName();
    const cached: BubblePackageEntry | null = BubblePackageManager.cachedEntry;
    if (cached !== null && BubblePackageManager.cachedDirName === dirName) {
      return cached;
    }
    let entry: BubblePackageEntry;
    if (dirName === BubblePackageManager.BUILTIN_DIR_NAME) {
      entry = BubblePackageManager.builtinEntry();
    } else {
      let loaded: BubblePackageEntry | null = null;
      try {
        loaded = BubblePackageManager.readEntry(BubblePackageManager.localDir(dirName));
      } catch (error) {
        loaded = null;
      }
      entry = loaded ?? BubblePackageManager.builtinEntry();
    }
    BubblePackageManager.cachedDirName = dirName;
    BubblePackageManager.cachedEntry = entry;
    return entry;
  }

  static invalidateCurrentEntry(): void {
    BubblePackageManager.cachedEntry = null;
    BubblePackageManager.cachedDirName = null;
  }

  static async loadEntries(): Promise<BubblePackageEntry[]> {
    const entries: BubblePackageEntry[] = [BubblePackageManager.builtinEntry()];
    const local: BubblePackageEntry[] = BubblePackageManager.loadLocal();
    local.sort((left: BubblePackageEntry, right: BubblePackageEntry): number => {
      if (left.config.updatedAt !== right.config.updatedAt) {
        return right.config.updatedAt - left.config.updatedAt;
      }
      if (left.config.name !== right.config.name) {
        return left.config.name < right.config.name ? -1 : 1;
      }
      if (left.dirName === right.dirName) return 0;
      return left.dirName < right.dirName ? -1 : 1;
    });
    return entries.concat(local);
  }

  static addOrUpdate(config: BubblePackageConfig, oldEntry: BubblePackageEntry | null = null): BubblePackageEntry {
    const normalized: BubblePackageConfig = BubblePackageManager.normalizeConfig(config);
    const name: string = BubblePackageManager.ifBlank(normalized.name.trim(), '段评气泡');
    const editable: boolean = oldEntry !== null && oldEntry.dirName.trim().length > 0
      && oldEntry.dirName !== BubblePackageManager.BUILTIN_DIR_NAME
      && oldEntry.source === BubblePackageSource.LOCAL;
    let dirName: string;
    if (editable && oldEntry !== null) {
      dirName = oldEntry.dirName;
    } else {
      const baseDirName: string = BubblePackageManager.ifBlank(
        BubblePackageManager.ifBlank(normalized.dirName, normalizeFileName(name)),
        'bubble_' + Date.now().toString());
      dirName = BubblePackageManager.uniqueDirName(baseDirName);
    }
    const dir: string = BubblePackageManager.localDir(dirName);
    const createdDirectory: boolean = !BubblePackageManager.exists(dir);
    if (!BubblePackageManager.mkdirs(dir) && !BubblePackageManager.isDirectory(dir)) {
      throw new Error('failed to create bubble package directory');
    }
    const next: BubblePackageConfig = BubblePackageManager.copyOf(normalized);
    next.name = name;
    next.dirName = dirName;
    next.updatedAt = Date.now();
    try {
      const validated: BubblePackageConfig = BubblePackageManager.validateImportedConfig(next, dir);
      const manifest: string = dir + '/' + BubblePackageManager.PACKAGE_FILE_NAME;
      const json: string = BubblePackageManager.toJson(validated);
      new AtomicTextFileStore(manifest).writeVerified(json, (storedJson: string): boolean => {
        try {
          const stored: BubblePackageConfig = BubblePackageManager.fromJson(storedJson);
          return BubblePackageManager.validateImportedConfig(stored, dir).dirName === dirName;
        } catch (error) {
          return false;
        }
      });
      BubblePackageManager.invalidateCurrentEntry();
      return new BubblePackageEntry(validated, BubblePackageSource.LOCAL, dirName, dir);
    } catch (error) {
      if (createdDirectory) BubblePackageManager.deletePathBestEffort(dir);
      throw error as Error;
    }
  }

  static async deleteLocal(entry: BubblePackageEntry): Promise<void> {
    if (entry.source === BubblePackageSource.BUILTIN || entry.dirName === BubblePackageManager.BUILTIN_DIR_NAME) return;
    BubblePackageManager.deleteTree(entry.localDir !== null ? entry.localDir : BubblePackageManager.localDir(entry.dirName));
    if (BubblePackageManager.activeDirName() === entry.dirName) {
      await BubbleSettings.setActiveDirName(BubblePackageManager.BUILTIN_DIR_NAME);
    }
    BubblePackageManager.invalidateCurrentEntry();
  }

  /** 本地气泡包目录（备份用；已排除内置与 temp/remote_cache）。 */
  static async localPackageDirs(): Promise<string[]> {
    const result: string[] = [];
    for (const entry of BubblePackageManager.loadLocal()) {
      if (entry.localDir !== null) result.push(entry.localDir);
    }
    return result;
  }

  /** 备份恢复路径：内容已在同分区暂存目录，跳过解压与解压炸弹校验，只验清单后原子安装。 */
  static async installStagedPackage(stagingDir: string): Promise<BubblePackageEntry> {
    return BubblePackageManager.withImportLock(async (): Promise<BubblePackageEntry> => {
      const dirName: string = BubblePackageManager.baseName(stagingDir);
      if (!BubblePackageManager.isPackageDirName(dirName)) {
        throw new Error('invalid bubble directory: ' + dirName);
      }
      const config: BubblePackageConfig =
        BubblePackageManager.readImportedConfig(stagingDir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, stagingDir);
      if (!(config.dirName.trim().length === 0 || config.dirName === dirName)) {
        throw new Error('bubble package identity mismatch: ' + config.dirName);
      }
      const root: string = BubblePackageManager.rootDir();
      BubblePackageManager.mkdirs(root);
      const parentDir: string = BubblePackageManager.canonicalize(root);
      const targetDir: string = BubblePackageManager.canonicalize(parentDir + '/' + dirName);
      if (BubblePackageManager.parentDir(targetDir) !== parentDir) {
        throw new Error('bubble directory escapes package root');
      }
      const backupDir: string = parentDir + '/.' + dirName + '.backup-' + util.generateRandomUUID(false);
      const entry: BubblePackageEntry = new BubbleDirectoryTransaction().install(targetDir, stagingDir, backupDir,
        (installedDir: string): BubblePackageEntry => {
          const installedConfig: BubblePackageConfig =
            BubblePackageManager.readImportedConfig(installedDir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, installedDir);
          const copy: BubblePackageConfig = BubblePackageManager.copyOf(installedConfig);
          copy.dirName = dirName;
          return new BubblePackageEntry(copy, BubblePackageSource.LOCAL, dirName, installedDir);
        });
      BubblePackageManager.invalidateCurrentEntry();
      return entry;
    });
  }

  /** 备份恢复：用备份里的整棵树替换本地 bubblePackages。返回实际安装的包数量。 */
  static async replacePackageTree(stagingRoot: string): Promise<number> {
    return BubblePackageManager.replacePackageTreeInto(stagingRoot, BubblePackageManager.rootDir());
  }

  static async replacePackageTreeInto(stagingRoot: string, targetRoot: string): Promise<number> {
    return BubblePackageManager.withImportLock(async (): Promise<number> => {
      const parentOfTarget: string = BubblePackageManager.parentDir(targetRoot);
      if (parentOfTarget.length === 0) {
        throw new Error('no parent for bubble package root');
      }
      BubblePackageManager.mkdirs(parentOfTarget);
      const targetDir: string = parentOfTarget + '/' + BubblePackageManager.baseName(targetRoot);
      const stagedDirs: string[] = BubblePackageManager.listDirectories(stagingRoot)
        .filter((dir: string): boolean => BubblePackageManager.isPackageDirName(BubblePackageManager.baseName(dir)));
      if (stagedDirs.length === 0) {
        throw new Error('no bubble package in backup');
      }
      for (const dir of stagedDirs) {
        BubblePackageManager.readImportedConfig(dir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, dir);
      }
      const backupDir: string = parentOfTarget + '/.' + BubblePackageManager.baseName(targetRoot)
        + '.backup-' + util.generateRandomUUID(false);
      const installedCount: number = new BubbleDirectoryTransaction().install(targetDir, stagingRoot, backupDir,
        (installedRoot: string): number => {
          const installedDirs: string[] = BubblePackageManager.listDirectories(installedRoot)
            .filter((dir: string): boolean => BubblePackageManager.isPackageDirName(BubblePackageManager.baseName(dir)));
          for (const dir of installedDirs) {
            BubblePackageManager.readImportedConfig(dir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, dir);
          }
          return installedDirs.length;
        });
      BubblePackageManager.invalidateCurrentEntry();
      const activeDir: string = BubblePackageManager.activeDirName();
      if (activeDir !== BubblePackageManager.BUILTIN_DIR_NAME && !BubblePackageManager.exists(targetRoot + '/' + activeDir)) {
        await BubbleSettings.setActiveDirName(BubblePackageManager.BUILTIN_DIR_NAME);
      }
      return installedCount;
    });
  }

  private static isPackageDirName(name: string): boolean {
    return name !== BubblePackageManager.BUILTIN_DIR_NAME
      && name !== 'temp'
      && name !== 'remote_cache'
      && !name.startsWith('.')
      && name.indexOf('/') < 0
      && name.indexOf('\\') < 0;
  }

  static async exportZip(entry: BubblePackageEntry): Promise<string> {
    if (entry.source === BubblePackageSource.BUILTIN) {
      throw new Error('内置气泡不可导出');
    }
    const dir: string = entry.localDir !== null ? entry.localDir : BubblePackageManager.localDir(entry.dirName);
    const zipFile: string = BubblePackageManager.tempDir() + '/' + entry.dirName + '.zip';
    if (BubblePackageManager.exists(zipFile)) BubblePackageManager.deleteTree(zipFile);
    if (!BubblePackageManager.zipStoreOnly(dir, zipFile) || !BubblePackageManager.exists(zipFile)
      || fs.statSync(zipFile).size <= 0) {
      throw new Error('气泡导出失败');
    }
    return zipFile;
  }

  static isBubblePackageZip(bytes: Uint8Array): boolean {
    return BubblePackageArchive.containsManifest(bytes);
  }

  /** 上游从 content:// / file:// 导入；本端只接受应用沙箱内文件路径（Uri 无对应物）。 */
  static async importZipUri(path: string): Promise<BubblePackageEntry> {
    const target: string = BubblePackageManager.importCacheDir() + '/import_' + util.generateRandomUUID(false) + '.zip';
    BubblePackageManager.mkdirs(BubblePackageManager.importCacheDir());
    BubblePackageManager.copyFile(path, target);
    try {
      return await BubblePackageManager.importZip(target);
    } finally {
      BubblePackageManager.deletePathBestEffort(target);
    }
  }

  static async importZipBytes(bytes: Uint8Array): Promise<BubblePackageEntry> {
    const target: string = BubblePackageManager.importCacheDir() + '/import_' + util.generateRandomUUID(false) + '.zip';
    BubblePackageManager.mkdirs(BubblePackageManager.importCacheDir());
    BubblePackageManager.writeBytes(target, bytes);
    try {
      return await BubblePackageManager.importZip(target);
    } finally {
      BubblePackageManager.deletePathBestEffort(target);
    }
  }

  static async importZip(zipFile: string): Promise<BubblePackageEntry> {
    return BubblePackageManager.withImportLock(async (): Promise<BubblePackageEntry> => {
      const unzipDir: string = BubblePackageManager.tempDir() + '/import_' + util.generateRandomUUID(false);
      try {
        const extracted: ExtractedBubblePackage = BubblePackageArchive.extract(zipFile, unzipDir);
        const packageFile: string = extracted.manifestFile;
        const resourceRoot: string = BubblePackageManager.parentDir(packageFile);
        const config: BubblePackageConfig = BubblePackageManager.readImportedConfig(packageFile, resourceRoot);
        const baseDirName: string = BubblePackageManager.safeImportedDirName(config);
        const dirName: string = BubblePackageManager.uniqueDirName(baseDirName);
        const root: string = BubblePackageManager.rootDir();
        BubblePackageManager.mkdirs(root);
        const parentDir: string = BubblePackageManager.canonicalize(root);
        const targetDir: string = BubblePackageManager.canonicalize(parentDir + '/' + dirName);
        if (BubblePackageManager.parentDir(targetDir) !== parentDir) {
          throw new Error('bubble directory escapes package root');
        }
        if (BubblePackageManager.exists(targetDir)) {
          throw new Error('bubble package target already exists');
        }
        const stagingDir: string = parentDir + '/.' + dirName + '.staging-' + util.generateRandomUUID(false);
        const backupDir: string = parentDir + '/.' + dirName + '.backup-' + util.generateRandomUUID(false);
        try {
          if (!BubblePackageManager.copyTree(resourceRoot, stagingDir, false)) {
            throw new Error('failed to stage imported bubble package');
          }
          const next: BubblePackageConfig = BubblePackageManager.copyOf(config);
          next.dirName = dirName;
          next.updatedAt = Date.now();
          BubblePackageManager.writeText(stagingDir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, BubblePackageManager.toJson(next));
          const verified: BubblePackageConfig =
            BubblePackageManager.readImportedConfig(stagingDir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, stagingDir);
          if (verified.dirName !== dirName) {
            throw new Error('staged bubble package identity mismatch');
          }
          const installed: BubblePackageEntry = new BubbleDirectoryTransaction().install(targetDir, stagingDir, backupDir,
            (installedDir: string): BubblePackageEntry => {
              const installedConfig: BubblePackageConfig =
                BubblePackageManager.readImportedConfig(installedDir + '/' + BubblePackageManager.PACKAGE_FILE_NAME, installedDir);
              if (installedConfig.dirName !== dirName) {
                throw new Error('installed bubble package identity mismatch');
              }
              return new BubblePackageEntry(installedConfig, BubblePackageSource.LOCAL, dirName, installedDir);
            });
          BubblePackageManager.invalidateCurrentEntry();
          return installed;
        } finally {
          BubblePackageManager.deletePathBestEffort(stagingDir);
        }
      } finally {
        BubblePackageManager.deletePathBestEffort(unzipDir);
      }
    });
  }

  private static readImportedConfig(file: string, resourceRoot: string | null = null): BubblePackageConfig {
    if (!BubblePackageManager.isFile(file)) {
      throw new Error('bubble package manifest is missing');
    }
    const size: number = fs.statSync(file).size;
    if (!(size >= 1 && size <= 512 * 1024)) {
      throw new Error('bubble package manifest is empty or too large');
    }
    const raw: BubblePackageConfig = BubblePackageManager.fromJson(BubblePackageManager.readText(file));
    return BubblePackageManager.validateImportedConfig(raw, resourceRoot);
  }

  private static validateImportedConfig(config: BubblePackageConfig, resourceRoot: string | null = null): BubblePackageConfig {
    const normalized: BubblePackageConfig = BubblePackageManager.normalizeConfig(config);
    if (normalized.name.length > 200) {
      throw new Error('bubble package name is too long');
    }
    if (normalized.svgTemplate.length > 512 * 1024) {
      throw new Error('bubble SVG template is too large');
    }
    BubbleSvgPolicy.validate(normalized.svgTemplate);
    if (resourceRoot === null) return normalized;
    const resources: PackageResource[] = PackageResourcePolicy.validateFiles(resourceRoot, normalized.resources);
    for (const reference of BubbleSvgPolicy.packageReferences(normalized.svgTemplate)) {
      let image: string | null = null;
      try {
        image = PackageResourcePolicy.resolve(resourceRoot, resources, reference, PackageResourcePolicy.TYPE_IMAGE);
      } catch (error) {
        image = null;
      }
      let font: string | null = null;
      if (image === null) {
        try {
          font = PackageResourcePolicy.resolve(resourceRoot, resources, reference, PackageResourcePolicy.TYPE_FONT);
        } catch (error) {
          font = null;
        }
      }
      const file: string | null = image !== null ? image : font;
      if (file === null) {
        throw new Error('bubble package resource is missing: ' + reference);
      }
      PackageResourcePolicy.validateResolvedFile(file,
        image !== null ? PackageResourcePolicy.TYPE_IMAGE : PackageResourcePolicy.TYPE_FONT, reference);
    }
    const hasPackageResources: boolean = resources.length > 0
      || BubbleSvgPolicy.packageReferences(normalized.svgTemplate).size > 0;
    const next: BubblePackageConfig = BubblePackageManager.copyOf(normalized);
    next.formatVersion = hasPackageResources ? 2 : Math.min(2, Math.max(1, normalized.formatVersion));
    next.resources = resources;
    return next;
  }

  private static safeImportedDirName(config: BubblePackageConfig): string {
    const requested: string = config.dirName.trim();
    if (requested.length > 0) {
      if (requested === '.' || requested === '..') {
        throw new Error('invalid bubble directory');
      }
      if (requested.startsWith('.')) {
        throw new Error('bubble directory must not be hidden');
      }
      if (requested.startsWith('/') || requested.indexOf('/') >= 0 || requested.indexOf('\\') >= 0) {
        throw new Error('bubble directory must be a single path segment');
      }
    }
    return BubblePackageManager.ifBlank(
      BubblePackageManager.ifBlank(requested, normalizeFileName(config.name)),
      'bubble_' + Date.now().toString());
  }

  private static deletePathBestEffort(path: string): void {
    try {
      if (BubblePackageManager.exists(path)) {
        BubblePackageManager.deleteTree(path);
      }
    } catch (error) {
      // 上游 runCatching 同样吞掉删除失败
    }
  }

  private static loadLocal(): BubblePackageEntry[] {
    const root: string = BubblePackageManager.rootDir();
    if (!BubblePackageManager.exists(root)) return [];
    const result: BubblePackageEntry[] = [];
    for (const name of BubblePackageManager.listNames(root)) {
      if (name.startsWith('.') || name === 'temp' || name === 'remote_cache'
        || name === BubblePackageManager.BUILTIN_DIR_NAME) {
        continue;
      }
      const dir: string = root + '/' + name;
      if (!BubblePackageManager.isDirectory(dir)) continue;
      const entry: BubblePackageEntry | null = BubblePackageManager.readEntry(dir);
      if (entry !== null) result.push(entry);
    }
    return result;
  }

  private static readEntry(dir: string): BubblePackageEntry | null {
    const root: string = BubblePackageManager.rootDir();
    BubblePackageManager.mkdirs(root);
    const parent: string = BubblePackageManager.canonicalize(root);
    const canonicalDir: string = BubblePackageManager.canonicalize(dir);
    if (BubblePackageManager.parentDir(canonicalDir) !== parent
      || BubblePackageManager.baseName(canonicalDir).startsWith('.')) {
      return null;
    }
    const file: string = canonicalDir + '/' + BubblePackageManager.PACKAGE_FILE_NAME;
    try {
      new AtomicTextFileStore(file).recoverInterruptedCommit();
      if (!BubblePackageManager.exists(file)) return null;
      const config: BubblePackageConfig = BubblePackageManager.readImportedConfig(file, canonicalDir);
      const dirName: string = BubblePackageManager.baseName(canonicalDir);
      const copy: BubblePackageConfig = BubblePackageManager.copyOf(config);
      copy.dirName = dirName;
      return new BubblePackageEntry(copy, BubblePackageSource.LOCAL, dirName, canonicalDir);
    } catch (error) {
      return null;
    }
  }

  private static normalizeConfig(config: BubblePackageConfig): BubblePackageConfig {
    const version: number = config.formatVersion > 0 ? config.formatVersion : 1;
    if (!(version >= 1 && version <= 2)) {
      throw new Error('unsupported bubble package version');
    }
    const size: number = Number.isFinite(config.sizeScale) ? config.sizeScale : 1;
    const resources: PackageResource[] = PackageResourcePolicy.normalize(config.resources ?? []);
    const next: BubblePackageConfig = BubblePackageManager.copyOf(config);
    next.name = BubblePackageManager.ifBlank(config.name.trim(), '段评气泡');
    next.svgTemplate = BubblePackageManager.ifBlank(config.svgTemplate, BubblePackageManager.defaultSvgTemplate());
    next.formatVersion = version;
    next.resources = resources;
    next.sizeScale = Math.min(BubblePackageManager.MAX_SIZE_SCALE, Math.max(BubblePackageManager.MIN_SIZE_SCALE, size));
    next.dayNormalColor = BubblePackageManager.normalizeColorOrBlank(config.dayNormalColor);
    next.dayEmphasisColor = BubblePackageManager.normalizeColorOrBlank(config.dayEmphasisColor);
    next.nightNormalColor = BubblePackageManager.normalizeColorOrBlank(config.nightNormalColor);
    next.nightEmphasisColor = BubblePackageManager.normalizeColorOrBlank(config.nightEmphasisColor);
    return next;
  }

  static normalizeStoredConfig(config: BubblePackageConfig): BubblePackageConfig {
    return BubblePackageManager.normalizeConfig(config);
  }

  private static normalizeColorOrBlank(value: string | null): string | null {
    const color: string = (value === null ? '' : value).trim();
    if (color.trim().length === 0) return null;
    return color.startsWith('#') ? color : '#' + color;
  }

  private static uniqueDirName(preferred: string): string {
    const clean: string = BubblePackageManager.ifBlank(normalizeFileName(preferred), 'bubble_' + Date.now().toString());
    if (!BubblePackageManager.exists(BubblePackageManager.localDir(clean))) return clean;
    for (let index: number = 2; index <= 999; index++) {
      const candidate: string = clean + '_' + index.toString();
      if (!BubblePackageManager.exists(BubblePackageManager.localDir(candidate))) return candidate;
    }
    return clean + '_' + Date.now().toString();
  }

  private static localDir(dirName: string): string {
    const root: string = BubblePackageManager.rootDir();
    BubblePackageManager.mkdirs(root);
    const parent: string = BubblePackageManager.canonicalize(root);
    const directory: string = BubblePackageManager.canonicalize(parent + '/' + dirName);
    if (BubblePackageManager.parentDir(directory) !== parent
      || BubblePackageManager.baseName(directory).startsWith('.')) {
      throw new Error('bubble directory escapes package root');
    }
    return directory;
  }

  private static defaultSvgTemplate(): string {
    const color: string = '${color}';
    const num: string = '${num}';
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">\n'
      + '  <path d="' + BubblePackageManager.DEFAULT_BUBBLE_PATH + '" fill="none" stroke="' + color
      + '" stroke-width="3.2" stroke-linejoin="round" stroke-linecap="round"/>\n'
      + '  <text x="32" y="32" dy=".35em" text-anchor="middle" font-family="sans-serif" font-size="15"'
      + ' font-weight="600" fill="' + color + '">' + num + '</text>\n'
      + '</svg>';
  }

  private static async withImportLock<T>(body: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = BubblePackageManager.importLock;
    let release: () => void = (): void => undefined;
    BubblePackageManager.importLock = new Promise<void>((resolve: () => void): void => {
      release = resolve;
    });
    await previous;
    try {
      return await body();
    } finally {
      release();
    }
  }

  private static copyOf(config: BubblePackageConfig): BubblePackageConfig {
    const copy: BubblePackageConfig = new BubblePackageConfig(config.name);
    copy.dirName = config.dirName;
    copy.svgTemplate = config.svgTemplate;
    copy.sizeScale = config.sizeScale;
    copy.dayNormalColor = config.dayNormalColor;
    copy.dayEmphasisColor = config.dayEmphasisColor;
    copy.nightNormalColor = config.nightNormalColor;
    copy.nightEmphasisColor = config.nightEmphasisColor;
    copy.updatedAt = config.updatedAt;
    copy.formatVersion = config.formatVersion;
    copy.resources = config.resources;
    return copy;
  }

  private static toJson(config: BubblePackageConfig): string {
    const resources: BubblePackageResourceJson[] = [];
    for (const resource of config.resources) {
      const item: BubblePackageResourceJson = {
        alias: resource.alias,
        path: resource.path,
        type: resource.type,
      };
      resources.push(item);
    }
    const value: BubblePackageConfigJson = {
      name: config.name,
      dirName: config.dirName,
      svgTemplate: config.svgTemplate,
      sizeScale: config.sizeScale,
      dayNormalColor: config.dayNormalColor,
      dayEmphasisColor: config.dayEmphasisColor,
      nightNormalColor: config.nightNormalColor,
      nightEmphasisColor: config.nightEmphasisColor,
      updatedAt: config.updatedAt,
      formatVersion: config.formatVersion,
      resources: resources,
    };
    return JSON.stringify(value);
  }

  private static fromJson(text: string): BubblePackageConfig {
    const raw: Record<string, Object> = JSON.parse(text) as Record<string, Object>;
    const config: BubblePackageConfig = new BubblePackageConfig(BubblePackageManager.asString(raw['name'], ''));
    config.dirName = BubblePackageManager.asString(raw['dirName'], '');
    config.svgTemplate = BubblePackageManager.asString(raw['svgTemplate'], '');
    config.sizeScale = BubblePackageManager.asNumber(raw['sizeScale'], 1);
    config.dayNormalColor = BubblePackageManager.asNullableString(raw['dayNormalColor']);
    config.dayEmphasisColor = BubblePackageManager.asNullableString(raw['dayEmphasisColor']);
    config.nightNormalColor = BubblePackageManager.asNullableString(raw['nightNormalColor']);
    config.nightEmphasisColor = BubblePackageManager.asNullableString(raw['nightEmphasisColor']);
    config.updatedAt = BubblePackageManager.asNumber(raw['updatedAt'], Date.now());
    config.formatVersion = BubblePackageManager.asNumber(raw['formatVersion'], 1);
    const resources: PackageResource[] = [];
    const list: Object[] = raw['resources'] as Object[];
    if (list !== undefined && list !== null) {
      for (const item of list) {
        const record: Record<string, Object> = item as Record<string, Object>;
        resources.push(new PackageResource(
          BubblePackageManager.asString(record['alias'], ''),
          BubblePackageManager.asString(record['path'], ''),
          BubblePackageManager.asString(record['type'], '')));
      }
    }
    config.resources = resources;
    return config;
  }

  private static asString(value: Object | undefined, fallback: string): string {
    return typeof value === 'string' ? value as string : fallback;
  }

  private static asNullableString(value: Object | undefined): string | null {
    return typeof value === 'string' ? value as string : null;
  }

  private static asNumber(value: Object | undefined, fallback: number): number {
    return typeof value === 'number' ? value as number : fallback;
  }

  private static ifBlank(value: string, fallback: string): string {
    return value.trim().length === 0 ? fallback : value;
  }

  private static mkdirs(path: string): boolean {
    if (BubblePackageManager.exists(path)) return BubblePackageManager.isDirectory(path);
    const parent: string = BubblePackageManager.parentDir(path);
    if (parent.length > 0 && parent !== path && !BubblePackageManager.exists(parent)) {
      BubblePackageManager.mkdirs(parent);
    }
    try {
      fs.mkdirSync(path);
    } catch (error) {
      return BubblePackageManager.isDirectory(path);
    }
    return true;
  }

  private static listNames(dir: string): string[] {
    try {
      return fs.listFileSync(dir);
    } catch (error) {
      return [];
    }
  }

  private static listDirectories(dir: string): string[] {
    const result: string[] = [];
    for (const name of BubblePackageManager.listNames(dir)) {
      const child: string = dir + '/' + name;
      if (BubblePackageManager.isDirectory(child)) result.push(child);
    }
    return result;
  }

  private static exists(path: string): boolean {
    return fs.accessSync(path);
  }

  private static isFile(path: string): boolean {
    try {
      return BubblePackageManager.exists(path) && fs.statSync(path).isFile();
    } catch (error) {
      return false;
    }
  }

  private static isDirectory(path: string): boolean {
    try {
      return BubblePackageManager.exists(path) && fs.statSync(path).isDirectory();
    } catch (error) {
      return false;
    }
  }

  private static readText(path: string): string {
    return fs.readTextSync(path);
  }

  private static writeText(path: string, text: string): void {
    BubblePackageManager.mkdirs(BubblePackageManager.parentDir(path));
    const handle: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(handle.fd, text);
    } finally {
      fs.closeSync(handle);
    }
  }

  private static writeBytes(path: string, bytes: Uint8Array): void {
    BubblePackageManager.mkdirs(BubblePackageManager.parentDir(path));
    const handle: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(handle.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
    } finally {
      fs.closeSync(handle);
    }
  }

  private static copyTree(source: string, target: string, overwrite: boolean): boolean {
    if (!BubblePackageManager.mkdirs(target)) {
      if (!BubblePackageManager.isDirectory(target)) return false;
    }
    for (const name of BubblePackageManager.listNames(source)) {
      const sourceChild: string = source + '/' + name;
      const targetChild: string = target + '/' + name;
      if (BubblePackageManager.isDirectory(sourceChild)) {
        if (BubblePackageManager.exists(targetChild) && !BubblePackageManager.isDirectory(targetChild)) {
          if (!overwrite) return false;
          BubblePackageManager.deleteTree(targetChild);
        }
        if (!BubblePackageManager.copyTree(sourceChild, targetChild, overwrite)) return false;
      } else {
        if (BubblePackageManager.exists(targetChild) && !overwrite) return false;
        const data: Uint8Array = BubblePackageManager.readAll(sourceChild);
        BubblePackageManager.writeBytes(targetChild, data);
      }
    }
    return true;
  }

  private static copyFile(source: string, target: string): void {
    BubblePackageManager.writeBytes(target, BubblePackageManager.readAll(source));
  }

  private static readAll(path: string): Uint8Array {
    const size: number = fs.statSync(path).size;
    if (size <= 0) return new Uint8Array(0);
    const handle: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const target: Uint8Array = new Uint8Array(size);
      let read: number = 0;
      while (read < size) {
        const chunk: ArrayBuffer = new ArrayBuffer(size - read);
        const count: number = fs.readSync(handle.fd, chunk, { offset: read, length: size - read });
        if (count <= 0) break;
        target.set(new Uint8Array(chunk, 0, count), read);
        read += count;
      }
      return target.subarray(0, read);
    } finally {
      fs.closeSync(handle);
    }
  }

  private static deleteTree(path: string): void {
    if (!BubblePackageManager.exists(path)) return;
    if (BubblePackageManager.isDirectory(path)) {
      for (const name of BubblePackageManager.listNames(path)) {
        BubblePackageManager.deleteTree(path + '/' + name);
      }
      try {
        fs.rmdirSync(path);
      } catch (error) {
        return;
      }
      return;
    }
    try {
      fs.unlinkSync(path);
    } catch (error) {
      // 已不存在时与上游 deleteRecursively 的 best-effort 一致
    }
  }

  private static zipStoreOnly(sourceDir: string, zipPath: string): boolean {
    const names: string[] = [];
    const collect = (dir: string, prefix: string): void => {
      for (const name of BubblePackageManager.listNames(dir)) {
        const child: string = dir + '/' + name;
        const relative: string = prefix.length === 0 ? name : prefix + '/' + name;
        if (BubblePackageManager.isDirectory(child)) {
          collect(child, relative + '/');
        } else {
          names.push(relative);
        }
      }
    };
    collect(sourceDir, '');
    if (names.length === 0) return false;
    const locals: Uint8Array[] = [];
    const centrals: Uint8Array[] = [];
    let offset: number = 0;
    for (const name of names) {
      const data: Uint8Array = BubblePackageManager.readAll(sourceDir + '/' + name);
      const nameBytes: Uint8Array = BubblePackageManager.encodeUtf8(name);
      const crc: number = crc32(data) >>> 0;
      const local: Uint8Array = new Uint8Array(30 + nameBytes.length);
      BubblePackageManager.writeU32(local, 0, 0x04034b50);
      BubblePackageManager.writeU16(local, 4, 20);
      BubblePackageManager.writeU16(local, 6, 0x0800);
      BubblePackageManager.writeU16(local, 8, 0);
      BubblePackageManager.writeU16(local, 10, 0);
      BubblePackageManager.writeU16(local, 12, 0);
      BubblePackageManager.writeU32(local, 14, crc);
      BubblePackageManager.writeU32(local, 18, data.length);
      BubblePackageManager.writeU32(local, 22, data.length);
      BubblePackageManager.writeU16(local, 26, nameBytes.length);
      BubblePackageManager.writeU16(local, 28, 0);
      local.set(nameBytes, 30);
      const central: Uint8Array = new Uint8Array(46 + nameBytes.length);
      BubblePackageManager.writeU32(central, 0, 0x02014b50);
      BubblePackageManager.writeU16(central, 4, 20);
      BubblePackageManager.writeU16(central, 6, 20);
      BubblePackageManager.writeU16(central, 8, 0x0800);
      BubblePackageManager.writeU16(central, 10, 0);
      BubblePackageManager.writeU16(central, 12, 0);
      BubblePackageManager.writeU16(central, 14, 0);
      BubblePackageManager.writeU32(central, 16, crc);
      BubblePackageManager.writeU32(central, 20, data.length);
      BubblePackageManager.writeU32(central, 24, data.length);
      BubblePackageManager.writeU16(central, 28, nameBytes.length);
      BubblePackageManager.writeU16(central, 30, 0);
      BubblePackageManager.writeU16(central, 32, 0);
      BubblePackageManager.writeU16(central, 34, 0);
      BubblePackageManager.writeU16(central, 36, 0);
      BubblePackageManager.writeU32(central, 38, 0);
      BubblePackageManager.writeU32(central, 42, offset);
      central.set(nameBytes, 46);
      locals.push(local);
      centrals.push(central);
      offset += local.length + data.length;
    }
    const centralSize: number = centrals.reduce((sum: number, item: Uint8Array): number => sum + item.length, 0);
    const eocd: Uint8Array = new Uint8Array(22);
    BubblePackageManager.writeU32(eocd, 0, 0x06054b50);
    BubblePackageManager.writeU16(eocd, 4, 0);
    BubblePackageManager.writeU16(eocd, 6, 0);
    BubblePackageManager.writeU16(eocd, 8, names.length);
    BubblePackageManager.writeU16(eocd, 10, names.length);
    BubblePackageManager.writeU32(eocd, 12, centralSize);
    BubblePackageManager.writeU32(eocd, 16, offset);
    BubblePackageManager.writeU16(eocd, 20, 0);
    const handle: fs.File = fs.openSync(zipPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      offset = 0;
      for (let index: number = 0; index < locals.length; index++) {
        fs.writeSync(handle.fd, BubblePackageManager.toArrayBuffer(locals[index]));
        fs.writeSync(handle.fd, BubblePackageManager.toArrayBuffer(BubblePackageManager.readAll(sourceDir + '/' + names[index])));
        offset += locals[index].length;
      }
      for (const central of centrals) {
        fs.writeSync(handle.fd, BubblePackageManager.toArrayBuffer(central));
      }
      fs.writeSync(handle.fd, BubblePackageManager.toArrayBuffer(eocd));
    } finally {
      fs.closeSync(handle);
    }
    return true;
  }

  private static toArrayBuffer(bytes: Uint8Array): ArrayBuffer {
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
  }

  private static writeU16(target: Uint8Array, offset: number, value: number): void {
    target[offset] = value & 0xff;
    target[offset + 1] = (value >>> 8) & 0xff;
  }

  private static writeU32(target: Uint8Array, offset: number, value: number): void {
    target[offset] = value & 0xff;
    target[offset + 1] = (value >>> 8) & 0xff;
    target[offset + 2] = (value >>> 16) & 0xff;
    target[offset + 3] = (value >>> 24) & 0xff;
  }

  private static encodeUtf8(value: string): Uint8Array {
    const bytes: number[] = [];
    for (let i: number = 0; i < value.length; i++) {
      let code: number = value.charCodeAt(i);
      if (code < 0x80) {
        bytes.push(code);
      } else if (code < 0x800) {
        bytes.push(0xc0 | (code >> 6), 0x80 | (code & 0x3f));
      } else {
        bytes.push(0xe0 | (code >> 12), 0x80 | ((code >> 6) & 0x3f), 0x80 | (code & 0x3f));
      }
    }
    return new Uint8Array(bytes);
  }

  private static parentDir(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index <= 0 ? '/' : path.substring(0, index);
  }

  private static baseName(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index < 0 ? path : path.substring(index + 1);
  }

  private static canonicalize(path: string): string {
    const parts: string[] = path.split('/');
    const stack: string[] = [];
    for (const part of parts) {
      if (part.length === 0 || part === '.') continue;
      if (part === '..') {
        if (stack.length > 0) stack.pop();
        continue;
      }
      stack.push(part);
    }
    return '/' + stack.join('/');
  }
}
