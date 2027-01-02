/**
 * 上游：app/src/main/java/io/legado/app/help/update/AppUpdateGitHub.kt（361 行）
 *
 * GitHub / 镜像更新清单拉取与选择：AppUpdateGitHub（object）实现 AppUpdateInterface；
 * 清单优先（official/beta channel，mirror 优先前缀）、API 回落、tag 反查、SemVer 比较、GitHub API 异常文案。
 * 常量、方法名、分支顺序、排序/去重语义逐字对齐（repoPath / githubApiBaseUrl / manifestTimeoutMillis /
 * checkTimeoutMillis；checkVariant / endpoint / getLatestRelease / getManifestReleases / getManifestRelease /
 * fetchManifest / getApiReleases / parseReleaseList / getReleaseByTag / findManifestRelease / getApiReleaseByTag /
 * getGithubApiBody / addGithubApiHeaders / check / checkNow / resolveLatest / SemVer / versionCompare）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H6」）：
 *  - Koin `GlobalContext.get().get<OtherSettingsGateway>()` → SettingsGateways.other（产品唯一设置门面）；
 *  - `Coroutine.async(scope) { checkNow() }` → Coroutine.create(scope, DISPATCHER_IO, DEFAULT, DISPATCHER_MAIN, ...)；
 *  - `kotlinx.coroutines.withTimeoutOrNull / withTimeout` → utils/CoroutineExtensions 的
 *    withTimeoutOrNullAsync / withTimeoutAsync（Promise.race + 定时器，**不中止**已发出请求）；
 *    超时异常类用 utils/CoroutineExtensions.TimeoutCancellationException；
 *  - `okHttpClient.newCallResponse { ... }` → OkHttpUtils.newCallResponse(HttpHelper.okHttpClient(), 0, null, ...)；
 *  - `java.time.ZoneId` → githubApiException 第四参改 `zoneOffsetMinutes: number | null`（null=系统默认时区，
 *    数值=固定偏移分钟；DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm") 的等价格式化见 formatRateLimitReset）；
 *  - `GSON.fromJsonObject/fromJsonArray` → GithubRelease.fromJson / fromJsonOrNull / fromJsonArray（Gson 反射 → 手写绑定，
 *    见 AppReleaseInfo.ets 头注释）；
 *  - Kotlin `object AppUpdateGitHub : AppUpdateInterface` → 静态方法类 + `INSTANCE` 适配单例（ArkTS 接口只能由实例实现）；
 *  - 取消类异常按 CancellationException / TimeoutCancellationException 判型后原样外抛，其余异常在 fetchManifest 内吞成 null。
 */
import { AppConst } from '../../constant/AppConst';
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import { CancellationException, Coroutine, CoroutineStart, DISPATCHER_IO, DISPATCHER_MAIN } from '../coroutine/Coroutine';
import type { CoroutineScope } from '../coroutine/Coroutine';
import { TimeoutCancellationException, withTimeoutAsync, withTimeoutOrNullAsync } from '../../utils/CoroutineExtensions';
import { SettingsGateways } from '../config/settings/SettingsGateways';
import { HttpHelper } from '../http/HttpHelper';
import { newCallResponse, text } from '../http/OkHttpUtils';
import type { Headers } from '../http/Headers';
import type { RequestBuilder } from '../http/Request';
import type { Response } from '../http/Response';
import { AppProduct, AppReleaseInfo, AppVariant, GithubRelease } from './AppReleaseInfo';
import type { Asset } from './AppReleaseInfo';
import { AppUpdateEndpoint, UPDATE_MIRROR_PREFIX, mirrorUrl } from './AppUpdateEndpoint';
import { AppUpdateUpdateInfo } from './AppUpdate';
import type { AppUpdateInterface } from './AppUpdate';

const REPO_PATH: string = 'HapeLee/legado-with-MD3';
const GITHUB_API_BASE_URL: string = 'https://api.github.com/repos/' + REPO_PATH + '/releases';
const MANIFEST_TIMEOUT_MILLIS: number = 2500;
const CHECK_TIMEOUT_MILLIS: number = 15000;

/** 上游 private data class ManifestFeed(releases, viaMirror) */
class ManifestFeed {
  readonly releases: GithubRelease[];
  readonly viaMirror: boolean;

