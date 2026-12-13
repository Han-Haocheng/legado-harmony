import { ConfigHost } from './ConfigHost';
import { ConfigNav, ConfigRoutes } from './ConfigNav';

/**
 * 设置子页直达宿主（#183 死项补齐，设置二级页重写车道）。
 *
 * 我的页四分组「阅读偏好 / 主题外观」行走 ROUTE_SETTINGS_READ / ROUTE_SETTINGS_THEME 主路由；
 * W4-v2 核对（#183 任务 1）确认这两条此前无 NavDestination 分支，点击落
 * UnimplementedRouteScreen 占位页（known-deviations「UI-v2 收口批」已登记）。
 * 设置二级页真身是 ConfigHost 体系（ui/config/**），本组件 = 主路由到设置体系的桥：
 * 进页时把设置内部栈复位后压入目标子页，退栈语义与设置主页一致（子页 → 设置主页 → 关闭整屏）。
 *
 * 与 SettingsRouteScreen（ui/main/routes，齿轮主入口，复位到设置主页）的分工：
 * 本组件是分组直达（复位到目标子页）；上游对应 MainRouteSettingsRead/Theme 两个直连 entry。
 */
@Component
export struct ConfigSectionScreen {
  /** 目标子页 = ConfigRoutes.READ / THEME；其余值按 ConfigHost 兜底落占位页 */
  @Prop section: string = ConfigRoutes.HOME;
  onBack: () => void = () => {};

  aboutToAppear(): void {
    ConfigNav.reset();
    ConfigNav.push(this.section);
  }

  build() {
    ConfigHost({
      onClose: () => {
        this.onBack();
      }
    })
  }
}
