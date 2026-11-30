/**
 * LabSettings —— 上游 domain/model/settings/LabSettings.kt（7 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类；三个布尔字段默认 false。
 */
export class LabSettings {
  readonly enabled: boolean;
  readonly eInkDisplay: boolean;
  readonly eyeProtection: boolean;

  constructor(enabled: boolean = false, eInkDisplay: boolean = false, eyeProtection: boolean = false) {
    this.enabled = enabled;
    this.eInkDisplay = eInkDisplay;
    this.eyeProtection = eyeProtection;
  }
}