  constructor(releases: GithubRelease[], viaMirror: boolean) {
    this.releases = releases;
    this.viaMirror = viaMirror;
  }
}

/** 上游 private data class ManifestRelease(release, viaMirror) */
class ManifestRelease {
  readonly release: GithubRelease;
  readonly viaMirror: boolean;

  constructor(release: GithubRelease, viaMirror: boolean) {
    this.release = release;
    this.viaMirror = viaMirror;
  }
}

/** 上游 private data class ReleaseFeed(releases, viaMirror) */
class ReleaseFeed {
  readonly releases: AppReleaseInfo[];
  readonly viaMirror: boolean;

  constructor(releases: AppReleaseInfo[], viaMirror: boolean) {
    this.releases = releases;
    this.viaMirror = viaMirror;
  }
}

function messageOf(error: Object): string {
  if (error instanceof Error) {
    return (error as Error).message;
  }
  return String(error);
}

/** Kotlin `catch (error: CancellationException) { throw error }` 的判型替身 */
function isCancellation(error: Object): boolean {
  return error instanceof CancellationException || error instanceof TimeoutCancellationException;
}

/** 上游 private data class SemVer + companion fun parse(version) */
class SemVer {
  readonly major: number;
  readonly minor: number;
  readonly patch: number;
  readonly preRelease: string | null;

  constructor(major: number, minor: number, patch: number, preRelease: string | null = null) {
    this.major = major;
    this.minor = minor;
    this.patch = patch;
    this.preRelease = preRelease;
  }

  compareTo(other: SemVer): number {
    if (this.major !== other.major) {
      return this.major - other.major;
    }
    if (this.minor !== other.minor) {
      return this.minor - other.minor;
    }
    if (this.patch !== other.patch) {
      return this.patch - other.patch;
    }
    if (this.preRelease === null && other.preRelease !== null) {
      return 1;
    }
    if (this.preRelease !== null && other.preRelease === null) {
      return -1;
    }
    if (this.preRelease === null && other.preRelease === null) {
      return 0;
    }
    const aParts: string[] = (this.preRelease as string).split('.');
    const bParts: string[] = (other.preRelease as string).split('.');
    const maxLen: number = Math.max(aParts.length, bParts.length);
    for (let i: number = 0; i < maxLen; i++) {
      if (i >= aParts.length) {
        return -1;
      }
      if (i >= bParts.length) {
        return 1;
      }
      const a: string = aParts[i];
      const b: string = bParts[i];
      const isANum: boolean = /^[0-9]+$/.test(a);
      const isBNum: boolean = /^[0-9]+$/.test(b);
      if (isANum && isBNum) {
        const cmp: number = parseInt(a, 10) - parseInt(b, 10);
        if (cmp !== 0) {
          return cmp;
        }
      } else {
        if (a !== b) {
          // Kotlin String.compareTo：字典序，返回首个不同字符的码位差（或长度差）——不是归一化的 ±1
          return stringCompare(a, b);
        }
      }
    }
    return 0;
  }

  /** 上游 SemVer.parse：Regex("(\d+)\.(\d+)\.(\d+)(?:[-_]([\w.]+))?").find(version) */
  static parse(version: string): SemVer {
    const regex: RegExp = /(\d+)\.(\d+)\.(\d+)(?:[-_]([\w.]+))?/;
    const match: RegExpExecArray | null = regex.exec(version);
    if (match === null) {
      throw new Error('Invalid version: ' + version);
    }
    const preText: string = match[4] === undefined ? '' : match[4];
    const pre: string | null = preText.trim().length === 0 ? null : preText;
    return new SemVer(parseInt(match[1], 10), parseInt(match[2], 10), parseInt(match[3], 10), pre);
  }
}

/** Kotlin String.compareTo 的逐码位比较（返回首个不同字符的码位差或长度差） */
function stringCompare(a: string, b: string): number {
  const len: number = Math.min(a.length, b.length);
  for (let i: number = 0; i < len; i++) {
    const ca: number = a.charCodeAt(i);
    const cb: number = b.charCodeAt(i);
    if (ca !== cb) {
      return ca - cb;
    }
  }
  return a.length - b.length;
}

