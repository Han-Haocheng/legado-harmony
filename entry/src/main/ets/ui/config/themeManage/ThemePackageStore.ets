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
import { fileIo as fs } from '@kit.CoreFileKit';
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

/**
 * 超时错误的消息前缀。**刻意不用自定义 Error 子类**：本版 ArkTS 把「自定义 Error 子类实例传给
 * (reason: Error) => void」判成 arkts-no-structural-typing（2026-12-02 构建 :142:16 实测），
 * 所以超时用一条带固定前缀的普通 Error 表达，识别靠消息前缀，不靠 instanceof、也不靠结构形状。
 *
 * 有界的目的**不是掩盖错误**，而是保证 UI 永不无限挂起。设备现象（2026-12-02 21:29，树 055438e）：
 * 点「保存当前主题」后日志停在 phase=before-name，之后 5 分钟无后续 phase、无 phase=failed、
 * 无新 faultlog，窗口却仍可交互 —— 同步长阻塞会触发 THREAD_BLOCK_6S 并落 faultlog，抛异常会被
 * ThemeManageScreen 的 catch 打成 phase=failed；两者都没出现，形态只可能是「某个 await 的 Promise
 * 永不 settle」。加超时是为了把「无限挂起」变成「该步失败 + 一条 phase=<tag>.timeout」。
 */
const FS_STEP_TIMEOUT_PREFIX: string = 'fs 步骤超时：';

export class ThemePackageStore {
  /** 保存链路单步 fs 的有界上限（ms）：集中一处，点检时调大/调小只改这里 */
  static readonly SAVE_STEP_TIMEOUT_MS: number = 1500;
  /**
   * 整条保存链路的外层兜底（ms）。内层每步各自有界，正常情况下外层永不触发；
   * 它只挡「以后有人在链路里加了新的无界 await」这类回归，让 UI 侧永远拿得到结果。
   */
  static readonly SAVE_TOTAL_TIMEOUT_MS: number = 30000;

  private readonly filesDir: string;

  constructor(filesDir: string) {
    this.filesDir = filesDir;
  }

  /** 判定是否本类打出的超时错误：只认消息前缀，不做结构类型判断、不用 any/unknown */
  static isStepTimeout(error: Error): boolean {
    return error.message.indexOf(FS_STEP_TIMEOUT_PREFIX) === 0;
  }

