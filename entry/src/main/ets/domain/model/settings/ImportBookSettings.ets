/**
 * ImportBookSettings —— 上游 domain/model/settings/ImportBookSettings.kt（8 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类；Long -> number。
 */
export class ImportBookSettings {
  readonly importBookPath: string | null;
  readonly bookImportFileName: string | null;
  readonly localBookImportSort: number;
  /** 上游 remoteServerId: Long */
  readonly remoteServerId: number;

  constructor(importBookPath: string | null = null, bookImportFileName: string | null = null,
    localBookImportSort: number = 0, remoteServerId: number = 0) {
    this.importBookPath = importBookPath;
    this.bookImportFileName = bookImportFileName;
    this.localBookImportSort = localBookImportSort;
    this.remoteServerId = remoteServerId;
  }
}