function pad2(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

/**
 * 上游 private fun formatRateLimitReset(value: String?, zoneId: ZoneId): String?
 * zoneOffsetMinutes = null 走本地时区（对应 ZoneId.systemDefault()）；否则按固定偏移分钟换算。
 */
function formatRateLimitReset(value: string | null, zoneOffsetMinutes: number | null): string | null {
  if (value === null || !/^[+-]?[0-9]+$/.test(value)) {
    return null;
  }
  const epochSeconds: number = parseInt(value, 10);
  if (isNaN(epochSeconds)) {
    return null;
  }
  const millis: number = epochSeconds * 1000;
  if (zoneOffsetMinutes === null) {
    const local: Date = new Date(millis);
    return local.getFullYear().toString() + '-' + pad2(local.getMonth() + 1) + '-' + pad2(local.getDate())
      + ' ' + pad2(local.getHours()) + ':' + pad2(local.getMinutes());
  }
  const shifted: Date = new Date(millis + zoneOffsetMinutes * 60000);
  return shifted.getUTCFullYear().toString() + '-' + pad2(shifted.getUTCMonth() + 1) + '-' + pad2(shifted.getUTCDate())
    + ' ' + pad2(shifted.getUTCHours()) + ':' + pad2(shifted.getUTCMinutes());
}

/**
 * 上游 internal fun githubApiException(code: Int, headers: Headers, body: String, zoneId: ZoneId = ZoneId.systemDefault())
 * 返回 NoStackTraceException（调用方 throw githubApiException(...)）。
 */
export function githubApiException(code: number, headers: Headers, body: string,
  zoneOffsetMinutes: number | null = null): NoStackTraceException {
  if (code === 403 || code === 429) {
    const retryAfterRaw: string | null = headers.get('Retry-After');
    const retryAfter: number | null = retryAfterRaw !== null && /^[+-]?[0-9]+$/.test(retryAfterRaw)
      ? parseInt(retryAfterRaw, 10) : null;
    if (retryAfter !== null && !isNaN(retryAfter)) {
      return new NoStackTraceException('GitHub API 请求受限，请在 ' + String(retryAfter) + ' 秒后重试');
    }
    if (headers.get('X-RateLimit-Remaining') === '0') {
      const resetAt: string | null = formatRateLimitReset(headers.get('X-RateLimit-Reset'), zoneOffsetMinutes);
      if (resetAt !== null) {
        return new NoStackTraceException('GitHub API 请求额度已用完，请在 ' + resetAt + ' 后重试');
      }
      return new NoStackTraceException('GitHub API 请求额度已用完，请稍后重试');
    }
    return new NoStackTraceException('GitHub API 暂时限制请求，请稍后重试');
  }
  let detail: string | null = null;
  try {
    const parsed: Object = JSON.parse(body) as Object;
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      const map: Record<string, Object> = parsed as Record<string, Object>;
      const messageValue: Object | undefined = map['message'];
      if (messageValue !== undefined && messageValue !== null) {
        const detailText: string = typeof messageValue === 'string' ? messageValue as string : String(messageValue);
        if (detailText.trim().length > 0) {
          detail = detailText;
        }
      }
    }
  } catch (e) {
    detail = null;
  }
  if (detail !== null) {
    return new NoStackTraceException('获取新版本出错(' + String(code) + '): ' + detail);
  }
  return new NoStackTraceException('获取新版本出错(' + String(code) + ')');
}

/** 上游 private fun Request.Builder.addGithubApiHeaders() */
function addGithubApiHeaders(builder: RequestBuilder): void {
  builder.header('Accept', 'application/vnd.github+json');
  builder.header('X-GitHub-Api-Version', '2026-03-10');
}

/** 上游 distinctBy { it.tagName }（保留首次出现） */
function distinctByTagName(releases: GithubRelease[]): GithubRelease[] {
  const seen: Set<string> = new Set<string>();
  const out: GithubRelease[] = [];
  for (const release of releases) {
    if (!seen.has(release.tagName)) {
      seen.add(release.tagName);
      out.push(release);
    }
  }
  return out;
}

