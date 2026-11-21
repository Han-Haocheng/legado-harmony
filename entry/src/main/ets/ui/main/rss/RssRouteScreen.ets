/**
 * 订阅页。上游：ui/main/rss/RssScreen.kt
 *
 * 本文件只是导航壳：真正的订阅界面在 ui/rss/RssHomeView.ets（源 → 分类 → 文章 → 阅读 的完整栈）。
 * 上游 RssScreen 也是薄壳，内容在 ui/rss/ 下。
 */
import { ReadTheme } from '../../../common/Constants';
import { RssHomeView } from '../../rss/RssHomeView';

@Component
export struct RssRouteScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;

  build() {
    Column() {
      RssHomeView({ theme: this.theme })
    }
    .width('100%')
    .height('100%')
  }
}
