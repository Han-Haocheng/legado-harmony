/**
 * MangaCloudOcrConfigRepository —— 上游 data/repository/manga/translation/MangaCloudOcrConfigRepository.kt（67 行）逐项复刻。
 *
 * 数据面 1:1：类/成员名、参数顺序、判据与调用顺序与上游一致；只有内部实现形态按本仓惯例改写。
 *
 * 形态差异：
 * - Context + File(context.noBackupFilesDir, "manga-cloud-ocr.json") -> 目录字符串 filesDir + 文件路径字符串
 *   （同 MangaTranslationRepository.ets 的 filesDir 口径；本端没有全局 ApplicationContext）。
 * - suspend -> async/Promise；Flow（observe = revision.map { get(provider) }.distinctUntilChanged()）->
 *   网关口径的一次性快照 observe() + subscribe(provider, listener) 变更订阅（StateFlow -> readonly + subscribe 口径；
 *   订阅立刻收到当前值，之后只在该 provider 的配置真的变化时收到，对应 distinctUntilChanged）。
 * - Mutex.withLock -> 同一 isolate 内按调用顺序串行（同 MangaTranslationRepository.ets 类注释口径，不移植 Mutex）。
 * - AtomicFile -> fs 同步 API 的等价实现：读前 restoreBackupIfNeeded()（.bak 存在则删主文件再 rename 过去，
 *   对应 AtomicFile.openRead 的恢复语义）；写临时文件 + fsyncSync(fd)（对应 output.fd.sync()）+ renameSync 覆盖主文件
 *   （同 FileUtils.replaceAtomic 的 rename 口径，目标已存在且 rename 被拒时退回直写）。
 * TODO(platform: fileIo.AtomicFile) 本仓 SDK 26.0.0 的 @ohos.file.fs 已提供 AtomicFile（@since 15，含 openRead() /
 *   readFully() / startWrite() / finishWrite()，语义即 Android AtomicFile 的临时文件 + 重命名 + .bak 恢复）。
 *   本文件先按 fs 同步 API 手写等价路径（因为无法在本机跑 hvigor 验证该类型的 ArkTS 用法），下一轮可直接替换成
 *   new fs.AtomicFile(file)，把「.bak 恢复」这块自写逻辑删掉。
 * - kotlinx.serialization Json { ignoreUnknownKeys = true; encodeDefaults = true } -> 本仓 MangaJsonElement 树读写
 *   （domain/model/manga/MangaJsonElement.ets，是与真实 kotlinx-serialization-json 逐字节对拍过的自研等价物）：
 *   键序 = MangaCloudOcrConfig 声明序（apiKey, secretKey, endpoint, region, accurate, model, authScheme），
 *   枚举键写常量名，encodeDefaults 下默认值字段照样写出、缺省字段走默认值、未知对象键忽略。
 * - 上游 SerializationException -> 本端 Error（spec 允许「错误处理细节」不同；调用侧只做通用兜底，不区分异常类型）。
 * - MangaOcrCredentialCipher.encrypt/decrypt 在本端是 Promise（HUKS 异步），故注入的 encrypt/decrypt 也是 Promise。
 * - 构造器默认值（file / cipher / encrypt / decrypt）用可选参数 + 构造体内解析表达：语义与上游默认值相同
 *   （不传 file 仍落在 filesDir/manga-cloud-ocr.json），避免「默认参数表达式引用前一个参数」这一本机无法验证的写法。
 * - 上游 `MangaCloudOcrConfig.copy(...)` -> 直接构造（无 clone 语义，字段逐个取值）。
 *
 * 安全口径（上游注释，逐字保留）：全局凭证绝不进入单书设置、锚点或译文图片缓存；toString 必须脱敏
 * （MangaCloudOcrConfig.toString 已脱敏，本仓储任何日志都不要打印 config 字段）。
 *
 * C 类平台替身（docs/known-deviations.md 口径）：
 *  - noBackupFilesDir -> filesDir。可证范围：应用私有目录的读写 + 同目录临时文件 + rename 的「要么旧全量、要么新全量」；
 *    失效范围：系统备份/云同步不排除该文件（上游在 Android 侧靠 noBackupFilesDir 显式排除）。
 *  - rename 覆盖已存在目标：上游 ATOMIC_MOVE + REPLACE_EXISTING 是强保证；fs.renameSync 在个别文件系统会拒绝，
 *    退回直写（同 FileUtils.replaceAtomic 的既有退回路径），此时不再原子。
 *
 * TODO(symbol: Kotlin String.trim()) JS trim 口径不同（JS 会裁 U+00A0/U+FEFF，Kotlin Char.isWhitespace 不裁 U+00A0）；
 *   mangaCloudOcrKotlinTrim 按 Kotlin 口径真实现。MangaAiTypesetter.ets 里有一份同名语义的私有实现（mangaKotlinTrim），
 *   两处都是 20 行、各自 private；待 Unicode 口径抽成公共模块后合并，不在本切片里跨文件导出。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { MangaCloudOcrGateway } from '../../../../domain/gateway/MangaCloudOcrGateway';
import { MangaCloudOcrConfig, MangaCloudOcrProvider } from '../../../../domain/model/manga/MangaCloudOcr';
import {
  MangaJsonElement, MangaJsonKind, MangaJsonObject, MangaJsonPrimitive
} from '../../../../domain/model/manga/MangaJsonElement';
import { mangaJsonElementToText, mangaParseJsonElement } from '../../../../domain/model/manga/MangaJsonElement';
import { MangaOcrCredentialCipher } from '../../../../data/security/MangaOcrCredentialCipher';
import { FileUtils } from '../../../../utils/FileUtils';
import { mangaCloudOcrProviderName } from './MangaCloudOcrProtocol';

/** 上游默认文件名（File(context.noBackupFilesDir, "manga-cloud-ocr.json")）。 */
export const MANGA_CLOUD_OCR_CONFIG_FILE_NAME: string = 'manga-cloud-ocr.json';
/** 上游 require(next.apiKey.length <= 4096 && next.secretKey.length <= 4096 && next.endpoint.length <= 2048) */
const MANGA_CLOUD_OCR_MAX_SECRET_LENGTH: number = 4096;
const MANGA_CLOUD_OCR_MAX_ENDPOINT_LENGTH: number = 2048;