/** AppUpdateInterface 的实现实例（上游 object 即单例；ArkTS 接口只能由实例实现） */
class AppUpdateGitHubImpl implements AppUpdateInterface {
  check(scope: CoroutineScope): Coroutine<AppUpdateUpdateInfo> {
    return AppUpdateGitHub.check(scope);
  }
}

/** 上游 object AppUpdateGitHub : AppUpdate.AppUpdateInterface */
export class AppUpdateGitHub {
  /** 单例门面（AppUpdate.gitHubUpdate 与 AppUpdateInterface 调用点用） */
  static readonly INSTANCE: AppUpdateInterface = new AppUpdateGitHubImpl();

  /** 上游 private val checkVariant（settings 缺失键回落 AppConst.appInfo.appVariant） */
  private static get checkVariant(): AppVariant {
    const variantValue: string = SettingsGateways.other.currentSettings.updateToVariant;
    if (variantValue === 'official_version') {
      return AppVariant.OFFICIAL;
    }
    if (variantValue === 'beta_release_version') {
      return AppVariant.BETA_RELEASE;
    }
    if (variantValue === 'all_version') {
      return AppVariant.ALL;
    }
    return AppConst.appInfo.appVariant;
  }

  /** 上游 private val endpoint: AppUpdateEndpoint */
  private static get endpoint(): AppUpdateEndpoint {
    return AppUpdateEndpoint.of(SettingsGateways.other.currentSettings.updateEndpoint);
  }

  private static async getLatestRelease(variant: AppVariant): Promise<ReleaseFeed> {
    const manifest: ManifestFeed | null = await AppUpdateGitHub.getManifestReleases(variant);
    if (manifest !== null) {
      const releases: AppReleaseInfo[] = [];
      for (const release of manifest.releases) {
        const infos: AppReleaseInfo[] = release.gitReleaseToAppReleaseInfo();
        for (const info of infos) {
          releases.push(info);
        }
      }
      releases.sort((a: AppReleaseInfo, b: AppReleaseInfo): number => b.createdAt - a.createdAt);
      return new ReleaseFeed(releases, manifest.viaMirror);
    }
    // 镜像模式只信任镜像清单：连不上时明确报错，不能静默当成“已是最新版本”。
    if (!AppUpdateGitHub.endpoint.usesGitHubApi) {
      throw new NoStackTraceException('无法获取更新信息，请检查网络或更换更新源');
    }
    const apiReleases: GithubRelease[] = await AppUpdateGitHub.getApiReleases(variant);
    const apiInfos: AppReleaseInfo[] = [];
    for (const release of apiReleases) {
      const infos: AppReleaseInfo[] = release.gitReleaseToAppReleaseInfo();
      for (const info of infos) {
        apiInfos.push(info);
      }
    }
    apiInfos.sort((a: AppReleaseInfo, b: AppReleaseInfo): number => b.createdAt - a.createdAt);
    return new ReleaseFeed(apiInfos, false);
  }

  private static async getManifestReleases(variant: AppVariant): Promise<ManifestFeed | null> {
    const channels: string[][] = [];
    if (variant === AppVariant.OFFICIAL) {
      channels.push(['official', 'false']);
    } else if (variant === AppVariant.BETA_RELEASE) {
      channels.push(['beta', 'true']);
    } else if (variant === AppVariant.ALL) {
      channels.push(['official', 'false']);
      channels.push(['beta', 'true']);
    } else {
      return null;
    }
    const releases: GithubRelease[] = [];
    let viaMirror: boolean = false;
    for (const channel of channels) {
      const expectsPreRelease: boolean = channel[1] === 'true';
      const release: ManifestRelease | null =
        await AppUpdateGitHub.getManifestRelease(channel[0], expectsPreRelease);
      if (release === null) {
        return null;
      }
      releases.push(release.release);
      // 只要有一份清单来自镜像，安装包也走镜像，避免清单与下载落在两条链路上。
      viaMirror = viaMirror || release.viaMirror;
    }
    return new ManifestFeed(releases, viaMirror);
  }

  private static async getManifestRelease(channel: string,
    expectsPreRelease: boolean): Promise<ManifestRelease | null> {
    const addresses: string[] = AppUpdateGitHub.endpoint.manifestUrls(REPO_PATH, channel);
    for (const address of addresses) {
      const release: GithubRelease | null = await AppUpdateGitHub.fetchManifest(address, expectsPreRelease);
      if (release === null) {
        continue;
      }
      return new ManifestRelease(release, address.startsWith(UPDATE_MIRROR_PREFIX));
    }
    return null;
  }

