import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { hasText, a11yText } from '../WidgetText';

/**
 * 空状态。上游：ui/widget/components/EmptyMessage.kt（30 个页面引用）
 *
 * 上游：图标 + 主文案 + 次要说明 + 可选操作按钮，居中显示。
 * 用法：EmptyMessage({ text: '书架还是空的', detail: '导入本地书或从书源搜书', actionText: '去搜书', onAction: ... })
 */
@Component
export struct EmptyMessage {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 文案由调用方传入（上游 R.string.*） */
  @Prop text: ResourceStr = '';
  @Prop detail: ResourceStr = '';
  @Prop actionText: ResourceStr = '';
  @Prop icon: string = '';
  onAction: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column({ space: 8 }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(36)
          .fontColor(this.colors().subText)
      }
      Text(this.text)
        .fontSize(WidgetTypography.bodyLarge)
        .fontColor(this.colors().subText)
        .textAlign(TextAlign.Center)
      if (hasText(this.detail)) {
        Text(this.detail)
          .fontSize(WidgetTypography.bodySmall)
          .fontColor(this.colors().subText)
          .textAlign(TextAlign.Center)
      }
      if (hasText(this.actionText)) {
        Text(this.actionText)
          .fontSize(WidgetTypography.labelLarge)
          .fontColor(this.colors().accent)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .accessibilityText(a11yText(this.getUIContext(), this.actionText))
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding(32)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
