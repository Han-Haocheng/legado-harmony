import { HosSpacing } from '../../theme/HosTokens';
import { AppBar, AppBarAction } from './AppBar';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * PageScaffold —— 页面内壳（**不碰导航栈**，裁决 ② 2026-12-03）。
 *
 * 为什么不是 Navigation + NavDestination：
 *   全仓 NavPathStack / NavDestination 只在 ui/main/MainNavigator.ets（6 处）与 MainNavBackGate.ets（1 处），
 *   pages/Index.ets 持一个页面级栈，所有屏都是它 NavDestination 的内容。屏内再包一层 Navigation 就是
 *   第二套返回栈（返回键、侧滑手势、NavPathStack.size 立刻分叉）。
 *
 * 结构：Column { AppBar; content(layoutWeight 1); actionBar(可选，钉底) }。
 *   content 槽给 Scroll / List / Tabs 等骨架自己决定滚动方式（不在这里写死 Scroll：
 *   设置页内容由内容决定高度，胶囊样式屏要 Tabs 占满剩余高度，两者不能共用一种滚动容器）。
 *
 * 使用示例（B1b 胶囊样式屏）:
 *   PageScaffold({ title: '胶囊样式', barKey: 'capsuleStyle', hasActionBar: true,
 *     onBack: () => this.onBack(),
 *     content: () => { this.tabsArea() },
 *     actionBar: () => { this.previewBar() } })
 */
@Component
export struct PageScaffold {
  @StorageProp('md3.revision') kitRevision: number = 0;
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，本字段只负责「值变了重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  /** AppBar 的 id 前缀，原样透传 */
  @Prop barKey: string = '';
  @Prop showBack: boolean = true;
  /** string：透传给 AppBar.backLabel */
  @Prop backLabel: string = '返回';
  /** true = 渲染 actionBar 槽（ArkUI 的 @BuilderParam 无法判空，必须显式给） */
  @Prop hasActionBar: boolean = false;
  onBack: () => void = () => {};
  actions: AppBarAction[] = [];
  @BuilderParam content: () => void = this.emptyContent;
  @BuilderParam actionBar: () => void = this.emptyActionBar;

  @Builder
  emptyContent() {
  }

  @Builder
  emptyActionBar() {
  }

  build() {
    Column() {
      AppBar({
        title: this.title,
        barKey: this.barKey,
        showBack: this.showBack,
        backLabel: this.backLabel,
        onBack: () => {
          this.onBack();
        },
        actions: this.actions
      })
      Column() {
        this.content()
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.hasActionBar) {
        Column() {
          this.actionBar()
        }
        .width('100%')
        .padding({ top: HosSpacing.sectionGap })
        .backgroundColor(KitTheme.scheme(this.kitRevision).background)
        .id(this.barKey.length > 0 ? this.barKey + '.actionbar' : '')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(KitTheme.scheme(this.kitRevision).background)
  }
}
