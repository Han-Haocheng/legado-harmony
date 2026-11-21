/**
 * 上游 help/http/HttpHelper.kt 的装配部分逐行对应。
 *
 * 上游是一组 top-level lazy val（okHttpClient / okHttpClientManga / cookieJar / getProxyClient /
 * HttpCacheType / getHttpCacheSize / clearHttpCache），ArkTS 没有 lazy val，改成 HttpHelper 静态成员 +
 * 一次性 init：
 *   HttpHelper.init(cacheDir, new OhosCacheFileSystem(), () => settings)   // 宿主启动时调一次
 *   HttpHelper.okHttpClient()    <-> 上游 okHttpClient
 *   HttpHelper.okHttpClientManga() <-> 上游 okHttpClientManga
 *   HttpHelper.getProxyClient(proxy) <-> 上游 getProxyClient(proxy)
 *
 * 上游的 userAgent / cronetEnabled 来自 domain 层 DownloadCacheSettingsGateway（本层不能反向依赖），
 * 因此由宿主注入 settingsProvider；未注入时用空 UA（与上游 settings 未初始化前的行为一致）。
 */
import { OhosHttpEngine } from './OhosHttpEngine';
import { OhosCacheFileSystem } from './CacheFileSystemOhos';
import { CacheFileSystem, HttpCache } from './HttpCache';
import { OkHttpClient } from './OkHttpClient';
import { ProxySpec } from './HttpEngine';
import { HttpClientConfig, createOkHttpClient, createOkHttpClientManga } from './HttpClientFactory';
import { MemoryCookieJar, memoryCookieJar } from './HttpClientInterceptors';
import { Interceptor } from './Interceptor';
import { Logger } from '../../utils/AppLog';

/** 上游 enum class HttpCacheType(val dirName: String, val maxSize: Long) */
export class HttpCacheType {
  static readonly COVER: HttpCacheType = new HttpCacheType('http_cache', 100 * 1024 * 1024);
  static readonly MANGA: HttpCacheType = new HttpCacheType('manga_cache', 100 * 1024 * 1024);

  readonly dirName: string;
  readonly maxSize: number;

  constructor(dirName: string, maxSize: number) {
    this.dirName = dirName;
    this.maxSize = maxSize;
  }
}

/** 上游 cacheSettingsGateway.currentSettings 的两个字段 */
export class HttpSettings {
  userAgent: string = '';
  cronetEnabled: boolean = false;
}

export class HttpHelper {
  private static cacheDirValue: string = '';
  private static fileSystemValue: CacheFileSystem = new OhosCacheFileSystem();
  private static settingsProvider: () => HttpSettings = () => new HttpSettings();
  private static mainClient: OkHttpClient | null = null;
  private static mangaClient: OkHttpClient | null = null;
  private static mangaProgressInterceptor: Interceptor | null = null;
  private static mangaRateLimitInterceptor: Interceptor | null = null;
  private static coverFileCacheCleaner: (() => Promise<void>) | null = null;
  private static readonly proxyClientCache: Map<string, OkHttpClient> = new Map<string, OkHttpClient>();

  /** 宿主启动时调用一次（上游的 lazy val 首次访问即初始化，这里显式化以便注入 cacheDir） */
  static init(cacheDir: string, fileSystem: CacheFileSystem,
    settingsProvider: () => HttpSettings): void {
    HttpHelper.cacheDirValue = cacheDir;
    HttpHelper.fileSystemValue = fileSystem;
    HttpHelper.settingsProvider = settingsProvider;
    HttpHelper.mainClient = null;
    HttpHelper.mangaClient = null;
    HttpHelper.proxyClientCache.clear();
  }

  /** 上游 val cookieJar */
  static cookieJar(): MemoryCookieJar {
    return memoryCookieJar;
  }

  static httpCache(type: HttpCacheType): HttpCache | null {
    if (HttpHelper.cacheDirValue.length === 0) {
      return null;
    }
    return new HttpCache(HttpHelper.cacheDirValue + '/' + type.dirName, type.maxSize,
      HttpHelper.fileSystemValue);
  }

  /** 上游 val okHttpClient */
  static okHttpClient(): OkHttpClient {
    const existing: OkHttpClient | null = HttpHelper.mainClient;
    if (existing !== null) {
      return existing;
    }
    const settings: HttpSettings = HttpHelper.settingsProvider();
    const config = new HttpClientConfig();
    config.engine = new OhosHttpEngine();
    config.cache = HttpHelper.httpCache(HttpCacheType.COVER);
    config.userAgent = settings.userAgent;
    config.cronetEnabled = settings.cronetEnabled;
    const client: OkHttpClient = createOkHttpClient(config);
    HttpHelper.mainClient = client;
    return client;
  }

