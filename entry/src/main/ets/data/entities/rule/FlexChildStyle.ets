/**
 * FlexChildStyle — 上游 data/entities/rule/FlexChildStyle.kt 逐项复刻（6 个字段，字段名保持上游 Gson 键名）。
 *
 * 上游用于 Android FlexboxLayout 的子项样式；本端前端面用 ArkUI 标准容器重设计，因此：
 *  - 字段与 JSON 形状 1:1 保留（书源 / 发现分类 / 编辑行的 style 列要能原样读写）；
 *  - alignSelf() 的 6 档映射是纯计算，照搬（auto=-1 / flex_start=0 / flex_end=1 / center=2 /
 *    baseline=3 / stretch=4 / 其它=-1）；
 *  - apply(view) 依赖 android.view.View 与 FlexboxLayout.LayoutParams，本端无该层，未搬（见 TODO）。
 */
export class FlexChildStyle {
  layout_flexGrow: number = 0;
  layout_flexShrink: number = 1;
  layout_alignSelf: string = 'auto';
  layout_flexBasisPercent: number = -1;
  layout_wrapBefore: boolean = false;
  /** 自定义的内部水平对齐属性 */
  layout_justifySelf: string = 'auto';

  /** 上游 companion object 的 defaultStyle（同一份默认实例）。 */
  static readonly defaultStyle: FlexChildStyle = new FlexChildStyle();

  /** 上游 fun alignSelf(): Int —— 纯映射，照搬。 */
  alignSelf(): number {
    switch (this.layout_alignSelf) {
      case 'auto':
        return -1;
      case 'flex_start':
        return 0;
      case 'flex_end':
        return 1;
      case 'center':
        return 2;
      case 'baseline':
        return 3;
      case 'stretch':
        return 4;
      default:
        return -1;
    }
  }

  /** TODO(平台): 上游 fun apply(view: View) 依赖 android.view.View + FlexboxLayout.LayoutParams，
   * 本端不存在该组件层（前端面按 ArkUI 重设计，不复刻 FlexboxLayout）。等 UI 侧确定样式消费方式后，
   * 在此按 ArkUI 布局属性落一份确切换算，不造替身。 */
}
