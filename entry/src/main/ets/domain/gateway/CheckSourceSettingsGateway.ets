/**
 * 逐项取自上游 `domain/gateway/CheckSourceSettingsGateway.kt`（20 行：1 个 data class + 1 个 interface）。
 * 差异：`Flow<CheckSourceSettings>` → getter 现算（本端无 Flow 通道，见 CheckSourceSettingsRepository 注释）。
 */
export class CheckSourceSettings {
  timeoutMillis: number = 180000;
  checkSearch: boolean = true;
  checkDiscovery: boolean = true;
  checkInfo: boolean = true;
  checkCategory: boolean = true;
  checkContent: boolean = true;
}

export interface CheckSourceSettingsGateway {
  readonly currentSettings: CheckSourceSettings;

  readonly settings: CheckSourceSettings;

  update(settings: CheckSourceSettings): Promise<void>;
}
