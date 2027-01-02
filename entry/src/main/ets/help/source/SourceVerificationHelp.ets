/**
 * 上游：app/src/main/java/io/legado/app/help/source/SourceVerificationHelp.kt（144 行）
 *
 * 源验证：getVerificationResult（验证码/防爬/滑块/点击字符，阻塞等待用户回填结果）、startBrowser（内置浏览器取页面）、
 * checkResult / setResult / getResult / clearResult（结果暂存 + 唤醒等待者）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H5」）：
 *  - LockSupport.parkNanos(this, 1.minutes) + LockSupport.unpark(Thread) + IntentData 暂存 Thread
 *    → VerificationWaiter（Promise：checkResult 调 unpark 唤醒；无 1 分钟轮询超时——无人回填时挂起等待，
 *    与上游永久循环阻塞等价；失效范围：不建模真实线程挂起/中断）；
 *  - CacheManager.putMemory(key, url to result)（Any Pair）→ 产品内存缓存只存 string：以 JSON [url,result]
 *    承载（getResult 解码，形状不符返回 null）；clearResult 走 CacheManager.delete；
 *  - 页面跳转 appCtx.startActivity<VerificationCodeActivity> / MainActivity.createWebViewIntent → 可注入
 *    SourceVerificationRouter（configureRouter）；未注入为 LoggingRouter（仅记日志，不打开页面）；
 *    失效范围：未接线前验证码页/内置浏览器不会打开；
 *  - OtherSettingsGateway.currentSettings.blockSourceBrowser（Koin）→ SettingsGateways.other.currentSettings
 *    （可注入 configureBrowserBlocked 覆盖，测试用）；
 *  - appCtx.toastOnUi(R.string.block_source_browser_error) → 可注入 toast 钩子（configureToast），
 *    文字取产品 string.json base 同值「Blocked: sources are not allowed to open the built-in browser」；
 *  - AppLog.putDebug → Logger.info；R.string.block_source_browser_error → 字面量（同值，不搬多语言解析）；
 *  - source.getTag()（BookSource 产品无此方法）→ 本地 sourceTag（BookSource.bookSourceName / RssSource.sourceName）；
 *    getSourceType() 复用 help/source/BaseSourceExtensions.ets；
 *  - 上游返回 Pair<String,String> → ArkTS 无元组 / Pair，返回 string[]（[0]=url，[1]=result），调用方按位取。
 */
import { BookSource } from '../../data/entities/BookSource';
import { RssSource } from '../../data/entities/RssSource';
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import { SettingsGateways } from '../config/settings/SettingsGateways';
import { CacheManager } from '../CacheManager';
import { IntentData } from '../IntentData';
import { isMainThread } from '../../utils/HandlerUtils';
import { getSourceType } from './BaseSourceExtensions';
import { Logger } from '../../utils/AppLog';

export type VerificationSource = BookSource | RssSource;

/** 上游 VerificationCodeActivity intent extras（imageUrl / sourceOrigin / sourceName / sourceType）。 */
export class VerificationStartParams {
  imageUrl: string = '';
  sourceOrigin: string = '';
  sourceName: string = '';
  sourceType: number = 0;
}

/** 上游 MainActivity.createWebViewIntent 的参数面。 */
export class BrowserStartParams {
  title: string = '';
  url: string = '';
  sourceOrigin: string = '';
  sourceName: string = '';
  sourceType: number = 0;
  saveResult: boolean = false;
  refetchAfterSuccess: boolean = true;
  html: string | null = null;
}

/** 页面路由端口（上游 Android Activity/Intent 启动的等价物）。 */
export interface SourceVerificationRouter {
  startVerification(params: VerificationStartParams): void;
  startBrowser(params: BrowserStartParams): void;
}

/** 上游 LockSupport.parkNanos/unpark + Thread 暂存的等价物：可被 unpark 唤醒的等待者。 */
class VerificationWaiter {
  private resumed: boolean = false;
  private resolvers: (() => void)[] = [];

