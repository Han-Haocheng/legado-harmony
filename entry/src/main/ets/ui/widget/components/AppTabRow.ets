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
      Text(title)
        .fontSize(WidgetTypography.bodyMedium)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.selectedIndex === index ? this.colors().accent : this.colors().subText)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    }
    .height(44)
    .padding(0)
    .borderRadius(0)
    .backgroundColor(Color.Transparent)
    // 选中指示器 = 上游 Material3 PrimaryScrollableTabRow 的 PrimaryIndicator：
    // 与**整个 tab 等宽**、3dp 厚、贴在 tab 底边（AppTabRow.kt:42-58 + :85-98）。
    // 用「底边 border」而不是再塞一个 Row 画线：border 宽度随按钮内容自适应，
    // 不会出现 width('100%') 在 Scroll 里被解析成整屏宽的问题。
    // 未选中时同宽透明，保证选中/未选中布局不跳动。
    .border({
      width: { bottom: 3 },
      color: { bottom: this.selectedIndex === index ? this.colors().accent : Color.Transparent }
    })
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
