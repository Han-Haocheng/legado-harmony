import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { hasText, resolve } from '../WidgetText';

/**
 * 设置页行组件（非紧凑版）。上游：
 *   settingItem/ListSettingItem.kt —— DropdownListSettingItem（38 处调用）
 *   settingItem/SliderSettingItem.kt —— SliderSettingItem（24 处）
 *   ui/config/customTheme/CustomThemeScreen.kt:230 —— CustomColorSettingItem（12 处；上游是页面私有，
 *     12 处跨页复用它画色块行，这里提升为共享件）
 *
 * 文本一律留参数（上游这些标题/描述都来自 R.string.*，等 agent-12 的资源抽取落地后由调用方传入）。
 */

/** 上游 DropdownListSettingItem：标题 + 当前值 + 下拉选择（ArkUI 映射为 bindMenu） */
@Component
export struct DropdownListSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop selectedValue: string = '';
  @Prop selectedDisplay: string = '';
  @Prop displayEntries: ResourceStr[] = [];
  @Prop entryValues: string[] = [];
  /** 本产物不提供的档位：仍列出但不可选（上游语义：让用户看到「这个版本还没有」） */
  @Prop unavailableValues: string[] = [];
  @Prop isEnabled: boolean = true;
  /** 选中不可用档位且提供了回调时的通知（上游 onUnavailableSelected） */
  onUnavailableSelected: (value: string) => void = () => {};
  onValueChange: (value: string) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private displayText(): string {
    if (this.selectedDisplay.length > 0) {
      return this.selectedDisplay;
    }
    for (let i: number = 0; i < this.entryValues.length; i++) {
      if (this.entryValues[i] === this.selectedValue && i < this.displayEntries.length) {
        return resolve(this.getUIContext(), this.displayEntries[i]);
      }
    }
    return this.selectedValue;
  }

  private menuElements(): MenuElement[] {
    const elements: MenuElement[] = [];
    for (let i: number = 0; i < this.displayEntries.length; i++) {
      // 集成接线（agent-4）：displayEntries 是 ResourceStr[]，本变量声明为 string → 末段走 resolve
      const value: string = i < this.entryValues.length ? this.entryValues[i] : resolve(this.getUIContext(), this.displayEntries[i]);
      let available: boolean = true;
      for (const blocked of this.unavailableValues) {
        if (blocked === value) {
          available = false;
          break;
        }
      }
      // MenuElement.value 收 ResourceStr，但选中标记要在解析后的字符串上拼，所以先 resolve
      const display: string = resolve(this.getUIContext(), this.displayEntries[i]);
      const element: MenuElement = {
        value: (value === this.selectedValue ? AppIcons.CHECK + ' ' : '') + display,
        enabled: this.isEnabled,
        action: () => {
          if (!this.isEnabled) {
            return;
          }
          if (!available) {
            this.onUnavailableSelected(value);
            return;
          }
          if (value !== this.selectedValue) {
            this.onValueChange(value);
          }
        }
      };
      elements.push(element);
    }
    return elements;
  }

  build() {
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyLarge)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelMedium)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.displayText())
        .fontSize(WidgetTypography.bodyMedium)
        .fontColor(this.isEnabled ? this.colors().accent : this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .bindMenu(this.menuElements())
      Text(AppIcons.DOWN)
        .fontSize(12)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.title + ' ' + this.displayText())
  }
}

/**
 * 上游 SliderSettingItem：标题 + 实时数值 + 滑杆（整数吸附；decimal=true 时 0.1 精度）。
 * 上游还支持「点数值切换成输入框」，本端先不做输入模式（等需要精确输入时再补）。
 */
@Component
export struct SliderSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop value: number = 0;
  @Prop minValue: number = 0;
  @Prop maxValue: number = 100;
  @Prop steps: number = 0;
  @Prop decimal: boolean = false;
  @Prop sliderEnabled: boolean = true;
  /** 自定义数值文案（上游 valueLabel）；空实现时按整数/一位小数格式化 */
  valueLabel: (value: number) => string = () => '';
  onValueChange: (value: number) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  /** 上游 snap()：整数吸附；decimal 时保留一位小数 */
  private snap(raw: number): number {
    if (this.decimal) {
      return Math.round(raw * 10) / 10;
    }
    return Math.round(raw);
  }

  private format(value: number): string {
    const label: string = this.valueLabel(value);
    if (label.length > 0) {
      return label;
    }
    if (value % 1 === 0) {
      return value.toString();
    }
    return value.toFixed(1);
  }

  @State dragValue: number = 0;

  aboutToAppear(): void {
    this.dragValue = this.value;
  }

  build() {
    Column({ space: 2 }) {
      Row() {
        Text(this.title)
          .fontSize(WidgetTypography.bodyLarge)
          .fontColor(this.sliderEnabled ? this.colors().text : this.colors().subText)
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
        Text(this.format(this.dragValue))
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().accent)
      }
      .width('100%')

      if (hasText(this.description)) {
        Text(this.description)
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }

      Slider({
        value: this.value,
        min: this.minValue,
        max: this.maxValue,
        step: this.decimal ? 0.1 : 1
      })
        .width('100%')
        .enabled(this.sliderEnabled)
        .selectedColor(this.colors().accent)
        .onChange((value: number, mode: SliderChangeMode) => {
          // 拖动中只更新显示值，松手（End）才真正应用，与上游 commitValue 一致
          this.dragValue = this.snap(value);
          if (mode === SliderChangeMode.End) {
            this.onValueChange(this.dragValue);
          }
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * 上游 CustomColorSettingItem（CustomThemeScreen.kt:230 的私有组件，12 处复用）：
 * 标题 + 颜色值文案 + 圆形色块 + 点击进取色面板。
 *
 * 取色面板由 ui/theme/ColorPickerSheet.ets 提供（另一个波次），本组件只负责展示与回调。
 * colorValue 用 ARGB 整数（与上游 Color.value / SettingSpec 的 Int 一致），0 表示「未设置」。
 */
@Component
export struct CustomColorSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  /** ARGB 颜色；0 表示未设置（上游 formatColorOption 返回 null 的分支） */
  @Prop colorValue: number = 0;
  /** 未设置时右侧文案（上游 R.string.click_to_select） */
  @Prop emptyOptionText: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  /** 上游 formatColorOption：ARGB → "#AARRGGBB"（大写）；0 视为未设置 */
  static formatColor(value: number): string {
    if (value === 0) {
      return '';
    }
    let hex: string = (value >>> 0).toString(16).toUpperCase();
    while (hex.length < 8) {
      hex = '0' + hex;
    }
    return '#' + hex;
  }

  build() {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyLarge)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
        Text(this.colorValue === 0 ? this.emptyOptionText : CustomColorSettingItem.formatColor(this.colorValue))
          .fontSize(WidgetTypography.labelMedium)
          .fontColor(this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.colorValue !== 0) {
        Row()
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(CustomColorSettingItem.formatColor(this.colorValue))
          .border({ width: 1, color: this.colors().outline })
      }
      Text(AppIcons.FORWARD)
        .fontSize(16)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.title + ' ' + (this.colorValue === 0 ? this.emptyOptionText : CustomColorSettingItem.formatColor(this.colorValue)))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}
