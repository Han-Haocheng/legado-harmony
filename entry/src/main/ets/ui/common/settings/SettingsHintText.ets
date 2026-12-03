import { HosColors, HosFontScale } from '../../theme/HosTokens';
import { SettingsTheme } from '../theme/SettingsTheme';

@Component
export struct SettingsHintText {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop text: ResourceStr = '';

  build() {
    Text(this.text)
      .fontSize(HosFontScale.px(12))
      .fontColor(SettingsTheme.accent())
      .width('100%')
      .padding({ left: 16, right: 16, top: 4, bottom: 8 })
  }
}
