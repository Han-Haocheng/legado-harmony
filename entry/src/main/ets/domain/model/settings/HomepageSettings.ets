/**
 * HomepageSettings —— 上游 domain/model/settings/HomepageSettings.kt（5 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类；字段名、默认值照抄。
 */
export class HomepageSettings {
  readonly hiddenSourceUrlsJson: string;

  constructor(hiddenSourceUrlsJson: string = '') {
    this.hiddenSourceUrlsJson = hiddenSourceUrlsJson;
  }
}
