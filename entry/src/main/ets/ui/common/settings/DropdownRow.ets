import { HosColors, HosFontScale, HosType } from '../../theme/HosTokens';
import { SettingRow } from './SettingRowBase';
import { hasText as hasSettingText, resolve as resolveSettingText } from '../../widget/WidgetText';
import { SettingsTheme } from '../theme/SettingsTheme';

@Component
export struct DropdownRow {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  @Prop description: ResourceStr = '';
  /** 当前值（entryValues 中的一项） */
  @Prop selectedValue: string = '';
  /** 显示名（可翻译，逐项 $r）；entryValues 是落库值，绝不翻译 */
  displayEntries: ResourceStr[] = [];
  entryValues: string[] = [];
  onValueChange: (value: string) => void = () => {};

  /** 上游把 selectedValue 映射回显示文字 */
  /** 显示名列表（strarray 优先，否则逐项 ResourceStr） */
  private displayList(): string[] {
    const list: string[] = [];
    for (let i = 0; i < this.displayEntries.length; i++) {
      list.push(resolveSettingText(this.getUIContext(), this.displayEntries[i]));
    }
    return list;
  }

  /** 当前值对应的显示文案（displayEntries 可翻译，entryValues 不可翻译） */
  private displayText(): string {
    const list: string[] = this.displayList();
    for (let i = 0; i < this.entryValues.length; i++) {
      if (this.entryValues[i] === this.selectedValue) {
        return i < list.length ? list[i] : this.selectedValue;
      }
    }
    return this.selectedValue;
  }

  private menuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    // bindMenu 的 MenuElement.value 只收 string，所以这里必须解析成文本（Resource 走 WidgetText）
    const list: string[] = this.displayList();
    for (let i = 0; i < this.entryValues.length; i++) {
      const value: string = this.entryValues[i];
      const label: string = i < list.length ? list[i] : value;
      const element: MenuElement = {
        value: label,
        action: () => {
          this.onValueChange(value);
        }
      };
      items.push(element);
    }
    return items;
  }

  build() {
    Row() {
      Column() {
        Text(this.title)
          .fontSize(HosFontScale.px(16))
          .fontColor(SettingsTheme.text())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (hasSettingText(this.description)) {
          Text(this.description)
            .fontSize(HosFontScale.px(12))
            .fontColor(SettingsTheme.subText())
            .width('100%')
            .textAlign(TextAlign.Start)
            .margin({ top: 2 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.displayText())
        .fontSize(HosFontScale.px(14))
        .fontColor(SettingsTheme.accent())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '45%' })
      Text('⌄')
        .fontSize(HosFontScale.px(HosType.subtitle2))
        .fontColor(SettingsTheme.subText())
        .margin({ left: 4 })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .accessibilityGroup(true)
    .bindMenu(this.menuItems())
  }
}
