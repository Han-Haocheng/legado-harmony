import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetMetrics, WidgetTypography } from '../WidgetTheme';
import { a11yText } from '../WidgetText';

/**
 * 下拉菜单。上游：
 *   menuItem/RoundDropdownMenu.kt（47 个页面引用）
 *   menuItem/RoundDropdownMenuItem.kt（57 个）
 *
 * 上游是 Compose 自绘的圆角浮层（RoundDropdownMenu + RoundDropdownMenuItem，可带前/后图标、
 * 选中态、禁用态）。ArkUI 有原生的 bindMenu（MenuElement 数组），浮层定位、返回键、点击外部
 * 关闭都由框架负责——再造一套自绘浮层既不合规也没必要。
 *
 * 所以本文件的形态是：**数据类 + 转换函数**，调用方把菜单挂在自己的锚点上：
 *   Text('更多').bindMenu(roundMenuElements(this.menuItems))
 *
 * 用法：
 *   const items: RoundDropdownMenuItem[] = [
 *     new RoundDropdownMenuItem('刷新', () => { ... }),
 *     new RoundDropdownMenuItem('删除', () => { ... }, false)
 *   ]
 *   Button('菜单').bindMenu(roundMenuElements(items))
 */
export class RoundDropdownMenuItem {
  text: string = '';
  isEnabled: boolean = true;
  selected: boolean = false;
  onTap: () => void = () => {};

  constructor(text: string, onTap: () => void, enabled: boolean = true, selected: boolean = false) {
    this.text = text;
    this.onTap = onTap;
    this.isEnabled = enabled;
    this.selected = selected;
  }
}

/**
 * 上游 RoundDropdownMenu 的一项 → ArkUI MenuElement。
 * 注意：MenuElement 的 enabled 字段在 API 12+ 可用；禁用项这里同时不挂 action，双保险。
 * 选中态用「✓ 前缀」表达（MenuElement 没有 selected 样式位），与上游 isSelected 的视觉等价。
 */
export function roundMenuElement(item: RoundDropdownMenuItem): MenuElement {
  const element: MenuElement = {
    value: item.selected ? '✓ ' + item.text : item.text,
    enabled: item.isEnabled,
    action: () => {
      if (item.isEnabled) {
        item.onTap();
      }
    }
  };
  return element;
}

export function roundMenuElements(items: RoundDropdownMenuItem[]): MenuElement[] {
  const elements: MenuElement[] = [];
  for (const item of items) {
    elements.push(roundMenuElement(item));
  }
  return elements;
}

/**
 * 上游 RoundDropdownMenuItem 的视觉替身（当调用方需要「菜单项行」而不是系统菜单时，例如
 * 自绘面板里的选项列表）。系统 bindMenu 优先，本组件只在自绘场景用。
 */
@Component
export struct RoundDropdownMenuItemView {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop text: ResourceStr = '';
  @Prop isEnabled: boolean = true;
  @Prop selected: boolean = false;
  onTap: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Row({ space: 8 }) {
      Text(this.text)
        .fontSize(WidgetTypography.bodyMedium)
        .fontColor(this.isEnabled ? this.colors().text : this.colors().subText)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Start)
      if (this.selected) {
        Text('✓')
          .fontSize(14)
          .fontColor(this.colors().accent)
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: 16, right: 16 })
    .borderRadius(WidgetMetrics.itemRadius)
    .accessibilityText(a11yText(this.getUIContext(), this.text))
    .onClick(() => {
      if (this.isEnabled) {
        this.onTap();
      }
    })
  }
}

/**
 * 上游 menuItem/RoundDropdownMenuItem.kt 里的 MenuItemIcon：菜单项前面的小图标。
 * 上游收 ImageVector，本端收 AppIcons 的字符替身；无障碍描述同样留参数。
 *
 * 用法：MenuItemIcon({ icon: AppIcons.REFRESH, description: $r('app.string.refresh') })
 */
@Component
export struct MenuItemIcon {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop icon: string = '';
  @Prop description: string = '';
  @Prop iconSize: number = 20;
  @Prop tint: string = '';

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  build() {
    Text(this.icon)
      .fontSize(this.iconSize)
      .fontColor(this.tint.length > 0 ? this.tint : this.colors().subText)
      .width(28)
      .textAlign(TextAlign.Center)
      .accessibilityText(a11yText(this.getUIContext(), this.description))
  }
}

