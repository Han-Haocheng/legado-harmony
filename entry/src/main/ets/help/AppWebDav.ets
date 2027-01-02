/**
 * 上游 help/AppWebDav.kt（481 行）中「阅读进度同步」用到的子集落地：
 * WebDavConfigState + AppWebDav.isConfigured / isOk / configState / rootWebDavUrl /
 * upConfig / ensureConfigured / getBookProgress / uploadBookProgress /
 * getBackupNames / lastBackUp / hasBackUp / backUpWebDav / restoreWebDav。
 *
 * 形态差异（ArkTS 无 Flow / 无 Koin / 无 splitties appCtx）：
 *  - object AppWebDav（进程单例）-> 静态 of(backupSettingsGateway) 首次建实例后复用；
 *  - StateFlow<WebDavConfigState> -> configState 快照 + subscribe(listener)（返回取消订阅函数）；
 *  - isConfiguredFlow -> isConfiguredFlow(): Promise<boolean>（一次性快照，仓内 Flow→Promise 口径）；
 *  - Mutex.withLock -> Promise 串行队列（configTail），保证 upConfig 不并发跑；
 *  - toastOnUi / AppLog / NetworkUtils.isAvailable 前置检查 -> 未移植；失败只落
 *    configState.message，无网时 PUT 失败，uploadBookProgress 同样返回 false（结果一致）。
 *
 * 平台能力现状（与 help/webdav/WebDav.ets 文件头一致，二者必须一起读）：
 *  - PROPFIND / MKCOL 已可用（@ohos.net.http 的 customMethod，@since 23；判定见
 *    help/http/OhosHttpMethod.ets），WebDav.makeAsDir() 不再是「显式抛错的缺口」；
 *  - upConfig() 已按上游（AppWebDav.kt:124-163）在 check 之后依次 makeAsDir()
 *    root / bookProgress / books / background 四个目录，并建 defaultBookWebDav
 *    （RemoteBookWebDav.create("${rootWebDavUrl}books/", authorization)）；
 *    Unconfigured/Failed 清 null。RemoteBookWebDav 的平台端口未注入时 init() 的 makeAsDir 只走 WebDav，
 *    不触碰端口；端口留待列表/下载/上传调用时 fail-closed（装配属 #796）。
 *  - 上游 isConfigured 只看「本地配了账号密码」（AppWebDav.kt:123-127），本端一致：不触发网络。
 *  - restoreWebDav 已按上游补齐全链（downloadTo → 删 backupPath → 解压 → Restore.restoreUnzipped\n *    → lastBackup），与 Backup.backupLocked 共用 BackupRestoreLock 互斥；差异见方法注释。
 */
import { BookProgress } from '../data/entities/BookProgress';
import { BackupSettings } from './config/settings/BackupSettings';
import { BackupSettingsGateway } from '../domain/gateway/BackupSettingsGateway';
import { forName, utf8Encode } from '../utils/Charsets';
import { Authorization } from './webdav/Authorization';
import { WebDav } from './webdav/WebDav';
import { WebDavException } from './webdav/WebDavException';
import { WebDavFile } from './webdav/WebDavFile';
import { UrlUtil } from '../utils/UrlUtil';
import { normalizeFileName } from '../utils/StringExtensions';
import { AlphanumComparator } from '../utils/AlphanumComparator';
import { common } from '@kit.AbilityKit';
import { FileUtils } from '../utils/FileUtils';
import { ZipUtils } from '../utils/ZipUtils';
import { Backup } from './storage/Backup';
import { BackupRestoreLock } from './storage/BackupRestoreLock';
import { Restore } from './storage/Restore';
import { RemoteBookWebDav } from '../model/remote/RemoteBookWebDav';

