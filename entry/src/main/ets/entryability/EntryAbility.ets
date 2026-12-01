import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppConfigBootstrap } from './AppConfigBootstrap';
import { MainNavigator } from '../ui/main/MainNavigator';
import { SystemBarTheme } from './SystemBarTheme';

const DOMAIN: number = 0x0000;
const TAG: string = 'Legado';

export default class EntryAbility extends UIAbility {
  /** 主窗口：状态栏跟随色板要在深浅色切换时重设（见 entryability/SystemBarTheme.ets） */
  private mainWindow: window.Window | null = null;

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
      // 字号倍数也要在首帧前发布：HosType/WidgetTypography 是 getter，首帧读到的是 AppStorage 里的值。
      // 不发布的话「设置里的字体大小」重启后仍是 1.0（2026-12-01 实测缺陷）。
      MainNavigator.applyPersistedFontScale();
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
      // 状态栏：内容装载成功后才拿得到主窗口。底色/文字色按当前 colorMode 解析系统令牌，
      // 不铺全屏（那会让每个页面都自己补安全区），见 entryability/SystemBarTheme.ets。
      this.mainWindow = windowStage.getMainWindowSync();
      SystemBarTheme.apply(this.mainWindow, this.context.resourceManager);
    });
  }

  /**
   * 系统配置变化（系统切深浅色，或应用 setColorMode 生效）后状态栏要重设：
   * 令牌在每次 apply 时重新解析，所以这里重设一次即可。
   */
  onConfigurationUpdate(newConfig: Configuration): void {
    hilog.info(DOMAIN, TAG, 'onConfigurationUpdate colorMode=%{public}s', String(newConfig.colorMode));
    SystemBarTheme.apply(this.mainWindow, this.context.resourceManager);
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
