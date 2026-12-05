import { hasText as hasSettingText } from '../theme/HasText';
import { AdaptivePadding } from '../../theme/AdaptivePadding';
import { HosOpacity, HosSizes, HosSpacing, HosType } from '../../theme/HosTokens';
import { AppIcons } from '../theme/icons/AppIcons';
import { HosIcon } from '../theme/icons/HosIcon';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * SliderRow —— 滑杆设置行（替代旧 config 设置组件的 SliderSettingItem（该文件已在 B2c 整文件删除））。
 *
 * 同批删除（旧 config 设置组件已在 B2c 整文件删除）：
 *   - 旧组件的 @Prop defaultValue（死参数：声明后 build() 从未读取，9 处调用点在传值）。本行不设该参数。
 *   - 旧组件用 SettingsTheme 间接取色，本行直取 HosTokens（依赖方向 config -> common，不再是 common -> config）。
 *
 * 初值口径：删除 defaultValue 后，滑杆显示值仍等于上游默认值 —— 初值只来自调用方传的 value
 *   （上游 value 由 state 持有，defaultValue 从未参与渲染，判据见 B2a 报告）。
 *
 * 上行外观 = 标题 + 说明 + 尾值 + 展开指示；点行展开/收起滑杆（上游 onValueChangeFinished 的提交时机
 * 对应 SliderChangeMode.End 与 Click）。
 */
@Component
export struct SliderRow {
  @StorageProp('md3.revision') kitRevision: number = 0;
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
              .fontColor(KitTheme.scheme(this.kitRevision).onSurface)
              .width('100%')
              .textAlign(TextAlign.Start)
            if (hasSettingText(this.description)) {
              Text(this.description)
                .fontSize(HosType.body3)
                .fontColor(KitTheme.scheme(this.kitRevision).onSurfaceVariant)
                .width('100%')
                .textAlign(TextAlign.Start)
                .margin({ top: KitTheme.spacing.xs })
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text(this.formatValue(this.value))
            .fontSize(HosType.body2)
            .fontColor(this.rowEnabled ? KitTheme.scheme(this.kitRevision).primary : KitTheme.scheme(this.kitRevision).outline)
            .maxLines(1)
          Row() {
            HosIcon({
              name: this.expanded ? AppIcons.CHEVRON_UP : AppIcons.CHEVRON_DOWN,
              label: '',
              iconSize: HosType.body3,
              tint: KitTheme.scheme(this.kitRevision).onSurfaceVariant
            })
          }
          .margin({ left: KitTheme.spacing.md })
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
            .selectedColor(KitTheme.scheme(this.kitRevision).primary)
            .enabled(this.rowEnabled)
            .onChange((value: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.onValueChange(value);
              }
            })
            .id(this.idOf('') + '.slider')
          Text(this.formatValue(this.value))
            .fontSize(HosType.body2)
            .fontColor(KitTheme.scheme(this.kitRevision).primary)
            .constraintSize({ minWidth: HosSizes.smallButton })
            .textAlign(TextAlign.End)
            .margin({ left: KitTheme.spacing.md })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: AdaptivePadding.horizontalPadding(), right: AdaptivePadding.horizontalPadding(), bottom: KitTheme.spacing.md })
      }
    }
    .width('100%')
  }
}