/**
 * 上游 sealed interface WebDavConfigState（AppWebDav.kt:41-60）：Idle / Unconfigured /
 * Preparing / Ready / Failed(message)。ArkTS 没有 sealed 类型，用 kind + message 表达，
 * 判定一律走 kind（与上游 `it == WebDavConfigState.Ready` 等价）。
 */
export class WebDavConfigState {
  /** 尚未取得过状态（App 刚启动，upConfig 还没跑） */
  static readonly KIND_IDLE: string = 'Idle';
  /** 本地没有账号或密码 */
  static readonly KIND_UNCONFIGURED: string = 'Unconfigured';
  /** 有配置，正在做网络初始化（校验授权） */
  static readonly KIND_PREPARING: string = 'Preparing';
  /** 本次进程内初始化成功，可真正读写云端 */
  static readonly KIND_READY: string = 'Ready';
  /** 网络初始化失败（账号密码错 / 无网络等） */
  static readonly KIND_FAILED: string = 'Failed';

  readonly kind: string;
  /** 仅 Failed 有值，对应上游 data class Failed(val message: String?) */
  readonly message: string | null;

  constructor(kind: string, message: string | null = null) {
    this.kind = kind;
    this.message = message;
  }

  static idle(): WebDavConfigState {
    return new WebDavConfigState(WebDavConfigState.KIND_IDLE);
  }

  static unconfigured(): WebDavConfigState {
    return new WebDavConfigState(WebDavConfigState.KIND_UNCONFIGURED);
  }

  static preparing(): WebDavConfigState {
    return new WebDavConfigState(WebDavConfigState.KIND_PREPARING);
  }

  static ready(): WebDavConfigState {
    return new WebDavConfigState(WebDavConfigState.KIND_READY);
  }

  static failed(message: string | null): WebDavConfigState {
    return new WebDavConfigState(WebDavConfigState.KIND_FAILED, message);
  }

  isReady(): boolean {
    return this.kind === WebDavConfigState.KIND_READY;
  }
}

/** 上游 private data class AppliedWebDavConfig（AppWebDav.kt:203-208） */
class AppliedWebDavConfig {
  readonly url: string;
  readonly account: string;
  readonly password: string;
  readonly dir: string;

  constructor(url: string, account: string, password: string, dir: string) {
    this.url = url;
    this.account = account;
    this.password = password;
    this.dir = dir;
  }

  /** data class 的结构相等（上游 `appliedConfig == config`） */
  equals(other: AppliedWebDavConfig): boolean {
    return this.url === other.url && this.account === other.account
      && this.password === other.password && this.dir === other.dir;
  }
}

export class AppWebDav {
  /** 上游 const val defaultWebDavUrl = "https://dav.jianguoyun.com/dav/"（AppWebDav.kt:74） */
  private static readonly DEFAULT_WEBDAV_URL: string = 'https://dav.jianguoyun.com/dav/';
  private static shared: AppWebDav | null = null;

  /** 上游 object AppWebDav 的单例入口（替代 Koin 注入） */
  static of(backupGateway: BackupSettingsGateway): AppWebDav {
    let instance: AppWebDav | null = AppWebDav.shared;
    if (instance === null) {
      instance = new AppWebDav(backupGateway);
      AppWebDav.shared = instance;
    }
    return instance;
  }

  private readonly backupGateway: BackupSettingsGateway;
  private configStateValue: WebDavConfigState = WebDavConfigState.idle();
  private authorizationValue: Authorization | null = null;
  /** 上游 @Volatile var defaultBookWebDav: RemoteBookWebDav?（AppWebDav.kt:91-92） */
  defaultBookWebDav: RemoteBookWebDav | null = null;
  private appliedConfigValue: AppliedWebDavConfig | null = null;
  private readonly listeners: Array<(state: WebDavConfigState) => void> = [];
  /** Mutex 替身：upConfig 串行执行 */
  private configTail: Promise<void> = Promise.resolve();

  private constructor(backupGateway: BackupSettingsGateway) {
    this.backupGateway = backupGateway;
  }

