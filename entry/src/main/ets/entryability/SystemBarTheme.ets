import { window } from '@kit.ArkUI';
import { resourceManager } from '@kit.LocalizationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0000;
const TAG: string = 'Legado';

/**
 * 状态栏跟随应用色板（2026-12-01）。
 *
 * 为什么需要这一层
 *   状态栏是**系统窗口**，底色不由应用页面布局决定。实测（模拟器 127.0.0.1:5555，深色）：
 *   书架页页面 #000000，状态栏区域仍是系统亮色底 #F5F5F3，而 WMS 已按应用 colorMode 把
 *   状态栏文字切成白色 → 对比度 ≈1.05:1，时间读不出来。
 *   改前全树 grep（setWindowSystemBarProperties / setWindowLayoutFullScreen / expandSafeArea）
 *   命中 0：应用从不碰 system bar，状态栏一直吃系统默认值。
 *
 * 做法（不铺全屏）
 *   不调 setWindowLayoutFullScreen(true)：那会让 60+ 个页面都要自己补安全区，回归面太大。
 *   只把状态栏底色/文字色显式设成**与页面同一套令牌**，深浅色切换时重设一次。
 *
 * 令牌取值在运行期用 ResourceManager 解析，不写字面量
 *   statusBarColor        ← app.color.page_background（页面底色；base #ffffff / dark #18181a）
 *   statusBarContentColor ← sys.color.ohos_id_color_text_primary（主文字色；base #182431 / dark #dbffffff）
 *   前者是 app 资源（resources/base|dark/element/color.json）：设备深色下
 *   sys.color.ohos_id_color_background 实测解析成 #000000，与页面期望值不符（2026-12-01）；
 *   后者仍走系统 id，在 dark 分区被覆盖，解析结果跟随应用 colorMode（由
 *   MainNavigator.applyPersistedThemeMode 写进 setColorMode）。
 *
 * SDK 出处（本机 /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/）
 *   @ohos.window.d.ts:4736          setWindowSystemBarProperties(props): Promise<void>
 *                                   （since 9，未废弃；回调重载 :4713 自 API 12 废弃，故走 Promise 形态）
 *   @ohos.window.d.ts:440           interface SystemBarProperties
 *   @ohos.window.d.ts:450           statusBarColor?: string（'#RRGGBB' / '#AARRGGBB'）
 *   @ohos.window.d.ts:484           statusBarContentColor?: string（设了它 isStatusBarLightIcon 失效）
 *   @ohos.window.d.ts:9274          WindowStage.getMainWindowSync(): Window
 *   @ohos.resourceManager.d.ts:2307 getColorSync(resId: number): number
 *   令牌 id（sysResource.js:12 / :93）ohos_id_color_background=125829129、ohos_id_color_text_primary=125829210
 */
export class SystemBarTheme {
  /**
   * 按当前资源解析结果重设状态栏；窗口或资源缺失时静默返回，异常只记日志（不影响启动）。
   *
   * @param win    主窗口（windowStage.getMainWindowSync() 的产物）
   * @param resMgr 应用资源管理器（this.context.resourceManager）
   */
  static apply(win: window.Window | null, resMgr: resourceManager.ResourceManager | null): void {
    if (win === null || resMgr === null) {
      return;
    }
    try {
      const props: window.SystemBarProperties = {
        statusBarColor: SystemBarTheme.hexOf(resMgr, $r('app.color.page_background')),
        statusBarContentColor: SystemBarTheme.hexOf(resMgr, $r('sys.color.ohos_id_color_text_primary'))
      };
      win.setWindowSystemBarProperties(props).catch((err: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'setWindowSystemBarProperties failed: %{public}s', err.message);
      });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'SystemBarTheme.apply failed: %{public}s', (error as Error).message);
    }
  }

  /**
   * 页面底色（`app.color.page_background`，按当前 colorMode 解析）的 '#AARRGGBB'。
   * 窗口底色兜底用（`Window.setWindowBackgroundColor`，@ohos.window.d.ts:6427）。
   * 资源缺失/解析失败返回 ''，调用方据此跳过——宁可不动窗口，也不写错色。
   */
  static pageBackgroundHex(resMgr: resourceManager.ResourceManager | null): string {
    if (resMgr === null) {
      return '';
    }
    try {
      return SystemBarTheme.hexOf(resMgr, $r('app.color.page_background'));
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'pageBackgroundHex failed: %{public}s', (error as Error).message);
      return '';
    }
  }

  /** 系统颜色资源 → '#AARRGGBB'（SystemBarProperties 只收字符串） */
  private static hexOf(resMgr: resourceManager.ResourceManager, color: Resource): string {
    const argb: number = resMgr.getColorSync(color.id) >>> 0;
    let hex: string = argb.toString(16).toUpperCase();
    while (hex.length < 8) {
      hex = '0' + hex;
    }
    return '#' + hex;
  }
}
