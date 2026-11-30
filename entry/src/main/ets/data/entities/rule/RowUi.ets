import { FlexChildStyle } from './FlexChildStyle';

/**
 * RowUi — 上游 data/entities/rule/RowUi.kt 逐项复刻（7 个字段 + Type 常量 + style()）。
 *
 * 差异（平台边界）：
 *  - 上游嵌套 object Type 投影为同级类 RowUiType（常量名与值不变：text / password / button /
 *    toggle / select），用法 RowUiType.text ↔ 上游 RowUi.Type.text。
 *  - 上游字段 val style 与同名方法 fun style() 在同一类里并存；ArkTS 不允许同名字段与方法，
 *    方法改名 resolveStyle()，语义不变（null 时回落 FlexChildStyle.defaultStyle）。
 *  - 上游重写的 equals / hashCode 未搬（同 BookSource.ets 的取舍），需要比较时按 name + type +
 *    action + default 显式比。
 */
export class RowUiType {
  static readonly text: string = 'text';
  static readonly password: string = 'password';
  static readonly button: string = 'button';
  static readonly toggle: string = 'toggle';
  static readonly select: string = 'select';
}

export class RowUi {
  name: string = '';
  type: string = RowUiType.text;
  action: string | null = null;
  chars: Array<string | null> | null = null;
  default: string | null = null;
  viewName: string | null = null;
  style: FlexChildStyle | null = null;

  /** 上游 fun style(): FlexChildStyle = style ?: FlexChildStyle.defaultStyle */
  resolveStyle(): FlexChildStyle {
    return this.style ?? FlexChildStyle.defaultStyle;
  }
}
