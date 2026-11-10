/**
 * 上游 `constant/PreferKey.kt` 里 RestoreConfigNormalizer / ConfigXml / BackupConfig 判定用到的单键。
 * 字符串值逐字取自上游 const val（生成脚本 tools/gen_key_groups.py 只负责分组表）。
 */
export class PreferKeys {
  static readonly themeMode: string = 'themeMode';
  static readonly showRss: string = 'showRss';
  static readonly threadCount: string = 'threadCount';
  static readonly bookshelfLayout: string = 'bookshelfLayout';
  static readonly bookshelfSelectedGroupId: string = 'bookshelfSelectedGroupId';
  static readonly saveTabPosition: string = 'saveTabPosition';
  static readonly showBrightnessView: string = 'showBrightnessView';
  static readonly brightnessVwPos: string = 'brightnessVwPos';
  static readonly readBrightnessMode: string = 'readBrightnessMode';
  static readonly readBrightnessControlPosition: string = 'readBrightnessControlPosition';
  static readonly webDavPassword: string = 'web_dav_password';
  static readonly bookInfoBackgroundBlur: string = 'bookInfoBackgroundBlur';
  static readonly bookInfoNetworkCoverBackground: string = 'bookInfoNetworkCoverBackground';
  static readonly bookInfoDefaultCoverBackground: string = 'bookInfoDefaultCoverBackground';
}
