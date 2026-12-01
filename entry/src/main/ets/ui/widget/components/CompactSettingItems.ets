import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';
import { AppIcons } from './AppIcon';
import { hasText, a11yText, resolve } from '../WidgetText';

/**
 * 紧凑设置行。上游：ui/widget/components/settingItem/CompactSettingItems.kt（333 行）
 *   CompactDropdownSettingItem（46）  CompactSliderSettingItem（127）
 *   CompactSwitchSettingItem（239）   CompactClickableSettingItem（296）
 *
 * 上游三引擎（Material/Miuix/Mochi）各写一遍，本端只保留 Material 形态的语义：
 *   高度 48、圆角 8、底色 surfaceLow、行内右侧放「当前值 / 开关 / 箭头」。
 * 文字入参一律 ResourceStr，可直接传 $r('app.string.xxx')（资源已全量落地）。
 *
 * 用法：
 *   CompactSwitchSettingItem({ title: $r('app.string.xxx'), checked: on, onCheckedChange: (v) => {} })
 *   CompactDropdownSettingItem({ title: '字号', selectedValue: '2', displayEntries: ['小','中'],
 *     entryValues: ['1','2'], onValueChange: (v) => {} })
 */
@Component
export struct CompactSwitchSettingItem {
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
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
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
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .constraintSize({ minHeight: 48 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(8)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }
}

/** 上游 CompactClickableSettingItem：紧凑可点行（右侧槽位，默认箭头） */
@Component
export struct CompactClickableSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop showChevron: boolean = true;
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
    Row({ space: 8 }) {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(2)
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      this.trailing()
      if (this.showChevron) {
        Text(AppIcons.FORWARD)
          .fontSize(16)
          .fontColor(this.colors().subText)
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .constraintSize({ minHeight: 48 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(8)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onTap();
    })
  }
}

/**
 * 上游 CompactDropdownSettingItem：紧凑下拉行。
 * 右侧是「当前选项」小胶囊（上游 TextCard），点击弹 bindMenu；选中项打 ✓。
 */
@Component
export struct CompactDropdownSettingItem {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  @Prop selectedValue: string = '';
  @Prop displayEntries: ResourceStr[] = [];
  @Prop entryValues: string[] = [];
  onValueChange: (value: string) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private currentEntry(): string {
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
      const display: string = resolve(this.getUIContext(), this.displayEntries[i]);
      const element: MenuElement = {
        value: (value === this.selectedValue ? AppIcons.CHECK + ' ' : '') + display,
        action: () => {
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
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().text)
          .width('100%')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
        if (hasText(this.description)) {
          Text(this.description)
            .fontSize(WidgetTypography.labelSmall)
            .fontColor(this.colors().subText)
            .width('100%')
            .maxLines(2)
            .textAlign(TextAlign.Start)
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(this.currentEntry())
        .fontSize(WidgetTypography.labelMedium)
        .fontColor(this.colors().text)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
        .borderRadius(8)
        .backgroundColor(this.colors().surface)
        .bindMenu(this.menuElements())
      Text(AppIcons.DOWN)
        .fontSize(12)
        .fontColor(this.colors().subText)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .constraintSize({ minHeight: 48 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(8)
    .margin({ bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }
}

/**
 * 上游 CompactSliderSettingItem：紧凑滑杆行。
 * 上游 Material 分支是「点行展开滑杆」（AnimatedVisibility），这里同样做成可展开：
 * 收起时只显示标题与当前值，点一下展开 Slider，松手（End）才提交。
 */
@Component
export struct CompactSliderSettingItem {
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
  @State expanded: boolean = false;
  @State dragValue: number = 0;
  onValueChange: (value: number) => void = () => {};

  aboutToAppear(): void {
    this.dragValue = this.value;
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private snap(raw: number): number {
    if (this.decimal) {
      return Math.round(raw * 10) / 10;
    }
    return Math.round(raw);
  }

  private valueText(): string {
    const value: number = this.expanded ? this.dragValue : this.value;
    return value % 1 === 0 ? value.toString() : value.toFixed(1);
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(this.title)
            .fontSize(WidgetTypography.bodyMedium)
            .fontColor(this.colors().text)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Start)
          if (hasText(this.description) && !this.expanded) {
            Text(this.description)
              .fontSize(WidgetTypography.labelSmall)
              .fontColor(this.colors().subText)
              .width('100%')
              .maxLines(2)
              .textAlign(TextAlign.Start)
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Text(this.valueText())
          .fontSize(WidgetTypography.bodyMedium)
          .fontColor(this.colors().accent)
        Text(this.expanded ? AppIcons.UP : AppIcons.DOWN)
          .fontSize(12)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      .onClick(() => {
        this.expanded = !this.expanded;
      })

      if (this.expanded) {
        Slider({
          value: this.value,
          min: this.minValue,
          max: this.maxValue,
          step: this.decimal ? 0.1 : 1
        })
          .width('100%')
          .selectedColor(this.colors().accent)
          .onChange((value: number, mode: SliderChangeMode) => {
            this.dragValue = this.snap(value);
            if (mode === SliderChangeMode.End) {
              this.onValueChange(this.dragValue);
            }
          })
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .constraintSize({ minHeight: 48 })
    .backgroundColor(this.colors().surfaceLow)
    .borderRadius(8)
    .margin({ bottom: 4 })
    .alignItems(HorizontalAlign.Start)
  }
}
