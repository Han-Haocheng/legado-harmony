/**
 * 旧版 UI 配置策略枚举与平台夜间模式变化判定（逻辑层 1:1）。上游：
 * app/src/main/java/io/legado/app/base/LegacyUiConfiguration.kt（18 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：
 *   enum class LegacyUiConfigurationPolicy { HotApply, RebindViewTree, ControlledRecreate, ApplyOnNextOpen }
 *   internal fun hasPlatformNightModeChanged(themeMode: String, previousUiMode: Int?, newUiMode: Int): Boolean
 *
 * 平台边界：android.content.res.Configuration.UI_MODE_NIGHT_MASK（0x30）由本仓既有
 * utils/ConfigurationExtensions.ets#UI_MODE_NIGHT_MASK 承载，本文件不另写第二份常量。
 * `internal fun` → 具名导出函数 hasPlatformNightModeChanged（ArkTS 无模块内可见性对等物）。
 */
import { UI_MODE_NIGHT_MASK } from '../utils/ConfigurationExtensions';

export enum LegacyUiConfigurationPolicy {
  HotApply = 0,
  RebindViewTree = 1,
  ControlledRecreate = 2,
  ApplyOnNextOpen = 3,
}

/** 上游 internal fun hasPlatformNightModeChanged(themeMode, previousUiMode, newUiMode) */
export function hasPlatformNightModeChanged(
  themeMode: string,
  previousUiMode: number | null,
  newUiMode: number,
): boolean {
  return themeMode === '0' && previousUiMode !== null &&
    ((previousUiMode & UI_MODE_NIGHT_MASK) !== (newUiMode & UI_MODE_NIGHT_MASK));
}
