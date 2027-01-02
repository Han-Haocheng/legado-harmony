/**
 * 上游：app/src/main/java/io/legado/app/help/update/AppReleaseInfo.kt（140 行）
 *
 * 更新 Release 解析与资产选择：AppReleaseInfo / AppVariant / AppProduct / GithubRelease / Asset /
 * selectCompatibleAssets（ABI 优先级 + 产品标记过滤 + 旧包回退）/ gitReleaseToAppReleaseInfo /
 * assetToAppReleaseInfo。字段名、成员顺序、默认值、分支顺序逐字对齐。
 *
 * `AppVariant` 的 canonical 唯一真源在本文件（上游声明在 AppReleaseInfo.kt:19-25）；
 * constant/AppConst.ets 改引本文件，§5.1 禁两套（替换即删除）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H6」）：
 *  - `android.os.Build.SUPPORTED_ABIS` → 默认读 @ohos.deviceInfo.abiList（逗号分隔）；
 *    可经 registerSupportedAbisProvider 注入（重放/测试固定值）；
 *  - `io.legado.app.BuildConfig.MANGA_LOCAL_ENGINE` → 产品 core 构建口径 false（AppProduct.CORE）；
 *    可经 registerMangaLocalEngineProvider 注入（comic 构建 true → AppProduct.COMIC）；
 *  - `@Keep` / `@SerializedName` 注解不落代码：Gson 反射按 @SerializedName 绑定 → 本文件
 *    GithubRelease.fromJson / fromJsonOrNull / fromJsonArray + Asset.fromJsonObject 手工按 JSON 键
 *    （prerelease / tag_name / created_at / browser_download_url / content_type / download_count）绑定；
 *    缺字段回落 Kotlin 默认值（布尔 false、数值 0、字符串 null/''，与 Gson 反射缺字段行为同口径）；
 *    非法 JSON 抛错（调用方按 GSON.fromJsonObject(...).getOrNull() 的语义 catch）；
 *  - `java.time.Instant.parse(createdAt).toEpochMilli()` → parseInstantMillis（ISO-8601 instant 形状校验
 *    后 Date.parse），非法输入抛错（对应 DateTimeParseException）。
 */
import { NoStackTraceException } from '../../exception/NoStackTraceException';
import deviceInfo from '@ohos.deviceInfo';

/** 上游 enum class AppVariant（成员顺序逐字；canonical 唯一真源）。 */
export enum AppVariant {
  OFFICIAL = 0,
  BETA_RELEASE = 1,
  ALL = 2,
  UNKNOWN = 3,
}

/** 上游 BuildConfig.MANGA_LOCAL_ENGINE：产品 core 构建为 false。 */
const MANGA_LOCAL_ENGINE_DEFAULT: boolean = false;

let mangaLocalEngineProvider: (() => boolean) | null = null;

/** 宿主注入 BuildConfig.MANGA_LOCAL_ENGINE（comic 构建 = true）；null 还原 core 口径 false。 */
export function registerMangaLocalEngineProvider(provider: (() => boolean) | null): void {
  mangaLocalEngineProvider = provider;
}

function mangaLocalEngine(): boolean {
  const provider: (() => boolean) | null = mangaLocalEngineProvider;
  return provider === null ? MANGA_LOCAL_ENGINE_DEFAULT : provider();
}

let supportedAbisProvider: (() => string[]) | null = null;

/** 宿主注入 Build.SUPPORTED_ABIS；null 读 deviceInfo.abiList。 */
export function registerSupportedAbisProvider(provider: (() => string[]) | null): void {
  supportedAbisProvider = provider;
}

function supportedAbis(): string[] {
  const provider: (() => string[]) | null = supportedAbisProvider;
  if (provider !== null) {
    return provider();
  }
  try {
    const raw: string = deviceInfo.abiList;
    const parts: string[] = raw.split(',');
    const out: string[] = [];
    for (const part of parts) {
      const trimmed: string = part.trim();
      if (trimmed.length > 0) {
        out.push(trimmed);
      }
    }
    return out;
  } catch (e) {
    return [];
  }
}

