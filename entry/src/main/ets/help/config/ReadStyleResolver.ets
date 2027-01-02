/**
 * 上游：app/src/main/java/io/legado/app/help/config/ReadStyleResolver.kt（199 行）
 *
 * 把 ReadBookConfig + 当前主题设置解析成渲染样式：ReadStyleMode（Day/Night/EInk）、
 * ReadBackground（type/value）、currentMode / isNightTheme / withCurrentBackground /
 * currentBackground / backgroundPath / currentBackgroundDrawable。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - `shellGateway.currentSettings.themeMode` / `themeGateway.currentSettings.appTheme` /
 *    `sysConfiguration.isNightMode` → 产品既有 `model/ReadSessionState.ets` 承接的同步快照
 *    （isNightThemeCompat / isEInkModeCompat / isNightTheme 唯一实现仍在 ReadSessionState，本类只委托，
 *    不写第二份；失效范围 = 设置变更后宿主未重推快照则读到旧值）；
 *  - `appCtx.externalFiles` → `configure(filesDir)`（由组合根 `di/AppModule.init` 注入 `context.filesDir`；
 *    本类不 import AppModule，避免 AppModule→ReadBookConfig→ReadStyleResolver→AppModule 模块环）；
 *  - `android.graphics.drawable.Drawable` → `ReadBackgroundDrawable`（isColor/color/bitmap 数据面替身）；
 *    `BitmapUtils.decodeAssetsBitmap / decodeBitmap / resizeAndRecycle` + `MaterialColors.getColor`
 *    → 可注入 `ReadStyleImagePort`（未注入时 currentBackgroundDrawable 走 fallback 分支，不伪造位图）；
 *  - `String.toColorInt()` → 产品唯一颜色解析出口 ui/common/theme/ColorUtils.parseArgb；
 *  - `FileUtils.resolveAssetFile`（Android assets）→ 产品该函数显式抛 TODO，这里捕获后按上游 ?: 回落原串；
 *  - Kotlin 同名重载（currentMode/currentBackground/currentBackgroundDrawable/backgroundPath）→ 可选参数 /
 *    拆名 `backgroundPathByType`（ArkTS 不支持重载）。
 */
import { image } from '@kit.ImageKit';
import { ReadBookConfig } from './ReadBookConfig';
import { ReadSessionState } from '../../model/ReadSessionState';
import { FileUtils } from '../../utils/FileUtils';
import { ColorUtils } from '../../ui/common/theme/ColorUtils';

/**
 * 上游 enum class ReadStyleMode { Day, Night, EInk }：ArkTS enum 在 Node strip-types 重放不支持，
 * 按 H1 AppUpdateEndpoint 先例改类 + 静态常量实例（toString 返回成员名，与 Kotlin enum name 一致）。
 */
export class ReadStyleMode {
  static readonly Day: ReadStyleMode = new ReadStyleMode('Day');
  static readonly Night: ReadStyleMode = new ReadStyleMode('Night');
  static readonly EInk: ReadStyleMode = new ReadStyleMode('EInk');

  readonly value: string;

  private constructor(value: string) {
    this.value = value;
  }

  toString(): string {
    return this.value;
  }
}

/** 上游 data class ReadBackground(val type: Int, val value: String) */
export class ReadBackground {
  readonly type: number;
  readonly value: string;

  constructor(type: number, value: string) {
    this.type = type;
    this.value = value;
  }
}

/** 上游 android.graphics.drawable.Drawable 的数据面替身：纯色（isColor=true）或位图 */
export class ReadBackgroundDrawable {
  readonly isColor: boolean;
  readonly color: number;
  readonly bitmap: image.PixelMap | null;

  private constructor(isColor: boolean, color: number, bitmap: image.PixelMap | null) {
    this.isColor = isColor;
    this.color = color;
    this.bitmap = bitmap;
  }

  static color(color: number): ReadBackgroundDrawable {
    return new ReadBackgroundDrawable(true, color, null);
  }

  static bitmap(bitmap: image.PixelMap): ReadBackgroundDrawable {
    return new ReadBackgroundDrawable(false, 0, bitmap);
  }
}

