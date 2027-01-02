import { fileIo as fs } from '@kit.CoreFileKit';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { DefaultData } from '../../help/DefaultData';
import { FileUtils } from '../../utils/FileUtils';
import { ZipUtils } from '../../utils/ZipUtils';
import { fontDir as fontLoaderFontDir } from '../../help/FontLoader';

/**
 * 上游 data/repository/ReadStyleRepository.kt（395 行）—— 排版配置的文件层。
 *
 * 已 1:1 落地：configFilePath / shareConfigFilePath / readConfigs / readShareConfig / save /
 * getAllPicBgStr / saveBackgroundImage / clearBgAndCache / export / exportStyles /
 * importStylesIfBundle / importConfig（上游方法名 import 是 ArkTS 关键字，改名见下）。
 *
 * 形状映射：
 *   - 构造参数：上游 (highlightRuleRepository) + appCtx.filesDir / externalFiles / externalCache。
 *     本端改为 (filesDir, externalFilesDir, externalCacheDir) 显式注入；highlightRuleRepository 缺失见 TODO。
 *   - File → 路径字符串 + utils/FileUtils；ZipOutputStream/ZipInputStream → utils/ZipUtils（zlib 无多条目 API，
 *     故多条目场景统一走「暂存目录 → compressFile」）。
 *   - GSON → JSON.parse/stringify + ReadBookConfig.normalize（与 data/AppConfigStoreDaoImpl 同一口径）。
 *   - 方法名 import 是 TypeScript/ArkTS 关键字，无法作为方法名，改叫 importConfig（调用点 1:1 对位）。
 *
 * TODO(缺 ReadStyleResolver.backgroundPath)：上游 addBackgroundFile 用 ReadStyleResolver 解析三份背景的
 *   实际路径（0 白天 / 1 夜间 / 2 EInk）。本端没有该类，这里只处理「type == 2（图片）」这一支，
 *   直接拿 bgStr 当路径；type 0（颜色）/ 1（assets）返回 null（不导出），见 private resolveBackgroundPath。
 * TODO(缺 HighlightRuleAssetTransfer)：上游导出前把高亮规则引用的背景图/字体转存进包里（prepareExport），
 *   导入时还原（restoreImport）。本端没有该类，**带高亮规则的样式导出/导入会显式抛错**（fail-closed），
 *   避免产出「规则还在、资源没进包」的坏包。
 * TODO(缺 HighlightRuleRepository.saveForConfig + HighlightRule.copyWithNewId)：导入还原规则后要按样式名绑库，
 *   本端没有该仓储，同样 fail-closed。
 * TODO(缺 Android 相册面)：上游 export 里对 content:// 走 ContentResolver；鸿蒙侧相册选择返回的是
 *   file:// 或 datashare:// 路径，本端只处理可读的沙箱/文件路径，content 分支留 TODO。
 */

export class ReadStyleRepository {
  /** 上游 ReadBookConfig.configFileName（上游伴生常量，本端 ReadBookConfig 未收录，按上游字面值内联） */
  static readonly CONFIG_FILE_NAME: string = 'readConfig.json';
  /** 上游 ReadBookConfig.shareConfigFileName */
  static readonly SHARE_CONFIG_FILE_NAME: string = 'shareReadConfig.json';

  private readonly filesDir: string;
  private readonly externalFilesDir: string;
  private readonly externalCacheDir: string;

  constructor(filesDir: string, externalFilesDir: string = filesDir, externalCacheDir: string = '') {
    this.filesDir = filesDir;
    this.externalFilesDir = externalFilesDir;
    this.externalCacheDir = externalCacheDir.length > 0 ? externalCacheDir : filesDir + '/cache';
  }

  /** 上游 val configFilePath = FileUtils.getPath(appCtx.filesDir, ReadBookConfig.configFileName) */
  get configFilePath(): string {
    return FileUtils.getPath(this.filesDir, [ReadStyleRepository.CONFIG_FILE_NAME]);
  }

