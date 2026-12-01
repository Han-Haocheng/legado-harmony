import { FlexChildStyle } from './FlexChildStyle';

/**
 * ExploreKind — 上游 data/entities/rule/ExploreKind.kt 逐项复刻（8 个字段 + Type 常量 + style()）。
 *
 * 差异（平台边界）：
 *  - 上游嵌套 object Type 在 ArkTS 不支持嵌套类，投影为同级类 ExploreKindType（常量名与值不变：
 *    url / text / button / toggle / select），用法 ExploreKindType.url ↔ 上游 ExploreKind.Type.url。
 *  - 上游字段 val style 与同名方法 fun style() 并存；ArkTS 同名字段与方法冲突，方法改名 resolveStyle()，
 *    语义不变（style 为 null 时回落 FlexChildStyle.defaultStyle）。
 *  - 上游重写的 equals / hashCode 未搬：本端数据层不依赖对象相等（与 BookSource.ets 同一取舍），
 *    需要比较时按 title + type + url + action + default 五字段显式比。
 */
export class ExploreKindType {
  static readonly url: string = 'url';
  static readonly text: string = 'text';
  static readonly button: string = 'button';
  static readonly toggle: string = 'toggle';
  static readonly select: string = 'select';
}

export class ExploreKind {
  title: string = '';
  url: string | null = null;
  type: string = ExploreKindType.url;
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
