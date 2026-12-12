import { ThemeExportData } from '../../domain/model/settings/ThemeExportData';
import { ThemeExportDataJson } from './ThemeExportDataJson';
import { ThemePackageManifest } from './ThemePackageManifest';

/**
 * 主题导入导出（数据面）—— 上游 help/config/ThemeImportExport.kt（393 行）。
 *
 * 本文件只放**可脱离 UI 独立计算**的部分：
 *  - parseThemeData / parseLegacyThemeData：新格式直读 + 旧版 R8 混淆字段名还原（上游 :265-289、:296-366）；
 *  - SavedTheme / AppliedThemeAssets / PreparedTheme 三个数据类（上游 :374-393 的全字段）；
 *  - prepareForApply 的编排顺序（上游 :129-190）。
 *
 * 平台替身（C 类，见 README/PORTING.md）：
 *  - 上游直接 File.appCtx/FileOutputStream 写资源；本端把「解码 base64」与「落盘」抽成两个注入函数
 *    （decodeBase64 / ThemeAssetSink），本文件因此**不含任何平台 API**，可在 Node 下重放；
 *  - 上游 asset 目录（externalFilesDir/bgImage…）与 UUID 文件名属于「落盘形态」，由 sink 实现方决定，
 *    与 ThemePackageManager 的 saved_themes/theme_<name>/ 布局无关。
 */
export class SavedTheme {
  /** 上游 SavedTheme.name */
  name: string;
  /** 上游 SavedTheme.data */
  data: ThemeExportData;
  /** 上游 SavedTheme.packageRootPath（本端存字符串路径，File → string） */
  packageRootPath: string | null;
  /** 上游 SavedTheme.packageManifest */
  packageManifest: ThemePackageManifest | null;

  constructor(name: string, data: ThemeExportData,
    packageRootPath: string | null = null, packageManifest: ThemePackageManifest | null = null) {
    this.name = name;
    this.data = data;
    this.packageRootPath = packageRootPath;
    this.packageManifest = packageManifest;
  }
}

/** 上游 internal data class AppliedThemeAssets（File → string 路径） */
export class AppliedThemeAssets {
  lightCoverPaths: string[] = [];
  darkCoverPaths: string[] = [];
  paths: Map<string, string> = new Map<string, string>();
  createdFiles: string[] = [];
}

/** 上游 internal data class PreparedTheme */
export class PreparedTheme {
  data: ThemeExportData;
  appliedAssets: AppliedThemeAssets;

  constructor(data: ThemeExportData, appliedAssets: AppliedThemeAssets) {
    this.data = data;
    this.appliedAssets = appliedAssets;
  }
}

/** 把 base64 资源的落盘动作抽象出来：返回写好的绝对路径 */
export interface ThemeAssetSink {
  /** key 为上游 AssetSource.key（bgImageLight / navIconHome / appFontPath …） */
  writeAsset(key: string, bytes: Uint8Array): string;
}

export class ThemeImportExport {
  /**
   * 上游 parseThemeData（:265）：三种形态
   *  1) 新格式：root 同时有 appTheme 与 themeMode → GSON 直读；
   *  2) 旧版混淆：root 有 a / A / y0 → parseObfuscatedThemeV1；
   *  3) 其他 → null。
   */
  static parseThemeData(json: string): ThemeExportData | null {
    let root: Record<string, Object | null>;
    try {
      root = JSON.parse(json) as Record<string, Object | null>;
    } catch (err) {
      return null;
    }
    if (root === null || typeof root !== 'object') {
      return null;
    }
    if (ThemeImportExport.has(root, 'appTheme') && ThemeImportExport.has(root, 'themeMode')) {
      return ThemeExportDataJson.fromJsonObject(root);
    }
    if (ThemeImportExport.has(root, 'a') && ThemeImportExport.has(root, 'A')
      && ThemeImportExport.has(root, 'y0')) {
      return ThemeImportExport.parseObfuscatedThemeV1(root);
    }
    return null;
  }

  static parseLegacyThemeData(json: string): ThemeExportData | null {
    return ThemeImportExport.parseThemeData(json);
  }

