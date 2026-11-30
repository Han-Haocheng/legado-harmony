import { fileIo as fs } from '@kit.CoreFileKit';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';

/**
 * 上游 data/repository/ReadStyleRepository.kt（395 行）—— 排版配置的文件层。
 *
 * 已 1:1 落地的部分（只依赖文件系统与 JSON）：
 *   configFilePath / shareConfigFilePath / readConfigs / readShareConfig / save / getAllPicBgStr
 * 其余方法全部压在未移植模块上，见下方逐段 TODO（方法体显式抛错，不返回空包/空图冒充成功）：
 *   - help/DefaultData（readConfigs：5 份默认排版，缺失时 readConfigs 的回落）
 *   - help/config/ReadStyleResolver.backgroundPath / Config.getBgPath（清背景缓存用）
 *   - utils/FileUtils（缓存目录、原子写、externalFiles/externalCache、getFile/copyBound）
 *   - utils/compress/ZipUtils（zip 打包 / 解包）
 *   - GSON（本端用 JSON.parse/stringify + ReadBookConfig.normalize，与 AppConfigStoreDaoImpl 同一口径）
 *   - HighlightRuleRepository / HighlightRuleAssetTransfer（高亮规则的资产迁移）
 *   - Android 相册面（content://、ContentResolver、OpenableColumns.DISPLAY_NAME）
 *
 * 形状映射：
 *   - 构造参数：上游 (highlightRuleRepository: HighlightRuleRepository) + 通过 appCtx.filesDir 取路径。
 *     本端改为 (filesDir: string)，highlightRuleRepository 缺失见 TODO。
 *   - File → 路径字符串 + @kit.CoreFileKit（同 TranslationCacheRepositoryImpl 的写法）。
 *   - 同步 IO：上游在调用点同步读写，本端同样用 fileIo 的 xxxSync。
 *
 * TODO(缺 ReadBookConfig 的伴生常量)：上游 object ReadBookConfig 里有
 *   const val configFileName = "readConfig.json" / const val shareConfigFileName = "shareReadConfig.json"。
 *   本端 help/config/ReadBookConfig.ets 只有数据类，没有这两个常量，这里按上游字面值内联，常量入库后改引用。
 * TODO(缺 DefaultData.readConfigs)：readConfigs 在「文件不存在 / JSON 损坏」时上游回落到 5 份默认排版。
 *   本端没有 DefaultData，故这两种情况显式抛错（让装配方知道排版列表没来源），而不是返回空数组——
 *   返回空数组会让上层把「配置丢了」当成「用户没有排版」。
 */
export class ReadStyleRepository {
  /** 上游 ReadBookConfig.configFileName（见类注释 TODO） */
  static readonly CONFIG_FILE_NAME: string = 'readConfig.json';
  /** 上游 ReadBookConfig.shareConfigFileName（见类注释 TODO） */
  static readonly SHARE_CONFIG_FILE_NAME: string = 'shareReadConfig.json';

  /** 上游 appCtx.filesDir 注入（本端由装配方传 ApplicationContext.filesDir） */
  private readonly filesDir: string;

  constructor(filesDir: string) {
    this.filesDir = filesDir;
  }

  /** 上游 val configFilePath = FileUtils.getPath(appCtx.filesDir, ReadBookConfig.configFileName) */
  get configFilePath(): string {
    return this.filesDir + '/' + ReadStyleRepository.CONFIG_FILE_NAME;
  }

  /** 上游 val shareConfigFilePath = FileUtils.getPath(appCtx.filesDir, ReadBookConfig.shareConfigFileName) */
  get shareConfigFilePath(): string {
    return this.filesDir + '/' + ReadStyleRepository.SHARE_CONFIG_FILE_NAME;
  }

  /**
   * 上游 fun readConfigs(): List<ReadBookConfig.Config>
   * 文件存在 → GSON.fromJsonArray（解析失败走 AppLog 后回落默认）；本端解析失败即抛（见类注释 TODO）。
   */
  async readConfigs(): Promise<ReadBookConfig[]> {
    if (!ReadStyleRepository.exists(this.configFilePath)) {
      throw new Error('ReadStyleRepository.readConfigs: 配置文件不存在，上游会回落到 DefaultData.readConfigs（本端未移植）');
    }
    const text: string = ReadStyleRepository.readText(this.configFilePath);
    let parsed: ReadBookConfig[];
    try {
      const raw: ReadBookConfig[] = JSON.parse(text) as ReadBookConfig[];
      parsed = raw.map((item: ReadBookConfig) => ReadBookConfig.normalize(item));
    } catch (err) {
      throw new Error('ReadStyleRepository.readConfigs: 排版配置文件解析失败（上游回落 DefaultData.readConfigs，本端未移植）：'
        + (err as Error).message);
    }
    return parsed;
  }

  /** 上游 fun readShareConfig(fallbackConfig): ReadBookConfig.Config（文件不存在或解析失败 → 传入的回落值） */
  async readShareConfig(fallbackConfig: ReadBookConfig): Promise<ReadBookConfig> {
    if (!ReadStyleRepository.exists(this.shareConfigFilePath)) {
      return fallbackConfig;
    }
    try {
      const text: string = ReadStyleRepository.readText(this.shareConfigFilePath);
      return ReadBookConfig.normalize(JSON.parse(text) as ReadBookConfig);
    } catch (err) {
      // 上游这里 printOnDebug 后返回 fallback（不抛），保持一致
      return fallbackConfig;
    }
  }

