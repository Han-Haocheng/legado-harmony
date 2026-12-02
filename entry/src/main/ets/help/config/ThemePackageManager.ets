import { ThemeExportData } from '../../domain/model/settings/ThemeExportData';
import { ThemeExportDataJson } from './ThemeExportDataJson';
import { ThemePackageManifest } from './ThemePackageManifest';
import { SavedTheme } from './ThemeImportExport';

/**
 * 主题包管理（数据面）—— 上游 help/config/ThemePackageManager.kt（1254 行）。
 *
 * 本文件只放**可脱离 UI/文件系统独立计算**的部分（其余是平台 IO，见下方「无 golden 覆盖」）：
 *  - 主题包常量（:59-73）：扩展名、manifest 路径、saved_themes 根、资源 key、（安全上限）；
 *  - 目录命名与查重（:667-671 savedThemeDir、:872 uniqueSavedThemeName）；
 *  - 导入名清洗（:879-903 importedThemeName 的纯字符串段）；
 *  - 包内路径校验（:939-954 resolvePackageFile）；
 *  - 资源扩展名（:1079-1086 sourceExtension）；
 *  - 资源 key ↔ 包内相对路径表（:1010-1068 assetSources）；
 *  - 可移植配置剥离（:982-1008 toPortableConfig / toSavedConfig）；
 *  - 已存主题读盘后的字段回填（:312-350 readSavedThemeFolder 的 config 部分）。
 *
 * 无 golden 覆盖（平台 API，脱离 UI 无法独立计算）：zip 解包/extractPackage、ZipOutputStream 写包、
 * File 复制与 rename、ContentResolver/OpenableColumns、CoverAlbumUseCase 图集。它们由装配层调用平台 API 实现，
 * 见 cases/theme-package-data/README.md「无 golden 覆盖」。
 *
 * 与 ThemePackageSettingsRepository 的衔接（禁止两套快照）：本文件**不定义**快照格式，
 * 一律经由 ThemePackageSettingsGateway.exportCurrent() 取 114 键快照（ThemeExportData），
 * 主题包内嵌的 config 就是这个对象；不一致会由 gateway 缺键检测暴露。
 */
export class ThemePackageConstants {
  static readonly FILE_EXTENSION: string = 'zip';
  static readonly FORMAT_VERSION: number = 1;
  static readonly MANIFEST_PATH: string = 'manifest.json';
  static readonly SAVED_THEME_DIR: string = 'saved_themes';
  static readonly MAX_ENTRY_COUNT: number = 4096;
  static readonly MAX_ENTRY_BYTES: number = 64 * 1024 * 1024;
  static readonly MAX_TOTAL_BYTES: number = 512 * 1024 * 1024;

  static readonly ASSET_BACKGROUND_LIGHT: string = 'background.light';
  static readonly ASSET_BACKGROUND_DARK: string = 'background.dark';
  static readonly ASSET_CONTAINER_LARGE_LIGHT: string = 'container.large.light';
  static readonly ASSET_CONTAINER_LARGE_DARK: string = 'container.large.dark';
  static readonly ASSET_CONTAINER_ITEM_LIGHT: string = 'container.item.light';
  static readonly ASSET_CONTAINER_ITEM_DARK: string = 'container.item.dark';
  static readonly ASSET_NAV_HOME: string = 'navigation.home';
  static readonly ASSET_NAV_BOOKSHELF: string = 'navigation.bookshelf';
  static readonly ASSET_NAV_EXPLORE: string = 'navigation.explore';
  static readonly ASSET_NAV_RSS: string = 'navigation.rss';
  static readonly ASSET_NAV_MY: string = 'navigation.my';
  static readonly ASSET_NAV_HOME_SELECTED: string = 'navigation.home.selected';
  static readonly ASSET_NAV_BOOKSHELF_SELECTED: string = 'navigation.bookshelf.selected';
  static readonly ASSET_NAV_EXPLORE_SELECTED: string = 'navigation.explore.selected';
  static readonly ASSET_NAV_RSS_SELECTED: string = 'navigation.rss.selected';
  static readonly ASSET_NAV_MY_SELECTED: string = 'navigation.my.selected';
  static readonly ASSET_FONT: string = 'font.app';
}

/** 上游 LegacyThemeMigrationResult（:1211） */
export class LegacyThemeMigrationResult {
  migratedCount: number = 0;
  failedCount: number = 0;

