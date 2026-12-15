// DEBUG-ONLY —— issue #361 W0 设备探针的独立 ability（别名 debug，不接主路径）。
// 用途：让探针页可以在零触控条件下被拉起：hdc shell aa start -a LayoutProbeAbility -b io.legato.kazusa
// 正式版应随探针页一并移除。
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'LayoutProbe';
const DOMAIN: number = 0x0000;

export default class LayoutProbeAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility onCreate');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('probe/LayoutMeasureProbe', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility loadContent failed: ' + JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, '%{public}s', 'LayoutProbeAbility loadContent ok');
    });
  }
}