/** 上游 BitmapUtils / MaterialColors 的平台能力注入点（无产品实现时 currentBackgroundDrawable 走 fallback） */
export interface ReadStyleImagePort {
  /** 上游 BitmapUtils.decodeAssetsBitmap(appCtx, "bg/<name>", width, height) */
  decodeAssetsBitmap(assetPath: string, width: number, height: number): image.PixelMap | null;
  /** 上游 BitmapUtils.decodeBitmap(path, width, height) */
  decodeBitmap(path: string, width: number, height: number): image.PixelMap | null;
  /** 上游 Bitmap.resizeAndRecycle(width, height) */
  resizeAndRecycle(bitmap: image.PixelMap, width: number, height: number): image.PixelMap | null;
  /** 上游 MaterialColors.getColor(appCtx, R.attr.colorSurface, Color.WHITE) */
  fallbackBackgroundColor(): number;
}

export class ReadStyleResolver {
  private static filesDirOverride: string = '';
  private static imagePort: ReadStyleImagePort | null = null;

  /** 平台替身注入点：显式指定外部文件根（对应上游 appCtx.externalFiles） */
  static configure(filesDir: string): void {
    ReadStyleResolver.filesDirOverride = filesDir;
  }

  /** 平台能力注入点：BitmapUtils / MaterialColors 替身 */
  static configureImagePort(port: ReadStyleImagePort | null): void {
    ReadStyleResolver.imagePort = port;
  }

  private static externalFiles(): string {
    if (ReadStyleResolver.filesDirOverride.length > 0) {
      return ReadStyleResolver.filesDirOverride;
    }
    throw new Error('ReadStyleResolver: filesDir 未注入，接入侧需先调用 configure(filesDir)');
  }

  /** 上游 private val isNightThemeCompat: Boolean get() = ReadSessionState 承接（见文件头） */
  private static isNightThemeCompat(): boolean {
    return ReadSessionState.isNightThemeCompat();
  }

  /** 上游 private val isEInkModeCompat: Boolean get() = themeGateway.currentSettings.appTheme == "4" */
  private static isEInkModeCompat(): boolean {
    return ReadSessionState.isEInkModeCompat();
  }

  /** 上游 fun currentMode(): ReadStyleMode = resolveReadStyleMode(isEInkModeCompat, isNightTheme) */
  static currentMode(isNightTheme?: boolean): ReadStyleMode {
    const night: boolean = isNightTheme === undefined ? ReadStyleResolver.isNightTheme() : isNightTheme;
    return resolveReadStyleMode(ReadStyleResolver.isEInkModeCompat(), night);
  }

  /** 上游 fun isNightTheme(): Boolean = ReadSessionState.isDarkThemeOverride ?: isNightThemeCompat */
  static isNightTheme(): boolean {
    return ReadSessionState.isNightTheme();
  }

  /** 上游 fun withCurrentBackground(config, bgType, bg): Config */
  static withCurrentBackground(config: ReadBookConfig, bgType: number, bg: string): ReadBookConfig {
    const next: ReadBookConfig = ReadBookConfig.copyOf(config);
    const mode: ReadStyleMode = ReadStyleResolver.currentMode();
    if (mode === ReadStyleMode.EInk) {
      next.bgTypeEInk = bgType;
      next.bgStrEInk = bg;
    } else if (mode === ReadStyleMode.Night) {
      next.bgTypeNight = bgType;
      next.bgStrNight = bg;
    } else {
      next.bgType = bgType;
      next.bgStr = bg;
    }
    return next;
  }

  /** 上游 fun currentBackground(config): ReadBackground */
  static currentBackground(config: ReadBookConfig, isNightTheme?: boolean): ReadBackground {
    const mode: ReadStyleMode = isNightTheme === undefined
      ? ReadStyleResolver.currentMode()
      : ReadStyleResolver.currentMode(isNightTheme);
    return ReadStyleResolver.currentBackgroundForMode(config, mode);
  }

  private static currentBackgroundForMode(config: ReadBookConfig, mode: ReadStyleMode): ReadBackground {
    if (mode === ReadStyleMode.EInk) {
      return new ReadBackground(config.bgTypeEInk, config.bgStrEInk);
    }
    if (mode === ReadStyleMode.Night) {
      return new ReadBackground(config.bgTypeNight, config.bgStrNight);
    }
    return new ReadBackground(config.bgType, config.bgStr);
  }