  constructor(migratedCount: number = 0, failedCount: number = 0) {
    this.migratedCount = migratedCount;
    this.failedCount = failedCount;
  }
}

/** 上游 AssetSource（:1009 附近的 data class，字段 key / sourcePath / entryBase） */
export class AssetSource {
  key: string;
  sourcePath: string | null;
  entryBase: string;

  constructor(key: string, sourcePath: string | null, entryBase: string) {
    this.key = key;
    this.sourcePath = sourcePath;
    this.entryBase = entryBase;
  }
}

export class ThemePackageManager {
  // ── 目录与命名（上游 :667-671 / :872-877）────────────────────────────────

  /** 上游 savedThemeDir(name)：URLEncoder.encode(name) 后拼 theme_ 前缀；编码为空时退回 "theme" */
  static savedThemeDirName(name: string): string {
    const encoded: string = ThemePackageManager.urlEncode(name);
    return 'theme_' + (encoded.trim().length === 0 ? 'theme' : encoded);
  }

  /** 上游 uniqueSavedThemeName：重名时追加「 2」「 3」…（exists 由调用方注入，便于脱离文件系统断言） */
  static uniqueSavedThemeName(name: string, exists: (dirName: string) => boolean): string {
    if (!exists(ThemePackageManager.savedThemeDirName(name))) {
      return name;
    }
    let index: number = 2;
    while (exists(ThemePackageManager.savedThemeDirName(name + ' ' + index))) {
      index += 1;
    }
    return name + ' ' + index;
  }

  /** 上游 urlEncode 口径：空格 → '+'，!'()* 逐个转义（encodeURIComponent 不转这几个） */
  static urlEncode(text: string): string {
    return encodeURIComponent(text)
      .replace(/%20/g, '+')
      .replace(/!/g, '%21')
      .replace(/'/g, '%27')
      .replace(/\(/g, '%28')
      .replace(/\)/g, '%29')
      .replace(/\*/g, '%2A');
  }

  /** 上游 importedThemeName 的纯字符串段（:896-903）：非法字符换 _、trim、去首尾 '.'、空则兜底 */
  static sanitizeImportedName(rawName: string): string {
    const replaced: string = rawName.replace(new RegExp('[\\\\/:*?"<>|]', 'g'), '_');
    const trimmed: string = replaced.trim().replace(/^\.+/, '').replace(/\.+$/, '');
    return trimmed.length === 0 ? '导入主题' : trimmed;
  }

  /** 上游 importedThemeName：包名优先，其次文件名去扩展名，再兜底 */
  static importedThemeName(displayName: string | null, packageName: string | null): string {
    let raw: string = '';
    if (packageName !== null && packageName.trim().length > 0) {
      raw = packageName;
    } else if (displayName !== null && displayName.length > 0) {
      raw = displayName.substring(0, displayName.lastIndexOf('.') < 0
        ? displayName.length : displayName.lastIndexOf('.'));
    }
    return ThemePackageManager.sanitizeImportedName(raw);
  }

  // ── 包内路径安全（上游 :939-954）─────────────────────────────────────────

  /** 相对路径合法性 + 越界校验；不合法直接抛错（与上游 require 同语义） */
  static resolvePackageFile(rootPath: string, relativePath: string): string {
    let normalized: string = relativePath;
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.trim().length === 0) {
      throw new Error('主题包包含空路径');
    }
    if (normalized.startsWith('/') || normalized.indexOf('\\') >= 0) {
      throw new Error('主题包路径无效: ' + relativePath);
    }
    const segments: string[] = normalized.split('/');
    for (let i: number = 0; i < segments.length; i++) {
      const segment: string = segments[i];
      if (segment.trim().length === 0 || segment === '.' || segment === '..') {
        throw new Error('主题包路径无效: ' + relativePath);
      }
    }
    const root: string = ThemePackageManager.normalizePath(rootPath);
    const target: string = ThemePackageManager.normalizePath(root + '/' + normalized);
    if (target !== root && target.indexOf(root + '/') !== 0) {
      throw new Error('主题包路径越界: ' + relativePath);
    }
    return target;
  }

