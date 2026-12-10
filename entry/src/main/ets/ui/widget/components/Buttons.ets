import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { hasText, a11yText } from '../WidgetText';
import { HosType, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 按钮族。上游：ui/widget/components/button/series/ 下的 Material3 Expressive 尺寸/语气矩阵
 * （SmallPlainButton 33 个页面、MediumTonalButton 63 个、SmallTonalButton 20 个…）
 * 与 button/ActionChip.kt。
 *
 * 上游矩阵是「尺寸(Small/Medium) × 语气(Plain/Tonal/Outlined)」，本文件按同一矩阵给出 5 个
 * 常用组合 + ActionChip；Animated* 系列（带按下动效）暂未移植，视觉上与本组一致。
 */

/**
 * 本文件各组件的一行用法（参数名以本端为准，与上游的差异见 ui/widget/PORTING.md §3.6）：
 *   SmallPlainButton({ text: '取消', isEnabled: true, onTap: () => {} })
 *   SmallTonalButton({ text: '已选', selected: true, onTap: () => {} })
 *   MediumTonalButton({ text: '阅读', isEnabled: true, onTap: () => {} })
 *   MediumPlainButton({ text: '稍后', isEnabled: true, onTap: () => {} })
 *   MediumOutlinedButton({ text: '导出', isEnabled: true, onTap: () => {} })
 *   AppIconButton({ icon: AppIcons.MORE, description: '更多', onTap: () => {} })
 *   ActionChip({ label: '玄幻', selected: true, onTap: () => {} })
 */

/** 上游 SmallPlainButton：小号文字/图标按钮，裸背景 */
@Component
export struct SmallPlainButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.xs }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(HosType.subtitle1)
          .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      }
      if (hasText(this.text)) {
        Text(this.text)
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      }
    }
    .height(WidgetMetrics.smallButtonSize)
    .padding({ left: 10, right: 10 })
    .borderRadius(WidgetMetrics.smallButtonSize / 2)
    .accessibilityText(a11yText(this.getUIContext(), hasText(this.description) ? this.description : this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 SmallTonalButton：小号填充按钮（浅色底） */
@Component
export struct SmallTonalButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  @Prop selected: boolean = false;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.xs }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(HosType.subtitle1)
          .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      }
      if (hasText(this.text)) {
        Text(this.text)
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      }
    }
    .height(WidgetMetrics.smallButtonSize)
    .padding({ left: 10, right: 10 })
    .borderRadius(WidgetMetrics.smallButtonSize / 2)
    .backgroundColor(this.selected ? this.colors().surfaceLow : this.colors().surfaceLow)
    .accessibilityText(a11yText(this.getUIContext(), hasText(this.description) ? this.description : this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 MediumTonalButton：中号主色填充按钮（页面主操作，如「阅读」「保存」） */
@Component
export struct MediumTonalButton {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(HosType.title4)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      }
      if (hasText(this.text)) {
        Text(this.text)
          .fontSize(WidgetTypography.labelLarge)
          .fontColor(KitTheme.scheme(this.kitRevision).onPrimary)
      }
    }
    .height(WidgetMetrics.mediumButtonHeight)
    .padding({ left: 18, right: 18 })
    .borderRadius(WidgetMetrics.mediumButtonHeight / 2)
    .backgroundColor(this.isEnabled ? this.colors().accent : this.colors().surfaceLow)
    .accessibilityText(a11yText(this.getUIContext(), hasText(this.description) ? this.description : this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 MediumPlainButton：中号文字按钮 */
@Component
export struct MediumPlainButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(HosType.title4)
          .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      }
      if (hasText(this.text)) {
        Text(this.text)
          .fontSize(WidgetTypography.labelLarge)
          .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
      }
    }
    .height(WidgetMetrics.mediumButtonHeight)
    .padding({ left: 14, right: 14 })
    .borderRadius(WidgetMetrics.mediumButtonHeight / 2)
    .accessibilityText(a11yText(this.getUIContext(), hasText(this.description) ? this.description : this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 MediumOutlinedButton：中号描边按钮（次要操作） */
@Component
export struct MediumOutlinedButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop icon: string = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(HosType.title4)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
      }
      if (hasText(this.text)) {
        Text(this.text)
          .fontSize(WidgetTypography.labelLarge)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
      }
    }
    .height(WidgetMetrics.mediumButtonHeight)
    .padding({ left: 16, right: 16 })
    .borderRadius(WidgetMetrics.mediumButtonHeight / 2)
    .border({ width: 1, color: this.colors().outline })
    .accessibilityText(a11yText(this.getUIContext(), hasText(this.description) ? this.description : this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 AppIconButton：纯图标按钮（方形热区 + 无障碍描述） */
@Component
export struct AppIconButton {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop icon: string = '';
  @Prop description: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  @Prop iconSize: number = 40;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.icon)
      .fontSize(this.iconSize * 0.5)
      .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
      .width(this.iconSize)
      .height(this.iconSize)
      .textAlign(TextAlign.Center)
      .borderRadius(this.iconSize / 2)
      .accessibilityText(a11yText(this.getUIContext(), this.description))
      .onClick(() => {
        if (this.isEnabled) {
          this.onTap();
        }
      })
  }
}

/** 上游 ActionChip：小圆角标签（可点），用于分类/标签 */
@Component
export struct ActionChip {
  @StorageProp('md3.revision') kitRevision: number = 0;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.label)
      .fontSize(WidgetTypography.labelMedium)
      .fontColor(this.selected ? KitTheme.scheme(this.kitRevision).onPrimary : this.colors().text)
      .backgroundColor(this.selected ? this.colors().accent : this.colors().surfaceLow)
      .borderRadius(HosRadius.card)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .accessibilityText(a11yText(this.getUIContext(), this.label))
      .onClick(() => {
        this.onTap();
      })
  }
}