  unpark(): void {
    if (this.resumed) {
      return;
    }
    this.resumed = true;
    const waiting: (() => void)[] = this.resolvers;
    this.resolvers = [];
    for (let i: number = 0; i < waiting.length; i++) {
      waiting[i]();
    }
  }

  wait(): Promise<void> {
    if (this.resumed) {
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void) => {
      this.resolvers.push(resolve);
    });
  }
}

/** 未接线路由：只记日志，不打开页面（与上游起 Activity 不同，失效范围见文件头）。 */
class LoggingRouter implements SourceVerificationRouter {
  startVerification(params: VerificationStartParams): void {
    Logger.warn('SourceVerificationHelp: 验证码页路由未接线（imageUrl=' + params.imageUrl + '）');
  }

  startBrowser(params: BrowserStartParams): void {
    Logger.warn('SourceVerificationHelp: 内置浏览器路由未接线（url=' + params.url + '）');
  }
}

function sourceTag(source: VerificationSource): string {
  if (source instanceof BookSource) {
    return source.bookSourceName;
  }
  return (source as RssSource).sourceName;
}

export class SourceVerificationHelp {
  /** 产品 string.json base 同值（上游 R.string.block_source_browser_error 的 en 资源）。 */
  static readonly BLOCKED_MESSAGE: string =
    'Blocked: sources are not allowed to open the built-in browser';

  private static router: SourceVerificationRouter = new LoggingRouter();
  private static browserBlockedProvider: (() => boolean) | null = null;
  private static toastHook: ((message: string) => void) | null = null;

  static configureRouter(router: SourceVerificationRouter | null): void {
    SourceVerificationHelp.router = router === null ? new LoggingRouter() : router;
  }

  static configureBrowserBlocked(provider: (() => boolean) | null): void {
    SourceVerificationHelp.browserBlockedProvider = provider;
  }

  static configureToast(hook: ((message: string) => void) | null): void {
    SourceVerificationHelp.toastHook = hook;
  }

  private static isBrowserBlocked(): boolean {
    if (SourceVerificationHelp.browserBlockedProvider !== null) {
      return SourceVerificationHelp.browserBlockedProvider();
    }
    return SettingsGateways.other.currentSettings.blockSourceBrowser;
  }

  private static notifyBrowserBlocked(source: VerificationSource): void {
    Logger.info('已阻止书源「' + sourceTag(source) + '」打开内置浏览器');
    const message: string = SourceVerificationHelp.BLOCKED_MESSAGE;
    if (SourceVerificationHelp.toastHook !== null) {
      SourceVerificationHelp.toastHook(message);
    } else {
      Logger.warn(message);
    }
  }

  private static resultKeyOf(sourceKey: string): string {
    return sourceKey + '_verificationResult';
  }

  /**
   * 获取书源验证结果（图片验证码 / 防爬 / 滑动验证码 / 点击字符等）。
   * 返回 [url, result]（上游 Pair<String, String>）。
   */
  static async getVerificationResult(source: VerificationSource | null, url: string, title: string,
    useBrowser: boolean, refetchAfterSuccess: boolean = true, html: string | null = null): Promise<string[]> {
    if (source === null) {
      throw new NoStackTraceException('getVerificationResult parameter source cannot be null');
    }
    if (!(url.length < 64 * 1024)) {
      throw new Error('getVerificationResult parameter url too long');
    }
    if (isMainThread()) {
      throw new Error('getVerificationResult must be called on a background thread');
    }
    if (useBrowser && SourceVerificationHelp.isBrowserBlocked()) {
      SourceVerificationHelp.notifyBrowserBlocked(source);
      throw new NoStackTraceException(SourceVerificationHelp.BLOCKED_MESSAGE);
    }
    const sourceKey: string = source.getKey();
    const key: string = SourceVerificationHelp.resultKeyOf(sourceKey);
    SourceVerificationHelp.clearResult(sourceKey);
    const waiter: VerificationWaiter = new VerificationWaiter();
    IntentData.put(key, waiter);
    if (!useBrowser) {
      const params: VerificationStartParams = new VerificationStartParams();
      params.imageUrl = url;
      params.sourceOrigin = sourceKey;
      params.sourceName = sourceTag(source);
      params.sourceType = getSourceType(source);
      SourceVerificationHelp.router.startVerification(params);
    } else {
      SourceVerificationHelp.startBrowserInternal(source, url, title, true, refetchAfterSuccess, html);
    }
    let waitUserInput: boolean = false;
    while (SourceVerificationHelp.getResult(sourceKey) === null) {
      if (!waitUserInput && html === null) {
        Logger.info('等待返回验证结果...');
        waitUserInput = true;
      }
      await waiter.wait();
    }
    const result: string[] | null = SourceVerificationHelp.getResult(sourceKey);
    if (result === null) {
      throw new NoStackTraceException('验证结果为空');
    }
    SourceVerificationHelp.clearResult(sourceKey);
    if (result[1].length === 0) {
      throw new NoStackTraceException('验证结果为空');
    }
    return result;
  }

