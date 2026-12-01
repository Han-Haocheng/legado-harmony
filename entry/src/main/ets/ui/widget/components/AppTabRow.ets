import { ReadTheme } from '../../../common/Constants';
import { WidgetColors, WidgetTypography } from '../WidgetTheme';

/**
 * 顶部标签行。上游：ui/widget/components/tabRow/AppTabRow.kt（19 个页面引用）
 * 另有 CardTabRow.kt（卡片式标签）未移植。
 *
 * 用法：AppTabRow({ titles: ['书籍', '目录'], selectedIndex: this.tab, onSelect: (i) => { this.tab = i } })
 */
@Component
export struct AppTabRow {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop titles: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop scrollable: boolean = true;
  onSelect: (index: number) => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  /**
   * 单个标签。整块用 Button 承载：Row/Column + focusable 在本 SDK 上不产生 tab 停靠点
   * （docs/ui-baseline §5.5 设备实测），Button 天然进 tab 序，视觉靠透明背景 + padding(0) 保持。
   */
  @Builder
  tabItem(title: string, index: number) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      Column({ space: 4 }) {
        Text(title)
          .fontSize(WidgetTypography.bodyMedium)
          .fontWeight(this.selectedIndex === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.selectedIndex === index ? this.colors().accent : this.colors().subText)
          .padding({ left: 12, right: 12 })
        Row()
          .width(20)
          .height(2)
          .borderRadius(1)
          .backgroundColor(this.selectedIndex === index ? this.colors().accent : Color.Transparent)
      }
      .height(44)
      .justifyContent(FlexAlign.Center)
    }
    .height(44)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .accessibilityText(title + (this.selectedIndex === index ? '，已选中' : ''))
    .onClick(() => {
      this.onSelect(index);
    })
  }

  build() {
    Scroll() {
      Row() {
        ForEach(this.titles, (title: string, index: number) => {
          this.tabItem(title, index)
        }, (title: string, index: number) => title + '#' + index.toString())
      }
      .alignItems(VerticalAlign.Center)
    }
    .scrollable(this.scrollable ? ScrollDirection.Horizontal : ScrollDirection.None)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(44)
    .align(Alignment.Start)
  }
}