  private static async fetchManifest(address: string,
    expectsPreRelease: boolean): Promise<GithubRelease | null> {
    try {
      return await withTimeoutOrNullAsync<GithubRelease | null>(MANIFEST_TIMEOUT_MILLIS,
        async (): Promise<GithubRelease | null> => {
          const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
            (builder: RequestBuilder): void => {
              builder.url(address);
            });
          try {
            if (!response.isSuccessful()) {
              return null;
            }
            const release: GithubRelease | null = GithubRelease.fromJsonOrNull(text(response.body, null));
            if (release === null) {
              return null;
            }
            const assets: Asset[] = release.assets === null ? [] : release.assets;
            let hasValidAsset: boolean = false;
            for (const asset of assets) {
              if (asset.isValid) {
                hasValidAsset = true;
                break;
              }
            }
            if (release.isPreRelease === expectsPreRelease && hasValidAsset) {
              return release;
            }
            return null;
          } finally {
            response.close();
          }
        });
    } catch (error) {
      if (isCancellation(error as Object)) {
        throw error as Error;
      }
      return null;
    }
  }

  private static async getApiReleases(variant: AppVariant): Promise<GithubRelease[]> {
    if (variant === AppVariant.ALL) {
      const releases: GithubRelease[] = AppUpdateGitHub.parseReleaseList(
        await AppUpdateGitHub.getGithubApiBody(GITHUB_API_BASE_URL));
      let latestOfficial: GithubRelease | null = null;
      try {
        latestOfficial = GithubRelease.fromJson(
          await AppUpdateGitHub.getGithubApiBody(GITHUB_API_BASE_URL + '/latest'));
      } catch (error) {
        if (isCancellation(error as Object)) {
          throw error as Error;
        }
        latestOfficial = null;
      }
      const combined: GithubRelease[] = [];
      if (latestOfficial !== null) {
        combined.push(latestOfficial);
      }
      for (const release of releases) {
        combined.push(release);
      }
      return distinctByTagName(combined);
    }
    const url: string = variant === AppVariant.OFFICIAL
      ? GITHUB_API_BASE_URL + '/latest' : GITHUB_API_BASE_URL;
    const body: string = await AppUpdateGitHub.getGithubApiBody(url);
    if (variant === AppVariant.OFFICIAL) {
      try {
        return [GithubRelease.fromJson(body)];
      } catch (error) {
        throw new NoStackTraceException('解析失败 ' + messageOf(error as Object));
      }
    }
    if (variant === AppVariant.BETA_RELEASE) {
      return AppUpdateGitHub.parseReleaseList(body)
        .filter((it: GithubRelease): boolean => it.isPreRelease);
    }
    return [];
  }

  private static parseReleaseList(body: string): GithubRelease[] {
    try {
      return GithubRelease.fromJsonArray(body);
    } catch (error) {
      throw new NoStackTraceException('解析失败 ' + messageOf(error as Object));
    }
  }

  static async getReleaseByTag(tag: string): Promise<AppUpdateUpdateInfo | null> {
    const manifestRelease: ManifestRelease | null = await AppUpdateGitHub.findManifestRelease(tag);
    let release: GithubRelease | null = manifestRelease === null ? null : manifestRelease.release;
    if (release === null && AppUpdateGitHub.endpoint.usesGitHubApi) {
      release = await AppUpdateGitHub.getApiReleaseByTag(tag);
    }
    if (release === null) {
      return null;
    }
    const infos: AppReleaseInfo[] = release.gitReleaseToAppReleaseInfo();
    const info: AppReleaseInfo | null = infos.length > 0 ? infos[0] : null;
    if (info === null) {
      return null;
    }
    const viaMirror: boolean = manifestRelease !== null && manifestRelease.viaMirror;
    return new AppUpdateUpdateInfo(info.versionName, info.note,
      viaMirror ? mirrorUrl(info.downloadUrl) : info.downloadUrl, info.name);
  }

  private static async findManifestRelease(tag: string): Promise<ManifestRelease | null> {
    const channels: string[][] = tag.toLowerCase().indexOf('beta') >= 0
      ? [['beta', 'true'], ['official', 'false']]
      : [['official', 'false'], ['beta', 'true']];
    for (const channel of channels) {
      const release: ManifestRelease | null = await AppUpdateGitHub.getManifestRelease(channel[0],
        channel[1] === 'true');
      if (release === null) {
        continue;
      }
      if (release.release.tagName === tag) {
        return release;
      }
    }
    return null;
  }

  private static async getApiReleaseByTag(tag: string): Promise<GithubRelease | null> {
    const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
      (builder: RequestBuilder): void => {
        builder.url(GITHUB_API_BASE_URL + '/tags/' + tag);
        addGithubApiHeaders(builder);
      });
    try {
      if (response.code === 404) {
        return null;
      }
      const body: string = text(response.body, null);
      if (!response.isSuccessful()) {
        throw githubApiException(response.code, response.headers, body);
      }
      return GithubRelease.fromJsonOrNull(body);
    } finally {
      response.close();
    }
  }

  private static async getGithubApiBody(url: string): Promise<string> {
    const response: Response = await newCallResponse(HttpHelper.okHttpClient(), 0, null,
      (builder: RequestBuilder): void => {
        builder.url(url);
        addGithubApiHeaders(builder);
      });
    try {
      const body: string = text(response.body, null);
      if (!response.isSuccessful()) {
        throw githubApiException(response.code, response.headers, body);
      }
      if (body.trim().length === 0) {
        throw new NoStackTraceException('获取新版本出错');
      }
      return body;
    } finally {
      response.close();
    }
  }

  /** 上游 override fun check(scope: CoroutineScope): Coroutine<AppUpdate.UpdateInfo> */
  static check(scope: CoroutineScope): Coroutine<AppUpdateUpdateInfo> {
    return Coroutine.create<AppUpdateUpdateInfo>(scope, DISPATCHER_IO, CoroutineStart.DEFAULT, DISPATCHER_MAIN, null,
      (_scope: CoroutineScope): Promise<AppUpdateUpdateInfo> => AppUpdateGitHub.checkNow());
  }

  /** 上游 suspend fun checkNow(): AppUpdate.UpdateInfo */
  static async checkNow(): Promise<AppUpdateUpdateInfo> {
    try {
      return await withTimeoutAsync<AppUpdateUpdateInfo>(CHECK_TIMEOUT_MILLIS,
        (): Promise<AppUpdateUpdateInfo> => AppUpdateGitHub.resolveLatest());
    } catch (error) {
      if (error instanceof TimeoutCancellationException) {
        throw new NoStackTraceException('检查更新超时');
      }
      throw error as Error;
    }
  }

  private static async resolveLatest(): Promise<AppUpdateUpdateInfo> {
    const currentVersion: string = AppConst.appInfo.versionName;
    const variant: AppVariant = AppUpdateGitHub.checkVariant;
    const feed: ReleaseFeed = await AppUpdateGitHub.getLatestRelease(variant);
    const releases: AppReleaseInfo[] = feed.releases;
    const filtered: AppReleaseInfo[] = variant === AppVariant.ALL
      ? releases
      : releases.filter((r: AppReleaseInfo): boolean => r.appVariant === variant);
    let latest: AppReleaseInfo | null = null;
    for (const r of filtered) {
      try {
        if (AppUpdateGitHub.versionCompare(r.versionName, currentVersion) > 0) {
          latest = r;
          break;
        }
      } catch (e) {
        // 上游 catch (_: Exception) { false }：版本号不合法的条目跳过
      }
    }
    if (latest === null) {
      throw new NoStackTraceException('已是最新版本');
    }
    return new AppUpdateUpdateInfo(latest.versionName, latest.note,
      feed.viaMirror ? mirrorUrl(latest.downloadUrl) : latest.downloadUrl, latest.name);
  }

  /** 上游 companion fun String.versionCompare(other: String): Int（对象内扩展 → 静态方法 versionCompare(a, b)） */
  static versionCompare(version: string, other: string): number {
    return SemVer.parse(version).compareTo(SemVer.parse(other));
  }
}
