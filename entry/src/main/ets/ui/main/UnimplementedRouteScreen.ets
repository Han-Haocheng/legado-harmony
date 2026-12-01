import { ReadTheme } from '../../common/Constants';
import { HosColors, HosType, HosRadius, HosSpacing } from '../theme/HosTokens';
import { WidgetColors } from '../widget/WidgetTheme';

/**
 * 未移植路由的占位页。
 *
 * 上游 ui/main/MainNavKey.kt 里 60+ 条路由中，本波次只落地了主界面 + 「更多」菜单涉及的
 * 那几个目的地；其余路由仍在 MainNavKey.ets 里登记了名字（保住上游的路由表），
 * 打开时落到这里，明确写出「上游是谁负责的」，而不是静默空白页或干脆不给入口。
 */
@Component
export struct UnimplementedRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @Prop routeName: string = '';
  @Prop upstreamOwner: string = '';
  onBack: () => void = () => {};

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(HosType.body2)
          .constraintSize({ minHeight: 36 })
          .backgroundColor(HosColors.componentNormal)
          .fontColor(HosColors.textPrimary)
          .onClick(() => {
            this.onBack();
          })
        Text('目的地')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Blank().width(56)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Column({ space: HosSpacing.sm }) {
        Text('这个页面还没有移植')
          .fontSize(HosType.subtitle1)
          .fontColor(this.textColor())
          .width('100%')
          .textAlign(TextAlign.Start)
        Text('路由：' + this.routeName)
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (this.upstreamOwner.length > 0) {
          Text('上游：' + this.upstreamOwner)
            .fontSize(HosType.body3)
            .fontColor(this.subColor())
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .width('100%')
      .padding(16)
      .margin({ left: 12, right: 12 })
      .backgroundColor(this.colors().surface)
      .borderRadius(HosRadius.card)
      .alignItems(HorizontalAlign.Start)

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}
