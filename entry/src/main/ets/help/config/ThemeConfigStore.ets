/**
 * 上游：app/src/main/java/io/legado/app/help/config/ThemeConfigStore.kt（308 行）
 *
 * 主题配置状态与切换事务：isNightTheme / configList / getTheme / applyDayNight* / initNightMode /
 * getBgImage / upConfig / save / addConfig(json|Config) / validateConfig / getConfigs / clearBg /
 * getDurConfig（getDayTheme / getNightTheme）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - `appCtx.filesDir` / `appCtx.externalFiles` → `configure(filesDir)` 或 `AppModule.context.filesDir`；
 *  - `shellSettingsGateway` / `themeSettingsGateway` → 产品 `SettingsGateways.appShell / .theme`（同步快照）；
 *  - `sysConfiguration.isNightMode` + themeMode → 产品既有 `ReadSessionState.isNightThemeCompat()`；
 *  - `AppCompatDelegate.setDefaultNightMode` → 记录 `lastNightMode` + 可注入 applier（产品主题切换由
 *    设置/宿主链负责，本类不直接改系统夜间模式；失效范围 = 未接 applier 时仅记账）；
 *  - `ReadConfigUpdateBus.post(setOf(ConfigUpdateAction.UpdateStyle))` → 可注入 hook，默认收到
 *    `[ConfigUpdateAction.UpdateStyle]` 字符串事件；失效范围 = 产品阅读器更新总线尚未移植，未接 hook 时事件不落地；
 *  - `R.color.md_*` 取色 → 上游 colors_material_design.xml 原值常量（产品无该资源名）；
 *  - `context.getPrefInt(key, default)` → `compatDsInt(AppConfigStore.preferences, key, default)`；
 *  - `DefaultData.themeConfigs`（assets/defaultData/themeConfig.json）→ `DefaultData.themeConfigs()` 内联重建；
 *  - `android.graphics.Bitmap` / `DisplayMetrics` / `BitmapUtils.decodeBitmap + stackBlur` → `image.PixelMap` /
 *    `DisplayMetrics` 替身 / `@kit.ImageKit` createImageSource+createPixelMapSync + `@kit.ArkGraphics2D` effectKit.blur
 *    （getBgImage 改为 async）；
 *  - `GSON.toJson / fromJson*` → JSON.stringify(null, 2)（GSON prettyPrinting + null 省略）+ JSON.parse；
 *  - `kotlin String.toColorInt()` → `ColorUtils.parseArgb`（只接受 #RRGGBB/#AARRGGBB；Android 还收 #RGB/#ARGB/颜色名，
 *    这些在替身里按非法处理）。
 */
import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { effectKit } from '@kit.ArkGraphics2D';
import { fileIo as fs } from '@kit.CoreFileKit';
import { SettingsGateways } from './settings/SettingsGateways';
import { AppConfigStore } from './AppConfigStore';
import { compatDsInt } from './ConfigPrefs';
import { DefaultData } from '../DefaultData';
import { ReadSessionState } from '../../model/ReadSessionState';
import { AppModule } from '../../di/AppModule';
import { FileUtils } from '../../utils/FileUtils';
import { PreferKey } from '../../constant/PreferKey';
import { hexString } from '../../utils/ConvertExtensions';
import { ColorUtils } from '../../ui/common/theme/ColorUtils';
import { ThemeConfigStoreConfig } from './ThemeConfigStoreConfig';

/**
 * 上游 constant/Theme.kt enum class Theme { Dark, Light, Auto }
 * ArkTS enum 在 strip-types 重放与 Kotlin enum 带属性映射上都不合适，按 H1 AppUpdateEndpoint 先例改类 + 静态常量实例。
 */
export class Theme {
  static readonly Dark: Theme = new Theme('Dark');
  static readonly Light: Theme = new Theme('Light');
  static readonly Auto: Theme = new Theme('Auto');

  readonly value: string;

  private constructor(value: string) {
    this.value = value;
  }

  toString(): string {
    return this.value;
  }
}

/** 上游 ui/book/read/ReadBookContract.kt 的 ConfigUpdateAction.UpdateStyle（本批只用到 UpdateStyle） */
export class ConfigUpdateAction {
  static readonly UpdateStyle: string = 'UpdateStyle';
}

/** 上游 android.util.DisplayMetrics 的数据面替身（getBgImage 只读 widthPixels/heightPixels） */
export class DisplayMetrics {
  widthPixels: number = 0;
  heightPixels: number = 0;
}