  /** 上游 val shareConfigFilePath = FileUtils.getPath(appCtx.filesDir, ReadBookConfig.shareConfigFileName) */
  get shareConfigFilePath(): string {
    return FileUtils.getPath(this.filesDir, [ReadStyleRepository.SHARE_CONFIG_FILE_NAME]);
  }

  /**
   * 上游 fun readConfigs(): List<Config>
   * 文件存在 → 解析并 normalize；文件缺失或解析失败 → 回落到 DefaultData.readConfigs（6 份预设），与上游一致。
   */
  async readConfigs(): Promise<ReadBookConfig[]> {
    if (FileUtils.exist(this.configFilePath)) {
      try {
        const raw: ReadBookConfig[] = JSON.parse(FileUtils.readText(this.configFilePath)) as ReadBookConfig[];
        return raw.map((item: ReadBookConfig) => ReadBookConfig.normalize(item));
      } catch (err) {
        // 上游 catch 后 AppLog 再回落（本端没有 AppLog 队列，直接回落；错误信息不带出去是为了不污染调用链）
      }
    }
    return DefaultData.readConfigs();
  }

  /** 上游 fun readShareConfig(fallbackConfig): Config（不存在/解析失败 → 传入回落值） */
  async readShareConfig(fallbackConfig: ReadBookConfig): Promise<ReadBookConfig> {
    if (!FileUtils.exist(this.shareConfigFilePath)) {
      return fallbackConfig;
    }
    try {
      return ReadBookConfig.normalize(JSON.parse(FileUtils.readText(this.shareConfigFilePath)) as ReadBookConfig);
    } catch (err) {
      return fallbackConfig;
    }
  }

  /** 上游 fun save(configs, shareConfig)：两条保存通道并发，必须原子写（FileUtils.writeTextAtomic） */
  async save(configs: ReadBookConfig[], shareConfig: ReadBookConfig): Promise<void> {
    FileUtils.writeTextAtomic(this.configFilePath, JSON.stringify(configs));
    FileUtils.writeTextAtomic(this.shareConfigFilePath, JSON.stringify(shareConfig));
  }

  /** 上游 fun getAllPicBgStr(configs)：图片型背景（bgType == 2）的取值，三种模式各查一次 */
  getAllPicBgStr(configs: ReadBookConfig[]): string[] {
    const list: string[] = [];
    for (let i: number = 0; i < configs.length; i++) {
      const config: ReadBookConfig = configs[i];
      if (config.bgType === 2) {
        list.push(config.bgStr);
      }
      if (config.bgTypeNight === 2) {
        list.push(config.bgStrNight);
      }
      if (config.bgTypeEInk === 2) {
        list.push(config.bgStrEInk);
      }
    }
    return list;
  }

  /**
   * 上游 fun saveBackgroundImage(inputStream: InputStream, displayName: String?): String
   * 文件名：displayName 的安全化名（空白兜底 read_bg.jpg）→ "<base>_<时间戳>.<ext>"；写失败即抛错。
   */
  saveBackgroundImage(bytes: Uint8Array, displayName: string | null): string {
    const bgDir: string = this.bgDir();
    FileUtils.createFolderIfNotExist(bgDir);
    const safeName: string = this.safeFileName(displayName, 'read_bg.jpg');
    const baseName: string = this.nameWithoutExtension(safeName).length > 0
      ? this.nameWithoutExtension(safeName) : 'read_bg';
    const extension: string = FileUtils.getExtension(safeName);
    const bgPath: string = FileUtils.getPath(bgDir, [baseName + '_' + Date.now() + '.' + extension]);
    // 同类缺陷：直接写目标，写到一半失败会留下半截图片、而调用方已经拿到这个路径。
    // 先写 .tmp-*，成功后 rename；失败只清临时文件，目标位置不产生坏图。
    const temp: string = ReadStyleRepository.tempPath(bgPath);
    if (!FileUtils.writeBytes(temp, bytes)) {
      FileUtils.delete(temp, true);
      throw new Error('save read background image failed');
    }
    if (!ReadStyleRepository.commitTemp(temp, bgPath)) {
      throw new Error('save read background image commit failed');
    }
    return bgPath;
  }