/** Kotlin Char.isWhitespace 口径（含 0x1C–0x1F，排除 U+00A0 / U+2007 / U+202F），与 JS \s 不同。 */
function mangaCloudOcrIsKotlinWhitespace(code: number): boolean {
  if (code === 0x20 || (code >= 0x09 && code <= 0x0d) || (code >= 0x1c && code <= 0x1f)) {
    return true;
  }
  if (code === 0x1680 || (code >= 0x2000 && code <= 0x2006) || (code >= 0x2008 && code <= 0x200a)) {
    return true;
  }
  return code === 0x2028 || code === 0x2029 || code === 0x205f || code === 0x3000;
}

/** 上游 String.trim()（Kotlin 口径，见文件头 TODO）。 */
export function mangaCloudOcrKotlinTrim(text: string): string {
  let start: number = 0;
  let end: number = text.length;
  while (start < end && mangaCloudOcrIsKotlinWhitespace(text.charCodeAt(start))) {
    start++;
  }
  while (end > start && mangaCloudOcrIsKotlinWhitespace(text.charCodeAt(end - 1))) {
    end--;
  }
  return text.substring(start, end);
}

/** 上游枚举键反解：kotlinx 用枚举常量名作 Map 键，未知键抛序列化异常（本端抛 Error，见文件头）。 */
export function mangaCloudOcrProviderOf(name: string): MangaCloudOcrProvider {
  if (name === 'BAIDU') {
    return MangaCloudOcrProvider.BAIDU;
  }
  if (name === 'TENCENT') {
    return MangaCloudOcrProvider.TENCENT;
  }
  if (name === 'PADDLE') {
    return MangaCloudOcrProvider.PADDLE;
  }
  if (name === 'PADDLE_SERVER') {
    return MangaCloudOcrProvider.PADDLE_SERVER;
  }
  throw new Error('manga-cloud-ocr.json: ' + name + ' is not a valid key for MangaCloudOcrProvider');
}

