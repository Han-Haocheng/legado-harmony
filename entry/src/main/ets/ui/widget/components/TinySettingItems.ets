import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { hasText, a11yText } from '../WidgetText';
import { HosType, HosRadius } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 紧凑设置项家族。上游：ui/widget/components/settingItem/TinySettingItems.kt（879 行，39 个页面引用）
 *
 * 上游是设置页/编辑页里那种「一行一个胶囊卡片」的紧凑行：56dp 高、圆角 12、可展开、
 * 右侧可挂自定义槽位。本文件实现其中最常用的 6 个：
 *   TinySettingItem          基础可点行（可展开）
 *   TinyClickableSettingItem 可点行 + 自定义右侧槽位
 *   TinySwitchSettingItem    开关行
 *   TinyDropdownSettingItem  下拉选择行（ArkUI 映射为 bindMenu）
 *   TinySliderSettingItem    滑杆行
 *   TinyColorSettingItem     颜色行（色块 + 标题，点击由调用方处理）
 *
 * 未移植（依赖背景图/取色面板能力，见 ui/widget/PORTING.md §2）：
 *   TinyColorModeSettingItem / TinyClearColorModeSettingItem / TinyBgImageModeSettingItem
 *   以及它们的私有 Pill/Card 子组件。
 *
 * 用法：
 *   TinySwitchSettingItem({ title: '自动缓存', checked: on, onCheckedChange: (v) => {} })
 */
@Component
export struct TinySettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop icon: string = '';
  /** 可展开：点行切换展开态（上游 expandContent + onExpandChange 非空时） */
  @Prop expandable: boolean = false;
  @Prop expanded: boolean = false;
  @Prop clickable: boolean = true;
  onTap: () => void = () => {};
  onExpandChange: (expanded: boolean) => void = () => {};

  @BuilderParam trailing: () => void = this.emptySlot;
  @BuilderParam expandContent: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Column() {
      Row({ space: KitTheme.spacing.sm }) {
        if (this.icon.length > 0) {
          Text(this.icon)
            .fontSize(HosType.subtitle1)
            .fontColor(this.colors().subText)
        }
        Column({ space: KitTheme.spacing.xs }) {
          Text(this.title)
            .fontSize(WidgetTypography.bodyMedium)
            .fontColor(this.colors().text)
            .width('100%')
            .textAlign(TextAlign.Start)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (hasText(this.description)) {
            Text(this.description)
              .fontSize(WidgetTypography.labelSmall)
              .fontColor(this.colors().subText)
              .width('100%')
              .textAlign(TextAlign.Start)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        this.trailing()

        if (this.expandable) {
          Text(this.expanded ? AppIcons.UP : AppIcons.DOWN)
            .fontSize(HosType.body3)
            .fontColor(this.colors().subText)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 56 })
      .padding({ left: 12, right: 12 })
      .alignItems(VerticalAlign.Center)
      .accessibilityText(a11yText(this.getUIContext(), this.title, this.description))
      .onClick(() => {
        if (this.expandable) {
          this.onExpandChange(!this.expanded);
          return;
        }
        if (this.clickable) {
          this.onTap();
        }
      })

      if (this.expandable && this.expanded) {
        Column() {
          this.expandContent()
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 8 })
      }
    }
    .width('100%')
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(HosRadius.card)
    .margin({ bottom: 4 })
  }
}

