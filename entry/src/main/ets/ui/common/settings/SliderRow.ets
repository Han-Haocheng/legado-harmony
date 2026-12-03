import { hasText as hasSettingText } from '../../widget/WidgetText';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { HosColors, HosOpacity, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { AppIcons } from '../theme/icons/AppIcons';
import { HosIcon } from '../theme/icons/HosIcon';

/**
 * SliderRow —— 滑杆设置行（替代 ui/config/components/SettingItems.ets:423-481 的 SliderSettingItem）。
 *
 * 同批删除：
 *   - 旧组件的 @Prop defaultValue:429（**死参数**：声明后 build() 里从未读取，但 9 处调用点在传值，
 *     TranslationConfig:72 / ThemeConfig:151 / ReadConfig:139,360,403 / MangaConfig:171,349,438,483 /
 *     胶囊样式屏:672）。本行不设该参数。
 *   - 旧组件用 SettingsTheme 间接取色，本行直取 HosTokens（去掉 config 依赖，方向 config -> common）。
 *
 * 初值口径（Lead 附加要求）：删除 defaultValue 后，滑杆显示值仍等于上游默认值 ——
 *   初值只来自调用方传的 value（上游 SliderSettingItem 的 value 由 state 持有，defaultValue 从未参与渲染）。
 *   依据：SettingItems.ets:428（value）/ :429（defaultValue，无引用）/:452-476（build 只用 value/min/max/step）。
 *
 * 上行外观 = 标题 + 说明 + 尾值 + 展开指示；点行展开/收起滑杆（上游 onValueChangeFinished 的提交时机
 * 对应 SliderChangeMode.End 与 Click）。
 */
@Component
export struct SliderRow {
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，本字段只负责「值变了重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop value: number = 0;
  @Prop min: number = 0;
  @Prop max: number = 100;
  @Prop step: number = 1;
  /** 行 id 后缀：生成 setting.row.<rowKey> 与 setting.row.<rowKey>.slider */
  @Prop rowKey: string = '';
  @Prop rowEnabled: boolean = true;
  /** 尾值格式化（上游 valueLabel / format） */
  formatValue: (value: number) => string = (value: number) => value.toString();
  onValueChange: (value: number) => void = () => {};
  @State private expanded: boolean = false;

  private idOf(suffix: string): string {
    return this.rowKey.length > 0 ? 'setting.row.' + this.rowKey + suffix : '';
  }

  build() {
    Column() {
      Row() {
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
          Text(this.formatValue(this.value))
            .fontSize(HosType.body2)
            .fontColor(this.rowEnabled ? HosColors.emphasize : HosColors.textTertiary)
            .maxLines(1)
          Row() {
            HosIcon({
              name: this.expanded ? AppIcons.CHEVRON_UP : AppIcons.CHEVRON_DOWN,
              label: '',
              iconSize: HosType.body3,
              tint: HosColors.textSecondary
            })
          }
          .margin({ left: HosSpacing.md })
          .alignItems(VerticalAlign.Center)
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          if (this.rowEnabled) {
            this.expanded = !this.expanded;
          }
        })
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
      .opacity(this.rowEnabled ? 1 : HosOpacity.disabled)
      .accessibilityGroup(true)
      .id(this.idOf(''))

      if (this.expanded) {
        Row() {
          Slider({
            value: this.value,
            min: this.min,
            max: this.max,
            step: this.step,
            style: SliderStyle.OutSet
          })
            .layoutWeight(1)
            .selectedColor(HosColors.emphasize)
            .enabled(this.rowEnabled)
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.onValueChange(value);
              }
            })
            .id(this.idOf('') + '.slider')
          Text(this.formatValue(this.value))
            .fontSize(HosType.body2)
            .fontColor(HosColors.emphasize)
            .constraintSize({ minWidth: HosSizes.smallButton })
            .textAlign(TextAlign.End)
            .margin({ left: HosSpacing.md })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: AdaptivePadding.horizontalPadding(), right: AdaptivePadding.horizontalPadding(), bottom: HosSpacing.md })
      }
    }
    .width('100%')
  }
}