  /** 上游 val isConfigured: Boolean：只看本地是否配了账号密码（纯本地判断，不触发网络） */
  get isConfigured(): boolean {
    const settings: BackupSettings = this.backupGateway.currentSettings;
    return settings.webDavAccount.trim().length > 0 && settings.webDavPassword.length > 0;
  }

  /** 上游 val isOk: 本次进程内初始化是否已成功（能真正读写云端） */
  get isOk(): boolean {
    return this.authorizationValue !== null;
  }

  /**
   * 上游 val isJianGuoYun get() = rootWebDavUrl.startsWith(defaultWebDavUrl, true)（AppWebDav.kt:109）。
   * 判定看的是「拼好子目录之后的 rootWebDavUrl 的前缀」，不是配置里的原始 url：
   * 配置了子文件夹的坚果云地址（https://dav.jianguoyun.com/dav/foo/）仍为 true。
   * Kotlin 的 ignoreCase 逐字符比较，本端用 toLowerCase 比较同一批 ASCII 字符（URL 只含 ASCII，等价）。
   */
  get isJianGuoYun(): boolean {
    return this.rootWebDavUrl().toLowerCase().startsWith(AppWebDav.DEFAULT_WEBDAV_URL.toLowerCase());
  }

  /** 上游 val configState: StateFlow<WebDavConfigState>（本端为快照 + subscribe） */
  get configState(): WebDavConfigState {
    return this.configStateValue;
  }

  /** 订阅状态变化（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: (state: WebDavConfigState) => void): () => void {
    this.listeners.push(listener);
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  /** 上游 isConfiguredFlow 的 Flow→Promise 口径：取 configState == Ready 的快照 */
  isConfiguredFlow(): Promise<boolean> {
    return Promise.resolve(this.configStateValue.isReady());
  }

  /** 订阅「可用性」布尔（对应上游 configState.map { it == Ready }） */
  subscribeIsConfigured(listener: (ready: boolean) => void): () => void {
    return this.subscribe((state: WebDavConfigState): void => {
      listener(state.isReady());
    });
  }

  /**
   * 上游 suspend fun upConfig()（AppWebDav.kt:155-201）。
   * 配置没变时直接返回（上游只推进 appliedConfig 的成功语义照抄）；
   * 账号或密码为空 -> Unconfigured 并清空 authorization；
   * 否则 Preparing -> 授权校验 -> Ready / Failed。
   */
  async upConfig(): Promise<void> {
    await this.withLock(async (): Promise<void> => {
      const config: AppliedWebDavConfig = this.snapshotConfig();
      const applied: AppliedWebDavConfig | null = this.appliedConfigValue;
      if (applied !== null && applied.equals(config)) {
        return;
      }
      if (config.account.length === 0 || config.password.length === 0) {
        this.appliedConfigValue = config;
        this.authorizationValue = null;
        this.defaultBookWebDav = null;
        this.setState(WebDavConfigState.unconfigured());
        return;
      }
      this.setState(WebDavConfigState.preparing());
      try {
        const authorization: Authorization = new Authorization(config.account, config.password);
        const reachable: boolean = await new WebDav(this.rootWebDavUrl(), authorization).check();
        if (!reachable) {
          throw new WebDavException('WebDAV 授权校验失败（401）：账号或密码错误');
        }
        // 上游 AppWebDav.kt:147-152：先 makeAsDir 四个目录，再建 defaultBookWebDav
        await new WebDav(this.rootWebDavUrl(), authorization).makeAsDir();
        await new WebDav(this.bookProgressUrl(), authorization).makeAsDir();
        await new WebDav(this.exportsWebDavUrl(), authorization).makeAsDir();
        await new WebDav(this.bgWebDavUrl(), authorization).makeAsDir();
        const rootBooksUrl: string = this.rootWebDavUrl() + 'books/';
        this.defaultBookWebDav = await RemoteBookWebDav.create(rootBooksUrl, authorization);
        this.authorizationValue = authorization;
        this.setState(WebDavConfigState.ready());
        this.appliedConfigValue = config;
      } catch (err) {
        this.authorizationValue = null;
        this.defaultBookWebDav = null;
        this.setState(WebDavConfigState.failed(messageOf(err)));
      }
    });
  }

