import { ReadTheme } from '../../common/Constants';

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

  private textColor(): string {
    return this.theme === ReadTheme.DARK ? '#E4E4E4' : (this.theme === ReadTheme.EYE ? '#2B3A2B' : '#1B1B1B');
  }

  private subColor(): string {
    return this.theme === ReadTheme.DARK ? '#8C8C8C' : (this.theme === ReadTheme.EYE ? '#5F6E5F' : '#8A8A8A');
  }

  private bg(): string {
    return this.theme === ReadTheme.DARK ? '#121212' : (this.theme === ReadTheme.EYE ? '#CCE8CF' : '#F5F5F3');
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(14)
          .height(36)
          .backgroundColor('#F0EDE8')
          .fontColor('#333333')
          .onClick(() => {
            this.onBack();
          })
        Text('目的地')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Blank().width(56)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 8 })

      Column({ space: 8 }) {
        Text('这个页面还没有移植')
          .fontSize(15)
          .fontColor(this.textColor())
          .width('100%')
          .textAlign(TextAlign.Start)
        Text('路由：' + this.routeName)
          .fontSize(12)
          .fontColor(this.subColor())
          .width('100%')
          .textAlign(TextAlign.Start)
        if (this.upstreamOwner.length > 0) {
          Text('上游：' + this.upstreamOwner)
            .fontSize(12)
            .fontColor(this.subColor())
            .width('100%')
            .textAlign(TextAlign.Start)
        }
      }
      .width('100%')
      .padding(16)
      .margin({ left: 12, right: 12 })
      .backgroundColor(this.theme === ReadTheme.DARK ? '#1D1D1D' : '#FFFFFF')
      .borderRadius(12)
      .alignItems(HorizontalAlign.Start)

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}
