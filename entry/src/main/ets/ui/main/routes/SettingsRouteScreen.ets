import { ConfigHost } from '../../config/ConfigHost';
import { ConfigNav } from '../../config/ConfigNav';

/**
 * 设置整屏。上游：MainRouteSettings → ui/config/（设置宿主）
 *
 * 设置页由设置体系那一波次实现（ui/config/ConfigHost.ets），本文件只做导航接线：
 *   - 进设置时把设置的内部栈复位到根页（上游每次打开都是一个新 entry，见 MainRouteSettings）
 *   - 关闭时退回导航栈上一层
 *   - 设置内部的「返回」由 ConfigHost 自己的顶栏与 NavDestination.onBackPressed 处理
 *     （deeper 一层时 ConfigHost.handleBack() 吃掉返回，见 pages/Index.ets 的 builder）
 */
@Component
export struct SettingsRouteScreen {
  onClose: () => void = () => {};

  aboutToAppear(): void {
    ConfigNav.reset();
  }

  build() {
    ConfigHost({
      onClose: () => {
        this.onClose();
      }
    })
  }
}
