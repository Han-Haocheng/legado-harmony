import { BookSourceRouteScreen } from '../../book/source/BookSourceRouteScreen';

/**
 * 书源管理。上游：MainRouteBookSourceManage → ui/book/source/manage/BookSourceManageScreen
 *
 * 实现已迁到 ui/book/source/**（上游同构结构）。该页自己管「管理 ↔ 编辑」的页面栈，
 * 所以本壳不再转发编辑跳转，只接返回。
 */
@Component
export struct BookSourceManageRouteScreen {
  onBack: () => void = () => {};
  /** 行菜单「调试」→ 上游 ui/book/source/debug/BookSourceDebugScreen.kt */
  onOpenDebug: (sourceUrl: string) => void = () => {};

  build() {
    BookSourceRouteScreen({
      initialPage: 0,
      sourceUrl: '',
      onExit: () => {
        this.onBack();
      },
      onOpenDebug: (sourceUrl: string) => {
        this.onOpenDebug(sourceUrl);
      }
    })
  }
}