interface RawThemeConfig {
  themeName?: string;
  isNightTheme?: boolean;
  primaryColor?: string;
  accentColor?: string;
  backgroundColor?: string;
  bottomBackground?: string;
  backgroundImgPath?: string | null;
  backgroundImgBlur?: number;
}

export class ThemeConfigStore {
  static readonly configFileName: string = 'themeConfig.json';

  /** 上游 AppCompatDelegate.MODE_NIGHT_* 取值 */
  static readonly MODE_NIGHT_FOLLOW_SYSTEM: number = -1;
  static readonly MODE_NIGHT_NO: number = 1;
  static readonly MODE_NIGHT_YES: number = 2;

  /** 上游 R.color.md_* 的 colors_material_design.xml 原值 */
  private static readonly COLOR_MD_BROWN_500: number = 0xFF795548;
  private static readonly COLOR_MD_RED_600: number = 0xFFE53935;
  private static readonly COLOR_MD_GREY_100: number = 0xFFF5F5F5;
  private static readonly COLOR_MD_GREY_200: number = 0xFFEEEEEE;
  private static readonly COLOR_MD_BLUE_GREY_600: number = 0xFF546E7A;
  private static readonly COLOR_MD_DEEP_ORANGE_800: number = 0xFFD84315;
  private static readonly COLOR_MD_GREY_900: number = 0xFF212121;
  private static readonly COLOR_MD_GREY_850: number = 0xFF303030;

  private static filesDirOverride: string = '';
  private static configListValue: ThemeConfigStoreConfig[] | null = null;
  private static configUpdateHook: ((actions: string[]) => void) | null = null;
  private static nightModeApplier: ((mode: number) => void) | null = null;
  private static lastNightModeValue: number = 0;

  /** 平台替身注入点：显式指定 filesDir（对应上游 appCtx.filesDir） */
  static configure(filesDir: string): void {
    ThemeConfigStore.filesDirOverride = filesDir;
  }

  /** 平台替身注入点：ReadConfigUpdateBus.post 的接收方 */
  static configureConfigUpdateHook(hook: ((actions: string[]) => void) | null): void {
    ThemeConfigStore.configUpdateHook = hook;
  }

  /** 平台替身注入点：AppCompatDelegate.setDefaultNightMode 的接收方 */
  static configureNightModeApplier(applier: ((mode: number) => void) | null): void {
    ThemeConfigStore.nightModeApplier = applier;
  }

  /** 最近一次 initNightMode 计算出的 AppCompatDelegate 模式值（替身可观察面） */
  static get lastNightMode(): number {
    return ThemeConfigStore.lastNightModeValue;
  }

  private static filesDir(): string {
    if (ThemeConfigStore.filesDirOverride.length > 0) {
      return ThemeConfigStore.filesDirOverride;
    }
    return AppModule.context.filesDir;
  }

  private static externalFiles(): string {
    if (ThemeConfigStore.filesDirOverride.length > 0) {
      return ThemeConfigStore.filesDirOverride;
    }
    return AppModule.context.filesDir;
  }

  static get configFilePath(): string {
    return FileUtils.getPath(ThemeConfigStore.filesDir(), [ThemeConfigStore.configFileName]);
  }

  /** 上游 val isNightTheme：themeMode "1" false / "2" true / 其它跟随系统（ReadSessionState 承接） */
  static get isNightTheme(): boolean {
    return ReadSessionState.isNightThemeCompat();
  }

  /** 上游 val configList: ArrayList<Config> by lazy { getConfigs() ?: DefaultData.themeConfigs } */
  static get configList(): ThemeConfigStoreConfig[] {
    if (ThemeConfigStore.configListValue === null) {
      const cList: ThemeConfigStoreConfig[] | null = ThemeConfigStore.getConfigs();
      const list: ThemeConfigStoreConfig[] = cList === null ? DefaultData.themeConfigs() : cList;
      ThemeConfigStore.configListValue = list.slice();
    }
    return ThemeConfigStore.configListValue;
  }

  /** 上游 fun getTheme() = if (isNightTheme) Theme.Dark else Theme.Light */
  static getTheme(): Theme {
    return ThemeConfigStore.isNightTheme ? Theme.Dark : Theme.Light;
  }

  /** 上游 fun applyDayNight(context) */
  static applyDayNight(context: common.Context): void {
    ThemeConfigStore.initNightMode();
    ThemeConfigStore.postUpdateStyle();
  }