  /**
   * 上游 suspend fun ensureConfigured()（AppWebDav.kt:210-216）：
   * isOk 直接返回；未配置则落 Unconfigured；配置齐备但未初始化成功则补一次 upConfig。
   */
  async ensureConfigured(): Promise<void> {
    if (this.isOk) {
      return;
    }
    if (!this.isConfigured) {
      this.setState(WebDavConfigState.unconfigured());
      return;
    }
    await this.upConfig();
  }

  /**
   * 上游 suspend fun testWebDav(): Boolean（AppWebDav.kt:256-281）。
   *
   * 顺序照上游：账号或密码为空 -> false（上游此处 toast「账号或密码为空」）；
   * 否则 Authorization + 授权校验（check）失败即抛 WebDavException 被 runCatching 收住 -> false；
   * 校验通过后再落一次 upConfig()（上游 :268-270 的注释：否则「测试同步」通过后 authorization 仍为空，
   * 阅读界面的进度同步入口不会出现）；最后返回 true（上游此时 toast「WebDAV 服务可用」）。
   * 上游返回 true 的含义是「授权校验通过」，不是「upConfig 一定成功」——本端保持同义，不额外收窄。
   * 平台差异：两个 toastOnUi 与 AppLog 未移植，结果只走返回值（Boolean 语义不变，toast 属 UI 副作用）。
   */
  async testWebDav(): Promise<boolean> {
    try {
      const settings: BackupSettings = this.backupGateway.currentSettings;
      const account: string = settings.webDavAccount;
      const password: string = settings.webDavPassword;
      if (account.length === 0 || password.length === 0) {
        return false;
      }
      const authorization: Authorization = new Authorization(account, password);
      const reachable: boolean = await new WebDav(this.rootWebDavUrl(), authorization).check();
      if (!reachable) {
        throw new WebDavException('WebDAV 授权校验失败（401）：账号或密码错误');
      }
      await this.upConfig();
      return true;
    } catch (err) {
      return false;
    }
  }

  /**
   * 上游 suspend fun getBackupNames(): ArrayList<String>（AppWebDav.kt:196-213）。
   *
   * 顺序照上游：rootWebDavUrl 下 PROPFIND Depth:1 -> listFiles -> AlphanumComparator 自然序排序
   * -> reversed -> 只留 displayName 以 "backup" 开头的名字（大小写敏感，同上游 startsWith）。
   * 未初始化（authorization == null）时上游抛 NoStackTraceException("webDav没有配置")；
   * 本端没有 NoStackTraceException，用普通 Error 表达（同属「不该被吞」的程序错误）。
   */
  async getBackupNames(): Promise<string[]> {
    const authorization: Authorization | null = this.authorizationValue;
    if (authorization === null) {
      throw new Error('webDav没有配置');
    }
    const files: WebDavFile[] = await new WebDav(this.rootWebDavUrl(), authorization).listFiles();
    files.sort((o1: WebDavFile, o2: WebDavFile): number =>
      AlphanumComparator.compare(o1.displayName, o2.displayName));
    files.reverse();
    const names: string[] = [];
    for (let i = 0; i < files.length; i++) {
      const name: string = files[i].displayName;
      if (name.startsWith('backup')) {
        names.push(name);
      }
    }
    return names;
  }

