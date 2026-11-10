// Kotlin 源: app/src/main/java/io/legado/app/domain/model/settings/ReadSettings.kt / OtherSettings.kt（最小集）
export interface ReadSettings {
  chineseConverterType: number;
  adaptSpecialStyle: boolean;
}

export interface OtherSettings {
  replaceEnableDefault: boolean;
}

export function defaultReadSettings(): ReadSettings {
  return { chineseConverterType: 0, adaptSpecialStyle: true };
}

export function defaultOtherSettings(): OtherSettings {
  return { replaceEnableDefault: true };
}