  /**
   * 上游 parseObfuscatedThemeV1（:296-366）：R8 混淆字段名 → ThemeExportData。
   * 映射表逐项照抄；缺省值取上游 :string/:boolean/:int/:float 的默认参数。
   * 注意：该旧格式**没有**夜间配色、mainNavigationOrder、图集等字段，一律落类默认值（与上游一致）。
   */
  static parseObfuscatedThemeV1(raw: Record<string, Object | null>): ThemeExportData {
    const d: ThemeExportData = new ThemeExportData();
    d.appTheme = ThemeImportExport.str(raw, 'a', '0');
    d.themeMode = ThemeImportExport.str(raw, 'b', '0');
    d.isPureBlack = ThemeImportExport.boolOf(raw, 'c');
    d.composeEngine = ThemeImportExport.str(raw, 'd', 'material');
    d.paletteStyle = ThemeImportExport.str(raw, 'e', 'tonalSpot');
    d.materialVersion = ThemeImportExport.str(raw, 'f', 'material3');
    d.customMode = ThemeImportExport.nullableStr(raw, 'g');
    d.customContrast = ThemeImportExport.str(raw, 'h', 'Default');
    d.launcherIcon = ThemeImportExport.str(raw, 'i', 'ic_launcher');
    d.isPredictiveBackEnabled = ThemeImportExport.boolOf(raw, 'j', true);
    d.fontScale = ThemeImportExport.intOf(raw, 'k', 10);
    d.enableDeepPersonalization = ThemeImportExport.boolOf(raw, 'l');
    d.cPrimary = ThemeImportExport.intOf(raw, 'm');
    d.cNPrimary = ThemeImportExport.intOf(raw, 'n');
    d.themeColor = ThemeImportExport.intOf(raw, 'o');
    d.secondaryThemeColor = ThemeImportExport.intOf(raw, 'p');
    d.primaryTextColor = ThemeImportExport.intOf(raw, 'q');
    d.secondaryTextColor = ThemeImportExport.intOf(raw, 'r');
    d.themeBackgroundColor = ThemeImportExport.intOf(raw, 's');
    d.labelContainerColor = ThemeImportExport.intOf(raw, 't');
    d.bookInfoInputColor = ThemeImportExport.intOf(raw, 'u');
    d.containerOpacity = ThemeImportExport.intOf(raw, 'v', 100);
    d.enableItemDivider = ThemeImportExport.boolOf(raw, 'w');
    d.itemDividerWidth = ThemeImportExport.numOf(raw, 'x', 1);
    d.itemDividerLength = ThemeImportExport.numOf(raw, 'y', 80);
    d.itemDividerColor = ThemeImportExport.intOf(raw, 'z');
    d.enableBlur = ThemeImportExport.boolOf(raw, 'A');
    d.enableProgressiveBlur = ThemeImportExport.boolOf(raw, 'B');
    d.topBarBlurRadius = ThemeImportExport.intOf(raw, 'C', 24);
    d.bottomBarBlurRadius = ThemeImportExport.intOf(raw, 'D', 8);
    d.topBarBlurAlpha = ThemeImportExport.intOf(raw, 'E', 73);
    d.bottomBarBlurAlpha = ThemeImportExport.intOf(raw, 'F', 40);
    d.bottomBarLensRadius = ThemeImportExport.numOf(raw, 'G', 24);
    d.topBarOpacity = ThemeImportExport.intOf(raw, 'H', 100);
    d.bottomBarOpacity = ThemeImportExport.intOf(raw, 'I', 100);
    d.enableCustomTagColors = ThemeImportExport.boolOf(raw, 'J');
    d.customTagColorsJson = ThemeImportExport.nullableStr(raw, 'K');
    d.showHome = ThemeImportExport.boolOf(raw, 'L', true);
    d.showDiscovery = ThemeImportExport.boolOf(raw, 'M', true);
    d.showRss = ThemeImportExport.boolOf(raw, 'N', true);
    d.showStatusBar = ThemeImportExport.boolOf(raw, 'O', true);
    d.swipeAnimation = ThemeImportExport.boolOf(raw, 'P', true);
    d.showBottomView = ThemeImportExport.boolOf(raw, 'Q', true);
    d.useFloatingBottomBar = ThemeImportExport.boolOf(raw, 'R');
    d.useFloatingBottomBarLiquidGlass = ThemeImportExport.boolOf(raw, 'S');
    d.tabletInterface = ThemeImportExport.str(raw, 'T', 'auto');
    d.labelVisibilityMode = ThemeImportExport.str(raw, 'U', 'auto');
    const homePage: string = ThemeImportExport.str(raw, 'V', 'bookshelf');
    // 首页已删（#183 总账 8）：历史值 'home' 导入映射到书架（用户拍板 P1）
    d.defaultHomePage = homePage === 'home' ? 'bookshelf' : homePage;
    d.navIconHome = ThemeImportExport.str(raw, 'W');
    d.navIconBookshelf = ThemeImportExport.str(raw, 'X');
    d.navIconExplore = ThemeImportExport.str(raw, 'Y');
    d.navIconRss = ThemeImportExport.str(raw, 'Z');
    d.navIconMy = ThemeImportExport.str(raw, 'a0');
    d.useMiuixMonet = ThemeImportExport.boolOf(raw, 'b0');
    d.useFlexibleTopAppBar = ThemeImportExport.boolOf(raw, 'c0', true);
    d.bgImageLight = ThemeImportExport.nullableStr(raw, 'd0');
    d.bgImageDark = ThemeImportExport.nullableStr(raw, 'e0');
    d.bgImageBlurring = ThemeImportExport.intOf(raw, 'f0');
    d.bgImageNBlurring = ThemeImportExport.intOf(raw, 'g0');
    d.appFontPath = ThemeImportExport.nullableStr(raw, 'h0');
    d.coverLoadOnlyWifi = ThemeImportExport.boolOf(raw, 'i0');
    d.coverUseDefault = ThemeImportExport.boolOf(raw, 'j0');
    d.coverShowShadow = ThemeImportExport.boolOf(raw, 'k0');
    d.coverShowStroke = ThemeImportExport.boolOf(raw, 'l0', true);
    d.coverDefaultColor = ThemeImportExport.boolOf(raw, 'm0', true);
    d.coverDefaultImage = ThemeImportExport.str(raw, 'n0');
    d.coverTextColor = ThemeImportExport.intOf(raw, 'o0', -16777216);
    d.coverShadowColor = ThemeImportExport.intOf(raw, 'p0', -16777216);
    d.coverShowName = ThemeImportExport.boolOf(raw, 'q0', true);
    d.coverShowAuthor = ThemeImportExport.boolOf(raw, 'r0', true);
    d.coverDefaultImageDark = ThemeImportExport.str(raw, 's0');
    d.coverTextColorN = ThemeImportExport.intOf(raw, 't0', -1);
    d.coverShadowColorN = ThemeImportExport.intOf(raw, 'u0', -1);
    d.coverShowNameN = ThemeImportExport.boolOf(raw, 'v0', true);
    d.coverShowAuthorN = ThemeImportExport.boolOf(raw, 'w0', true);
    d.coverInfoOrientation = ThemeImportExport.str(raw, 'x0', '0');
    const assets: Object | null | undefined = raw['y0'];
    if (assets !== null && assets !== undefined) {
      const map: Record<string, Object> = assets as Record<string, Object>;
      const keys: string[] = Object.keys(map);
      const result: Map<string, string> = new Map<string, string>();
      for (let i: number = 0; i < keys.length; i++) {
        result.set(keys[i], String(map[keys[i]]));
      }
      d.assets = result;
    }
    return d;
  }