  /**
   * 上游 suspend fun lastBackUp(): Result<WebDavFile?>（AppWebDav.kt:239-254），
   * 仓储侧调 `.getOrThrow()`（data/repository/WebDavBackupRepository.kt:37-46）。
   * ArkTS 没有 Result，本端按「getOrThrow 的最终行为」表达：异常直接抛出，正常返回
   * displayName 以 "backup" 开头且 lastModify 最大的那个；没有匹配项返回 null。
   */
  async lastBackUp(): Promise<WebDavFile | null> {
    const authorization: Authorization | null = this.authorizationValue;
    if (authorization === null) {
      return null;
    }
    const files: WebDavFile[] = await new WebDav(this.rootWebDavUrl(), authorization).listFiles();
    files.reverse();
    let lastBackupFile: WebDavFile | null = null;
    for (let i = 0; i < files.length; i++) {
      const file: WebDavFile = files[i];
      if (!file.displayName.startsWith('backup')) {
        continue;
      }
      if (lastBackupFile === null || file.lastModify > lastBackupFile.lastModify) {
        lastBackupFile = file;
      }
    }
    return lastBackupFile;
  }

  /** 上游 suspend fun hasBackUp(backUpName): Boolean（AppWebDav.kt:225-231） */
  async hasBackUp(backUpName: string): Promise<boolean> {
    const authorization: Authorization | null = this.authorizationValue;
    if (authorization === null) {
      return false;
    }
    return new WebDav(this.rootWebDavUrl() + backUpName, authorization).exists();
  }

  /**
   * 上游 suspend fun backUpWebDav(fileName: String)（AppWebDav.kt:291-297）：
   *   if (!NetworkUtils.isAvailable()) return
   *   authorization?.let { WebDav("$rootWebDavUrl$fileName", it).upload(Backup.zipFilePath) }
   *
   * 平台边界（C 类偏差，登记 docs/known-deviations.md）：上游从全局 appCtx 推出
   * Backup.zipFilePath（固定 tmp_backup.zip）；本端 ArkTS 没有全局 appCtx，且
   * BackupExporter.exportZip 的产物是「用户用系统保存框选定的 URI」、并在 finally 内被删除，
   * 没有可跨层读取的固定路径常量（help/storage/Backup.ets:174-177 是模块私有常量）。
   * 因此把「要上传的本地 zip 路径」显式列为第二参数——这是本仓既有的平台边界惯例
   * （如 HttpHelper.init(cacheDir, ...) 替代 Kotlin 的全局 appCtx）。
   * 其余语义照上游：authorization 为空静默返回；zip 不存在时 WebDav.uploadFile 抛
   * WebDavException('文件不存在')，不假装上传成功。NetworkUtils.isAvailable 未移植（同文件头）。
   */
  async backUpWebDav(fileName: string, zipFilePath: string): Promise<void> {
    const authorization: Authorization | null = this.authorizationValue;
    if (authorization === null) {
      return;
    }
    const putUrl: string = this.rootWebDavUrl() + fileName;
    await new WebDav(putUrl, authorization).uploadFile(zipFilePath);
  }

