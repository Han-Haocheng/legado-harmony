import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppConfigBootstrap } from './AppConfigBootstrap';
import { MainNavigator } from '../ui/main/MainNavigator';

const DOMAIN: number = 0x0000;
const TAG: string = 'Legado';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 上游 App.onCreate 首行是 AppConfigStore.init(context)：设置系统必须先装配，
    // 否则任何设置读写都会抛「AppConfigStore 未初始化」。这里同步启动、页面侧 await 就绪。
    AppConfigBootstrap.start(this.context);
    // 设置还没读出来：先跟随系统（与旧行为一致），避免启动瞬间闪一下错误的外观
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    // 设置就绪后按持久化的 themeMode 覆盖一次：HosTokens 的 sys.color.* 依赖系统 colorMode
    // 才能取到 dark 分区，否则用户在设置里选「暗色」而系统是亮色时整棵树仍是亮色
    AppConfigBootstrap.ready(this.context).then(() => {
      MainNavigator.applyPersistedThemeMode(this.context);
    });
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent succeeded');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onBackground');
  }
}