  /**
   * 上游 fun clearBgAndCache(configs)：删掉 bg 目录里没有被任何排版引用的文件，
   * 以及导入导出留下的缓存（readConfig 目录 / readConfig.zip）。
   */
  async clearBgAndCache(configs: ReadBookConfig[]): Promise<void> {
    const referenced: Set<string> = new Set<string>();
    for (let i: number = 0; i < configs.length; i++) {
      const config: ReadBookConfig = configs[i];
      for (let bgIndex: number = 0; bgIndex < 3; bgIndex++) {
        const path: string | null = this.resolveBackgroundPath(config, bgIndex);
        if (path !== null) {
          referenced.add(path);
        }
      }
    }
    const bgDir: string = this.bgDir();
    if (FileUtils.exist(bgDir)) {
      // 先移入同目录回收站、全部移成功才真删：中途失败把已移的移回，
      // 旧做法逐个 delete，删到一半失败会留下「配置还引用的图没了」的坏引用。
      const trash: string = ReadStyleRepository.trashDir(bgDir);
      const moved: string[] = [];
      let movedOk: boolean = true;
      try {
        fs.mkdirSync(trash, true);
      } catch (err) {
        movedOk = false;
      }
      const names: string[] = FileUtils.exist(bgDir) ? fs.listFileSync(bgDir) : [];
      if (movedOk) {
        for (let i: number = 0; i < names.length; i++) {
          const child: string = FileUtils.getPath(bgDir, [names[i]]);
          if (referenced.has(child) || names[i].startsWith('.trash-')) {
            continue;
          }
          try {
            fs.moveFileSync(child, FileUtils.getPath(trash, [names[i]]));
            moved.push(names[i]);
          } catch (err) {
            movedOk = false;
            break;
          }
        }
      }
      if (movedOk) {
        for (let i: number = 0; i < moved.length; i++) {
          FileUtils.delete(FileUtils.getPath(trash, [moved[i]]), false);
        }
        FileUtils.delete(trash, true);
      } else {
        for (let i: number = 0; i < moved.length; i++) {
          try {
            fs.moveFileSync(FileUtils.getPath(trash, [moved[i]]), FileUtils.getPath(bgDir, [moved[i]]));
          } catch (err) {
            // 移回失败：文件仍在 .trash-* 里（不是坏引用，配置指向的原路径没了才算），记日志
          }
        }
        FileUtils.delete(trash, true);
      }
    }
    FileUtils.delete(this.importDir(), true);
    FileUtils.delete(FileUtils.getPath(this.externalCacheDir, ['readConfig.zip']), true);
  }

  /**
   * 上游 fun export(config): ByteArray —— 把一份样式打成「单样式包」：
   * 三份背景 + 两款字体 + 高亮规则资产 + config.json，一起压成 readConfig.zip 后返回字节。
   */
  async export(config: ReadBookConfig): Promise<Uint8Array> {
    if (config.highlightRules.length > 0) {
      throw new Error('ReadStyleRepository.export: 该样式带高亮规则，需要 HighlightRuleAssetTransfer（本端未移植），拒绝导出缺资源的包');
    }
    const exportDir: string = this.exportDir();
    FileUtils.delete(exportDir, true);
    FileUtils.createFolderIfNotExist(exportDir);
    const exportFiles: string[] = [];
    let exportConfig: ReadBookConfig = ReadBookConfig.copyOf(config);

    for (let bgIndex: number = 0; bgIndex < 3; bgIndex++) {
      exportConfig = this.addBackgroundFile(exportDir, exportConfig, bgIndex, exportFiles);
    }
    const textFont: string = this.addAssetFile(exportDir, exportConfig.textFont, exportFiles);
    const titleFont: string = this.addAssetFile(exportDir, exportConfig.titleFont, exportFiles);
    exportConfig.textFont = textFont;
    exportConfig.titleFont = titleFont;

    const configFile: string = FileUtils.getPath(exportDir, [ReadStyleRepository.CONFIG_FILE_NAME]);
    FileUtils.writeTextAtomic(configFile, JSON.stringify(exportConfig));
    exportFiles.push(configFile);

    const zipFilePath: string = this.singleZipPath();
    FileUtils.delete(zipFilePath, true);
    const zipped: boolean = await ZipUtils.zipFiles(exportFiles, zipFilePath);
    if (!zipped) {
      throw new Error('ReadStyleRepository.export: 打包失败');
    }
    const bytes: Uint8Array | null = FileUtils.readBytes(zipFilePath);
    if (bytes === null) {
      throw new Error('ReadStyleRepository.export: 读取压缩包失败');
    }
    return bytes;
  }