  /** 上游 fun applyDayNightLive() */
  static applyDayNightLive(): void {
    ThemeConfigStore.initNightMode();
    ThemeConfigStore.postUpdateStyle();
  }

  /** 上游 fun applyDayNightInit(context) */
  static applyDayNightInit(context: common.Context): void {
    ThemeConfigStore.initNightMode();
  }

  private static postUpdateStyle(): void {
    const hook: ((actions: string[]) => void) | null = ThemeConfigStore.configUpdateHook;
    if (hook !== null) {
      hook([ConfigUpdateAction.UpdateStyle]);
    }
  }

  /** 上游 fun initNightMode()：themeMode "1" -> NO / "2" -> YES / 其它 -> FOLLOW_SYSTEM */
  static initNightMode(): void {
    const themeMode: string = SettingsGateways.appShell.currentSettings.themeMode;
    let mode: number;
    if (themeMode === '1') {
      mode = ThemeConfigStore.MODE_NIGHT_NO;
    } else if (themeMode === '2') {
      mode = ThemeConfigStore.MODE_NIGHT_YES;
    } else {
      mode = ThemeConfigStore.MODE_NIGHT_FOLLOW_SYSTEM;
    }
    ThemeConfigStore.lastNightModeValue = mode;
    const applier: ((mode: number) => void) | null = ThemeConfigStore.nightModeApplier;
    if (applier !== null) {
      applier(mode);
    }
  }

  /** 上游 fun getBgImage(context, metrics): Bitmap?（替身返回 PixelMap?，改 async） */
  static async getBgImage(context: common.Context,
    metrics: DisplayMetrics): Promise<image.PixelMap | null> {
    const theme = SettingsGateways.theme.currentSettings;
    let bgPath: string | null = null;
    let bgBlur: number = 0;
    const themeMode: Theme = ThemeConfigStore.getTheme();
    if (themeMode === Theme.Light) {
      bgPath = theme.backgroundImageLight;
      bgBlur = theme.backgroundImageBlurring;
    } else if (themeMode === Theme.Dark) {
      bgPath = theme.backgroundImageDark;
      bgBlur = theme.backgroundImageDarkBlurring;
    }
    if (bgPath === null || bgPath.trim().length === 0) {
      return null;
    }
    const bgImage: image.PixelMap | null =
      ThemeConfigStore.decodeBitmap(bgPath, metrics.widthPixels, metrics.heightPixels);
    if (bgBlur === 0) {
      return bgImage;
    }
    if (bgImage === null) {
      return null;
    }
    try {
      const filter = effectKit.createEffect(bgImage);
      return await filter.blur(bgBlur).getEffectPixelMap();
    } catch (err) {
      return null;
    }
  }

  /** 上游 BitmapUtils.decodeBitmap(path, width, height) → ImageKit 同步解码（失败返回 null） */
  private static decodeBitmap(path: string, width: number, height: number): image.PixelMap | null {
    try {
      const source: image.ImageSource = image.createImageSource(path);
      const options: image.DecodingOptions = {
        desiredSize: { width: width, height: height }
      };
      return source.createPixelMapSync(options);
    } catch (err) {
      return null;
    }
  }

  /** 上游 fun upConfig()：读文件配置并逐个 addConfig */
  static upConfig(): void {
    const configs: ThemeConfigStoreConfig[] | null = ThemeConfigStore.getConfigs();
    if (configs !== null) {
      for (let i: number = 0; i < configs.length; i++) {
        ThemeConfigStore.addConfigObject(configs[i]);
      }
    }
  }

  /** 与上游 GSON.toJson(configList) 同文本（prettyPrinting 两空格、字段声明序、null 省略） */
  private static configsToJson(list: ThemeConfigStoreConfig[]): string {
    if (list.length === 0) {
      return '[]';
    }
    const parts: string[] = [];
    for (let i: number = 0; i < list.length; i++) {
      const lines: string[] = ThemeConfigStoreConfig.toJson(list[i]).split('\n');
      const indented: string[] = lines.map((line: string): string => '  ' + line);
      parts.push(indented.join('\n'));
    }
    return '[\n' + parts.join(',\n') + '\n]';
  }

  /** 上游 fun save() = FileUtils.writeTextAtomic(configFilePath, GSON.toJson(configList)) */
  static save(): void {
    const json: string = ThemeConfigStore.configsToJson(ThemeConfigStore.configList);
    FileUtils.writeTextAtomic(ThemeConfigStore.configFilePath, json);
  }