/** 上游 data class AppReleaseInfo（字段顺序逐字）。 */
export class AppReleaseInfo {
  readonly appVariant: AppVariant;
  readonly createdAt: number;
  readonly note: string;
  readonly name: string;
  readonly downloadUrl: string;
  readonly assetUrl: string;
  readonly versionName: string;

  constructor(appVariant: AppVariant, createdAt: number, note: string, name: string,
    downloadUrl: string, assetUrl: string, versionName: string) {
    this.appVariant = appVariant;
    this.createdAt = createdAt;
    this.note = note;
    this.name = name;
    this.downloadUrl = downloadUrl;
    this.assetUrl = assetUrl;
    this.versionName = versionName;
  }
}

/**
 * 上游 enum class AppProduct(val tag: String) { CORE("core"), COMIC("comic") }：
 * ArkTS enum 不能带构造参数/companion → 类 + 静态常量实例（按 H1 AppUpdateEndpoint 先例）。
 */
export class AppProduct {
  static readonly CORE: AppProduct = new AppProduct('core');
  static readonly COMIC: AppProduct = new AppProduct('comic');

  readonly tag: string;

  private constructor(tag: string) {
    this.tag = tag;
  }

  /** 上游 AppProduct.entries（声明顺序 CORE, COMIC） */
  static get entries(): AppProduct[] {
    return [AppProduct.CORE, AppProduct.COMIC];
  }

  /** 上游 companion val current: AppProduct get() = if (BuildConfig.MANGA_LOCAL_ENGINE) COMIC else CORE */
  static get current(): AppProduct {
    return mangaLocalEngine() ? AppProduct.COMIC : AppProduct.CORE;
  }

  /** Kotlin enum name（CORE / COMIC） */
  get name(): string {
    return this === AppProduct.COMIC ? 'COMIC' : 'CORE';
  }

  toString(): string {
    return this.name;
  }
}

function stringField(obj: Record<string, Object>, key: string, fallback: string | null): string | null {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null) {
    return fallback;
  }
  return String(value);
}

function booleanField(obj: Record<string, Object>, key: string): boolean {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null) {
    return false;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

function intField(obj: Record<string, Object>, key: string): number {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null) {
    return 0;
  }
  if (typeof value === 'number') {
    return Math.trunc(value as number);
  }
  const parsed: number = parseInt(String(value), 10);
  return isNaN(parsed) ? 0 : parsed;
}

/**
 * 上游 data class GithubRelease（@SerializedName 三处：prerelease/tag_name/created_at）。
 * 字段缺失按 Gson 反射：对象字段 null、布尔 false；数组元素 null 由 fromJsonArray 过滤。
 */
export class GithubRelease {
  readonly assets: Asset[] | null;
  readonly body: string | null;
  readonly isPreRelease: boolean;
  readonly tagName: string;
  readonly name: string | null;
  readonly createdAt: string | null;

  constructor(assets: Asset[] | null, body: string | null, isPreRelease: boolean, tagName: string,
    name: string | null, createdAt: string | null) {
    this.assets = assets;
    this.body = body;
    this.isPreRelease = isPreRelease;
    this.tagName = tagName;
    this.name = name;
    this.createdAt = createdAt;
  }

  /** 上游 fun gitReleaseToAppReleaseInfo(supportedAbis = Build.SUPPORTED_ABIS.asList(), product = AppProduct.current) */
  gitReleaseToAppReleaseInfo(supportedAbisIn: string[] = supportedAbis(),
    product: AppProduct = AppProduct.current): AppReleaseInfo[] {
    const assets: Asset[] | null = this.assets;
    if (assets === null) {
      throw new NoStackTraceException('获取新版本出错');
    }
    const version: string = this.tagName;
    const note: string = this.body === null ? '' : this.body;
    return selectCompatibleAssets(assets, supportedAbisIn, product)
      .map((it: Asset): AppReleaseInfo => it.assetToAppReleaseInfo(this.isPreRelease, note, version));
  }