  /**
   * 上游 fun exportStyles(configs): ByteArray —— 外层 zip，每个条目是一份单样式包（格式与 export 一致），
   * 条目名 = 样式名清洗 + .zip，重名追加序号。export 的临时目录固定，所以必须串行逐份导出。
   */
  async exportStyles(configs: ReadBookConfig[]): Promise<Uint8Array> {
    const staging: string = this.exportStylesStagingDir();
    FileUtils.delete(staging, true);
    FileUtils.createFolderIfNotExist(staging);
    const usedNames: Set<string> = new Set<string>();
    try {
      for (let i: number = 0; i < configs.length; i++) {
        const entryName: string = this.styleZipEntryName(configs[i].name, usedNames);
        const inner: Uint8Array = await this.export(configs[i]);
        FileUtils.writeBytes(FileUtils.getPath(staging, [entryName]), inner);
      }
      const outerZipPath: string = FileUtils.getPath(this.externalCacheDir, ['readConfigs.zip']);
      // 先打到 .tmp-*，成功后再 rename 覆盖：失败时目标位置要么是旧包、要么不存在，
      // 不会留下「能拷走但缺后几份样式」的半个 zip。
      const outerZipTemp: string = ReadStyleRepository.tempPath(outerZipPath);
      FileUtils.delete(outerZipTemp, true);
      if (!await ZipUtils.zipFile(staging, outerZipTemp, null)) {
        FileUtils.delete(outerZipTemp, true);
        throw new Error('ReadStyleRepository.exportStyles: 外层打包失败');
      }
      if (!ReadStyleRepository.commitTemp(outerZipTemp, outerZipPath)) {
        throw new Error('ReadStyleRepository.exportStyles: 外层压缩包落位失败');
      }
      const bytes: Uint8Array | null = FileUtils.readBytes(outerZipPath);
      if (bytes === null) {
        throw new Error('ReadStyleRepository.exportStyles: 读取压缩包失败');
      }
      return bytes;
    } finally {
      FileUtils.delete(staging, true);
    }
  }

  /**
   * 上游 fun importStylesIfBundle(byteArray, prepareConfig = {it}): List<Config>?
   * 判定：顶层没有 config.json、条目全是 .zip → 批量包，逐份 importConfig 后返回；否则返回 null。
   */
  async importStylesIfBundle(bytes: Uint8Array, prepareConfig: (config: ReadBookConfig) => ReadBookConfig): Promise<ReadBookConfig[] | null> {
    const unzipDir: string = this.bundleStagingDir();
    FileUtils.delete(unzipDir, true);
    FileUtils.createFolderIfNotExist(unzipDir);
    const outerZipPath: string = FileUtils.getPath(this.externalCacheDir, ['readConfigs.zip']);
    FileUtils.delete(outerZipPath, true);
    if (!FileUtils.writeBytes(outerZipPath, bytes)) {
      throw new Error('ReadStyleRepository.importStylesIfBundle: 写入外层压缩包失败');
    }
    try {
      await ZipUtils.unZipToPath(outerZipPath, unzipDir);
      const entries: string[] = ZipUtils.listFilesRecursive(unzipDir);
      const zipEntries: string[] = [];
      for (let i: number = 0; i < entries.length; i++) {
        if (entries[i].toLowerCase().endsWith('.zip')) {
          zipEntries.push(entries[i]);
        }
      }
      if (zipEntries.length === 0) {
        return null;
      }
      zipEntries.sort();
      const configs: ReadBookConfig[] = [];
      for (let i: number = 0; i < zipEntries.length; i++) {
        const innerBytes: Uint8Array | null = FileUtils.readBytes(zipEntries[i]);
        if (innerBytes === null) {
          throw new Error('ReadStyleRepository.importStylesIfBundle: 读取内层包失败 ' + zipEntries[i]);
        }
        configs.push(await this.importConfig(innerBytes, prepareConfig));
      }
      return configs;
    } finally {
      FileUtils.delete(unzipDir, true);
    }
  }