  /** 上游 :1079-1086 sourceExtension：.9.png 保留后缀；否则取小写扩展名（1-8 位字母数字），字体兜底 ttf */
  static sourceExtension(path: string, key: string): string {
    const fileName: string = ThemePackageManager.lastPathSegment(path);
    if (fileName.toLowerCase().endsWith('.9.png')) {
      return '9.png';
    }
    const dot: number = fileName.lastIndexOf('.');
    const candidate: string = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    if (new RegExp('^[a-z0-9]{1,8}$').test(candidate)) {
      return candidate;
    }
    return key === ThemePackageConstants.ASSET_FONT ? 'ttf' : 'img';
  }

  // ── 资源 key ↔ 包内路径（上游 :1010-1068）───────────────────────────────

  static assetSources(config: ThemeExportData): AssetSource[] {
    const list: AssetSource[] = [];
    list.push(new AssetSource(ThemePackageConstants.ASSET_BACKGROUND_LIGHT,
      config.bgImageLight, 'assets/background/light'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_BACKGROUND_DARK,
      config.bgImageDark, 'assets/background/dark'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_CONTAINER_LARGE_LIGHT,
      config.largeContainerBackgroundImageLight, 'assets/container/large/light'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_CONTAINER_LARGE_DARK,
      config.largeContainerBackgroundImageDark, 'assets/container/large/dark'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_CONTAINER_ITEM_LIGHT,
      config.itemBackgroundImageLight, 'assets/container/item/light'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_CONTAINER_ITEM_DARK,
      config.itemBackgroundImageDark, 'assets/container/item/dark'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_HOME,
      config.navIconHome, 'assets/navigation/home'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_BOOKSHELF,
      config.navIconBookshelf, 'assets/navigation/bookshelf'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_EXPLORE,
      config.navIconExplore, 'assets/navigation/explore'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_RSS,
      config.navIconRss, 'assets/navigation/rss'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_MY,
      config.navIconMy, 'assets/navigation/my'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_HOME_SELECTED,
      config.navIconHomeSelected, 'assets/navigation/home-selected'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_BOOKSHELF_SELECTED,
      config.navIconBookshelfSelected, 'assets/navigation/bookshelf-selected'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_EXPLORE_SELECTED,
      config.navIconExploreSelected, 'assets/navigation/explore-selected'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_RSS_SELECTED,
      config.navIconRssSelected, 'assets/navigation/rss-selected'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_NAV_MY_SELECTED,
      config.navIconMySelected, 'assets/navigation/my-selected'));
    list.push(new AssetSource(ThemePackageConstants.ASSET_FONT,
      config.appFontPath, 'assets/fonts/app'));
    return list;
  }

  /** 上游 exportAssets（:682-698）：key → 「entryBase.扩展名」；源路径为空则跳过 */
  static assetEntryPaths(config: ThemeExportData): Map<string, string> {
    const out: Map<string, string> = new Map<string, string>();
    const sources: AssetSource[] = ThemePackageManager.assetSources(config);
    for (let i: number = 0; i < sources.length; i++) {
      const source: AssetSource = sources[i];
      const path: string | null = source.sourcePath;
      if (path === null || path.trim().length === 0) {
        continue;
      }
      out.set(source.key, source.entryBase + '.' + ThemePackageManager.sourceExtension(path, source.key));
    }
    return out;
  }

  // ── 配置剥离（上游 :982-1008）──────────────────────────────────────────

  /** 上游 toPortableConfig：清空全部资源路径与图集选择（主题包只留配置语义） */
  static toPortableConfig(data: ThemeExportData): ThemeExportData {
    const next: ThemeExportData = ThemeExportDataJson.clone(data);
    next.bgImageLight = null;
    next.bgImageDark = null;
    next.largeContainerBackgroundImageLight = null;
    next.largeContainerBackgroundImageDark = null;
    next.itemBackgroundImageLight = null;
    next.itemBackgroundImageDark = null;
    next.navIconHome = '';
    next.navIconBookshelf = '';
    next.navIconExplore = '';
    next.navIconRss = '';
    next.navIconMy = '';
    next.navIconHomeSelected = '';
    next.navIconBookshelfSelected = '';
    next.navIconExploreSelected = '';
    next.navIconRssSelected = '';
    next.navIconMySelected = '';
    next.appFontPath = null;
    next.coverDefaultImage = '';
    next.coverDefaultImageDark = '';
    next.selectedCoverAlbumId = null;
    next.assets = null;
    return next;
  }

  /** 上游 toSavedConfig：剥离资源但**保留**图集选择 */
  static toSavedConfig(data: ThemeExportData): ThemeExportData {
    const next: ThemeExportData = ThemePackageManager.toPortableConfig(data);
    next.selectedCoverAlbumId = data.selectedCoverAlbumId;
    return next;
  }

