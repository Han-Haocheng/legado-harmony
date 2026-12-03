import { hasText as hasSettingText } from '../../widget/WidgetText';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { HosColors, HosOpacity, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * SwitchRow —— 开关设置行（替代 ui/config/components/SettingItems.ets:281-333 的 SwitchSettingItem）。
 *
 * 两条触发路径照抄上游（点标题区切换 + 点 Toggle 本身），且**不重复触发**：
 * 点击挂在左侧文本列上，Toggle 的点击冒泡不会回到文本列（上游注释 SettingItems.ets:32-34 的结论）。
 * enabled 用 HosOpacity 表达（系统无 disabled 语义色，见 HosTokens 的 HosOpacity 注释）。
 */
@Component
export struct SwitchRow {
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，本字段只负责「值变了重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop checked: boolean = false;
  /** 不叫 enabled：ArkUI CustomComponent 基类已有 enabled，覆写基类属未定义行为（旧组件同名注释 :289-290） */
  @Prop switchEnabled: boolean = true;
  @Prop rowKey: string = '';
  onCheckedChange: (value: boolean) => void = () => {};

  private idOf(suffix: string): string {
    return this.rowKey.length > 0 ? 'setting.row.' + this.rowKey + suffix : '';
  }

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.textPrimary)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosType.body3)
            .fontColor(HosColors.textSecondary)
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: HosSpacing.xs })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .onClick(() => {
        if (this.switchEnabled) {
          this.onCheckedChange(!this.checked);
        }
      })
      .id(this.idOf('') + '.label')

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .selectedColor(HosColors.emphasize)
        .enabled(this.switchEnabled)
        .opacity(this.switchEnabled ? 1 : HosOpacity.disabled)
        .margin({ left: HosSpacing.sm })
        .onChange((isOn: boolean) => {
          if (this.switchEnabled) {
            this.onCheckedChange(isOn);
          }
        })
        .id(this.idOf(''))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({
      left: AdaptivePadding.horizontalPadding(),
      right: AdaptivePadding.horizontalPadding(),
      top: HosSpacing.rowVertical,
      bottom: HosSpacing.rowVertical
    })
    .constraintSize({ minHeight: HosSizes.settingRowMinHeight })
    .accessibilityGroup(true)
  }
}