  /**
   * 上游 fun import(byteArray, prepareConfig = {it}): Config —— 解 zip → 读 config.json →
   * prepareConfig → 字体/背景落地 → 高亮规则还原 → 预热颜色缓存。
   */
  async importConfig(bytes: Uint8Array, prepareConfig: (config: ReadBookConfig) => ReadBookConfig): Promise<ReadBookConfig> {
    const configZipPath: string = this.singleZipPath();
    FileUtils.delete(configZipPath, true);
    if (!FileUtils.writeBytes(configZipPath, bytes)) {
      throw new Error('ReadStyleRepository.importConfig: 写入压缩包失败');
    }
    const configDir: string = this.importDir();
    FileUtils.delete(configDir, true);
    FileUtils.createFolderIfNotExist(configDir);
    await ZipUtils.unZipToPath(configZipPath, configDir);

    const configFile: string = FileUtils.getPath(configDir, [ReadStyleRepository.CONFIG_FILE_NAME]);
    if (!FileUtils.exist(configFile)) {
      throw new Error('ReadStyleRepository.importConfig: 包内缺少 ' + ReadStyleRepository.CONFIG_FILE_NAME);
    }
    let config: ReadBookConfig = prepareConfig(
      ReadBookConfig.normalize(JSON.parse(FileUtils.readText(configFile)) as ReadBookConfig));

    if (config.highlightRules.length > 0) {
      throw new Error('ReadStyleRepository.importConfig: 包内带高亮规则，需要 HighlightRuleAssetTransfer.restoreImport + HighlightRuleRepository.saveForConfig（本端未移植）');
    }

    // 两阶段落地（背景/字体可能 5 个文件）：先登记要拷哪几份，全部拷成 .tmp-* 后再逐个 rename。
    // 旧做法边解析边直接拷进 bgDir/fontDir，第 3 份失败时前 2 份已经落地、config.json 却没写，
    // 留下「配置不引用但占着磁盘」的半成品。
    const copies: string[][] = [];
    config.textFont = this.importFont(configDir, config.textFont, copies);
    config.titleFont = this.importFont(configDir, config.titleFont, copies);
    config.bgStr = this.importBackground(configDir, config.bgType, config.bgStr, copies);
    config.bgStrNight = this.importBackground(configDir, config.bgTypeNight, config.bgStrNight, copies);
    config.bgStrEInk = this.importBackground(configDir, config.bgTypeEInk, config.bgStrEInk, copies);
    this.commitAssetCopies(copies);
    return config;
  }

  // ---- 内部：目录定位 --------------------------------------------------------

  // ---- 文件系统原子性辅助 ----------------------------------------------------

  /** 同目录临时名（同一卷内 rename 原子；跨卷退化为复制+删除，仍是「先写后换」） */
  private static tempPath(target: string): string {
    return target + '.tmp-' + Date.now();
  }

  /** 临时文件 rename 成目标；失败清临时文件并返回 false，目标保持原样 */
  private static commitTemp(temp: string, target: string): boolean {
    try {
      // moveFileSync 在目标已存在时可能拒绝，先删目标；删除与 rename 之间是同一目录的极短窗口
      FileUtils.delete(target, true);
      fs.moveFileSync(temp, target);
      return true;
    } catch (err) {
      FileUtils.delete(temp, true);
      return false;
    }
  }

  /** 取路径的目录部分（FileUtils 没有现成的 dirname） */
  private static dirPartOf(path: string): string {
    const index: number = path.lastIndexOf('/');
    return index > 0 ? path.substring(0, index) : path;
  }

  /** 同目录回收站（点前缀，不会被当成背景图） */
  private static trashDir(dir: string): string {
    return FileUtils.getPath(dir, ['.trash-' + Date.now()]);
  }