/** 上游 data class 的 equals：逐字段比较（distinctUntilChanged 与 Map 去重都靠它）。 */
export function mangaCloudOcrConfigEquals(left: MangaCloudOcrConfig, right: MangaCloudOcrConfig): boolean {
  return left.apiKey === right.apiKey && left.secretKey === right.secretKey &&
    left.endpoint === right.endpoint && left.region === right.region &&
    left.accurate === right.accurate && left.model === right.model &&
    left.authScheme === right.authScheme;
}

function mangaCloudOcrJsonString(object: MangaJsonObject, key: string, path: string, fallback: string): string {
  const element: MangaJsonElement | null = object.get(key);
  if (element === null || element.kind === MangaJsonKind.NULL) {
    return fallback;
  }
  if (element.kind !== MangaJsonKind.STRING) {
    throw new Error(path + '.' + key + ': expected JSON string');
  }
  return (element as MangaJsonPrimitive).content;
}

function mangaCloudOcrJsonBoolean(object: MangaJsonObject, key: string, path: string, fallback: boolean): boolean {
  const element: MangaJsonElement | null = object.get(key);
  if (element === null || element.kind === MangaJsonKind.NULL) {
    return fallback;
  }
  const value: boolean | null = element.kind === MangaJsonKind.BOOLEAN
    ? (element as MangaJsonPrimitive).booleanOrNull() : null;
  if (value === null) {
    throw new Error(path + '.' + key + ': expected JSON boolean');
  }
  return value;
}

/** MangaCloudOcrConfig 的序列化半边（字段序 = 上游 data class 声明序，encodeDefaults 全写）。 */
function mangaCloudOcrConfigJson(config: MangaCloudOcrConfig): MangaJsonObject {
  const object = new MangaJsonObject();
  object.put('apiKey', new MangaJsonPrimitive(MangaJsonKind.STRING, config.apiKey, true));
  object.put('secretKey', new MangaJsonPrimitive(MangaJsonKind.STRING, config.secretKey, true));
  object.put('endpoint', new MangaJsonPrimitive(MangaJsonKind.STRING, config.endpoint, true));
  object.put('region', new MangaJsonPrimitive(MangaJsonKind.STRING, config.region, true));
  object.put('accurate', new MangaJsonPrimitive(MangaJsonKind.BOOLEAN, config.accurate ? 'true' : 'false', false));
  object.put('model', new MangaJsonPrimitive(MangaJsonKind.STRING, config.model, true));
  object.put('authScheme', new MangaJsonPrimitive(MangaJsonKind.STRING, config.authScheme, true));
  return object;
}

/** MangaCloudOcrConfig 的反序列化半边：缺省字段走 data class 默认值，类型不符抛错。 */
function mangaCloudOcrConfigFromJson(object: MangaJsonObject, path: string): MangaCloudOcrConfig {
  return new MangaCloudOcrConfig(
    mangaCloudOcrJsonString(object, 'apiKey', path, ''),
    mangaCloudOcrJsonString(object, 'secretKey', path, ''),
    mangaCloudOcrJsonString(object, 'endpoint', path, ''),
    mangaCloudOcrJsonString(object, 'region', path, 'ap-guangzhou'),
    mangaCloudOcrJsonBoolean(object, 'accurate', path, true),
    mangaCloudOcrJsonString(object, 'model', path, 'PP-OCRv6'),
    mangaCloudOcrJsonString(object, 'authScheme', path, 'Bearer'));
}

/** 上游 json.encodeToString<Map<MangaCloudOcrProvider, MangaCloudOcrConfig>>(map)（键 = 枚举常量名，序 = Map 插入序）。 */
export function mangaCloudOcrConfigsToJson(entries: Map<MangaCloudOcrProvider, MangaCloudOcrConfig>): string {
  const root = new MangaJsonObject();
  entries.forEach((config: MangaCloudOcrConfig, provider: MangaCloudOcrProvider): void => {
    root.put(mangaCloudOcrProviderName(provider), mangaCloudOcrConfigJson(config));
  });
  return mangaJsonElementToText(root);
}

/** 上游 json.decodeFromString<Map<...>>(text)：ignoreUnknownKeys 只对对象内的未知**字段**生效，
 *  Map 的枚举键未知会让 kotlinx 抛异常，本端同样抛错（不是静默丢弃）。 */
