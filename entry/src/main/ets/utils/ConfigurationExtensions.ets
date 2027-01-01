/**
 * 上游 utils/ConfigurationExtensions.kt（13 行）1:1 落地：
 *
 *   val sysConfiguration: Configuration get() = appCtx.resources.configuration
 *   val Configuration.isNightMode: Boolean
 *       get() {
 *           val mode = uiMode and Configuration.UI_MODE_NIGHT_MASK
 *           return mode == Configuration.UI_MODE_NIGHT_YES
 *       }
 *
 * 平台边界（档 4 替身）：
 *  - android.content.res.Configuration → 本文件导出的 Configuration（只含 uiMode）与常量；
 *    Android 的 uiMode 位掩码语义（UI_MODE_NIGHT_MASK=0x30 / NIGHT_YES=0x20）照抄。
 *  - splitties.init.appCtx.resources.configuration → 由装配层经 registerSysConfiguration() 注入
 *    一个「读取当前系统配置」的 provider（EntryAbility.onConfigurationUpdate 是天然推入点）；
 *    未注入时返回 uiMode=0（非夜间，与 Android 未设置/未定义时 isNightMode=false 一致）。
 *  - Kotlin 扩展属性 isNightMode → 具名导出函数 isNightMode(configuration)（ArkTS 无扩展属性）。
 */
export const UI_MODE_NIGHT_MASK: number = 0x30;
export const UI_MODE_NIGHT_YES: number = 0x20;
export const UI_MODE_NIGHT_NO: number = 0x10;
export const UI_MODE_NIGHT_UNDEFINED: number = 0x00;

/** android.content.res.Configuration 的最小替身（只承载 uiMode） */
export class Configuration {
  uiMode: number = 0;

  constructor(uiMode: number = 0) {
    this.uiMode = uiMode;
  }
}

let sysConfigurationProvider: (() => Configuration) | null = null;

/** 装配层注入系统配置读取源（appCtx.resources.configuration 的平台替身入口） */
export function registerSysConfiguration(provider: () => Configuration): void {
  sysConfigurationProvider = provider;
}

/** 上游 val sysConfiguration: Configuration */
export function sysConfiguration(): Configuration {
  if (sysConfigurationProvider !== null) {
    return sysConfigurationProvider();
  }
  return new Configuration();
}

/** 上游 val Configuration.isNightMode: Boolean */
export function isNightMode(configuration: Configuration): boolean {
  const mode: number = configuration.uiMode & UI_MODE_NIGHT_MASK;
  return mode === UI_MODE_NIGHT_YES;
}