  /** 启动内置浏览器（上游 saveResult/refetchAfterSuccess 可空，按 == true / != false 取真值）。 */
  static startBrowser(source: VerificationSource | null, url: string, title: string,
    saveResult: boolean = false, refetchAfterSuccess: boolean = true, html: string | null = null): void {
    if (source === null) {
      throw new NoStackTraceException('startBrowser parameter source cannot be null');
    }
    if (!(url.length < 64 * 1024)) {
      throw new Error('startBrowser parameter url too long');
    }
    if (SourceVerificationHelp.isBrowserBlocked()) {
      SourceVerificationHelp.notifyBrowserBlocked(source);
      return;
    }
    const waiter: VerificationWaiter = new VerificationWaiter();
    IntentData.put(SourceVerificationHelp.resultKeyOf(source.getKey()), waiter);
    SourceVerificationHelp.startBrowserInternal(source, url, title, saveResult === true,
      refetchAfterSuccess !== false, html);
  }

  private static startBrowserInternal(source: VerificationSource, url: string, title: string,
    saveResult: boolean, refetchAfterSuccess: boolean, html: string | null): void {
    const params: BrowserStartParams = new BrowserStartParams();
    params.title = title;
    params.url = url;
    params.sourceOrigin = source.getKey();
    params.sourceName = sourceTag(source);
    params.sourceType = getSourceType(source);
    params.saveResult = saveResult;
    params.refetchAfterSuccess = refetchAfterSuccess;
    params.html = html;
    SourceVerificationHelp.router.startBrowser(params);
  }

  static checkResult(sourceKey: string): void {
    if (SourceVerificationHelp.getResult(sourceKey) === null) {
      SourceVerificationHelp.setResult(sourceKey, '');
    }
    const thread: Object | null = IntentData.get(SourceVerificationHelp.resultKeyOf(sourceKey));
    if (thread instanceof VerificationWaiter) {
      thread.unpark();
    }
  }

  static setResult(sourceKey: string, result: string, url: string = ''): void {
    // 上游 CacheManager.putMemory(key, url to result)：产品内存缓存只存 string，以 JSON [url,result] 承载
    CacheManager.putMemory(SourceVerificationHelp.resultKeyOf(sourceKey), JSON.stringify([url, result]));
  }

  static getResult(sourceKey: string): string[] | null {
    const raw: string | null = CacheManager.getFromMemory(SourceVerificationHelp.resultKeyOf(sourceKey));
    if (raw === null) {
      return null;
    }
    try {
      const pair: Object[] = JSON.parse(raw) as Object[];
      if (!Array.isArray(pair) || pair.length !== 2) {
        return null;
      }
      if (typeof pair[0] !== 'string' || typeof pair[1] !== 'string') {
        return null;
      }
      return [pair[0] as string, pair[1] as string];
    } catch (err) {
      return null;
    }
  }

  static clearResult(sourceKey: string): void {
    CacheManager.delete(SourceVerificationHelp.resultKeyOf(sourceKey));
  }
}
