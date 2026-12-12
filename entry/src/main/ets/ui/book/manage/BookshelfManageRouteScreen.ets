import { BookshelfManageScreen } from './BookshelfManageScreen';

/**
 * 书架管理路由宿主。上游：ui/book/manage/BookshelfManageScreen.kt 的 BookshelfManageRouteScreen
 *（参数 groupId：从书架某个分组进入时只显示该分组）。
 *
 * 鸿蒙端与 ui/main/ 的约定：本组件只负责「进去 / 返回」，
 * 需要定位到某个分组时由宿主传 groupId（-1 = 全部），不在本组件里持有路由状态。
 */
@Component
export struct BookshelfManageRouteScreen {
  /** 进入时的分组（-1 = 全部；0 = 未分组） */
  groupId: number = -1;

  onBack: () => void = () => {};
  /** 集成接线（agent-4）：向上透传书籍信息入口（上游 onOpenBookInfo） */
  onOpenBookInfo: (name: string, author: string, bookUrl: string) => void = () => {};
  /** 波 1（issue #140 #43/#44）：书籍/书籍集合变更回传，由导航宿主通知书架页重读库 */
  onBooksChanged: (bookUrls: string[]) => void = () => {};
  /** Goal #162：书源管理入口（上游书架更多菜单 MainRouteSourceManage 语义），由导航宿主承接 */
  onOpenSourceManage: () => void = () => {};

  build() {
    Column() {
      BookshelfManageScreen({
        initialGroupId: this.groupId,
        onBack: () => {
          this.onBack();
        },
        onOpenBookInfo: (name: string, author: string, bookUrl: string) => {
          this.onOpenBookInfo(name, author, bookUrl);
        },
        onBooksChanged: (bookUrls: string[]) => {
          this.onBooksChanged(bookUrls);
        },
        onOpenSourceManage: () => {
          this.onOpenSourceManage();
        }
      })
    }
    .width('100%')
    .height('100%')
  }
}
