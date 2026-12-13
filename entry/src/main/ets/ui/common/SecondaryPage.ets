import { HosColors, HosSizes, HosSpacing, HosType } from '../theme/HosTokens';
import { AppIcons } from './theme/icons/AppIcons';
import { HosIcon } from './theme/icons/HosIcon';

/**
 * SecondaryPage —— 全仓唯一二级页模板（2026-12-13 用户令「统一化二级页面」）。
 *
 * 官方构成（ux-design「标题栏/组件构成/二级页标题」：二级标题栏用 NavDestination 组合，
 * 返回钮 + 左对齐页名 = NavDestination 通用标题的系统默认形态）+ 内容插槽：
 *   back（24vp 图标 + 48vp 热区）｜ 左对齐页名（20fp Medium）｜ 内容滚动插槽。
 *
 * 数值全部取官方推荐值 / 系统令牌映射（HosTokens = sys.float.ohos_id_* base 分区），不自造：
 *   - 栏最小高 56vp：标题栏默认单行高（ux-design titlebar「如何使用」+「设备差异/手机设备」）
 *     → HosSizes.topBarHeight（navigation_bar_height）
 *   - 返回图标 24vp → HosSizes.icon（navigation_bar_menu_icon_size）
 *   - 返回键热区 48vp → HosSizes.appBarButton（HDS §2.4 热区 48vp；下限 40vp = HosSizes.touchTarget）
 *   - 栏左右内边距 4vp → HosSpacing.xs（elements_margin_horizontal_s，与 AppBar 现行同值）
 *   - 返回钮与页名间距 8vp → HosSpacing.sm（elements_margin_horizontal_m）
 *   - 页名 20fp Medium → HosType.title3（headline8；与 AppBar 现行页名取值一致）
 *   - 内容区上下内边距 8/24vp → HosSpacing.sm / HosSpacing.xxl
 *     （elements_margin_horizontal_m / default_padding_bottom_fixed；原 SettingsPage 字面量 8/24 收进令牌）
 *
 * 形态边界（不是第二套顶栏）：本模板只承载官方「二级页标题」构成（返回 + 左对齐页名，无动作槽）；
 * 带动作槽/副标题的页面仍走 PageScaffold + AppBar（全仓唯一顶栏实现）；返回图标复用
 * HosIcon + AppIcons，不另画。
 *
 * 迁移账：SettingsPage（设置子页外壳，居中标题版）已整体被本模板替代——ui/config/** 21 个
 * 设置子页本批直切本模板；ui/config 之外的 9 个消费屏经 SettingsPage 过渡别名壳继承本模板，
 * 第二波逐屏收口后删壳（docs/facts/no-dup-migration.md 登记）。rss/explore/bookshelf 等未迁移
 * 二级页同批登记，清单只许变短。
 */
@Component
export struct SecondaryPage {
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，值变了本组件重绘 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @Prop title: ResourceStr = '';
  /** UiTest id 前缀（<pageKey>.bar / .back / .title）；沿用 SettingsPage 的 pageKey 约定 */
  @Prop pageKey: string = 'secondaryPage';
  /** string：accessibilityText 只收 string */
  @Prop backLabel: string = '返回';
  onBack: () => void = () => {};
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  private idOf(suffix: string): string {
    return this.pageKey.length > 0 ? this.pageKey + '.' + suffix : '';
  }

  /** 官方构成左件：返回钮（24vp 图标 + 48vp 热区，外包 Row 才能挂 onClick） */
  @Builder
  backSlot() {
    Row() {
      HosIcon({ name: AppIcons.BACK, label: this.backLabel, iconSize: HosSizes.icon, tint: HosColors.textPrimary })
    }
    .width(HosSizes.appBarButton)
    .height(HosSizes.appBarButton)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onBack();
    })
    .id(this.idOf('back'))
  }

  build() {
    Column() {
      Row() {
        this.backSlot()
        Text(this.title)
          .fontSize(HosType.title3)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Start)
          .layoutWeight(1)
          .margin({ left: HosSpacing.sm })
          .id(this.idOf('title'))
        Row()
          .width(HosSizes.appBarButton)
          .height(HosSizes.appBarButton)
      }
      .width('100%')
      .constraintSize({ minHeight: HosSizes.topBarHeight })
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.xs, right: HosSpacing.xs })
      .backgroundColor(HosColors.background)
      .id(this.idOf('bar'))
      Scroll() {
        Column() {
          this.content()
        }
        .width('100%')
        .padding({ top: HosSpacing.sm, bottom: HosSpacing.xxl })
      }
      .width('100%')
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(HosColors.background)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
