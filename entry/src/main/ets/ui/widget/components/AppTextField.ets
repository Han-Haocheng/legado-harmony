import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { a11yText, hasText } from ../WidgetText;

/**
 * 输入框。上游：ui/widget/components/AppTextField.kt（56 个页面引用）
 *
 * 上游同时有 TextFieldState 版与 value/onValueChange 版，参数覆盖 label / placeholder /
 * leading/trailing icon / prefix/suffix / supportingText / isError / lineLimits。
 * ArkTS 版保留最常用的那组：label / placeholder / value / isError + supportingText + 单行/多行。
 *
 * 用法：AppTextField({ label: '分组名称', placeholder: '输入名称', value: draft, onValueChange: (v) => { ... } })
 */
@Component
export struct AppTextField {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop label: ResourceStr = '';
  @Prop placeholder: ResourceStr = '';
  @Prop value: string = '';
  @Prop isError: boolean = false;
  @Prop supportingText: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  @Prop readOnly: boolean = false;
  @Prop multiline: boolean = false;
  @Prop maxLength: number = 0;
  onValueChange: (value: string) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column({ space: 4 }) {
      if (hasText(this.label)) {
        Text(this.label)
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      if (this.multiline) {
        TextArea({ text: this.value, placeholder: this.placeholder })
          .height(96)
          .enabled(this.isEnabled)
          .fontSize(WidgetTypography.bodyMedium)
          .backgroundColor(this.colors().surfaceLow)
          .onChange((value: string) => {
            if (!this.readOnly) {
              this.onValueChange(value);
            }
          })
      } else {
        TextInput({ text: this.value, placeholder: this.placeholder })
          .height(44)
          .enabled(this.isEnabled)
          .fontSize(WidgetTypography.bodyMedium)
          .backgroundColor(this.colors().surfaceLow)
          .border(this.isError ? { width: 1, color: this.colors().danger } : { width: 0 })
          .onChange((value: string) => {
            if (!this.readOnly) {
              this.onValueChange(value);
            }
          })
      }
      if (hasText(this.supportingText)) {
        Text(this.supportingText)
          .fontSize(WidgetTypography.labelSmall)
          .fontColor(this.isError ? this.colors().danger : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
