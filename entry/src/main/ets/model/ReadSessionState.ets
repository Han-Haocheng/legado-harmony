import { image } from '@kit.ImageKit';

/**
 * ReadSessionState —— 上游 model/ReadSessionState.kt（45 行，2 个类型 + 6 个成员）逐项复刻。
 * 用途（上游注释，语义保留）：仅在当前阅读会话内有效的渲染资源，不参与持久化。
 *
 * 形态差异：
 *  - Kotlin object -> 类 + 静态成员（本仓既有做法）；
 *  - data class BackgroundSnapshot(drawable: Drawable?, meanColor: Int) -> 同级导出类，
 *    Drawable 没有鸿蒙等价物，改用 image.PixelMap | null（同 CoverAlbumImageInput 的替身口径）；
 *  - var x (internal set) -> 私有静态字段 + 公开静态 setter（单例语义、写入点集中）；
 *  - background / backgroundMeanColor（private set）-> 只暴露 getter，写入只走 applyBackground，与上游一致。
 *
 * 关于兼容判据（上游在 ReadStyleResolver 里私有，本类承接，供 ReadBookConfig 使用）：
 *  - isNightThemeCompat = when (AppShellSettings.themeMode) { "1" -> false; "2" -> true; else -> 系统是否为夜间 };
 *  - isEInkModeCompat   = ThemeSettings.appTheme == "4"。
 * 产品侧 settings gateway 是异步接口（help/config/settings/* 是 ConfigPrefs 快照），
 * 所以 themeMode / appTheme / systemNightMode 三项由接入侧在启动与设置变更后推进来（与 bindReadSettings 同一 C 类替身），
 * 读取路径与上游一致：同步、无等待。失效范围：设置变更后未重推则读到旧值。
 */
export class BackgroundSnapshot {
  readonly drawable: image.PixelMap | null;
  readonly meanColor: number;

  constructor(drawable: image.PixelMap | null, meanColor: number) {
    this.drawable = drawable;
    this.meanColor = meanColor;
  }
}

export class ReadSessionState {
  /** 上游 var isComic: Boolean = false（internal set） */
  private static isComicValue: boolean = false;

  /** 上游 @Volatile var isDarkThemeOverride: Boolean? = null（internal set）：null 表示由兼容判据决定 */
  private static darkThemeOverride: boolean | null = null;

  /** 上游 var lastNavigationBarHeight: Int = 0 */
  static lastNavigationBarHeight: number = 0;

  /** 上游 var background: Drawable? = null（private set） */
  private static backgroundValue: image.PixelMap | null = null;

  /** 上游 var backgroundMeanColor: Int = 0（private set） */
  private static backgroundMeanColorValue: number = 0;

  /** 上游 AppShellSettings.themeMode（"0" 跟随系统 / "1" 浅色 / "2" 深色） */
  private static themeModeValue: string = '0';

  /** 上游 ThemeSettings.appTheme（"4" 表示墨水屏主题） */
  private static appThemeValue: string = '0';

  /** 上游 sysConfiguration.isNightMode */
  private static systemNightModeValue: boolean = false;

  /** 上游 var isComic 的写入点（阅读器进会话时设置） */
  static setComic(value: boolean): void {
    ReadSessionState.isComicValue = value;
  }

  /** 上游 var isComic 的读取点 */
  static isComic(): boolean {
    return ReadSessionState.isComicValue;
  }

  /** 上游 getter isDarkThemeOverride（null = 未覆盖） */
  static isDarkThemeOverride(): boolean | null {
    return ReadSessionState.darkThemeOverride;
  }

  /** 上游 var isDarkThemeOverride 的写入点（internal set；传 null 清除覆盖） */
  static setDarkThemeOverride(value: boolean | null): void {
    ReadSessionState.darkThemeOverride = value;
  }

  /** 上游 readSettings/壳设置快照的推入点：themeMode（见文件头 C 类替身说明） */
  static setThemeMode(themeMode: string): void {
    ReadSessionState.themeModeValue = themeMode;
  }

  /** 上游 ThemeSettings.appTheme 的推入点 */
  static setAppTheme(appTheme: string): void {
    ReadSessionState.appThemeValue = appTheme;
  }

  /** 上游 sysConfiguration.isNightMode 的推入点（系统深浅色变化时同步） */
  static setSystemNightMode(isNight: boolean): void {
    ReadSessionState.systemNightModeValue = isNight;
  }

  /** 上游 ReadStyleResolver.isNightThemeCompat（私有属性，此处承接） */
  static isNightThemeCompat(): boolean {
    const mode: string = ReadSessionState.themeModeValue;
    if (mode === '1') {
      return false;
    }
    if (mode === '2') {
      return true;
    }
    return ReadSessionState.systemNightModeValue;
  }

  /** 上游 ReadStyleResolver.isEInkModeCompat（私有属性，此处承接）：appTheme == "4" 即墨水屏主题 */
  static isEInkModeCompat(): boolean {
    return ReadSessionState.appThemeValue === '4';
  }

  /** 上游 ReadStyleResolver.isNightTheme() = isDarkThemeOverride ?: isNightThemeCompat */
  static isNightTheme(): boolean {
    const override: boolean | null = ReadSessionState.darkThemeOverride;
    return override === null ? ReadSessionState.isNightThemeCompat() : override;
  }

  /** 上游 getter background */
  static background(): image.PixelMap | null {
    return ReadSessionState.backgroundValue;
  }

  /** 上游 getter backgroundMeanColor */
  static backgroundMeanColor(): number {
    return ReadSessionState.backgroundMeanColorValue;
  }

  /**
   * 上游 fun loadBackground(width, height): BackgroundSnapshot
   * = ReadBookConfig.durConfig.curBgDrawable(width, height) + 按 drawable 类型取均色。
   * TODO(接入): curBgDrawable（ReadStyleResolver.currentBackgroundDrawable）与 Drawable 均色提取都还没移植——
   * 前者要背景图解码/缩放、后者要取平均色，属渲染与图片能力层；二者落地后在此接上，
   * 目前返回空 drawable + 0 均色（只影响背景快照，不影响配色字段的读写）。
   */
  static async loadBackground(width: number, height: number): Promise<BackgroundSnapshot> {
    return new BackgroundSnapshot(null, 0);
  }

  /** 上游 fun applyBackground(snapshot)：会话内背景与均色的唯一写入口 */
  static applyBackground(snapshot: BackgroundSnapshot): void {
    ReadSessionState.backgroundValue = snapshot.drawable;
    ReadSessionState.backgroundMeanColorValue = snapshot.meanColor;
  }
}