  /**
   * 上游 suspend fun restoreWebDav(name: String)（AppWebDav.kt:216-223）：
   *   authorization?.let {
   *     val webDav = WebDav(rootWebDavUrl + name, it)
   *     BackupRestoreLock.withLock {
   *       webDav.downloadTo(Backup.zipFilePath, true)
   *       FileUtils.delete(Backup.backupPath)
   *       ZipUtils.unZipToPath(File(Backup.zipFilePath), Backup.backupPath)
   *       Restore.restoreUnzipped(Backup.backupPath)
   *       LocalConfig.lastBackup = System.currentTimeMillis()
   *     }
   *   }
   *
   * 与上游的差异（登记 docs/known-deviations.md）：
   *   1. 多一个 context 参数：上游由全局 appCtx 推出 Backup.zipFilePath / backupPath，
   *      ArkTS 无全局 appCtx（与同文件 backUpWebDav 的第二参数同一平台边界口径）；
   *   2. 未配置（authorization == null）时**不**沿用上游的静默 no-op，改为显式抛错——
   *      静默正是「配置能填、恢复实际不成立却看起来成功」的来源；
   *   3. LocalConfig.lastBackup 由 Backup.writeLastBackup 转发到 help/config/LocalConfig.ets（help 批 H3 落点），
   *      写在 lock 内、与上游同一位置。
   * 失败语义：链上任一步抛错都直接透出（不解压半套、不吞），锁在 finally 内释放（BackupRestoreLock）。
   */
  async restoreWebDav(name: string, context: common.UIAbilityContext): Promise<void> {
    const authorization: Authorization | null = this.authorizationValue;
    if (authorization === null) {
      throw new WebDavException('WebDav.restoreWebDav(' + name + '): webDav没有配置');
    }
    const zipFilePath: string = Backup.zipFilePath(context);
    const backupPath: string = Backup.backupPath(context);
    await BackupRestoreLock.withLock(async (): Promise<void> => {
      const webDav = new WebDav(this.rootWebDavUrl() + name, authorization);
      await webDav.downloadTo(zipFilePath, true);
      FileUtils.delete(backupPath);
      await ZipUtils.unZipToPath(zipFilePath, backupPath);
      await Restore.restoreUnzipped(backupPath);
      await Backup.writeLastBackup(Date.now());
    });
  }

  /**
   * 上游 suspend fun getBookProgress(name, author): BookProgress?（AppWebDav.kt:428-448）。
   * 先 GET 进度文件；404 / 非 JSON / 任何异常一律 null（上游 runCatching 同一语义）。
   */
  async getBookProgress(name: string, author: string): Promise<BookProgress | null> {
    const authorization: Authorization | null = this.authorizationValue;
    if (authorization === null) {
      return null;
    }
    try {
      const url: string = this.getProgressUrl(name, author);
      const bytes: Uint8Array = await new WebDav(url, authorization).download();
      const json: string = forName('utf-8').decode(bytes);
      if (!isJson(json)) {
        return null;
      }
      return parseBookProgress(json);
    } catch (err) {
      return null;
    }
  }

  /**
   * 上游 suspend fun uploadBookProgress(bookProgress, onSuccess): Boolean（AppWebDav.kt:390-409）。
   * 未初始化 / 未开同步开关 / 上传失败都返回 false；成功返回 true。
   */
  async uploadBookProgress(progress: BookProgress): Promise<boolean> {
    try {
      const authorization: Authorization | null = this.authorizationValue;
      if (authorization === null) {
        return false;
      }
      if (!this.backupGateway.currentSettings.syncBookProgress) {
        return false;
      }
      const json: string = bookProgressToJson(progress);
      const url: string = this.getProgressUrl(progress.name, progress.author);
      await new WebDav(url, authorization).upload(utf8Encode(json), 'application/json');
      return true;
    } catch (err) {
      return false;
    }
  }

  /**
   * 上游 val rootWebDavUrl（AppWebDav.kt:129-139）：默认坚果云地址、补尾斜杠、再拼 webDavDir。
   */
  private rootWebDavUrl(): string {
    const settings: BackupSettings = this.backupGateway.currentSettings;
    const configUrl: string = settings.webDavUrl.trim();
    let url: string = configUrl.length === 0 ? AppWebDav.DEFAULT_WEBDAV_URL : configUrl;
    if (!url.endsWith('/')) {
      url = url + '/';
    }
    const dir: string = settings.webDavDir.trim();
    if (dir.length > 0) {
      url = url + dir + '/';
    }
    return url;
  }

  /** 上游 private val bookProgressUrl get() = "${rootWebDavUrl}bookProgress/" */
  private bookProgressUrl(): string {
    return this.rootWebDavUrl() + 'bookProgress/';
  }

