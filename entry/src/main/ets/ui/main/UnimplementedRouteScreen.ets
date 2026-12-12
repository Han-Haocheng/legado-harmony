import { ReadTheme } from '../../common/Constants';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../../ui/theme/HosTokens';
import { AppIcons } from '../common/theme/icons/AppIcons';
import { HosIcon } from '../common/theme/icons/HosIcon';

/**
 * 未移植路由的占位页（2026-12-04 arkui-kit 试点屏；#184 起 md3 组件改原生 ArkUI）。
 *
 * 上游 ui/main/MainNavKey.kt 里 60+ 条路由中，本波次只落地了主界面 + 「更多」菜单涉及的
 * 几个目的地；其余路由仍在 MainNavKey.ets 里登记了名字（保住上游的路由表），
 * 打开时落到这里，明确写出「上游是谁负责的」，而不是静默空白页或干脆不给入口。
 *
 * #184 移除 md3 主题包（2026-12-12）：
 *   - 原 Kit 系组件（顶栏/文本/卡片）改原生 ArkUI（Row/Text/Column），形态对齐
 *     ui/common/scaffold/AppBar.ets 的判据（48vp 键位 + 56vp 最小高 + 居中标题）；
 *   - 取色/取尺寸全部走 HosTokens 系统资源令牌，深浅色随系统自动切换；
 *   - 原 KitTheme.setMode 单向推送与 @StorageProp('md3.revision') 订阅随包一起删除——
 *     readTheme 仍是本仓唯一主题真源，本页不再向任何全局主题层回写。
 */
@Component
export struct UnimplementedRouteScreen {
  @Prop routeName: string = '';
  @Prop upstreamOwner: string = '';
  onBack: () => void = () => {};

  /** 返回键：48vp 热区，外包 Row 才能挂 onClick（自定义组件上不挂事件） */
  @Builder
  backSlot() {
    Row() {
      HosIcon({ name: AppIcons.BACK, label: '返回', iconSize: HosType.title2, tint: HosColors.textPrimary })
    }
    .width(HosSizes.appBarButton)
    .height(HosSizes.appBarButton)
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onBack();
    })
    .id('unimplemented.back')
  }

  /** 卡片正文：显式 content（延续原 KitCard 写法，不用尾随 builder 挂属性链）。 */
  @Builder
  cardBody() {
    Column({ space: HosSpacing.sm }) {
      Text('这个页面还没有移植')
        .fontSize(HosType.subtitle1)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
      Text('路由：' + this.routeName)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textSecondary)
      if (this.upstreamOwner.length > 0) {
        Text('上游：' + this.upstreamOwner)
          .fontSize(HosType.body2)
          .fontColor(HosColors.textSecondary)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Column() {
      Row() {
        this.backSlot()
        Text('目的地')
          .fontSize(HosType.title3)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .id('unimplemented.title')
        Row()
          .width(HosSizes.appBarButton)
          .height(HosSizes.appBarButton)
      }
      .width('100%')
      .constraintSize({ minHeight: HosSizes.topBarHeight })
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.xs, right: HosSpacing.xs })
      .id('unimplemented.bar')

      Column() {
        Column() {
          this.cardBody()
        }
        .width('100%')
        .padding(HosSpacing.md)
        .backgroundColor(HosColors.surface)
        .borderRadius(HosRadius.grid)
      }
      .width('100%')
      .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.md })

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