export function mangaCloudOcrConfigsFromJson(text: string): Map<MangaCloudOcrProvider, MangaCloudOcrConfig> {
  const element: MangaJsonElement | null = mangaParseJsonElement(text);
  if (element === null || element.kind !== MangaJsonKind.OBJECT) {
    throw new Error('manga-cloud-ocr.json: expected JSON object of MangaCloudOcrProvider -> MangaCloudOcrConfig');
  }
  const root = element as MangaJsonObject;
  const result = new Map<MangaCloudOcrProvider, MangaCloudOcrConfig>();
  for (const key of root.keys()) {
    const provider: MangaCloudOcrProvider = mangaCloudOcrProviderOf(key);
    const value: MangaJsonElement | null = root.get(key);
    if (value === null || value.kind !== MangaJsonKind.OBJECT) {
      throw new Error('manga-cloud-ocr.json.' + key + ': expected JSON object');
    }
    result.set(provider, mangaCloudOcrConfigFromJson(value as MangaJsonObject, 'manga-cloud-ocr.json.' + key));
  }
  return result;
}

/** 上游 `previous + (provider to encoded)`：已存在的键保持原位置被替换，新键追加到末尾（LinkedHashMap 语义）。 */
export function mangaCloudOcrMergedConfigs(previous: Map<MangaCloudOcrProvider, MangaCloudOcrConfig>,
  provider: MangaCloudOcrProvider, encoded: MangaCloudOcrConfig): Map<MangaCloudOcrProvider, MangaCloudOcrConfig> {
  const merged = new Map<MangaCloudOcrProvider, MangaCloudOcrConfig>();
  previous.forEach((config: MangaCloudOcrConfig, key: MangaCloudOcrProvider): void => {
    merged.set(key, key === provider ? encoded : config);
  });
  if (!previous.has(provider)) {
    merged.set(provider, encoded);
  }
  return merged;
}

/** 订阅记录：provider + 回调 + 上次投递值（对应 distinctUntilChanged 的比较基准）。 */
class MangaCloudOcrConfigListener {
  readonly provider: MangaCloudOcrProvider;
  readonly notify: (config: MangaCloudOcrConfig) => void;
  last: MangaCloudOcrConfig;

  constructor(provider: MangaCloudOcrProvider, notify: (config: MangaCloudOcrConfig) => void,
    last: MangaCloudOcrConfig) {
    this.provider = provider;
    this.notify = notify;
    this.last = last;
  }
}

/**
 * 上游 MangaCloudOcrConfigRepository(context, file, cipher, encrypt, decrypt) : MangaCloudOcrGateway。
 * 说明：上游读写的都是**密文** Map；只有 get()/update() 的入参经 reveal() 解密，写回时重新加密（trim 后加密）。
 */
export class MangaCloudOcrConfigRepository implements MangaCloudOcrGateway {
  private readonly file: string;
  private readonly encryptValue: (value: string) => Promise<string>;
  private readonly decryptValue: (value: string) => Promise<string>;
  private readonly listeners: MangaCloudOcrConfigListener[] = [];
  private revision: number = 0;
  private temporaryCounter: number = 0;

  constructor(filesDir: string, file?: string, cipher?: MangaOcrCredentialCipher,
    encrypt?: (value: string) => Promise<string>, decrypt?: (value: string) => Promise<string>) {
    // 上游 file = File(context.noBackupFilesDir, "manga-cloud-ocr.json") / cipher = MangaOcrCredentialCipher() /
    // encrypt = cipher::encrypt / decrypt = cipher::decrypt 的默认值；本端用可选参数 + 构造体内解析，
    // 语义相同（显式传参时与上游一致），避开「默认参数表达式引用前一个参数」这一本机无法验证的写法。
    this.file = file === undefined ? filesDir + '/' + MANGA_CLOUD_OCR_CONFIG_FILE_NAME : file;
    const credentialCipher: MangaOcrCredentialCipher = cipher === undefined ? new MangaOcrCredentialCipher() : cipher;
    this.encryptValue = encrypt === undefined
      ? (value: string): Promise<string> => credentialCipher.encrypt(value) : encrypt;
    this.decryptValue = decrypt === undefined
      ? (value: string): Promise<string> => credentialCipher.decrypt(value) : decrypt;
  }

