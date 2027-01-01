/**
 * 上游：app/src/main/java/io/legado/app/help/config/ThemeConfigStore.kt:264-306 的嵌套
 * `@Keep data class Config(themeName, isNightTheme, primaryColor, accentColor, backgroundColor,
 * `bottomBackground, backgroundImgPath, backgroundImgBlur)`。
 *
 * 平台边界（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H3」）：
 *  - Kotlin 嵌套 data class → 顶层类 `ThemeConfigStoreConfig`（ArkTS 无嵌套类，避 DefaultData ↔
 *    ThemeConfigStore 循环 import，独立文件由 DefaultData 直接引用）；
 *  - `hashCode() = GSON.toJson(this).hashCode()` → `toJson(this)`（与上游 GSON 同口径：prettyPrinting
 *    两空格缩进、disableHtmlEscaping、null 字段省略）+ Java String.hashCode 复刻；
 *  - `equals(other: Any?)` → `equals(other: ThemeConfigStoreConfig | null)` 逐字段比较。
 */
import type { ConfigValue } from './ConfigPrefs';

interface ThemeConfigJson {
  themeName: string;
  isNightTheme: boolean;
  primaryColor: string;
  accentColor: string;
  backgroundColor: string;
  bottomBackground: string;
  backgroundImgPath: string | undefined;
  backgroundImgBlur: number;
}

/** 上游 Java String.hashCode：s[0]*31^(n-1) + ... 的 32 位有符号累加 */
function javaStringHash(value: string): number {
  let hash: number = 0;
  for (let i: number = 0; i < value.length; i++) {
    hash = (Math.imul(31, hash) + value.charCodeAt(i)) | 0;
  }
  return hash;
}

export class ThemeConfigStoreConfig {
  themeName: string;
  isNightTheme: boolean;
  primaryColor: string;
  accentColor: string;
  backgroundColor: string;
  bottomBackground: string;
  backgroundImgPath: string | null;
  backgroundImgBlur: number;

  constructor(themeName: string, isNightTheme: boolean, primaryColor: string, accentColor: string,
    backgroundColor: string, bottomBackground: string, backgroundImgPath: string | null,
    backgroundImgBlur: number) {
    this.themeName = themeName;
    this.isNightTheme = isNightTheme;
    this.primaryColor = primaryColor;
    this.accentColor = accentColor;
    this.backgroundColor = backgroundColor;
    this.bottomBackground = bottomBackground;
    this.backgroundImgPath = backgroundImgPath;
    this.backgroundImgBlur = backgroundImgBlur;
  }

  /** 与上游 GSON.toJson(Config) 同文本（字段声明序、null 省略、prettyPrinting） */
  static toJson(config: ThemeConfigStoreConfig): string {
    const json: ThemeConfigJson = {
      themeName: config.themeName,
      isNightTheme: config.isNightTheme,
      primaryColor: config.primaryColor,
      accentColor: config.accentColor,
      backgroundColor: config.backgroundColor,
      bottomBackground: config.bottomBackground,
      backgroundImgPath: config.backgroundImgPath === null ? undefined : config.backgroundImgPath,
      backgroundImgBlur: config.backgroundImgBlur
    };
    return JSON.stringify(json, null, 2);
  }

  /** 上游 override fun hashCode(): Int = GSON.toJson(this).hashCode() */
  hashCode(): number {
    return javaStringHash(ThemeConfigStoreConfig.toJson(this));
  }

  /** 上游 override fun equals(other: Any?): Boolean（逐字段比较） */
  equals(other: ThemeConfigStoreConfig | null): boolean {
    if (other === null) {
      return false;
    }
    return other.themeName === this.themeName
      && other.isNightTheme === this.isNightTheme
      && other.primaryColor === this.primaryColor
      && other.accentColor === this.accentColor
      && other.backgroundColor === this.backgroundColor
      && other.bottomBackground === this.bottomBackground
      && other.backgroundImgPath === this.backgroundImgPath
      && other.backgroundImgBlur === this.backgroundImgBlur;
  }

  /** 上游 fun toMap(): Map<String, Any?>（插入序同字段声明序） */
  toMap(): Map<string, ConfigValue> {
    const map: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    map.set('themeName', this.themeName);
    map.set('isNightTheme', this.isNightTheme);
    map.set('primaryColor', this.primaryColor);
    map.set('accentColor', this.accentColor);
    map.set('backgroundColor', this.backgroundColor);
    map.set('bottomBackground', this.bottomBackground);
    map.set('backgroundImgPath', this.backgroundImgPath);
    map.set('backgroundImgBlur', this.backgroundImgBlur);
    return map;
  }
}