  /** 上游 fun backgroundPath(config, bgIndex): String?（bgIndex 0/1/2，其余 error） */
  static backgroundPath(config: ReadBookConfig, bgIndex: number): string | null {
    let bgType: number;
    let bgStr: string;
    if (bgIndex === 0) {
      bgType = config.bgType;
      bgStr = config.bgStr;
    } else if (bgIndex === 1) {
      bgType = config.bgTypeNight;
      bgStr = config.bgStrNight;
    } else if (bgIndex === 2) {
      bgType = config.bgTypeEInk;
      bgStr = config.bgStrEInk;
    } else {
      throw new Error('unknown bgIndex: ' + bgIndex);
    }
    return ReadStyleResolver.backgroundPathByType(bgType, bgStr);
  }

  /** 上游 fun backgroundPath(bgType, bgStr): String?（重载拆名） */
  static backgroundPathByType(bgType: number, bgStr: string): string | null {
    if (bgType !== 2) {
      return null;
    }
    if (bgStr.indexOf('/') < 0) {
      // 裸文件名 ⇒ <externalFiles>/bg/<name>
      return FileUtils.getPath(ReadStyleResolver.externalFiles(), ['bg', bgStr]);
    }
    // 含分隔符：绝对路径 / 历史相对路径先归一化到真实文件，找不到保持原样
    let resolved: string | null = null;
    try {
      resolved = FileUtils.resolveAssetFile(bgStr);
    } catch (err) {
      resolved = null;
    }
    return resolved === null ? bgStr : resolved;
  }

  /** 上游 fun currentBackgroundDrawable(config, width, height[, isNightTheme]): Drawable */
  static currentBackgroundDrawable(config: ReadBookConfig, width: number, height: number,
    isNightTheme?: boolean): ReadBackgroundDrawable {
    const mode: ReadStyleMode = isNightTheme === undefined
      ? ReadStyleResolver.currentMode()
      : ReadStyleResolver.currentMode(isNightTheme);
    if (width === 0 || height === 0) {
      return ReadStyleResolver.fallbackBackground();
    }
    const background: ReadBackground = ReadStyleResolver.currentBackgroundForMode(config, mode);
    try {
      if (background.type === 0) {
        const color: number | null = ColorUtils.parseArgb(background.value);
        if (color === null) {
          throw new Error('unknown color: ' + background.value);
        }
        return ReadBackgroundDrawable.color(color);
      }
      const port: ReadStyleImagePort | null = ReadStyleResolver.imagePort;
      if (port === null) {
        return ReadStyleResolver.fallbackBackground();
      }
      if (background.type === 1) {
        const assetPath: string = 'bg/' + background.value;
        const bitmap: image.PixelMap | null = port.decodeAssetsBitmap(assetPath, width, height);
        const resized: image.PixelMap | null = bitmap === null ? null : port.resizeAndRecycle(bitmap, width, height);
        return resized === null ? ReadStyleResolver.fallbackBackground() : ReadBackgroundDrawable.bitmap(resized);
      }
      const path: string = background.value.indexOf('/') >= 0
        ? background.value
        : FileUtils.getPath(ReadStyleResolver.externalFiles(), ['bg', background.value]);
      const bitmap: image.PixelMap | null = port.decodeBitmap(path, width, height);
      const resized: image.PixelMap | null = bitmap === null ? null : port.resizeAndRecycle(bitmap, width, height);
      return resized === null ? ReadStyleResolver.fallbackBackground() : ReadBackgroundDrawable.bitmap(resized);
    } catch (err) {
      // 上游 catch OutOfMemoryError / Exception 后走 fallback（printOnDebug 不输出）
      return ReadStyleResolver.fallbackBackground();
    }
  }

  private static fallbackBackground(): ReadBackgroundDrawable {
    const port: ReadStyleImagePort | null = ReadStyleResolver.imagePort;
    const fallbackColor: number = port === null ? 0xFFFFFFFF : port.fallbackBackgroundColor();
    return ReadBackgroundDrawable.color(fallbackColor);
  }
}

/** 上游 internal fun resolveReadStyleMode(isEInkMode, isNightTheme): ReadStyleMode */
export function resolveReadStyleMode(isEInkMode: boolean, isNightTheme: boolean): ReadStyleMode {
  if (isEInkMode) {
    return ReadStyleMode.EInk;
  }
  if (isNightTheme) {
    return ReadStyleMode.Night;
  }
  return ReadStyleMode.Day;
}