  /** 上游 fun addConfig(json: String): Boolean */
  static addConfig(json: string): boolean {
    const parsed: ThemeConfigStoreConfig | null = ThemeConfigStore.parseConfig(json.trim().length === 0
      ? '' : ThemeConfigStore.trimControl(json));
    if (parsed !== null) {
      if (ThemeConfigStore.validateConfig(parsed)) {
        ThemeConfigStore.addConfigObject(parsed);
        return true;
      }
    }
    return false;
  }

  /** 上游 `json.trim { it < ' ' }`：去首尾控制字符（charCode < 32） */
  private static trimControl(value: string): string {
    let start: number = 0;
    let end: number = value.length;
    while (start < end && value.charCodeAt(start) < 32) {
      start++;
    }
    while (end > start && value.charCodeAt(end - 1) < 32) {
      end--;
    }
    return value.substring(start, end);
  }

  private static parseConfig(json: string): ThemeConfigStoreConfig | null {
    let raw: Object | null;
    try {
      raw = JSON.parse(json) as Object | null;
    } catch (err) {
      return null;
    }
    if (raw === null || raw === undefined || typeof raw !== 'object' || Array.isArray(raw)) {
      return null;
    }
    return ThemeConfigStore.fromRaw(raw as RawThemeConfig);
  }

  private static fromRaw(raw: RawThemeConfig): ThemeConfigStoreConfig {
    const themeName: string = typeof raw.themeName === 'string' ? raw.themeName : '';
    const isNightTheme: boolean = typeof raw.isNightTheme === 'boolean' ? raw.isNightTheme : false;
    const primaryColor: string = typeof raw.primaryColor === 'string' ? raw.primaryColor : '';
    const accentColor: string = typeof raw.accentColor === 'string' ? raw.accentColor : '';
    const backgroundColor: string = typeof raw.backgroundColor === 'string' ? raw.backgroundColor : '';
    const bottomBackground: string = typeof raw.bottomBackground === 'string' ? raw.bottomBackground : '';
    const backgroundImgPath: string | null =
      typeof raw.backgroundImgPath === 'string' ? raw.backgroundImgPath : null;
    const backgroundImgBlur: number =
      typeof raw.backgroundImgBlur === 'number' ? Math.trunc(raw.backgroundImgBlur) : 0;
    return new ThemeConfigStoreConfig(themeName, isNightTheme, primaryColor, accentColor,
      backgroundColor, bottomBackground, backgroundImgPath, backgroundImgBlur);
  }

  /** 上游 fun addConfig(newConfig: Config) */
  static addConfigObject(newConfig: ThemeConfigStoreConfig): void {
    if (!ThemeConfigStore.validateConfig(newConfig)) {
      return;
    }
    const list: ThemeConfigStoreConfig[] = ThemeConfigStore.configList;
    for (let i: number = 0; i < list.length; i++) {
      if (newConfig.themeName === list[i].themeName) {
        list[i] = newConfig;
        return;
      }
    }
    list.push(newConfig);
    ThemeConfigStore.save();
  }

