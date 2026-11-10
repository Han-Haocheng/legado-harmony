// Kotlin 源: app/src/main/java/io/legado/app/domain/gateway/ReadSettingsGateway.kt / OtherSettingsGateway.kt（最小集）
import type { OtherSettings, ReadSettings } from "../model/settings/Settings";

export interface ReadSettingsGateway {
  readonly currentSettings: ReadSettings;
}

export interface OtherSettingsGateway {
  readonly currentSettings: OtherSettings;
}