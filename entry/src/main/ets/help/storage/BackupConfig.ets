import { BackupKeyGroups } from '../../service/backup/model/BackupKeyGroups';
import { PreferKeys } from '../../constant/PreferKeys';

/**
 * 转写上游 `help/storage/BackupConfig.kt` 的配置语义部分：`keyIsNotIgnore` / `dbIsNotIgnored`。
 * 键分组在 model/BackupKeyGroups.ts（生成物）；`when` 分支顺序与上游逐行一致。
 *
 * 边界：4 个 ignoreConfig 的 json 文件读写、`R.string` 标题、`save*Config()` 未转写（见 README §3），
 * 判定入参换成显式的 IgnoreFlags / dbIgnore 映射（`config[key] == true` 口径不变）。
 */
export class IgnoreFlags {
  readonly ignoreReadConfig: boolean;
  readonly ignoreThemeMode: boolean;
  readonly ignoreThemeConfig: boolean;
  readonly ignoreCoverConfig: boolean;
  readonly ignoreBookshelfLayout: boolean;
  readonly ignoreShowRss: boolean;
  readonly ignoreThreadCount: boolean;
  readonly ignoreLocalBook: boolean;
  readonly ignoreManga: boolean;

  constructor(
    ignoreReadConfig: boolean = false,
    ignoreThemeMode: boolean = false,
    ignoreThemeConfig: boolean = false,
    ignoreCoverConfig: boolean = false,
    ignoreBookshelfLayout: boolean = false,
    ignoreShowRss: boolean = false,
    ignoreThreadCount: boolean = false,
    ignoreLocalBook: boolean = false,
    ignoreManga: boolean = false,
  ) {
    this.ignoreReadConfig = ignoreReadConfig;
    this.ignoreThemeMode = ignoreThemeMode;
    this.ignoreThemeConfig = ignoreThemeConfig;
    this.ignoreCoverConfig = ignoreCoverConfig;
    this.ignoreBookshelfLayout = ignoreBookshelfLayout;
    this.ignoreShowRss = ignoreShowRss;
    this.ignoreThreadCount = ignoreThreadCount;
    this.ignoreLocalBook = ignoreLocalBook;
    this.ignoreManga = ignoreManga;
  }

  /** 上游 `ignoreConfig[...] == true` 的 9 个 getter，入参换成「key -> Boolean」表 */
  static of(config: Map<string, boolean>): IgnoreFlags {
    return new IgnoreFlags(
      config.get(BackupKeyGroups.readConfigKey) === true,
      config.get(PreferKeys.themeMode) === true,
      config.get(BackupKeyGroups.themeConfigKey) === true,
      config.get(BackupKeyGroups.coverConfigKey) === true,
      config.get(PreferKeys.bookshelfLayout) === true,
      config.get(PreferKeys.showRss) === true,
      config.get(PreferKeys.threadCount) === true,
      config.get(BackupKeyGroups.localBookKey) === true,
      config.get(BackupKeyGroups.mangaKey) === true,
    );
  }
}

/** 上游 `BackupConfig.dbIsNotIgnored(key, isBackup)`：对应 map 里 == true 表示忽略 */
export function dbIsNotIgnored(
  key: string,
  isBackup: boolean,
  restoreDbIgnoreConfig: Map<string, boolean>,
  backupDbIgnoreConfig: Map<string, boolean>,
): boolean {
  const config = isBackup ? backupDbIgnoreConfig : restoreDbIgnoreConfig;
  return config.get(key) !== true;
}

function inGroup(group: string[], key: string): boolean {
  for (const item of group) {
    if (item === key) {
      return true;
    }
  }
  return false;
}

/** 上游 `BackupConfig.keyIsNotIgnore(key, isBackup)`，when 分支顺序逐行保留 */
export function keyIsNotIgnore(key: string, isBackup: boolean, flags: IgnoreFlags): boolean {
  for (const ignored of BackupKeyGroups.alwaysIgnoredPreferenceKeys) {
    if (ignored === key) {
      return false;
    }
  }
  if (isBackup) {
    if (flags.ignoreReadConfig && inGroup(BackupKeyGroups.readPrefKeys, key)) return false;
    if (flags.ignoreThemeConfig && inGroup(BackupKeyGroups.themePrefKeys, key)) return false;
    if (flags.ignoreCoverConfig && inGroup(BackupKeyGroups.coverPrefKeys, key)) return false;
    if (flags.ignoreBookshelfLayout && inGroup(BackupKeyGroups.bookshelfPrefKeys, key)) return false;
    if (flags.ignoreManga && inGroup(BackupKeyGroups.mangaPrefKeys, key)) return false;
    if (PreferKeys.themeMode === key && flags.ignoreThemeMode) return false;
    if (PreferKeys.showRss === key && flags.ignoreShowRss) return false;
    if (PreferKeys.threadCount === key && flags.ignoreThreadCount) return false;
    return true;
  }
  if (flags.ignoreReadConfig && inGroup(BackupKeyGroups.readPrefKeys, key)) return false;
  if (flags.ignoreThemeConfig && inGroup(BackupKeyGroups.themePrefKeys, key)) return false;
  if (flags.ignoreCoverConfig && inGroup(BackupKeyGroups.coverPrefKeys, key)) return false;
  if (flags.ignoreBookshelfLayout && inGroup(BackupKeyGroups.bookshelfPrefKeys, key)) return false;
  if (flags.ignoreManga && inGroup(BackupKeyGroups.mangaPrefKeys, key)) return false;
  if (PreferKeys.themeMode === key && flags.ignoreThemeMode) return false;
  if (PreferKeys.showRss === key && flags.ignoreShowRss) return false;
  if (PreferKeys.threadCount === key && flags.ignoreThreadCount) return false;
  return true;
}