  /**
   * 两阶段落地：先全部拷成 .tmp-*，全部成功后再逐个 rename。
   * 拷贝阶段失败 → 已有目标文件一个不动（只清临时文件）；rename 阶段失败 → 已改名的前几个留下，
   * 未改名的清临时文件。跨 5 个文件的完全原子做不到（无日志），这里只保证「不会出现半截文件」。
   */
  private commitAssetCopies(copies: string[][]): void {
    const staged: string[] = [];
    try {
      for (let i: number = 0; i < copies.length; i++) {
        const source: string = copies[i][0];
        const target: string = copies[i][1];
        FileUtils.createFolderIfNotExist(ReadStyleRepository.dirPartOf(target));
        const temp: string = ReadStyleRepository.tempPath(target);
        FileUtils.delete(temp, true);
        if (!FileUtils.copyTo(source, temp)) {
          throw new Error('ReadStyleRepository.importConfig: 资源落地失败 ' + source);
        }
        staged.push(temp + '\u0000' + target);
      }
      for (let i: number = 0; i < staged.length; i++) {
        const pair: string[] = staged[i].split('\u0000');
        if (!ReadStyleRepository.commitTemp(pair[0], pair[1])) {
          throw new Error('ReadStyleRepository.importConfig: 资源落位失败 ' + pair[1]);
        }
      }
    } catch (err) {
      for (let i: number = 0; i < staged.length; i++) {
        FileUtils.delete(staged[i].split('\u0000')[0], true);
      }
      throw err as Error;
    }
  }

  private bgDir(): string {
    return FileUtils.getPath(this.externalFilesDir, ['bg']);
  }

  /** 上游 appCtx.externalFiles.getFile("font")：字体目录口径唯一真源是 help/FontLoader.ets#fontDir（改引） */
  private fontDir(): string {
    const dir: string | null = fontLoaderFontDir(this.externalFilesDir);
    return dir === null ? FileUtils.getPath(this.externalFilesDir, ['font']) : dir;
  }

  private exportDir(): string {
    return FileUtils.getPath(this.externalCacheDir, ['readConfigExport']);
  }

  private importDir(): string {
    return FileUtils.getPath(this.externalCacheDir, ['readConfig']);
  }

  private exportStylesStagingDir(): string {
    return FileUtils.getPath(this.externalCacheDir, ['readConfigStylesStaging']);
  }

  private bundleStagingDir(): string {
    return FileUtils.getPath(this.externalCacheDir, ['readConfigBundleStaging']);
  }

  private singleZipPath(): string {
    return FileUtils.getPath(this.externalCacheDir, ['readConfig.zip']);
  }

  // ---- 内部：导出辅助 --------------------------------------------------------

  /** 上游 addBackgroundFile(exportDir, config, bgIndex, exportFiles)：把第 bgIndex 份背景打进包并改名 */
  private addBackgroundFile(exportDir: string, config: ReadBookConfig, bgIndex: number,
    exportFiles: string[]): ReadBookConfig {
    const sourcePath: string | null = this.resolveBackgroundPath(config, bgIndex);
    if (sourcePath === null) {
      return config;
    }
    const exportedName: string = this.addAssetFile(exportDir, sourcePath, exportFiles);
    if (exportedName.length === 0) {
      return config;
    }
    if (bgIndex === 0) {
      config.bgStr = exportedName;
    } else if (bgIndex === 1) {
      config.bgStrNight = exportedName;
    } else if (bgIndex === 2) {
      config.bgStrEInk = exportedName;
    }
    return config;
  }

  /** 上游 addAssetFile(exportDir, sourcePath, exportFiles)：读不到就跳过（返回空串），不让整包失败 */
  private addAssetFile(exportDir: string, sourcePath: string, exportFiles: string[]): string {
    if (sourcePath.length === 0) {
      return '';
    }
    const fileName: string | null = this.assetFileName(sourcePath);
    if (fileName === null) {
      return '';
    }
    const target: string = FileUtils.getPath(exportDir, [fileName]);
    let copied: boolean = false;
    try {
      if (!FileUtils.exist(sourcePath) || !FileUtils.copyTo(sourcePath, target)) {
        return '';
      }
      copied = true;
    } catch (err) {
      copied = false;
    }
    if (!copied) {
      return '';
    }
    if (!exportFiles.includes(target)) {
      exportFiles.push(target);
    }
    return FileUtils.getName(target);
  }

