import { HosColors, HosFontScale, HosType } from '../../theme/HosTokens';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { LegadoTypography } from '../../theme/Typography';
import { hasText as hasSettingText } from '../../widget/WidgetText';
import { SettingsTheme } from '../theme/SettingsTheme';

const TYPO: LegadoTypography = LegadoTypography.material3();

/** 卡片内单行条目的通用骨架：标题 / 说明 / 选项文字（上游 SettingItem 的 ListItem 布局） */
@Component
export struct SettingRow {
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop option: ResourceStr = '';
  @Prop showChevron: boolean = false;
  @Prop arrowDown: boolean = false;
  @Prop arrowExpanded: boolean = false;
  onTap: () => void = () => {};
  @BuilderParam trailing: () => void = this.emptyTrailing;

  @Builder
  emptyTrailing() {
  }

  build() {
    Row() {
      Column() {
        // 上游 SettingItem：title=titleMedium、description=bodySmall、option=labelMediumEmphasized
        Text(this.title)
          .fontSize(HosFontScale.px(TYPO.titleMedium.fontSize))
          .fontWeight(TYPO.titleMedium.fontWeight)
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosFontScale.px(TYPO.bodySmall.fontSize))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
        if (hasSettingText(this.option)) {
          Text(this.option)
            .fontSize(HosFontScale.px(TYPO.labelMediumEmphasized.fontSize))
            .fontWeight(TYPO.labelMediumEmphasized.fontWeight)
            .fontColor(SettingsTheme.accent())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.showChevron) {
        Text('›')
          .fontSize(HosFontScale.px(HosType.title3))
          .fontColor(SettingsTheme.subText())
          .margin({ left: 8 })
      }
      if (this.arrowDown) {
        Text(this.arrowExpanded ? '⌃' : '⌄')
          .fontSize(HosFontScale.px(HosType.subtitle1))
          .fontColor(SettingsTheme.subText())
          .margin({ left: 8 })
      }
      this.trailing()
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AdaptivePadding.horizontalPadding(),
      right: AdaptivePadding.horizontalPadding(),
      top: 14,
      bottom: 14
    })
    .accessibilityGroup(true)
    .onClick(() => {
      this.onTap();
    })
  }
}

/** 上游 ClickableSettingItem：点击跳转/执行，尾部 chevron */
