/**
 * WebDavBackup —— 上游 domain/model/WebDavBackup.kt（6 行）逐项复刻。
 *
 * data class -> 带只读字段的类；lastModify 是毫秒时间戳（Long -> number）。
 */
export class WebDavBackup {
  readonly name: string;
  /** 上游 lastModify: Long（毫秒时间戳） */
  readonly lastModify: number;

  constructor(name: string, lastModify: number) {
    this.name = name;
    this.lastModify = lastModify;
  }
}