  /** 上游 assetFileName(sourcePath)：取文件名并做安全化（非法字符 → _，去首尾点） */
  private assetFileName(sourcePath: string): string | null {
    const raw: string = FileUtils.getName(sourcePath);
    const safe: string = this.sanitizeAssetName(raw);
    return safe.length > 0 ? safe : null;
  }

  /** 上游 importBackground(configDir, bgType, bgStr) */
  private importBackground(configDir: string, bgType: number, bgStr: string, copies: string[][]): string {
    if (bgType !== 2) {
      return bgStr;
    }
    const bgName: string = FileUtils.getName(bgStr);
    const bgPath: string = FileUtils.getPath(this.bgDir(), [bgName]);
    if (!FileUtils.exist(bgPath)) {
      const packaged: string = FileUtils.getPath(configDir, [bgName]);
      if (FileUtils.exist(packaged)) {
        copies.push([packaged, bgPath]);
      }
    }
    return bgPath;
  }

  /** 上游 importFont(configDir, fontName)：包内有就落到 font 目录，返回落盘路径；没有返回空串 */
  private importFont(configDir: string, fontName: string, copies: string[][]): string {
    if (fontName.length === 0) {
      return '';
    }
    const fontPath: string = FileUtils.getPath(this.fontDir(), [fontName]);
    const packaged: string = FileUtils.getPath(configDir, [fontName]);
    if (!FileUtils.exist(packaged)) {
      return '';
    }
    if (!FileUtils.exist(fontPath)) {
      copies.push([packaged, fontPath]);
    }
    return fontPath;
  }

  /**
   * 上游 ReadStyleResolver.backgroundPath(config, bgIndex)（见类注释 TODO）：
   * 本端只支持图片型（type == 2）且文件存在的情况；颜色/assets 返回 null（不导出）。
   */
  private resolveBackgroundPath(config: ReadBookConfig, bgIndex: number): string | null {
    let bgType: number = 0;
    let bgStr: string = '';
    if (bgIndex === 0) {
      bgType = config.bgType;
      bgStr = config.bgStr;
    } else if (bgIndex === 1) {
      bgType = config.bgTypeNight;
      bgStr = config.bgStrNight;
    } else if (bgIndex === 2) {
      bgType = config.bgTypeEInk;
      bgStr = config.bgStrEInk;
    } else {
      return null;
    }
    if (bgType !== 2 || bgStr.length === 0) {
      return null;
    }
    return FileUtils.exist(bgStr) ? bgStr : null;
  }

  /** 上游 styleZipEntryName(styleName, usedNames)：清洗 + .zip，重名追加 -2、-3… */
  private styleZipEntryName(styleName: string, usedNames: Set<string>): string {
    let safeName: string = this.sanitizeAssetName(styleName.trim());
    if (safeName.length === 0) {
      safeName = 'style';
    }
    let name: string = safeName + '.zip';
    let sequence: number = 1;
    while (usedNames.has(name)) {
      sequence += 1;
      name = safeName + '-' + sequence + '.zip';
    }
    usedNames.add(name);
    return name;
  }

  /** 上游正则 [\\\\/:*?"<>|] → _，再去首尾点 */
  private sanitizeAssetName(raw: string): string {
    let safe: string = raw.trim().replace(/[\\/:*?"<>|]/g, '_');
    while (safe.startsWith('.')) {
      safe = safe.substring(1);
    }
    while (safe.endsWith('.')) {
      safe = safe.substring(0, safe.length - 1);
    }
    return safe;
  }

  private safeFileName(displayName: string | null, fallback: string): string {
    if (displayName !== null && displayName.trim().length > 0) {
      const name: string = FileUtils.getName(displayName).trim();
      if (name.length > 0) {
        return name;
      }
    }
    return fallback;
  }

  private nameWithoutExtension(fileName: string): string {
    const dot: number = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(0, dot) : fileName;
  }
}
