import { HosSizes } from '../../../theme/HosTokens';
import { AppIcons } from './AppIcons';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * HosIcon —— 图标的最小绘制壳：一个字符 + 尺寸 + 着色 + 无障碍描述。
 *
 * 与 ui/widget/components/AppIcon.ets:39-60 的差别（不是行为改进，是依赖方向）：
 *   旧组件读 WidgetTheme（WidgetColors.of(readTheme)），那是 widget 的适配层；
 *   ui/common 只认 HosTokens，所以这里直接取 HosColors，不引入 widget 依赖。
 *   旧组件保留到 B3（gallery + 书架一起迁），届时删除——迁移中清单登记在 refs/b1 与提交信息。
 */
@Component
export struct HosIcon {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，本字段只负责「值变了重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 字符图标，取 AppIcons.XXX */
  @Prop name: string = AppIcons.BACK;
  /** 无障碍描述；空串 = 装饰性图标（不朗读）。用 string 而非 ResourceStr：accessibilityText 只收 string（编译实测 8 条错之一） */
  @Prop label: string = '';
  /** 尺寸（vp） */
  @Prop iconSize: number = HosSizes.icon;
  /** 着色；留空 = 主文字色 */
  @Prop tint: ResourceColor = KitTheme.scheme(this.kitRevision).onSurface;

  build() {
    Text(this.name)
      .fontSize(this.iconSize)
      .fontColor(this.tint)
      .textAlign(TextAlign.Center)
      .accessibilityText(this.label)
  }
}