  /** GSON.fromJsonObject<GithubRelease>(json) 的严格版：非法 JSON / 非对象抛错 */
  static fromJson(json: string): GithubRelease {
    const raw: Object = JSON.parse(json) as Object;
    return GithubRelease.fromJsonElement(raw);
  }

  /** GSON.fromJsonObject<GithubRelease>(json).getOrNull() */
  static fromJsonOrNull(json: string | null): GithubRelease | null {
    if (json === null) {
      return null;
    }
    try {
      return GithubRelease.fromJson(json);
    } catch (e) {
      return null;
    }
  }

  /** GSON.fromJsonArray<GithubRelease>(json).getOrThrow()（null 元素过滤） */
  static fromJsonArray(json: string): GithubRelease[] {
    const raw: Object = JSON.parse(json) as Object;
    if (!Array.isArray(raw)) {
      throw new Error('期望 JSON 数组');
    }
    const out: GithubRelease[] = [];
    for (const item of raw as Object[]) {
      if (item === null || item === undefined) {
        continue;
      }
      out.push(GithubRelease.fromJsonElement(item));
    }
    return out;
  }

  private static fromJsonElement(element: Object): GithubRelease {
    if (element === null || element === undefined || typeof element !== 'object' || Array.isArray(element)) {
      throw new Error('期望 JSON 对象');
    }
    const obj: Record<string, Object> = element as Record<string, Object>;
    const assetsValue: Object | undefined = obj['assets'];
    let assets: Asset[] | null = null;
    if (assetsValue !== undefined && assetsValue !== null) {
      if (!Array.isArray(assetsValue)) {
        throw new Error('assets 不是 JSON 数组');
      }
      assets = [];
      for (const item of assetsValue as Object[]) {
        if (item === null || item === undefined) {
          continue;
        }
        if (typeof item !== 'object' || Array.isArray(item)) {
          throw new Error('assets 元素不是 JSON 对象');
        }
        assets.push(Asset.fromJsonObject(item as Record<string, Object>));
      }
    }
    return new GithubRelease(
      assets,
      stringField(obj, 'body', null),
      booleanField(obj, 'prerelease'),
      stringField(obj, 'tag_name', '') as string,
      stringField(obj, 'name', null),
      stringField(obj, 'created_at', null)
    );
  }
}

/** 上游 releaseAbis：ABI 匹配优先级（顺序即优先级）。 */
const RELEASE_ABIS: string[] = ['arm64-v8a', 'armeabi-v7a', 'x86_64', 'armeabi', 'x86'];

/** 上游 private val Asset.releaseAbi: String? = releaseAbis.firstOrNull { name.contains(it, ignoreCase = true) } */
function releaseAbiOf(asset: Asset): string | null {
  const lowerName: string = asset.name.toLowerCase();
  for (const abi of RELEASE_ABIS) {
    if (lowerName.indexOf(abi.toLowerCase()) >= 0) {
      return abi;
    }
  }
  return null;
}

/** 上游 private val Asset.releaseProduct: AppProduct? = AppProduct.entries.firstOrNull { name.contains("-" + it.tag + "-", ignoreCase = true) } */
function releaseProductOf(asset: Asset): AppProduct | null {
  const lowerName: string = asset.name.toLowerCase();
  for (const product of AppProduct.entries) {
    if (lowerName.indexOf('-' + product.tag.toLowerCase() + '-') >= 0) {
      return product;
    }
  }
  return null;
}

