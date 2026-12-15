// DEBUG-ONLY —— issue #361 W0 设备探针的独立 ability（别名 debug，不接主路径）。
// 用途：让探针页可以在零触控条件下被拉起：hdc shell aa start -a LayoutProbeAbility -b io.legato.kazusa
// 正式版应随探针页一并移除。
import { AbilityConstant, UIAbility, Want, bundleManager } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'LayoutProbe';
const DOMAIN: number = 0x0000;

export default class LayoutProbeAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility onCreate');
  }

  /**
   * fail-closed 调试门控（照 MyScreen.ets:69-74 的 appProvisionType 口径）：
   * 只有 debug 构建才加载探针页；读不到 / 抛异常 / 非 debug 一律按 release 处理（不加载页面、直接终止）。
   */
  private isDebugProvision(): boolean {
    try {
      const bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      return bundleInfo.appInfo.appProvisionType === 'debug';
    } catch (err) {
      hilog.error(DOMAIN, TAG, '%{public}s',
        'LayoutProbeAbility provisionType 读取失败，按 release 处理: ' + JSON.stringify(err));
      return false;
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    if (!this.isDebugProvision()) {
      hilog.error(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility 非 debug 构建，拒绝加载探针页并退出');
      this.context.terminateSelf((err) => {
        hilog.error(DOMAIN, TAG, '%{public}s', 'terminateSelf: ' + JSON.stringify(err));
      });
      return;
    }
    windowStage.loadContent('probe/LayoutMeasureProbe', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility loadContent failed: ' + JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility loadContent ok');
    });
  }
}
