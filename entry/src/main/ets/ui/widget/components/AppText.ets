import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';

/**
 * 文本原语。上游：ui/widget/components/text/AppText.kt（被 137 个页面引用，组件库引用数第一）
 *
 * 上游行为：默认样式取 LegadoTheme.typography.bodyMedium、默认色取 colorScheme.onSurface，
 * 传入的 color / fontSize / maxLines / overflow / textAlign 覆盖默认。ArkTS 版一一对应。
 *
 * 用法：AppText({ text: '字数 12 万', style: AppTextStyle.BODY_SMALL, color: colors.subText })
 */
export enum AppTextStyle {
  TITLE_LARGE = 0,
  TITLE_MEDIUM = 1,
  TITLE_SMALL = 2,
  BODY_LARGE = 3,
  BODY_MEDIUM = 4,
  BODY_SMALL = 5,
  LABEL_LARGE = 6,
  LABEL_MEDIUM = 7,
  LABEL_SMALL = 8
}

@Component
export struct AppText {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop text: ResourceStr = '';
  @Prop style: AppTextStyle = AppTextStyle.BODY_MEDIUM;
  /** 空串表示用主题色（上游 Color.Unspecified 的等价物） */
  @Prop color: string = '';
  @Prop fontWeight: number = 400;
  @Prop maxLines: number = 999;
  @Prop lineHeight: number = 0;
  @Prop textAlignSelf: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private fontSize(): number {
    if (this.style === AppTextStyle.TITLE_LARGE) {
      return WidgetTypography.titleLarge;
    }
    if (this.style === AppTextStyle.TITLE_MEDIUM) {
      return WidgetTypography.titleMedium;
    }
    if (this.style === AppTextStyle.TITLE_SMALL) {
      return WidgetTypography.titleSmall;
    }
    if (this.style === AppTextStyle.BODY_LARGE) {
      return WidgetTypography.bodyLarge;
    }
    if (this.style === AppTextStyle.BODY_SMALL) {
      return WidgetTypography.bodySmall;
    }
    if (this.style === AppTextStyle.LABEL_LARGE) {
      return WidgetTypography.labelLarge;
    }
    if (this.style === AppTextStyle.LABEL_MEDIUM) {
      return WidgetTypography.labelMedium;
    }
    if (this.style === AppTextStyle.LABEL_SMALL) {
      return WidgetTypography.labelSmall;
    }
    return WidgetTypography.bodyMedium;
  }

  private textAlignValue(): TextAlign {
    if (this.textAlignSelf === 1) {
      return TextAlign.Center;
    }
    if (this.textAlignSelf === 2) {
      return TextAlign.End;
    }
    return TextAlign.Start;
  }

  build() {
    Text(this.text)
      .fontSize(this.fontSize())
      .fontWeight(this.fontWeight)
      .fontColor(this.color.length > 0 ? this.color : this.colors().text)
      .maxLines(this.maxLines)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .lineHeight(this.lineHeight > 0 ? this.lineHeight : this.fontSize() * 1.5)
      .textAlign(this.textAlignValue())
  }
}