/** 上游 private fun List<Asset>.ofProduct(product: AppProduct?): List<Asset> */
function ofProduct(assets: Asset[], product: AppProduct | null): Asset[] {
  if (product === null) {
    return assets;
  }
  const tagged: Asset[] = assets.filter((asset: Asset): boolean => releaseProductOf(asset) !== null);
  if (tagged.length === 0) {
    return assets;
  }
  return tagged.filter((asset: Asset): boolean => releaseProductOf(asset) === product);
}

/** 上游 internal fun selectCompatibleAssets(assets, supportedAbis, product = null) */
export function selectCompatibleAssets(assets: Asset[], supportedAbisIn: string[],
  product: AppProduct | null = null): Asset[] {
  const validAssets: Asset[] = assets.filter((asset: Asset): boolean => asset.isValid);
  for (const supportedAbi of supportedAbisIn) {
    const matchingAssets: Asset[] = validAssets.filter((asset: Asset): boolean => {
      const abi: string | null = releaseAbiOf(asset);
      return abi !== null && abi.toLowerCase() === supportedAbi.toLowerCase();
    });
    if (matchingAssets.length > 0) {
      return ofProduct(matchingAssets, product);
    }
  }
  const noAbi: Asset[] = validAssets.filter((asset: Asset): boolean => releaseAbiOf(asset) === null);
  return ofProduct(noAbi, product);
}

/**
 * java.time.Instant.parse(createdAt).toEpochMilli() 的替身：
 * 只接受 ISO-8601 instant 形状 yyyy-MM-ddTHH:mm:ss[.fff…](Z|±HH:mm)，否则抛错。
 */
function parseInstantMillis(createdAt: string): number {
  const pattern: RegExp = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,9})?(Z|[+-]\d{2}:\d{2})$/;
  if (!pattern.test(createdAt)) {
    throw new Error('DateTimeParseException: ' + createdAt);
  }
  const millis: number = Date.parse(createdAt);
  if (isNaN(millis)) {
    throw new Error('DateTimeParseException: ' + createdAt);
  }
  return millis;
}

/** 上游 @Keep data class Asset（@SerializedName 四处：browser_download_url/content_type/created_at/download_count） */
export class Asset {
  readonly apkUrl: string;
  readonly contentType: string;
  readonly createdAt: string;
  readonly downloadCount: number;
  readonly id: number;
  readonly name: string;
  readonly state: string;
  readonly url: string;

  constructor(apkUrl: string, contentType: string, createdAt: string, downloadCount: number,
    id: number, name: string, state: string, url: string) {
    this.apkUrl = apkUrl;
    this.contentType = contentType;
    this.createdAt = createdAt;
    this.downloadCount = downloadCount;
    this.id = id;
    this.name = name;
    this.state = state;
    this.url = url;
  }

  /** 上游 val isValid get() = (contentType == "application/vnd.android.package-archive") && (state == "uploaded") */
  get isValid(): boolean {
    return this.contentType === 'application/vnd.android.package-archive' && this.state === 'uploaded';
  }

  /** 上游 fun assetToAppReleaseInfo(preRelease, note, version): AppReleaseInfo */
  assetToAppReleaseInfo(preRelease: boolean, note: string, version: string): AppReleaseInfo {
    const timestamp: number = parseInstantMillis(this.createdAt);
    const appVariant: AppVariant = preRelease ? AppVariant.BETA_RELEASE : AppVariant.OFFICIAL;
    return new AppReleaseInfo(appVariant, timestamp, note, this.name, this.apkUrl, this.url, version);
  }

  /** Gson 反射绑定 @SerializedName 的等价物（字段缺失：字符串 ''、数值 0） */
  static fromJsonObject(obj: Record<string, Object>): Asset {
    return new Asset(
      stringField(obj, 'browser_download_url', '') as string,
      stringField(obj, 'content_type', '') as string,
      stringField(obj, 'created_at', '') as string,
      intField(obj, 'download_count'),
      intField(obj, 'id'),
      stringField(obj, 'name', '') as string,
      stringField(obj, 'state', '') as string,
      stringField(obj, 'url', '') as string
    );
  }
}