  /**
   * 上游 fun save(configs, shareConfig)：两条保存通道会并发落到这里，上游用 writeTextAtomic
   * （删掉再写既有杀进程丢配置窗口，也会互相看到写了一半的文件）。
   * 本端实现：先写同目录 .tmp 再 rename 覆盖 —— 语义与 writeTextAtomic 一致（跨平台无 FileUtils，故就地实现）。
   */
  async save(configs: ReadBookConfig[], shareConfig: ReadBookConfig): Promise<void> {
    ReadStyleRepository.writeTextAtomic(this.configFilePath, JSON.stringify(configs));
    ReadStyleRepository.writeTextAtomic(this.shareConfigFilePath, JSON.stringify(shareConfig));
  }

  /**
   * 上游 fun getAllPicBgStr(configs): ArrayList<String> —— 把「图片型背景」（bgType == 2）的取值收集出来，
   * 备份时据此把背景图一起带走。三种模式（白天 / 夜间 / EInk）各查一次。
   */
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
   * 上游 fun clearBgAndCache(configs)（见下方 TODO 块）：清掉没有任何排版引用的背景图与导入导出缓存。
   * 依赖未就位，方法体显式抛错 —— 静默返回会让「背景图一直堆在磁盘上」变成看不见的问题。
   */
  async clearBgAndCache(_configs: ReadBookConfig[]): Promise<void> {
    throw new Error('ReadStyleRepository.clearBgAndCache: ReadStyleResolver.backgroundPath / FileUtils / externalFiles 尚未移植');
  }

  /*
   * TODO(缺 ReadStyleResolver.backgroundPath + Config.getBgPath + FileUtils + externalFiles/externalCache)：
   *   fun clearBgAndCache(configs: List<ReadBookConfig.Config>)
   *   逻辑：收集三种背景路径 → 删掉 bg 目录里没被引用的文件 → 删 externalCache 下 readConfig 目录与 readConfig.zip。
   *   本端缺 bg 目录定位（上游 appCtx.externalFiles.getFile("bg")）、缺 ReadStyleResolver.backgroundPath、
   *   缺 FileUtils.delete，故整体留空。
   *
   * TODO(缺 Android 相册面 + FileUtils.writeInputStream)：
   *   fun saveBackgroundImage(inputStream: InputStream, displayName: String?): String
   *   逻辑：文件名安全化（保留扩展名）、bg 目录下 "<base>_<时间戳>.<ext>"、写失败即 error。
   *
   * TODO(缺 ZipUtils + FileUtils + GSON + HighlightRuleRepository/HighlightRuleAssetTransfer)：
   *   fun export(config): ByteArray
   *     背景三份（bgType/bgTypeNight/bgTypeEInk）与两款字体先复制进导出目录，高亮规则资产经
   *     HighlightRuleAssetTransfer.prepareExport 转存，config.json 用 GSON 序列化，最后 zip 成 readConfig.zip 返回字节。
   *   fun exportStyles(configs): ByteArray
   *     逐份 export 后打外层 zip；条目名 = 样式名清洗（[\\/:*?"<>|] → _，去首尾点）+ .zip，重名追加 -2、-3…
   *   fun importStylesIfBundle(byteArray, prepareConfig): List<Config>?
   *     判据：外层 zip 里条目全是 .zip（没有 config.json）→ 逐份 import；否则 null 回落单份 import。
   *   fun import(byteArray, prepareConfig): Config
   *     解 zip 到缓存目录 → 读 config.json → prepareConfig → 字体/背景就地落到 externalFiles → 高亮规则
   *     HighlightRuleAssetTransfer.restoreImport + highlightRuleRepository.saveForConfig →
   *     最后预热 curTextColor/curTextAccentColor/curTextShadowColor（必须排在最后一次 copy 之后）。
   *
   * 以上方法都至少同时缺两项依赖，写任何一个都会引入「导出的包里少了背景/字体」这类静默错误，
   * 因此在本批不落地；接入顺序建议：FileUtils/ZipUtils → DefaultData → HighlightRule* → 再按上游顺序逐个补齐。
   */

  // ---- 文件 IO（与 TranslationCacheRepositoryImpl 同一套写法） -----------------

  private static exists(path: string): boolean {
    try {
      fs.accessSync(path);
      return true;
    } catch (err) {
      return false;
    }
  }

  private static readText(path: string): string {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const size: number = fs.statSync(path).size;
      if (size <= 0) {
        return '';
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      const readLen: number = fs.readSync(file.fd, buffer);
      const bytes: Uint8Array = new Uint8Array(buffer, 0, readLen);
      return new TextDecoder('utf-8').decode(bytes);
    } finally {
      fs.closeSync(file);
    }
  }

  /**
   * 上游 FileUtils.writeTextAtomic：写临时文件 → rename 覆盖。
   * 目标文件要么是旧内容、要么是新内容，不会出现「写了一半」的可见状态。
   */
  private static writeTextAtomic(path: string, content: string): void {
    const tmpPath: string = path + '.tmp';
    const file = fs.openSync(tmpPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, content);
    } finally {
      fs.closeSync(file);
    }
    try {
      fs.renameSync(tmpPath, path);
    } catch (err) {
      try {
        fs.unlinkSync(tmpPath);
      } catch (ignored) {
        // 临时文件已不存在则忽略
      }
      throw err as Error;
    }
  }
}