  /** 上游 private val exportsWebDavUrl get() = "${rootWebDavUrl}books/"（AppWebDav.kt:72） */
  private exportsWebDavUrl(): string {
    return this.rootWebDavUrl() + 'books/';
  }

  /** 上游 private val bgWebDavUrl get() = "${rootWebDavUrl}background/"（AppWebDav.kt:73） */
  private bgWebDavUrl(): string {
    return this.rootWebDavUrl() + 'background/';
  }

  /** 上游 getProgressUrl（AppWebDav.kt:410-412） */
  private getProgressUrl(name: string, author: string): string {
    return this.bookProgressUrl() + this.getProgressFileName(name, author);
  }

  /**
   * 上游 getProgressFileName（AppWebDav.kt:414-416）：
   * UrlUtil.replaceReservedChar("${name}_${author}".normalizeFileName()) + ".json"
   * —— 顺序不能反（先截非法文件名字符，再做 URL 保留字符转义）。
   */
  private getProgressFileName(name: string, author: string): string {
    return UrlUtil.replaceReservedChar(normalizeFileName(name + '_' + author)) + '.json';
  }

  private setState(state: WebDavConfigState): void {
    this.configStateValue = state;
    const snapshot: Array<(state: WebDavConfigState) => void> = this.listeners.slice();
    for (let i = 0; i < snapshot.length; i++) {
      snapshot[i](state);
    }
  }

  private snapshotConfig(): AppliedWebDavConfig {
    const settings: BackupSettings = this.backupGateway.currentSettings;
    return new AppliedWebDavConfig(settings.webDavUrl, settings.webDavAccount,
      settings.webDavPassword, settings.webDavDir);
  }

  /** Mutex 替身：把 task 排到队尾，前一个完成后才执行 */
  private async withLock(task: () => Promise<void>): Promise<void> {
    const previous: Promise<void> = this.configTail;
    let release: () => void = () => {};
    this.configTail = new Promise<void>((resolve: () => void) => {
      release = resolve;
    });
    await previous;
    try {
      await task();
    } finally {
      release();
    }
  }
}

/** 上游 GSON.toJson(BookProgress)：字段顺序 = data class 声明顺序（name, author, index, pos, time, title） */
function bookProgressToJson(progress: BookProgress): string {
  return JSON.stringify(progress);
}

/** 上游 GSON.fromJsonObject<BookProgress>(json)：缺字段回落 BookProgress 的默认值 */
function parseBookProgress(json: string): BookProgress | null {
  const parsed: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
  const progress: BookProgress = new BookProgress();
  progress.name = readText(parsed, 'name');
  progress.author = readText(parsed, 'author');
  progress.durChapterIndex = readInt(parsed, 'durChapterIndex');
  progress.durChapterPos = readInt(parsed, 'durChapterPos');
  progress.durChapterTime = readInt(parsed, 'durChapterTime');
  progress.durChapterTitle = readNullableText(parsed, 'durChapterTitle');
  return progress;
}

/** 上游 String.isJson()：trim 后以 { 或 [ 开头且能解析 */
function isJson(text: string): boolean {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return false;
  }
  const first: string = trimmed.charAt(0);
  if (first !== '{' && first !== '[') {
    return false;
  }
  try {
    JSON.parse(trimmed);
    return true;
  } catch (err) {
    return false;
  }
}

function readText(json: Record<string, Object>, key: string): string {
  const value: Object = json[key];
  if (typeof value === 'string') {
    return value as string;
  }
  return '';
}

function readNullableText(json: Record<string, Object>, key: string): string | null {
  const value: Object = json[key];
  if (typeof value === 'string') {
    return value as string;
  }
  return null;
}

function readInt(json: Record<string, Object>, key: string): number {
  const value: Object = json[key];
  if (typeof value === 'number') {
    return Math.trunc(value as number);
  }
  return 0;
}

function messageOf(err: Object): string {
  if (err instanceof Error) {
    return err.message;
  }
  return '未知错误';
}