  /**
   * 上游 val okHttpClientManga：okHttpClient.newBuilder() 换缓存 + 在 index 1 插进度/限速拦截器。
   * 进度与限速属于其它域，通过 setMangaInterceptors 注入；未注入时与原客户端一致。
   */
  static okHttpClientManga(): OkHttpClient {
    const existing: OkHttpClient | null = HttpHelper.mangaClient;
    if (existing !== null) {
      return existing;
    }
    const base: OkHttpClient = HttpHelper.okHttpClient();
    const client: OkHttpClient = createOkHttpClientManga(base,
      HttpHelper.httpCache(HttpCacheType.MANGA), HttpHelper.mangaProgressInterceptor,
      HttpHelper.mangaRateLimitInterceptor);
    HttpHelper.mangaClient = client;
    return client;
  }

  /** 注入漫画进度回调 / 并发限速拦截器（上游直接 new 在 interceptors().add(1, ...) 里） */
  static setMangaInterceptors(progress: Interceptor | null,
    rateLimit: Interceptor | null): void {
    HttpHelper.mangaProgressInterceptor = progress;
    HttpHelper.mangaRateLimitInterceptor = rateLimit;
    HttpHelper.mangaClient = null;
  }

  /**
   * 上游 fun getProxyClient(proxy: String? = null): OkHttpClient
   * 解析 `(http|socks4|socks5)://(.*):(\d{2,5})(@.*@.*)?`（正则与 group 下标照抄）。
   */
  static getProxyClient(proxy: string | null): OkHttpClient {
    if (proxy === null || proxy.trim().length === 0) {
      return HttpHelper.okHttpClient();
    }
    const cached: OkHttpClient | undefined = HttpHelper.proxyClientCache.get(proxy);
    if (cached !== undefined) {
      return cached;
    }
    const regex: RegExp = /(http|socks4|socks5):\/\/(.*):(\d{2,5})(@.*@.*)?/;
    const match: RegExpExecArray | null = regex.exec(proxy);
    if (match === null) {
      // 上游 ms.first() 在无匹配时抛 NoSuchElementException
      throw new Error('no proxy matched: ' + proxy);
    }
    const type: string = match[1] === 'http' ? 'http' : 'socks';
    const host: string = match[2];
    const port: number = Number(match[3]);
    let username: string = '';
    let password: string = '';
    const auth: string | undefined = match[4];
    if (auth !== undefined && auth.length > 0) {
      const segments: string[] = auth.split('@');
      username = segments[1];
      password = segments[2];
    }
    if (host.length === 0) {
      return HttpHelper.okHttpClient();
    }
    const config = new HttpClientConfig();
    config.engine = HttpHelper.okHttpClient().engine();
    config.cache = HttpHelper.httpCache(HttpCacheType.COVER);
    config.userAgent = HttpHelper.settingsProvider().userAgent;
    config.cronetEnabled = HttpHelper.settingsProvider().cronetEnabled;
    config.proxy = new ProxySpec(type, host, port, username, password);
    const client: OkHttpClient = createOkHttpClient(config);
    HttpHelper.proxyClientCache.set(proxy, client);
    return client;
  }

  /** 上游 fun getHttpCacheSize(type): Long */
  static async getHttpCacheSize(type: HttpCacheType): Promise<number> {
    const cache: HttpCache | null = HttpHelper.httpCache(type);
    if (cache === null) {
      return 0;
    }
    return cache.size();
  }

  /**
   * 上游 fun clearHttpCache(type)：COVER 同时清持久化封面文件缓存（CoverFileCache，位于其它域，
   * 通过 setCoverFileCacheCleaner 注入），MANGA 只清漫画缓存。
   */
  static async clearHttpCache(type: HttpCacheType): Promise<void> {
    const cache: HttpCache | null = HttpHelper.httpCache(type);
    if (cache !== null) {
      await cache.delete();
    }
    if (type === HttpCacheType.COVER) {
      const cleaner: (() => Promise<void>) | null = HttpHelper.coverFileCacheCleaner;
      if (cleaner !== null) {
        await cleaner();
      }
    }
  }

  static setCoverFileCacheCleaner(cleaner: (() => Promise<void>) | null): void {
    HttpHelper.coverFileCacheCleaner = cleaner;
  }

  /** 调试用：当前装配状态（不含敏感内容） */
  static describe(): string {
    return 'HttpHelper{cacheDir=' + HttpHelper.cacheDirValue
      + ', main=' + (HttpHelper.mainClient === null ? 'null' : 'ready')
      + ', proxyClients=' + HttpHelper.proxyClientCache.size.toString() + '}';
  }
}
