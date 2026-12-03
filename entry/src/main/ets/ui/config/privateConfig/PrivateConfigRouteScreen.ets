/**
 * 隐私设置的路由壳。上游：ui/config/privateConfig/PrivateConfigRouteScreen.kt（138 行）。
 *
 * 上游这层做的事（逐条对照本端结论）：
 *   1. 生物识别「解锁信封」引导（标题/副标题/确认/取消 + 加密校验）→ 不可用：端上未接入生物识别，
 *      LocalPreferenceKeys.PRIVATE_BIOMETRIC_* 只有键位，没有采集/校验实现
 *   2. 电池优化白名单引导对话框（BatteryOptimizationUtils）→ 不可用：鸿蒙没有对应的电池优化白名单接口；
 *      设置项里给出的替代做法是系统「应用启动管理」，不在本页处理
 *   3. 首次进入时按状态决定是否直接弹验证 → 由 PrivateAccessRepository.isAppStartVerifiedNow() 提供，
 *      本端在应用启动装配处处理（entryability），页面壳不重复
 *
 * 因此本壳只做两件事：把隐私设置页挂到设置树里（ConfigRoutes.PRIVATE），以及把返回接给设置栈。
 *
 * 功能点清单：
 *   [x] 1. 承载 PrivateConfigScreen（真实设置读写）
 *   [x] 2. 返回交给设置栈（ConfigHost 的 back()）
 *   [ ] 3. 生物识别信封引导：不可用（见上）
 *   [ ] 4. 电池优化白名单引导：不可用（平台无对应接口）
 *   [ ] 5. 启动主动验证：由启动装配负责，不在本页
 */
import { PrivateConfigScreen } from './PrivateConfigScreen';

@Component
export struct PrivateConfigRouteScreen {
  onBack: () => void = () => {};

  build() {
    PrivateConfigScreen({
      onBack: () => {
        this.onBack();
      }
    })
  }
}
