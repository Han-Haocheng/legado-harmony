import { HdsListItemCard, SuffixTextAndArrow } from '@kit.UIDesignKit';
import { hasText as hasSettingText, resolve as resolveSettingText } from '../theme/HasText';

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

  /** 无障碍文本 = 标题 + 说明 + 当前值（旧 accessibilityGroup 朗读语义） */
  private accessibility(): string {
    const title: string = resolveSettingText(this.getUIContext(), this.title);
    const desc: string = resolveSettingText(this.getUIContext(), this.description);
    const value: string = this.displayText();
    return desc.length > 0 ? title + '，' + desc + '，' + value : title + '，' + value;
  }

  /**
   * build() —— HDS 重生长（#183 设置二级页重写车道）：
   * 旧手拼 Row + Text('⌄') 替换为 HdsListItemCard + SuffixTextAndArrow（当前值 + 箭头尾注）；
   * 下拉菜单仍 bindMenu（HDS 无下拉原语 → ArkUI 口径），菜单项由 menuItems() 生成不变。
   */
  build() {
    HdsListItemCard({
      textItem: {
        primaryText: { text: this.title },
        secondaryText: { text: hasSettingText(this.description)
          ? resolveSettingText(this.getUIContext(), this.description) : ' ' }
      },
      suffixItem: new SuffixTextAndArrow(
        { text: this.displayText() },
        {}
      ),
      onClick: () => {
        // 菜单锚点 = 整卡；HDS 卡片自身处理按压态，bindMenu 由修饰器挂接
      },
      accessibilityOptions: {
        accessibilityText: this.accessibility()
      }
    })
    .bindMenu(this.menuItems())
  }
}

/**
 * ===== 预览（issue #172 用户令：重生长的行原语附 @Preview 静态入口）=====
 */
@Preview({ title: 'DropdownRowHDS', width: 360, height: 140, deviceType: 'Phone' })
@Component
struct PreviewDropdownRow {
  build() {
    Column() {
      DropdownRow({
        title: '深色模式',
        selectedValue: '0',
        displayEntries: ['跟随系统', '亮色主题', '暗色主题'],
        entryValues: ['0', '1', '2'],
        onValueChange: (value: string) => {
        }
      })
    }
    .width('100%')
    .padding(12)
    .backgroundColor($r('sys.color.background_primary'))
  }
}