  /**
   * 上游 override fun observe(provider) = revision.map { get(provider) }.distinctUntilChanged()。
   * 网关口径返回一次性快照；要持续变更请用 subscribe()（Flow 的 collect 对应物）。
   */
  async observe(provider: MangaCloudOcrProvider): Promise<MangaCloudOcrConfig> {
    return this.get(provider);
  }

  /**
   * 上游 override suspend fun get(provider) = withContext(IO) { lock.withLock { read()[provider]?.reveal() ?: MangaCloudOcrConfig() } }。
   * 注意：没有配置时返回**全默认**实例（不是 null），与上游一致。
   */
  async get(provider: MangaCloudOcrProvider): Promise<MangaCloudOcrConfig> {
    const stored = this.read();
    const config: MangaCloudOcrConfig | undefined = stored.get(provider);
    if (config === undefined) {
      return new MangaCloudOcrConfig();
    }
    return this.reveal(config);
  }

  /**
   * 上游 override suspend fun update(provider, transform)：模块级读写锁外**只读一次**，
   * transform 收到的是解密后的当前配置；写回时其他 provider 的密文原样保留。
   */
  async update(provider: MangaCloudOcrProvider,
    transform: (config: MangaCloudOcrConfig) => MangaCloudOcrConfig): Promise<void> {
    const previous = this.read();
    const storedPrevious: MangaCloudOcrConfig | undefined = previous.get(provider);
    const base: MangaCloudOcrConfig = storedPrevious === undefined
      ? new MangaCloudOcrConfig() : await this.reveal(storedPrevious);
    const next: MangaCloudOcrConfig = transform(base);
    if (!(next.apiKey.length <= MANGA_CLOUD_OCR_MAX_SECRET_LENGTH &&
      next.secretKey.length <= MANGA_CLOUD_OCR_MAX_SECRET_LENGTH &&
      next.endpoint.length <= MANGA_CLOUD_OCR_MAX_ENDPOINT_LENGTH)) {
      throw new Error('API key and secret key must be at most 4096 characters, endpoint at most 2048');
    }
    const encoded = new MangaCloudOcrConfig(
      await this.encryptValue(mangaCloudOcrKotlinTrim(next.apiKey)),
      await this.encryptValue(mangaCloudOcrKotlinTrim(next.secretKey)),
      next.endpoint, next.region, next.accurate, next.model, next.authScheme);
    // 上游：if (File(file.path + ".bak").exists()) AtomicFile(file).openRead().close()
    // AtomicFile.openRead 的副作用就是「把 .bak 恢复成主文件」，这里照做后再写。
    this.restoreBackupIfNeeded();
    this.writeConfigs(mangaCloudOcrMergedConfigs(previous, provider, encoded));
    this.revision += 1;
    await this.publishRevision();
  }

