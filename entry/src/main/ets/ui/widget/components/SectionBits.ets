import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';

/**
 * 小件：分组标题与分隔线。上游：
 *   components/SectionTitle.kt（23 行，45 处调用）：居中的分组小标题
 *   components/divider/PillDivider.kt（59 行，19 处）：居中的短药丸分隔线（占父宽 20%）
 *   components/divider/PillHeaderDivider.kt（57 行）：带标题的药丸分隔线（本轮未移植）
 *
 * 用法：
 *   SectionTitle({ title: $r('app.string.xxx') })
 *   PillDivider()
 */

/** 上游 SectionTitle：整行居中、labelMedium 加粗、上下 8dp */
@Component
export struct SectionTitle {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.title)
      .fontSize(WidgetTypography.labelMedium)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.colors().subText)
      .width('100%')
      .padding({ top: 8, bottom: 8 })
      .textAlign(TextAlign.Center)
  }
}

/** 上游 PillDivider：居中短横线（宽度按父宽比例、圆角），用于视觉分组 */
@Component
export struct PillDivider {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop thickness: number = 2;
  /** 相对父容器的宽度比例（上游 0.2f） */
  @Prop widthFraction: number = 0.2;
  @Prop color: string = '';

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private widthValue(): string {
    return (this.widthFraction * 100).toString() + '%';
  }

  build() {
    Row() {
      Row()
        .width(this.widthValue())
        .height(this.thickness)
        .borderRadius(this.thickness)
        .backgroundColor(this.color.length > 0 ? this.color : this.colors().outline)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .justifyContent(FlexAlign.Center)
  }
}