/** 上游 TinyClickableSettingItem：可点行（右侧可挂自定义槽位） */
@Component
export struct TinyClickableSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop icon: string = '';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  @BuilderParam trailing: () => void = this.emptySlot;

  @Builder
  emptySlot() {
    Column()
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      if (this.icon.length > 0) {
        Text(this.icon)
          .fontSize(HosType.subtitle1)
          .fontColor(this.colors().subText)
      }
      Column({ space: KitTheme.spacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
          .maxLines(1)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
            .maxLines(2)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      this.trailing()
      Text(AppIcons.FORWARD)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(HosRadius.card)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(a11yText(this.getUIContext(), this.title, this.description))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/** 上游 TinySwitchSettingItem：开关行 */
@Component
export struct TinySwitchSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop checked: boolean = false;
  @Prop switchEnabled: boolean = true;
  onCheckedChange: (value: boolean) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      Column({ space: KitTheme.spacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().text)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .enabled(this.switchEnabled)
        .accessibilityText(a11yText(this.getUIContext(), this.title))
        .onChange((isOn: boolean) => {
          if (isOn !== this.checked) {
            this.onCheckedChange(isOn);
          }
        })
    }
    .width('100%')
    // 固定高度会让 1.6× 字号的行被裁：改成最小高度，由内容撑高
    .constraintSize({ minHeight: 56 })
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(HosRadius.card)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * 上游 TinyDropdownSettingItem：下拉选择行。
 * displayEntries 是展示文案，entryValues 是等长取值数组（上游用两个平行数组，保持一致）；
 * unavailableValues 里的取值在菜单里置灰。
 */
@Component
export struct TinyDropdownSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop selectedValue: string = '';
  @Prop selectedDisplay: string = '';
  @Prop displayEntries: string[] = [];
  @Prop entryValues: string[] = [];
  @Prop unavailableValues: string[] = [];
  @Prop isEnabled: boolean = true;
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
        return this.displayEntries[i];
      }
    }
    return this.selectedValue;
  }

  private menuElements(): MenuElement[] {
    const elements: MenuElement[] = [];
    for (let i: number = 0; i < this.displayEntries.length; i++) {
      const value: string = i < this.entryValues.length ? this.entryValues[i] : this.displayEntries[i];
      let available: boolean = true;
      for (const blocked of this.unavailableValues) {
        if (blocked === value) {
          available = false;
          break;
        }
      }
      const item: MenuElement = {
        value: (value === this.selectedValue ? AppIcons.CHECK + ' ' : '') + this.displayEntries[i],
        enabled: available,
        action: () => {
          if (available && value !== this.selectedValue) {
            this.onValueChange(value);
          }
        }
      };
      elements.push(item);
    }
    return elements;
  }

  build() {
    Row({ space: KitTheme.spacing.sm }) {
      Column({ space: KitTheme.spacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.displayText())
        .fontSize(WidgetTypography.bodySmall)
        .fontColor(this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .bindMenu(this.menuElements())
      Text(AppIcons.DOWN)
        .fontSize(HosType.body3)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(HosRadius.card)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.title + ' 当前 ' + this.displayText())
  }
}

/** 上游 TinySliderSettingItem：滑杆行（值显示在标题右侧） */
@Component
export struct TinySliderSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop value: number = 0;
  @Prop minValue: number = 0;
  @Prop maxValue: number = 100;
  @Prop stepValue: number = 1;
  @Prop valueText: string = '';
  @Prop sliderEnabled: boolean = true;
  onValueChange: (value: number) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private valueLabel(): string {
    if (this.valueText.length > 0) {
      return this.valueText;
    }
    return this.value.toString();
  }

  build() {
    Column({ space: KitTheme.spacing.xs }) {
      Row() {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().text)
          .layoutWeight(1)
          .textAlign(TextAlign.Start)
        Text(this.valueLabel())
          .fontSize(WidgetTypography.bodySmall)
          .fontColor(this.colors().accent)
      }
      .width('100%')

      if (hasText(this.description)) {
        Text(this.description)
          .fontSize(WidgetTypography.labelSmall)
          .fontColor(this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
      }

      Slider({
        value: this.value,
        min: this.minValue,
        max: this.maxValue,
        step: this.stepValue
      })
        .width('100%')
        .enabled(this.sliderEnabled)
        .selectedColor(this.colors().accent)
        .onChange((value: number) => {
          this.onValueChange(value);
        })
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(HosRadius.card)
    .margin({ bottom: 4 })
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * 上游 TinyColorSettingItem：颜色行（左侧色块 + 标题，点击后由调用方打开取色面板）。
 *
 * 取色面板本身由 ui/theme/ColorPickerSheet.ets 提供（另一个波次），本组件只负责展示与回调，
 * 不内置面板 —— 避免和那边重复实现。
 */
@Component
export struct TinyColorSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  /** #AARRGGBB 或 #RRGGBB */
  @Prop colorValue: string = '#00000000';
  @Prop isEnabled: boolean = true;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: KitTheme.spacing.md }) {
      Row()
        .width(24)
        .height(24)
        .borderRadius(KitTheme.radius.md)
        .backgroundColor(this.colorValue)
        .border({ width: 1, color: this.colors().outline })

      Column({ space: KitTheme.spacing.xs }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.colorValue)
        .fontSize(WidgetTypography.labelSmall)
        .fontColor(this.colors().subText)
      Text(AppIcons.FORWARD)
        .fontSize(HosType.subtitle1)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(HosRadius.card)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.title + ' ' + this.colorValue)
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}
