import { HdsTabs, HdsTabsFloatingStyle } from '@kit.UIDesignKit';
import { HosColors, HosSizes } from '../theme/HosTokens';

/**
 * FloatingTabBar（#199 重写，2026-12-13）：悬浮胶囊底栏独立模块。
 * 官方悬浮形态三约束（OpenViking 资源库 ui-design-hds-tabs-bar-floating/约束条件）：
 * barPosition=BarPosition.End + vertical=false + barOverlap=true。
 * 样式全部走 HdsTabs 组件官方默认：barFloatingStyle 传空对象（不设自定义边距/宽度）——
 * 宽度按窗口断点自适应计算（4 页签上限 328vp；平板建议 1.15 倍）、布局形式 A/B/C 按
 * 窗口断点自动选择（ux-design/bottomtab「悬浮式页签」_2/_4）；控件默认自带系统导航条
 * 避让，无需自算避让（ux-design/bottomtab「如何使用」_1）。
 * 本模块不写任何自造样式数字（#199 教训：自造 12vp margin/12vp 垫层均已删除）。
 */
@Component
export struct FloatingTabBar {
  /** 页签内容（TabContent 列表，调用方经 Builder 传入） */
  @BuilderParam tabs: () => void = emptyTabs;
  /** 当前页签（受控：状态归调用方，模块经 onIndexChange 上抛变更） */
  @Prop index: number = 0;
  /** 页签切换回调 */
  onIndexChange: (index: number) => void = (_index: number): void => {};
  /** 官方默认悬浮样式（空对象=全部字段取组件默认） */
  private floatingDefaults: HdsTabsFloatingStyle = {};

  build() {
    HdsTabs({ barPosition: BarPosition.End, index: this.index }) {
      this.tabs()
    }
    .vertical(false)
    .barMode(BarMode.Fixed)
    .barHeight('auto')
    .barBackgroundColor(HosColors.surface)
    .scrollable(true)
    .animationDuration(200)
    .onChange((index: number): void => {
      this.onIndexChange(index);
    })
    .barOverlap(true)
    .barFloatingStyle(this.floatingDefaults)
    .width('100%')
    .height('100%')
  }
}

/**
 * FloatingBarInset：悬浮胶囊带内容让位占位（各 TabContent 通用一个组件，非逐页硬编码）。
 * barOverlap(true) 是官方悬浮形态约束（约束条件文档原文「使 TabBar 悬浮于 TabContent」），
 * TabContent 铺到胶囊后是该形态的结构事实；若胶囊带下留有可交互元素，页签点击会与内容
 * 双命中（#199）。官方悬浮式底部页签默认高度 56vp（ux-design/bottomtab「如何使用」_1
 * 「悬浮式底部页签默认高度为56vp」；「悬浮式页签」_1「高度统一为 56 vp」），各 TabContent
 * 内容流末尾让出同高全宽空白带：胶囊带下无可交互元素，双命中在结构上消失。
 * 占位不挂点击、不拦截事件（非垫层补丁，无 hitTest 数字层）。
 */
@Component
export struct FloatingBarInset {
  build() {
    Row()
      .width('100%')
      // 官方悬浮式默认高度 56vp（出处见上）；HosSizes.topBarHeight 同为 56vp 档位，取值同源
      .height(HosSizes.topBarHeight)
  }
}

@Builder
function emptyTabs() {
}