  /** 上游 private fun validateConfig(config): Boolean（四个颜色逐个 toColorInt，非法即 false） */
  private static validateConfig(config: ThemeConfigStoreConfig): boolean {
    try {
      if (ColorUtils.parseArgb(config.primaryColor) === null) {
        return false;
      }
      if (ColorUtils.parseArgb(config.accentColor) === null) {
        return false;
      }
      if (ColorUtils.parseArgb(config.backgroundColor) === null) {
        return false;
      }
      if (ColorUtils.parseArgb(config.bottomBackground) === null) {
        return false;
      }
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 上游 private fun getConfigs(): List<Config>?：文件存在→解析，失败/缺失→null */
  private static getConfigs(): ThemeConfigStoreConfig[] | null {
    const configFile: string = ThemeConfigStore.configFilePath;
    if (FileUtils.exist(configFile)) {
      try {
        const json: string = FileUtils.readText(configFile);
        return ThemeConfigStore.parseConfigArray(json);
      } catch (err) {
        // 上游 catch 后 printOnDebug，再回落 null
      }
    }
    return null;
  }

  /** 上游 GSON.fromJsonArray<Config>(json)：顶层非数组/元素非对象抛错，null 元素跳过 */
  private static parseConfigArray(json: string): ThemeConfigStoreConfig[] {
    const raw: Object | null = JSON.parse(json) as Object | null;
    if (raw === null || raw === undefined || !Array.isArray(raw)) {
      throw new Error('themeConfig.json is not an array');
    }
    const array: Object[] = raw as Object[];
    const list: ThemeConfigStoreConfig[] = [];
    for (let i: number = 0; i < array.length; i++) {
      const item: Object | null = array[i];
      if (item === null || item === undefined) {
        continue;
      }
      if (typeof item !== 'object' || Array.isArray(item)) {
        throw new Error('themeConfig.json array item is not an object');
      }
      list.push(ThemeConfigStore.fromRaw(item as RawThemeConfig));
    }
    return list;
  }

  /** 上游 fun clearBg()：清理无用背景图片（backgroundImage / backgroundImageNight 两个目录） */
  static clearBg(): void {
    const theme = SettingsGateways.theme.currentSettings;
    const bgImagePath: string | null = theme.backgroundImageLight;
    ThemeConfigStore.clearBgDir(PreferKey.bgImage, bgImagePath);
    const bgImageNPath: string | null = theme.backgroundImageDark;
    ThemeConfigStore.clearBgDir(PreferKey.bgImageN, bgImageNPath);
  }

  private static clearBgDir(dirName: string, keepPath: string | null): void {
    const dir: string = FileUtils.getPath(ThemeConfigStore.externalFiles(), [dirName]);
    let names: string[];
    try {
      names = fs.listFileSync(dir);
    } catch (err) {
      return;
    }
    for (let i: number = 0; i < names.length; i++) {
      const child: string = dir + '/' + names[i];
      if (child !== keepPath) {
        try {
          fs.unlinkSync(child);
        } catch (err) {
          // 上游 File.delete() 失败静默
        }
      }
    }
  }

  /** 上游 fun getDurConfig(context): Config */
  static getDurConfig(context: common.Context): ThemeConfigStoreConfig {
    const isNight: boolean = ThemeConfigStore.isNightTheme;
    const name: string = isNight ? 'MD3-Night' : 'MD3-Day';
    if (isNight) {
      return ThemeConfigStore.getNightTheme(context, name);
    }
    return ThemeConfigStore.getDayTheme(context, name);
  }

  private static getDayTheme(context: common.Context, name: string): ThemeConfigStoreConfig {
    const primary: number = compatDsInt(AppConfigStore.preferences, PreferKey.cPrimary,
      ThemeConfigStore.COLOR_MD_BROWN_500);
    const accent: number = compatDsInt(AppConfigStore.preferences, PreferKey.cAccent,
      ThemeConfigStore.COLOR_MD_RED_600);
    const background: number = compatDsInt(AppConfigStore.preferences, PreferKey.cBackground,
      ThemeConfigStore.COLOR_MD_GREY_100);
    const bBackground: number = compatDsInt(AppConfigStore.preferences, PreferKey.cBBackground,
      ThemeConfigStore.COLOR_MD_GREY_200);
    const theme = SettingsGateways.theme.currentSettings;
    const bgImgPath: string | null = theme.backgroundImageLight;
    const bgImgBlur: number = theme.backgroundImageBlurring;
    return new ThemeConfigStoreConfig(
      name,
      false,
      '#' + hexString(primary),
      '#' + hexString(accent),
      '#' + hexString(background),
      '#' + hexString(bBackground),
      bgImgPath,
      bgImgBlur
    );
  }

  private static getNightTheme(context: common.Context, name: string): ThemeConfigStoreConfig {
    const primary: number = compatDsInt(AppConfigStore.preferences, PreferKey.cNPrimary,
      ThemeConfigStore.COLOR_MD_BLUE_GREY_600);
    const accent: number = compatDsInt(AppConfigStore.preferences, PreferKey.cNAccent,
      ThemeConfigStore.COLOR_MD_DEEP_ORANGE_800);
    const background: number = compatDsInt(AppConfigStore.preferences, PreferKey.cNBackground,
      ThemeConfigStore.COLOR_MD_GREY_900);
    const bBackground: number = compatDsInt(AppConfigStore.preferences, PreferKey.cNBBackground,
      ThemeConfigStore.COLOR_MD_GREY_850);
    const theme = SettingsGateways.theme.currentSettings;
    const bgImgPath: string | null = theme.backgroundImageDark;
    const bgImgBlur: number = theme.backgroundImageDarkBlurring;
    return new ThemeConfigStoreConfig(
      name,
      true,
      '#' + hexString(primary),
      '#' + hexString(accent),
      '#' + hexString(background),
      '#' + hexString(bBackground),
      bgImgPath,
      bgImgBlur
    );
  }
}