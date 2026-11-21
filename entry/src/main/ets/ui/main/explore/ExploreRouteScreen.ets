/**
 * 发现页。上游：ui/main/explore/ExploreScreen.kt
 *
 * 上游这一页在本移植里还没有对应实现，本波次只把导航骨架立起来：
 * 页面本身是占位，明确写出「未移植」和上游位置，避免让人以为功能丢了。
 * 上游发现页是书源发现入口（feature/explore）。
 */
import { ReadTheme } from '../../../common/Constants';

@Component
export struct ExploreRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;

  private bg(): string {
    return this.theme === ReadTheme.DARK ? '#121212' : (this.theme === ReadTheme.EYE ? '#CCE8CF' : '#F5F5F3');
  }

  private textColor(): string {
    return this.theme === ReadTheme.DARK ? '#E4E4E4' : (this.theme === ReadTheme.EYE ? '#2B3A2B' : '#1B1B1B');
  }

  private subColor(): string {
    return this.theme === ReadTheme.DARK ? '#8C8C8C' : (this.theme === ReadTheme.EYE ? '#5F6E5F' : '#8A8A8A');
  }

  build() {
    Column() {
      Text('发现')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.textColor())
        .width('100%')
        .padding({ left: 16, right: 16, top: 16, bottom: 8 })

      Column({ space: 8 }) {
        Text('这一页还没有移植')
          .fontSize(15)
          .fontColor(this.textColor())
          .width('100%')
          .textAlign(TextAlign.Start)
        Text('上游：ui/main/explore/ExploreScreen.kt')
          .fontSize(12)
          .fontColor(this.subColor())
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .width('100%')
      .padding(16)
      .margin({ left: 16, right: 16, top: 8 })
      .backgroundColor(this.theme === ReadTheme.DARK ? '#1D1D1D' : '#FFFFFF')
      .borderRadius(12)
      .alignItems(HorizontalAlign.Start)

      Blank()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
    .alignItems(HorizontalAlign.Start)
  }
}