  /**
   * Flow<MangaCloudOcrConfig> 的 collect 对应物（StateFlow -> readonly + subscribe 口径）：
   * 订阅立刻收到当前值（上游 StateFlow.map 的首个发射），之后只在该 provider 配置变化时收到（distinctUntilChanged）。
   * 返回退订函数。
   */
  async subscribe(provider: MangaCloudOcrProvider,
    listener: (config: MangaCloudOcrConfig) => void): Promise<() => void> {
    const record = new MangaCloudOcrConfigListener(provider, listener, await this.get(provider));
    this.listeners.push(record);
    listener(record.last);
    return (): void => {
      const index: number = this.listeners.indexOf(record);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  /** 上游 revision.value += 1 后所有 observe 重新取一次值；distinctUntilChanged 只在真的变化时投递。 */
  private async publishRevision(): Promise<void> {
    const snapshot: MangaCloudOcrConfigListener[] = this.listeners.slice();
    for (const record of snapshot) {
      const config: MangaCloudOcrConfig = await this.get(record.provider);
      if (!mangaCloudOcrConfigEquals(config, record.last)) {
        record.last = config;
        record.notify(config);
      }
    }
  }

  /** 上游 private fun MangaCloudOcrConfig.reveal() = copy(apiKey = decrypt(apiKey), secretKey = decrypt(secretKey))。 */
  private async reveal(config: MangaCloudOcrConfig): Promise<MangaCloudOcrConfig> {
    return new MangaCloudOcrConfig(
      await this.decryptValue(config.apiKey),
      await this.decryptValue(config.secretKey),
      config.endpoint, config.region, config.accurate, config.model, config.authScheme);
  }

  /**
   * 上游 private fun read()：主文件与 .bak 都不存在 -> 空 Map；否则经 AtomicFile.openRead 读全文再反序列化。
   * 读全文用 fs.readTextSync（**不是** FileUtils.readText：后者会 trim 并吞掉错误，语义不同）。
   */
  private read(): Map<MangaCloudOcrProvider, MangaCloudOcrConfig> {
    const backup: string = this.file + '.bak';
    if (!FileUtils.exist(this.file) && !FileUtils.exist(backup)) {
      return new Map<MangaCloudOcrProvider, MangaCloudOcrConfig>();
    }
    this.restoreBackupIfNeeded();
    const text: string = fs.readTextSync(this.file, { encoding: 'utf-8' });
    return mangaCloudOcrConfigsFromJson(text);
  }

  /** Android AtomicFile.openRead 的恢复语义：.bak 存在则（忽略失败地）删主文件、再把 .bak rename 成主文件。 */
  private restoreBackupIfNeeded(): void {
    const backup: string = this.file + '.bak';
    if (!FileUtils.exist(backup)) {
      return;
    }
    try {
      fs.unlinkSync(this.file);
    } catch (error) {
      // 上游 AtomicFile 同样忽略「主文件不存在 / 删不掉」
    }
    FileUtils.move(backup, this.file);
  }

  /** 上游：临时文件写全文 + output.fd.sync() + Files.move(ATOMIC_MOVE, REPLACE_EXISTING)，finally 删临时文件。 */
  private writeConfigs(entries: Map<MangaCloudOcrProvider, MangaCloudOcrConfig>): void {
    const text: string = mangaCloudOcrConfigsToJson(entries);
    const parent: string = MangaCloudOcrConfigRepository.parentDirectory(this.file);
    if (parent.length > 0) {
      FileUtils.createFolderIfNotExist(parent);
    }
    const temporary: string = this.temporaryPath(parent);
    try {
      this.writeTextSynced(temporary, text);
      try {
        fs.renameSync(temporary, this.file);
      } catch (error) {
        // 个别文件系统 rename 不覆盖已存在目标（同 FileUtils.replaceAtomic 的退回路径）：退化为直写，失去原子性
        this.writeTextSynced(this.file, text);
      }
    } finally {
      try {
        fs.unlinkSync(temporary);
      } catch (error) {
        // 上游 finally { temporary.delete() }：rename 成功后临时文件已不存在，删除失败无意义
      }
    }
  }

  /** 上游 File.createTempFile(".${file.name}.", ".tmp", file.parentFile)：同目录、带随机中缀。 */
  private temporaryPath(parent: string): string {
    const name: string = MangaCloudOcrConfigRepository.fileName(this.file);
    this.temporaryCounter += 1;
    const unique: string = String(Date.now()) + '-' + String(this.temporaryCounter);
    const temporary: string = '.' + name + '.' + unique + '.tmp';
    return parent.length > 0 ? parent + '/' + temporary : temporary;
  }

  /** 上游 FileOutputStream(temporary).use { write; fd.sync() }。 */
  private writeTextSynced(path: string, text: string): void {
    const handle = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(handle.fd, text);
      fs.fsyncSync(handle.fd);
    } finally {
      fs.closeSync(handle);
    }
  }

  private static fileDir(path: string): string {
    const slash: number = path.lastIndexOf('/');
    return slash > 0 ? path.substring(0, slash) : '';
  }

  private static parentDirectory(path: string): string {
    return MangaCloudOcrConfigRepository.fileDir(path);
  }

  private static fileName(path: string): string {
    const slash: number = path.lastIndexOf('/');
    return slash >= 0 ? path.substring(slash + 1) : path;
  }
}