  /** 上游 prepareLegacyJson（:250） */
  static prepareLegacyJson(json: string, decodeBase64: (base64: string) => Uint8Array,
    sink: ThemeAssetSink): PreparedTheme | null {
    const data: ThemeExportData | null = ThemeImportExport.parseThemeData(json);
    if (data === null) {
      return null;
    }
    return ThemeImportExport.prepareForApply(data, decodeBase64, sink, true);
  }

  /**
   * 上游 prepareForApply（:129-190）：把内嵌 base64 资源落盘，并把路径写回 data。
   * 顺序：先处理非封面资源（background/container/nav/font），再按 applyCoverAssets 决定是否处理封面图集；
   * 落盘返回的路径组回 lightCoverPaths / darkCoverPaths / paths，封面以「,」拼回 coverDefaultImage(Dark)。
   */
  static prepareForApply(data: ThemeExportData, decodeBase64: (base64: string) => Uint8Array,
    sink: ThemeAssetSink, applyEmbeddedCoverAssets: boolean = true): PreparedTheme {
    const embedded: AppliedThemeAssets = new AppliedThemeAssets();
    const assets: Map<string, string> | null = data.assets;
    if (assets !== null) {
      assets.forEach((base64: string, key: string) => {
        if (base64.trim().length === 0) {
          return;
        }
        if (!applyEmbeddedCoverAssets && key.indexOf('coverDefaultImage') === 0) {
          return;
        }
        const path: string = sink.writeAsset(key, decodeBase64(base64));
        if (key.indexOf('coverDefaultImage') === 0) {
          if (key.indexOf('coverDefaultImage') + 'coverDefaultImage'.length === key.length
            || key.substring('coverDefaultImage'.length, 'coverDefaultImage'.length + 4) !== 'Dark') {
            embedded.lightCoverPaths.push(path);
          } else {
            embedded.darkCoverPaths.push(path);
          }
        } else {
          embedded.paths.set(key, path);
        }
        embedded.createdFiles.push(path);
      });
    }
    const applied: AppliedThemeAssets = new AppliedThemeAssets();
    applied.paths = embedded.paths;
    applied.createdFiles = embedded.createdFiles;
    applied.lightCoverPaths = embedded.lightCoverPaths.length > 0
      ? embedded.lightCoverPaths : ThemeImportExport.toCoverPaths(data.coverDefaultImage);
    applied.darkCoverPaths = embedded.darkCoverPaths.length > 0
      ? embedded.darkCoverPaths : ThemeImportExport.toCoverPaths(data.coverDefaultImageDark);

    const next: ThemeExportData = ThemeExportDataJson.clone(data);
    next.bgImageLight = ThemeImportExport.pickPath(embedded, 'bgImageLight', data.bgImageLight);
    next.bgImageDark = ThemeImportExport.pickPath(embedded, 'bgImageDark', data.bgImageDark);
    next.largeContainerBackgroundImageLight = ThemeImportExport.pickPath(
      embedded, 'largeContainerBackgroundImageLight', data.largeContainerBackgroundImageLight);
    next.largeContainerBackgroundImageDark = ThemeImportExport.pickPath(
      embedded, 'largeContainerBackgroundImageDark', data.largeContainerBackgroundImageDark);
    next.itemBackgroundImageLight = ThemeImportExport.pickPath(
      embedded, 'itemBackgroundImageLight', data.itemBackgroundImageLight);
    next.itemBackgroundImageDark = ThemeImportExport.pickPath(
      embedded, 'itemBackgroundImageDark', data.itemBackgroundImageDark);
    next.navIconHome = ThemeImportExport.pickText(embedded, 'navIconHome', data.navIconHome);
    next.navIconBookshelf = ThemeImportExport.pickText(embedded, 'navIconBookshelf', data.navIconBookshelf);
    next.navIconExplore = ThemeImportExport.pickText(embedded, 'navIconExplore', data.navIconExplore);
    next.navIconRss = ThemeImportExport.pickText(embedded, 'navIconRss', data.navIconRss);
    next.navIconMy = ThemeImportExport.pickText(embedded, 'navIconMy', data.navIconMy);
    next.navIconHomeSelected = ThemeImportExport.pickText(
      embedded, 'navIconHomeSelected', data.navIconHomeSelected);
    next.navIconBookshelfSelected = ThemeImportExport.pickText(
      embedded, 'navIconBookshelfSelected', data.navIconBookshelfSelected);
    next.navIconExploreSelected = ThemeImportExport.pickText(
      embedded, 'navIconExploreSelected', data.navIconExploreSelected);
    next.navIconRssSelected = ThemeImportExport.pickText(
      embedded, 'navIconRssSelected', data.navIconRssSelected);
    next.navIconMySelected = ThemeImportExport.pickText(
      embedded, 'navIconMySelected', data.navIconMySelected);
    next.appFontPath = ThemeImportExport.pickPath(embedded, 'appFontPath', data.appFontPath);
    next.coverDefaultImage = applied.lightCoverPaths.join(',');
    next.coverDefaultImageDark = applied.darkCoverPaths.join(',');
    next.assets = null;
    return new PreparedTheme(next, applied);
  }

