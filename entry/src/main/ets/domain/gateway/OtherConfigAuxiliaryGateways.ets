/**
 * OtherConfigAuxiliaryGateways —— 上游 domain/gateway/OtherConfigAuxiliaryGateways.kt（25 行：
 * 1 个 data class + 3 个 interface）逐项复刻。
 *
 * 形态差异：data class -> 带只读字段与默认值构造参数的类；同步 fun（isProcessTextEnabled）按本端
 * gateway 口径统一返回 Promise（同 AppLocaleGateway / DatabaseMaintenanceGateway 文件头）。
 */
export class DirectLinkRule {
  readonly uploadUrl: string;
  readonly downloadUrlRule: string;
  readonly summary: string;
  readonly compress: boolean;

  constructor(uploadUrl: string, downloadUrlRule: string, summary: string, compress: boolean = false) {
    this.uploadUrl = uploadUrl;
    this.downloadUrlRule = downloadUrlRule;
    this.summary = summary;
    this.compress = compress;
  }
}

export interface DirectLinkSettingsGateway {
  /** 上游 suspend fun loadRule(): DirectLinkRule */
  loadRule(): Promise<DirectLinkRule>;

  /** 上游 suspend fun loadDefaultRules(): List<DirectLinkRule> */
  loadDefaultRules(): Promise<DirectLinkRule[]>;

  /** 上游 suspend fun saveRule(rule: DirectLinkRule) */
  saveRule(rule: DirectLinkRule): Promise<void>;

  /** 上游 suspend fun testRule(rule: DirectLinkRule): String */
  testRule(rule: DirectLinkRule): Promise<string>;
}

export interface LocalPasswordGateway {
  /** 上游 suspend fun setPassword(password: String?)（传 null 表示清除） */
  setPassword(password: string | null): Promise<void>;
}

export interface OtherConfigSystemGateway {
  /** 上游 fun isProcessTextEnabled(): Boolean（同步；本端 gateway 统一 Promise） */
  isProcessTextEnabled(): Promise<boolean>;

  /** 上游 suspend fun setProcessTextEnabled(enabled: Boolean) */
  setProcessTextEnabled(enabled: boolean): Promise<void>;

  /** 上游 suspend fun clearWebViewData() */
  clearWebViewData(): Promise<void>;
}