  /**
   * 有界执行：把任何可能永不 settle 的 Promise 变成「最多等 ms」。
   * 超时抛带前缀的普通 Error，**不静默转成功** —— 由调用方决定该步失败后是中止还是降级。
   * 定时器在正常 settle 时清掉，避免链路长了以后堆 setTimeout 句柄。
   */
  static withTimeout<T>(task: Promise<T>, ms: number, tag: string): Promise<T> {
    return new Promise<T>((resolve: (value: T) => void, reject: (reason: Error) => void) => {
      let settled: boolean = false;
      const timer: number = setTimeout(() => {
        if (settled) {
          return;
        }
        settled = true;
        ThemePackageStore.trace(tag + '.timeout', 'ms=' + ms.toString());
        reject(new Error(FS_STEP_TIMEOUT_PREFIX + tag + ' 超过 ' + ms.toString() + 'ms 未返回'));
      }, ms);
      task.then((value: T): void => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timer);
        resolve(value);
      }, (error: Error): void => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timer);
        reject(error);
      });
    });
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

  // ---- 异步 fs（A1：UI 线程禁止同步 fs；utils/FileUtils.ets 是共享工具，不在本批改动范围）----

  private static parentOf(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index > 0 ? path.substring(0, index) : '';
  }

  /**
   * 存在性（异步 + 有界）。实现从 fs.access 换成 fs.stat，两条是**实际差异**：
   *  1 语义二义 vs 单义：access 的声明（本机 /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/
   *    @ohos.file.fs.d.ts:237-239）一边写 `@returns true=存在 / false=不存在`，一边又把
   *    13900002（No such file）列进 `@throws` —— 同一个「不存在」既可 resolve 也可 reject，
   *    走哪支由运行时版本决定；stat 只有一条路：不存在必然抛 13900002（同文件 :3166），
   *    于是「resolve 就一定存在」成立，捕获到的异常才真正代表「不是正常存在」。
   *  2 信息量：access 只答「存在且可访问」，stat 还能用 Stat.isDirectory() 区分目录/文件；
   *    保存链路两头都要判（saved_themes/theme_* 是目录，asset 源与 manifest 是文件）。
   *  3 有界：换 API 不等于好了 —— 设备上「不 settle」可能落在任何一个 fs 原语上，
   *    所以这里**统一套 withTimeout**，超时按「该步失败（此处降级为不存在）」继续。
   * 若判定 access 本身无问题（d.ts 也只给了签名与 @throws，**签名不足以判定 settle 行为**），
   * 仍切换的理由是 1+2；挂起靠超时兜，不指望换原语治挂起。
   */
  private static async pathExists(path: string, tag: string): Promise<boolean> {
    try {
      await ThemePackageStore.withTimeout(fs.stat(path), ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag);
      return true;
    } catch (error) {
      if (ThemePackageStore.isStepTimeout(error as Error)) {
        ThemePackageStore.trace(tag + '.degraded', 'path=' + path + ' 该步按「不存在」继续（不冒充成功）');
      }
      // 不存在 / 无权限 / 超时：都按「没有」处理（与 FileUtils.exist 同义）
      return false;
    }
  }

  /** 建目录（有界）。已存在视为成功；**超时不算成功**（目录是否真建出来未知，继续写会出半截包） */
  private static async mkdirs(path: string, tag: string = 'mkdir'): Promise<void> {
    try {
      await ThemePackageStore.withTimeout(fs.mkdir(path, true), ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag);
    } catch (error) {
      if (ThemePackageStore.isStepTimeout(error as Error)) {
        throw new Error('建目录超时（' + tag + '）：' + path);
      }
      // 已存在（含并发创建）视为成功，与上游 file.exists() 判定一致
    }
  }

  /**
   * 有界递归删目录（回滚用）。返回是否删干净；任何一步失败只返回 false，**不抛**
   * —— 回滚失败不能掩盖真正的保存错误，但会通过 phase=rollback ok=false 暴露出来。
   */
  private static async removeTree(path: string, tag: string): Promise<boolean> {
    let ok: boolean = true;
    try {
      const names: string[] = await ThemePackageStore.withTimeout(fs.listFile(path),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag + '.list');
      for (let i: number = 0; i < names.length; i++) {
        const child: string = path + '/' + names[i];
        let isDir: boolean = false;
        try {
          const info: fs.Stat = await ThemePackageStore.withTimeout(fs.stat(child),
            ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag + '.stat');
          isDir = info.isDirectory();
        } catch (error) {
          ok = false;
          continue;
        }
        if (isDir) {
          const childOk: boolean = await ThemePackageStore.removeTree(child, tag);
          ok = ok && childOk;
        } else {
          try {
            await ThemePackageStore.withTimeout(fs.unlink(child),
              ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag + '.unlink');
          } catch (error) {
            ok = false;
          }
        }
      }
      await ThemePackageStore.withTimeout(fs.rmdir(path),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag + '.rmdir');
    } catch (error) {
      ok = false;
    }
    return ok;
  }

  /** 单次拷贝（有界）；超时按失败抛出，不返回半截结果 */
  private static async copyFileBounded(src: string, target: string, tag: string): Promise<void> {
    try {
      await ThemePackageStore.withTimeout(fs.copyFile(src, target),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, tag);
    } catch (error) {
      if (ThemePackageStore.isStepTimeout(error as Error)) {
        throw new Error('拷贝超时（' + tag + '）：' + src);
      }
      throw new Error('拷贝失败（' + tag + '）：' + src + ' ' + (error as Error).message);
    }
  }

  /** 原子拷贝：先写 .tmp 再 rename，失败退回直接覆盖（对齐 FileUtils.copyFileAtomic 的语义） */
  private static async copyFileAtomic(src: string, target: string): Promise<void> {
    const parent: string = ThemePackageStore.parentOf(target);
    if (parent.length > 0) {
      await ThemePackageStore.mkdirs(parent, 'copy.mkdir');
    }
    const tmp: string = target + '.tmp';
    await ThemePackageStore.copyFileBounded(src, tmp, 'copyFile');
    try {
      await ThemePackageStore.withTimeout(fs.rename(tmp, target),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'copy.rename');
    } catch (error) {
      if (ThemePackageStore.isStepTimeout(error as Error)) {
        // rename 可能已生效也可能没有：不猜，直接按失败中止，避免写出半截包
        throw new Error('改名超时（copy.rename）：' + target);
      }
      await ThemePackageStore.copyFileBounded(tmp, target, 'copyFile.fallback');
      try {
        await ThemePackageStore.withTimeout(fs.unlink(tmp), ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'copy.unlink');
      } catch (unlinkError) {
        ThemePackageStore.trace('copy.unlink.failed', tmp + ' ' + (unlinkError as Error).message);
      }
    }
  }

  /** 打开临时文件（有界） */
  private static async openBounded(path: string): Promise<fs.File> {
    try {
      return await ThemePackageStore.withTimeout(
        fs.open(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'manifest.open');
    } catch (error) {
      throw new Error('打开临时文件失败：' + path + ' ' + (error as Error).message);
    }
  }

  /** 原子写文本：.tmp + rename（对齐 FileUtils.writeTextAtomic），每一步都有界 */
  private static async writeTextAtomic(path: string, text: string): Promise<void> {
    const parent: string = ThemePackageStore.parentOf(path);
    if (parent.length > 0) {
      await ThemePackageStore.mkdirs(parent, 'write.mkdir');
    }
    const tmp: string = path + '.tmp';
    const file: fs.File = await ThemePackageStore.openBounded(tmp);
    try {
      await ThemePackageStore.withTimeout(fs.write(file.fd, text),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'manifest.write');
    } catch (error) {
      throw new Error('写临时文件失败：' + tmp + ' ' + (error as Error).message);
    } finally {
      try {
        await ThemePackageStore.withTimeout(fs.close(file),
          ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'manifest.close');
      } catch (closeError) {
        // 关闭超时/失败不覆盖上面的失败原因，也不当成功：只记一条
        ThemePackageStore.trace('manifest.close.failed', tmp + ' ' + (closeError as Error).message);
      }
    }
    try {
      await ThemePackageStore.withTimeout(fs.rename(tmp, path),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'manifest.rename');
    } catch (error) {
      throw new Error('清单落地失败：' + path + ' ' + (error as Error).message);
    }
  }

  /**
   * 目录名撞车时取唯一显示名（上游 ThemePackageManager.uniqueSavedThemeName 的异步版）。
   * 上游那个静态方法要求注入**同步** exists 回调，没法在里面 await，所以这里按同一命名规则
   * 重写一遍循环（「 2」「 3」…），语义与 ThemePackageManager.ets:89-97 逐行对应。
   * 为什么不直接调上游：调用点必须在 UI 线程之外等待，回调用同步 fs 正是 A1 的卡点。
   */
  async uniqueName(displayName: string): Promise<string> {
    const wanted: string = displayName.trim().length === 0 ? '未命名主题' : displayName.trim();
    const firstDir: string = ThemePackageManager.savedThemeDirName(wanted);
    const firstPath: string = this.absDir(firstDir);
    ThemePackageStore.trace('name.check', 'path=' + firstPath);
    if (!(await ThemePackageStore.pathExists(firstPath, 'name.check'))) {
      ThemePackageStore.trace('name.result', 'value=free dir=' + firstDir);
      return wanted;
    }
    let index: number = 2;
    let candidateDir: string = ThemePackageManager.savedThemeDirName(wanted + ' ' + index);
    ThemePackageStore.trace('name.check', 'path=' + this.absDir(candidateDir));
    while (await ThemePackageStore.pathExists(this.absDir(candidateDir), 'name.check')) {
      index += 1;
      candidateDir = ThemePackageManager.savedThemeDirName(wanted + ' ' + index);
      ThemePackageStore.trace('name.check', 'path=' + this.absDir(candidateDir));
    }
    ThemePackageStore.trace('name.result', 'value=free dir=' + candidateDir + ' index=' + index.toString());
    return wanted + ' ' + index;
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
      // 保存用的暂存目录（<正式名>_<nonce>.tmp）不算主题：正常失败会被 rollback 删掉，
      // 进程被杀这类极端残留一律过滤，避免「空目录被计成已保存主题」
      if (dirName.endsWith('.tmp')) {
        continue;
      }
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

  private async writeManifestAsync(dirName: string, manifest: ThemePackageManifest): Promise<void> {
    const dirPath: string = this.absDir(dirName);
    await ThemePackageStore.mkdirs(dirPath, 'manifest.mkdir');
    await ThemePackageStore.writeTextAtomic(FileUtils.getPath(dirPath, [ThemePackageConstants.MANIFEST_PATH]),
      manifest.toJson());
  }

  private writeManifest(dirName: string, manifest: ThemePackageManifest): void {
    const dirPath: string = this.absDir(dirName);
    FileUtils.createFolderIfNotExist(dirPath);
    FileUtils.writeTextAtomic(FileUtils.getPath(dirPath, [ThemePackageConstants.MANIFEST_PATH]), manifest.toJson());
  }

  /**
   * 上游 AssetSource.legacyAssetKey 的对照表（ThemePackageManager.kt:1152-1172）。
   * 本端 AssetSource 只有 key/sourcePath/entryBase 三个字段，且 help/config/** 不在本批写域，
   * 所以这张表只能在这里镜像一份；用错会让「有没有内嵌兜底」判反。
   */
  private static legacyAssetKeyOf(key: string): string {
    switch (key) {
      case ThemePackageConstants.ASSET_BACKGROUND_LIGHT: return 'bgImageLight';
      case ThemePackageConstants.ASSET_BACKGROUND_DARK: return 'bgImageDark';
      case ThemePackageConstants.ASSET_CONTAINER_LARGE_LIGHT: return 'largeContainerBackgroundImageLight';
      case ThemePackageConstants.ASSET_CONTAINER_LARGE_DARK: return 'largeContainerBackgroundImageDark';
      case ThemePackageConstants.ASSET_CONTAINER_ITEM_LIGHT: return 'itemBackgroundImageLight';
      case ThemePackageConstants.ASSET_CONTAINER_ITEM_DARK: return 'itemBackgroundImageDark';
      case ThemePackageConstants.ASSET_NAV_HOME: return 'navIconHome';
      case ThemePackageConstants.ASSET_NAV_BOOKSHELF: return 'navIconBookshelf';
      case ThemePackageConstants.ASSET_NAV_EXPLORE: return 'navIconExplore';
      case ThemePackageConstants.ASSET_NAV_RSS: return 'navIconRss';
      case ThemePackageConstants.ASSET_NAV_MY: return 'navIconMy';
      case ThemePackageConstants.ASSET_NAV_HOME_SELECTED: return 'navIconHomeSelected';
      case ThemePackageConstants.ASSET_NAV_BOOKSHELF_SELECTED: return 'navIconBookshelfSelected';
      case ThemePackageConstants.ASSET_NAV_EXPLORE_SELECTED: return 'navIconExploreSelected';
      case ThemePackageConstants.ASSET_NAV_RSS_SELECTED: return 'navIconRssSelected';
      case ThemePackageConstants.ASSET_NAV_MY_SELECTED: return 'navIconMySelected';
      case ThemePackageConstants.ASSET_FONT: return 'appFontPath';
      default: return key;
    }
  }

  /**
   * 保存当前主题（上游 ThemeManageViewModel.saveCurrentTheme → ThemePackageManager.saveTheme）：
   * config 走 toSavedConfig（剥离图片/图标路径但保留图集选择），资源按 assetSources 复制进 assets/**，
   * manifest.assets 记「key → 相对路径」，重启后靠 savedThemeData 回填绝对路径。
   */
  /**
   * 保存当前主题（A1：设备上点击即 appfreeze，改成分阶段 + 让出主线程 + 逐步日志）。
   *
   * 设备证据（2026-12-02，树 51a3c60）：3 份 THREAD_BLOCK_6S，主线程停在
   * deamon_io_waiter.cpp HandleFileDescriptorEvent，且 files/saved_themes 下没有产出的文件。
   * 由此得出两条：① 卡点在 fs 探测/拷贝，不是纯内存计算；② manifest 是**最后**写的，
   * 所以「目录建了但文件 0」符合「第一个 asset 的 fs 调用就没回来」。
   * 三条改动（都保留日志，便于点检复跑定位）：
   *   a. 源路径**不按 scheme 放宽**（2026-12-02 Lead 裁决）：URI 与沙箱绝对路径走同一条
   *      「尝试拷贝 → 失败查内嵌兜底 → 无兜底中断保存」判定，依据上游 :514-530 对两者同等处理；
   *      URI 走 FileAccessFramework 可能不返回，由每步 1.5s 有界超时兜住，超时按读取失败处理，
   *      最终报「无法读取主题资源: <path>」让整次保存失败，不再静默跳过写出缺资源的主题；
   *   b. 每个 asset 之间 await 一次 setTimeout(0)，把 N 次同步拷贝切成 N 个短块，避免累计超 6s 触发冻结；
   *   c. 入口记「开始/已有目录/目录建好/每个 asset/清单写完」，卡在哪一段下次日志直接读得出；
   *   d. 写的是 <正式名>_<nonce>.tmp 暂存目录，成功后 rename 转正、失败只删暂存（phase=rollback）。
   */
  async saveCurrent(displayName: string, data: ThemeExportData): Promise<SavedThemeEntry> {
    const started: number = Date.now();
    // A1 语句级探针：每条 phase 之间只隔一小段同步代码，卡在哪一步下次日志直接读得出。
    // step 同时是失败时的定位字段：任何一步抛（含 fs 超时）都会打成 phase=failed step=<step>。
    let step: string = 'enter';
    // 本次新建的暂存目录（回滚只认它，绝不碰正式目录）
    let tempDirName: string = '';
    let tempPath: string = '';
    let tempCreated: boolean = false;
    ThemePackageStore.trace('enter', 'name=' + displayName);
    try {
      step = 'before-name';
      ThemePackageStore.trace('before-name', '');
      const unique: string = await this.uniqueName(displayName);
      ThemePackageStore.trace('after-name', 'unique=' + unique + ' ms=' + (Date.now() - started).toString());
      step = 'dir-name';
      const finalDirName: string = ThemePackageManager.savedThemeDirName(unique);
      const finalPath: string = this.absDir(finalDirName);
      step = 'dir.exists';
      if (await ThemePackageStore.pathExists(finalPath, 'dir.exists')) {
        throw new Error('同名主题已存在：' + unique);
      }
      // 上游 :352-388 saveThemeFolder：先写 <正式名>_<uuid>.tmp 暂存目录，清单落盘后再 renameTo 正式目录，
      // 失败只删暂存（:384-387）。因此失败后磁盘状态与保存前一致，不会留下被列表当主题的空目录。
      step = 'mkdir';
      const nonce: string = Date.now().toString() + '_' + Math.trunc(Math.random() * 1000000).toString();
      tempDirName = finalDirName + '_' + nonce + '.tmp';
      tempPath = this.absDir(tempDirName);
      await ThemePackageStore.mkdirs(tempPath, 'mkdir');
      tempCreated = true;
      ThemePackageStore.trace('mkdir', 'tmp=' + tempPath + ' ms=' + (Date.now() - started).toString());
      await ThemePackageStore.yieldToUi();
      const manifest: ThemePackageManifest = new ThemePackageManifest();
      manifest.formatVersion = ThemePackageConstants.FORMAT_VERSION;
      manifest.name = unique;
      manifest.config = ThemePackageManager.toSavedConfig(data);
      step = 'sources';
      const sources: AssetSource[] = ThemePackageManager.assetSources(data);
      ThemePackageStore.trace('sources', 'count=' + sources.length.toString()
        + ' ms=' + (Date.now() - started).toString());
      for (let i: number = 0; i < sources.length; i++) {
        const source: AssetSource = sources[i];
        const path: string | null = source.sourcePath;
        step = 'asset#' + i.toString();
        if (path === null || path.trim().length === 0) {
          continue;
        }
        // 上游 :514-530 只分「源路径非空」与「拷贝成功/失败」两种，不按 scheme 区别对待：
        // URI 源（file: / content:）与沙箱绝对路径走**同一条**判定（Lead 2026-12-02 裁决）。
        const relative: string = source.entryBase + '.'
          + ThemePackageManager.sourceExtension(path, source.key);
        const target: string = ThemePackageManager.resolvePackageFile(tempPath, relative);
        let copied: boolean = false;
        try {
          await ThemePackageStore.copyFileAtomic(path, target);
          copied = true;
        } catch (error) {
          // 读取失败探针：URI 打不开、源不存在、拷贝/改名超时都归这里，但仍要按下面的规则决定去留
          ThemePackageStore.trace('asset.read.failed', source.key + ' ' + path
            + ' e=' + (error as Error).message);
        }
        if (!copied) {
          // 上游 :526-528：只有 config.assets 里该资源有内嵌兜底时才允许跳过，否则中断整次保存
          const legacyKey: string = ThemePackageStore.legacyAssetKeyOf(source.key);
          let embedded: string = '';
          if (data.assets !== null) {
            const raw: string | undefined = data.assets.get(legacyKey);
            if (raw !== undefined) {
              embedded = raw;
            }
          }
          if (embedded.trim().length === 0) {
            throw new Error('无法读取主题资源: ' + path);
          }
          ThemePackageStore.trace('asset.embed.fallback', source.key + ' ' + path);
          continue;
        }
        manifest.assets.set(source.key, relative);
        ThemePackageStore.trace('asset', '#' + i.toString() + ' ' + source.key
          + ' ms=' + (Date.now() - started).toString());
        // b. 每拷一个就让出主线程，避免连续 IO 累计到冻结阈值
        await ThemePackageStore.yieldToUi();
      }
      step = 'manifest';
      await this.writeManifestAsync(tempDirName, manifest);
      ThemePackageStore.trace('manifest', tempPath + '/manifest.json assets='
        + manifest.assets.size.toString() + ' totalMs=' + (Date.now() - started).toString());
      // 上游 :375-381：正式目录已存在则先删（上面已校验不存在，这里只防并发），再原子改名
      step = 'rename';
      await ThemePackageStore.withTimeout(fs.rename(tempPath, finalPath),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'rename.tmp2final');
      tempCreated = false;
      ThemePackageStore.trace('rename', finalPath + ' ms=' + (Date.now() - started).toString());
      return new SavedThemeEntry(finalDirName, finalPath, unique, manifest, false);
    } catch (error) {
      // 回滚：只删本次新建的暂存目录（对齐上游 :384-387 的 tempRoot.deleteRecursively()）。
      // 正式目录名在保存前已校验不存在，所以这里绝不会误删已存在的同名主题。
      if (tempCreated && tempPath.length > 0) {
        const cleaned: boolean = await ThemePackageStore.removeTree(tempPath, 'rollback');
        ThemePackageStore.trace('rollback', 'dir=' + tempPath + ' ok=' + (cleaned ? 'true' : 'false'));
      }
      // 不许「假成功」：任一步失败（含 fs 超时、asset 拷贝超时、清单落地失败）都从这里往上抛，
      // 上游 ThemeManageScreen 会打第二条 phase=failed 并 toast，不会写出半截 manifest 当成功。
      ThemePackageStore.trace('failed', 'step=' + step + ' e=' + (error as Error).message);
      throw new Error('保存链路失败（step=' + step + '）：' + (error as Error).message);
    }
  }

  /** 日志（hilog 可 grep 'ThemeManage:save'）：阶段名 + 附注，点检复跑后按最后一条定位 */
  static trace(phase: string, detail: string): void {
    console.info('[ThemeManage:save] phase=' + phase + ' ' + detail);
  }

  /** 让出主线程一个事件循环：setTimeout(0) 之后 UI 可以绘制/响应一次 */
  static yieldToUi(): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(resolve, 0);
    });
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
  async rename(dirName: string, newName: string): Promise<string> {
    const manifest: ThemePackageManifest | null = this.manifestOf(dirName);
    if (manifest === null) {
      throw new Error('主题清单损坏，无法改名');
    }
    const unique: string = await this.uniqueName(newName);
    const targetDirName: string = ThemePackageManager.savedThemeDirName(unique);
    manifest.name = unique;
    const source: string = this.absDir(dirName);
    const target: string = this.absDir(targetDirName);
    await this.writeManifestAsync(dirName, manifest);
    if (targetDirName === dirName) {
      return dirName;
    }
    try {
      // 与保存链路同病同治：fs 步骤一律有界（rename 不属于 save 路径，但同样是「不 settle 就没救」）
      await ThemePackageStore.withTimeout(fs.rename(source, target),
        ThemePackageStore.SAVE_STEP_TIMEOUT_MS, 'rename.dir');
    } catch (error) {
      throw new Error('改名失败：目录移动被拒绝（' + (error as Error).message + '）');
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
      const unique: string = await this.uniqueName(rawName);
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
  async importLegacy(filePath: string): Promise<SavedThemeEntry> {
    const text: string = FileUtils.readText(filePath);
    const baseName: string = FileUtils.getName(filePath);
    const dot: number = baseName.lastIndexOf('.');
    const displayName: string = dot > 0 ? baseName.substring(0, dot) : baseName;
    const unique: string = await this.uniqueName(displayName);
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
  async migrateLegacy(): Promise<LegacyMigrationOutcome> {
    const outcome: LegacyMigrationOutcome = new LegacyMigrationOutcome();
    const files: string[] = this.legacyFiles();
    for (let i: number = 0; i < files.length; i++) {
      const file: string = files[i];
      try {
        await this.importLegacy(file);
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

  /** 当前主题快照（导出/保存都用它）：仓库 exportCurrent 的 116 字段（null 省略，本次态 104 键） */
  static cloneForSave(data: ThemeExportData): ThemeExportData {
    return ThemeExportDataJson.clone(data);
  }
}
