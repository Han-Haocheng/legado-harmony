/**
 * MangaCloudOcr —— 上游 domain/model/manga/MangaCloudOcr.kt（36 行）逐项复刻。
 *
 * 形态差异：data class.copy(...) -> mergeDraft 内直接构造（字段逐个取值，语义一致）；
 * 异常继承 IllegalStateException -> 继承 Error。
 * 安全口径（上游注释）：全局凭证绝不进入单书设置、锚点或译文图片缓存；toString 必须脱敏。
 */

export enum MangaCloudOcrProvider { BAIDU, TENCENT, PADDLE, PADDLE_SERVER }

export class MangaCloudOcrConfig {
  readonly apiKey: string;
  readonly secretKey: string;
  readonly endpoint: string;
  readonly region: string;
  readonly accurate: boolean;
  readonly model: string;
  readonly authScheme: string;

  constructor(apiKey: string = '', secretKey: string = '', endpoint: string = '',
    region: string = 'ap-guangzhou', accurate: boolean = true, model: string = 'PP-OCRv6',
    authScheme: string = 'Bearer') {
    this.apiKey = apiKey;
    this.secretKey = secretKey;
    this.endpoint = endpoint;
    this.region = region;
    this.accurate = accurate;
    this.model = model;
    this.authScheme = authScheme;
  }

  /** Apply only user-edited fields to the latest shared configuration. */
  mergeDraft(base: MangaCloudOcrConfig, draft: MangaCloudOcrConfig): MangaCloudOcrConfig {
    return new MangaCloudOcrConfig(
      draft.apiKey !== base.apiKey ? draft.apiKey : this.apiKey,
      draft.secretKey !== base.secretKey ? draft.secretKey : this.secretKey,
      draft.endpoint !== base.endpoint ? draft.endpoint : this.endpoint,
      draft.region !== base.region ? draft.region : this.region,
      draft.accurate !== base.accurate ? draft.accurate : this.accurate,
      draft.model !== base.model ? draft.model : this.model,
      draft.authScheme !== base.authScheme ? draft.authScheme : this.authScheme);
  }

  /** 上游 override fun toString() = "MangaCloudOcrConfig(credentials=redacted)" */
  toString(): string {
    return 'MangaCloudOcrConfig(credentials=redacted)';
  }
}

/** The host requests access; retry remains an explicit user action. */
export class MangaCloudOcrPermissionRequiredException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'MangaCloudOcrPermissionRequiredException';
  }
}
