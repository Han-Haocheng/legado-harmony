import { ReadRecordOverviewScreen } from './ReadRecordOverviewScreen';
import { ReadRecordScreen } from './ReadRecordScreen';

/**
 * 阅读记录路由宿主。上游：ui/book/readRecord/ReadRecordScreen.kt 的 ReadRecordRouteScreen
 * + 总览页由 onSummaryClick 打开（独立目的地）。
 *
 * 鸿蒙端把「列表 ↔ 总览」收在本组件内部的一层页面栈里（page 0/1）：
 * 列表页的「总览」按钮进总览，总览的返回回到列表，列表的返回交回宿主（MainScreen）。
 * 这样 ui/main/ 只需要挂一个 RouteScreen，不必为总览再注册一条路由。
 */
@Component
export struct ReadRecordRouteScreen {
  /** 0 = 阅读记录列表；1 = 阅读总览 */
  @State page: number = 0;

  /** 交回宿主的返回（列表页返回时触发） */
  onBack: () => void = () => {};
  /** 打开某本书的详情/阅读（上游 onBookClick(bookName, bookAuthor)） */
  onOpenBook: (bookName: string, bookAuthor: string) => void = () => {};

  build() {
    Column() {
      if (this.page === 1) {
        ReadRecordOverviewScreen({
          onBack: () => {
            this.page = 0;
          }
        })
      } else {
        ReadRecordScreen({
          onBack: () => {
            this.onBack();
          },
          onOpenOverview: () => {
            this.page = 1;
          },
          onOpenBook: (bookName: string, bookAuthor: string) => {
            this.onOpenBook(bookName, bookAuthor);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