  /** 上游 readSavedThemeFolder（:312-350）的 config 回填：resolved 为「资源 key → 本地绝对路径」 */
  static savedThemeData(manifest: ThemePackageManifest,
    resolved: Map<string, string>): ThemeExportData {
    const data: ThemeExportData = ThemeExportDataJson.clone(manifest.config);
    data.bgImageLight = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_BACKGROUND_LIGHT, null);
    data.bgImageDark = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_BACKGROUND_DARK, null);
    data.largeContainerBackgroundImageLight = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_CONTAINER_LARGE_LIGHT, null);
    data.largeContainerBackgroundImageDark = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_CONTAINER_LARGE_DARK, null);
    data.itemBackgroundImageLight = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_CONTAINER_ITEM_LIGHT, null);
    data.itemBackgroundImageDark = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_CONTAINER_ITEM_DARK, null);
    data.navIconHome = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_HOME);
    data.navIconBookshelf = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_BOOKSHELF);
    data.navIconExplore = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_EXPLORE);
    data.navIconRss = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_RSS);
    data.navIconMy = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_MY);
    data.navIconHomeSelected = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_HOME_SELECTED);
    data.navIconBookshelfSelected = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_BOOKSHELF_SELECTED);
    data.navIconExploreSelected = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_EXPLORE_SELECTED);
    data.navIconRssSelected = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_RSS_SELECTED);
    data.navIconMySelected = ThemePackageManager.resolvedText(resolved,
      ThemePackageConstants.ASSET_NAV_MY_SELECTED);
    data.appFontPath = ThemePackageManager.resolvedOr(resolved,
      ThemePackageConstants.ASSET_FONT, null);
    data.assets = null;
    return data;
  }

  /** 上游 readSavedThemeFolder 的 SavedTheme 组装（name 取 manifest.name，空白则退目录名） */
  static savedThemeFromFolder(folderName: string, folderPath: string,
    manifest: ThemePackageManifest, resolved: Map<string, string>): SavedTheme {
    const name: string = manifest.name !== null && manifest.name.trim().length > 0
      ? manifest.name : folderName;
    return new SavedTheme(name, ThemePackageManager.savedThemeData(manifest, resolved),
      folderPath, manifest);
  }

  /** 上游 hasLegacySavedThemes（:237）：saved_themes 根下的 .json 文件 */
  static legacyJsonNames(fileNames: string[]): string[] {
    const out: string[] = [];
    for (let i: number = 0; i < fileNames.length; i++) {
      const name: string = fileNames[i];
      if (name.endsWith('.json')) {
        out.push(name);
      }
    }
    return out;
  }

  /** 旧格式迁移的一份：名字去扩展名 → 唯一名 → 解析（失败计入 failed） */
  static migrateLegacyName(fileName: string, exists: (dirName: string) => boolean): string {
    const base: string = fileName.substring(0, fileName.lastIndexOf('.'));
    return ThemePackageManager.uniqueSavedThemeName(base, exists);
  }

  /**
   * 上游 readSavedThemeFolder :326-345 的 `localAssets[ASSET_NAV_*].orEmpty()`：
   * 资源缺失时回**空串**（不是 null），所以导航图标字段在本端仍是 string。
   */
  private static resolvedText(resolved: Map<string, string>, key: string): string {
    const value: string | undefined = resolved.get(key);
    return value === undefined ? '' : value;
  }

  private static resolvedOr(resolved: Map<string, string>, key: string,
    fallback: string | null): string | null {
    const value: string | undefined = resolved.get(key);
    return value === undefined ? fallback : value;
  }

  /** 归一路径：去掉重复 '/' 与结尾 '/'（不解析 ..，越界由前缀校验兜住） */
  private static normalizePath(path: string): string {
    const parts: string[] = path.split('/');
    const kept: string[] = [];
    for (let i: number = 0; i < parts.length; i++) {
      const part: string = parts[i];
      if (part.length === 0 || part === '.') {
        continue;
      }
      kept.push(part);
    }
    return path.startsWith('/') ? '/' + kept.join('/') : kept.join('/');
  }

  private static lastPathSegment(path: string): string {
    const withoutQuery: string = path.split('?')[0];
    const parts: string[] = withoutQuery.split('/');
    return parts.length === 0 ? '' : parts[parts.length - 1];
  }
}
