import { AbilityConstant, Configuration, UIAbility, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppConfigBootstrap } from './AppConfigBootstrap';
import { DefaultData } from '../help/DefaultData';
import { CastSyntaxStore } from '../feature/reader/core/cast/CastSyntaxStore';
import { MainNavigator } from '../ui/main/MainNavigator';
import { SystemBarTheme } from './SystemBarTheme';
import { Constants } from '../common/Constants';
import { PreferKey } from '../constant/PreferKey';
import { TtsEngineRegistry } from '../help/audio/TtsEnginePort';
import { SystemTtsEngine } from '../help/audio/SystemTtsEngine';
import { FlutterAbility, FlutterEngine } from '@ohos/flutter_ohos';
import { BusChannels } from '../bridge/BusChannels';
import { CacheBookServicePlatformHost } from '../service/cachebook/CacheBookServicePlatform';

const DOMAIN: number = 0x0000;
const TAG: string = 'Legado';

export default class EntryAbility extends FlutterAbility {  // Flutter 引擎宿主（issue #511 B0）
  /** 主窗口：状态栏与窗口底色都要随色板重设（见 entryability/SystemBarTheme.ets） */
  /** 命名避开 FlutterAbility 的 private mainWindow（同名私有属性会导致 "incorrectly extends" 编译错） */
  private entryMainWindow: window.Window | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // FlutterAbility.onCreate 是引擎唯一入口（建 delegate/engine、pushUIAbility），必须最先跑
    super.onCreate(want, launchParam);
    // ① 先把外观定下来（同步、短路径）。窗口在这之后才创建，startWindowBackground 才可能按
    //    暗色解析。不能等 AppConfigBootstrap.ready()：那是异步读盘（getPreferences + loadAll），
    //    实测等到它就绪时系统早已按「系统亮色」画完启动背景 → 暗色冷启动整屏 #FFFFFF ≈1.4s
    //    （2026-12-01 设备复验：系统亮色 + 应用内强制暗色）。
    this.applyThemeModeEarly();
    // P0-a（Goal #183）：主线程预加载 @legado/jsengine（进程级 dlopen 注册 libquickjsbridge.so），
    // 使 worker 线程后续 import 命中进程缓存——jscrash-2054/2055 worker 首次 import dlopen failed
    // （NativeModuleErrorInfo load module default/entry failed）的防御层；不阻塞启动。
    import('@legado/jsengine').catch((err: Object) => {
      hilog.error(DOMAIN, TAG, 'jsengine preload failed: %{public}s', String(err));
    });
    // ② 设置系统仍照旧异步装配（页面侧 await AppConfigBootstrap.ready）
    AppConfigBootstrap.start(this.context);
    // 多角色识别符号的 prefs 句柄（上游由 Koin 注入全局 Context；本端在组合根注入，可随时 getSync）
    CastSyntaxStore.install(this.context);
    // ③ 装配完成后按设置库的权威值再覆盖一次（同步读失败或值与库不一致时兜底），
    //    并把窗口底色、状态栏重新刷一遍（此时窗口已存在）
    AppConfigBootstrap.ready(this.context).then(() => {
      MainNavigator.applyPersistedThemeMode(this.context);
      // 字号倍数也要在首帧前发布：HosType/WidgetTypography 是 getter，首帧读到的是 AppStorage 里的值。
      // 不发布的话「设置里的字体大小」重启后仍是 1.0（2026-12-01 实测缺陷）。
      MainNavigator.applyPersistedFontScale();
      this.applyWindowChrome();
    });
    // ④ 默认数据版本门控迁移（上游 App.kt:191 DefaultData.upVersion()，每次冷启动跑一次轻量门控）。
    //    必须晚于 AppConfigStore 就绪（needUpDictRule 读 legado_settings）；单独一条链，
    //    失败只记日志，不影响外观/首帧启动路径。
    AppConfigBootstrap.ready(this.context)
      .then(() => DefaultData.upVersion(this.context))
      .catch((error: Error) => {
        hilog.error(DOMAIN, TAG, 'DefaultData.upVersion failed: %{public}s', error.message);
      });
    // ⑤ 朗读引擎接线（#407）：注册系统 TTS 外壳工厂。纯静态赋值、与 settings/窗口无关，
    //    同步注册（放在 onCreate 末尾与其它同步装配同形）；否则朗读路径在装配完成前
    //    可能先跑，createShell() 会拿到 null。外壳本身不在这里做异步 create()，
    //    平台不可用由 SystemTtsEngine.create()/capability() 按注册表状态显式报原因。
    TtsEngineRegistry.registerShell(() => new SystemTtsEngine());
    // ⑥ 通知动作回链（卡 A，issue #773）：冷启参数在 launchWant；AppModule.init 尚未完成时由宿主静态队列排队，
    //    页面在 AppModule.init 后调 drainPending() 投递。
    const launchWant: Want | undefined = this.launchWant;
    CacheBookServicePlatformHost.dispatchWant(launchWant !== undefined ? launchWant : want);
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate');
  }

  onNewWant(want: Want, launchParams: AbilityConstant.LaunchParam): void {
    // FlutterAbility.onNewWant 必须先跑（delegate 转发）；随后派发缓存书通知动作（卡 A，issue #773）
    super.onNewWant(want, launchParams);
    CacheBookServicePlatformHost.dispatchWant(want);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onDestroy');
    super.onDestroy();
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // FlutterAbility.onWindowStageCreate 自己 loadContent(pagePath(), storage) 并把 viewId 写进 LocalStorage；
    // 这里不再二次 loadContent（重复装载会踩首屏），窗口工作改到 super 之后同步做。
    super.onWindowStageCreate(windowStage);
    this.entryMainWindow = windowStage.getMainWindowSync();
    // 兜底：启动窗口由系统绘制，若它仍是亮的，主窗口一出现就把自身底色设成页面色，
    // 把「splash 亮 → 首帧暗」之间可能残留的白帧压到 ≤1 帧。
    this.applyWindowChrome();
  }

  /**
   * 系统配置变化（系统切深浅色，或应用 setColorMode 生效）后窗口底色与状态栏要重设：
   * 令牌每次重新解析，所以这里重设一次即可。
   */
  onConfigurationUpdate(newConfig: Configuration): void {
    hilog.info(DOMAIN, TAG, 'onConfigurationUpdate colorMode=%{public}s', String(newConfig.colorMode));
    this.applyWindowChrome();
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageDestroy');
    super.onWindowStageDestroy();
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onForeground');
    super.onForeground();
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onBackground');
    super.onBackground();
  }

  /**
   * 启动路由（#527 批⑤ P5 默认入口翻面，用户 2026-12-22「新页面单一视野」拍板）：
   * 默认（无参数）进 Flutter 容器 pages/FlutterHostPage；仅 flutterHost=0 显式走
   * 旧 ArkTS 入口 pages/Index——调试后门保留，旧入口行为不删只降级
   * （B0 opt-in 口径的语义翻转：flutterHost 缺省 = Flutter 宿主）。
   */
  pagePath(): string {
    const want: Want | undefined = this.launchWant;
    if (want !== undefined && want.parameters !== undefined) {
      const raw: Object | undefined = want.parameters['flutterHost'];
      if (raw !== undefined && raw !== null && String(raw) === '0') {
        return 'pages/Index';
      }
    }
    return 'pages/FlutterHostPage';
  }

  /** 引擎就绪后挂总线：EntryAbility 只留这一行（通道细节在 bridge/BusChannels.ets） */
  configureFlutterEngine(flutterEngine: FlutterEngine): void {
    super.configureFlutterEngine(flutterEngine);
    BusChannels.attach(flutterEngine);
  }

  /**
   * 启动早期的外观：只同步读 preferences 里的 themeMode 一个键，不装配设置库。
   *
   * 约束（不许踩）：
   *   - 不阻塞：只读一个键，读不到就按「跟随系统」，绝不 await、绝不重试；
   *   - 不抛：任何异常都吞掉记日志，启动照常继续；
   *   - 口径与设置库一致：盘上是 's:2' 这种带类型前缀的编码（见 data/AppConfigStoreDaoImpl.ets
   *     encode/decode），无前缀的存量值按纯字符串处理，与 decode 的兼容口径同源。
   */
  private applyThemeModeEarly(): void {
    let themeMode: string = '0';
    try {
      const options: preferences.Options = { name: Constants.PREF_NAME };
      const pref: preferences.Preferences = preferences.getPreferencesSync(this.context, options);
      const stored: string = String(pref.getSync(PreferKey.themeMode, ''));
      themeMode = stored.startsWith('s:') ? stored.substring(2) : stored;
      if (themeMode !== '1' && themeMode !== '2') {
        themeMode = '0';
      }
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'early themeMode read failed (%{public}s), follow system', (err as Error).message);
      themeMode = '0';
    }
    MainNavigator.applyThemeMode(this.context, themeMode);
  }

  /** 按当前 colorMode 重设窗口底色 + 状态栏；窗口还没就绪时静默跳过 */
  private applyWindowChrome(): void {
    const win: window.Window | null = this.entryMainWindow;
    if (win === null) {
      return;
    }
    const pageBackground: string = SystemBarTheme.pageBackgroundHex(this.context.resourceManager);
    if (pageBackground.length > 0) {
      try {
        win.setWindowBackgroundColor(pageBackground);
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'setWindowBackgroundColor failed: %{public}s', (error as Error).message);
      }
    }
    SystemBarTheme.apply(win, this.context.resourceManager);
  }
}