  private static pickPath(applied: AppliedThemeAssets, key: string,
    fallback: string | null): string | null {
    const value: string | undefined = applied.paths.get(key);
    return value === undefined ? fallback : value;
  }

  private static pickText(applied: AppliedThemeAssets, key: string, fallback: string): string {
    const value: string | undefined = applied.paths.get(key);
    return value === undefined ? fallback : value;
  }

  private static toCoverPaths(text: string): string[] {
    const parts: string[] = text.split(',');
    const out: string[] = [];
    for (let i: number = 0; i < parts.length; i++) {
      const trimmed: string = parts[i].trim();
      if (trimmed.length > 0) {
        out.push(trimmed);
      }
    }
    return out;
  }

  private static has(raw: Record<string, Object | null>, key: string): boolean {
    return typeof raw[key] !== 'undefined' && raw[key] !== null;
  }

  /** 上游 :359 JsonObject.string(key, default = "") —— fallback 必须有默认值，否则调用点只传 (raw, key) 会缺参 */
  private static str(raw: Record<string, Object | null>, key: string,
    fallback: string = ''): string {
    const value: Object | null | undefined = raw[key];
    return value === null || value === undefined ? fallback : String(value);
  }

  private static nullableStr(raw: Record<string, Object | null>, key: string): string | null {
    const value: Object | null | undefined = raw[key];
    return value === null || value === undefined ? null : String(value);
  }

  private static boolOf(raw: Record<string, Object | null>, key: string,
    fallback: boolean = false): boolean {
    const value: Object | null | undefined = raw[key];
    if (value === null || value === undefined) {
      return fallback;
    }
    const text: string = String(value);
    return text === 'true' || text === '1';
  }

  private static intOf(raw: Record<string, Object | null>, key: string,
    fallback: number = 0): number {
    const value: Object | null | undefined = raw[key];
    if (value === null || value === undefined) {
      return fallback;
    }
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? Math.round(parsed) : fallback;
  }

  private static numOf(raw: Record<string, Object | null>, key: string,
    fallback: number = 0): number {
    const value: Object | null | undefined = raw[key];
    if (value === null || value === undefined) {
      return fallback;
    }
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? parsed : fallback;
  }
}
