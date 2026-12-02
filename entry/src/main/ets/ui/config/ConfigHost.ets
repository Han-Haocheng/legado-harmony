import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { ConfigNav, ConfigRouteInfo, ConfigRoutes } from './ConfigNav';
import { ConfigNavScreen, ConfigPendingScreen } from './ConfigNavScreen';
import { PrivateConfigRouteScreen } from './privateConfig/PrivateConfigRouteScreen';
import { SettingsTheme } from './components/SettingItems';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { BackupConfigScreen } from './backupConfig/BackupConfigScreen';
import { BubbleConfigScreen } from './bubbleConfig/BubbleConfigScreen';
import { CoverConfigScreen } from './coverConfig/CoverConfigScreen';
import { DownloadCacheConfigScreen } from './downloadCacheConfig/DownloadCacheConfigScreen';
import { LabConfigScreen } from './labConfig/LabConfigScreen';
import { MangaConfigScreen } from './mangaConfig/MangaConfigScreen';
import { OtherConfigScreen } from './otherConfig/OtherConfigScreen';
import { ReadConfigScreen } from './readConfig/ReadConfigScreen';
import { SettingsSearchScreen } from './search/SettingsSearchScreen';
import { ThemeConfigScreen } from './themeConfig/ThemeConfigScreen';
import { TranslationConfigScreen } from './translation/TranslationConfigScreen';
import { CastVoicePoolScreen } from '../book/readaloud/cast/CastVoicePoolScreen';
import { AiConfigScreen } from './ai/AiConfigScreen';
import { AiProviderEditScreen } from './ai/AiProviderEditScreen';
import { AiModelEditScreen } from './ai/AiModelEditScreen';
import { AiPromptConfigScreen } from './ai/AiPromptConfigScreen';
import { AiSummaryConfigScreen } from './ai/AiSummaryConfigScreen';
import { CoverAlbumManageScreen } from './coverConfig/CoverAlbumManageScreen';
import { CustomThemeScreen } from './customTheme/CustomThemeScreen';
import { ThemeManageScreen } from './themeManage/ThemeManageScreen';

/**
 * 设置体系宿主：整屏设置页的路由容器。
 *
 * 对应上游 MainNavGraph 里 MainRouteSettings* 那一段 entry 分派：上游每个子页在 NavDisplay 里
 * 注册一个 entry，这里用 ConfigNav 的 route 串起同一棵子树，宿主只要决定「显示/关闭设置」。
 *
 * 宿主接入（按上游「设置是整页」的形态，替换现在的半模态 view/SettingsSheet.ets 入口）：
 *   1) 显隐用宿主自己的状态：if (this.configOpen) { ConfigHost({ onClose: () => { this.configOpen = false; } }) }
 *   2) 返回手势：onBackPress 里 if (ConfigHost.handleBack()) { return true }，返回 false 时再自己关整屏。
 *   3) 不改 pages/ 也能用：ConfigHost 自带顶栏返回键，根页返回即回调 onClose。
 *
 * 设置读写全部走 help/config 的 SettingsGateways（W6 交付、接口冻结）：
 * 读 SettingsGateways.<x>.currentSettings，写 SettingsGateways.<x>.update(cur => cur.clone() 后改)。
 * 设置存储（AppConfigStore）由装配点在启动时 init；本组件只消费，不再自带任何临时读写层。
 */
@Component
export struct ConfigHost {
  @StorageLink('uiConfigRoute') private route: string = ConfigRoutes.HOME;
  /** 关闭整屏设置（根页返回时触发） */
  onClose: () => void = () => {};

  aboutToAppear(): void {
    // themeMode='0' 时跟随系统深色：从宿主 Context 的 colorMode 取一次（AppStorage 里没有现成值）。
    // 取不到就保持浅色——与旧行为一致，不会因为读不到配置而崩。
    SettingsTheme.setSystemDark(this.isSystemDark());
    if (AppStorage.get<string>(ConfigNav.KEY_ROUTE) === undefined) {
      ConfigNav.reset();
    }
  }

  /** 系统当前是否深色（ConfigurationConstant.ColorMode.COLOR_MODE_DARK = 1） */
  private isSystemDark(): boolean {
    try {
      const context: Context | undefined = this.getUIContext().getHostContext();
      if (context === undefined || context === null) {
        return false;
      }
      // UIAbilityContext 才有 config（Configuration.colorMode），基类 Context 没有
      const abilityContext: common.UIAbilityContext = context as common.UIAbilityContext;
      return abilityContext.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } catch (err) {
      return false;
    }
  }

  /**
   * 宿主页面在 onBackPress 里调：内部还能回退就吃掉这次返回，返回 false 表示已在设置根页，
   * 由宿主自己关闭整屏设置。
   */
  static handleBack(): boolean {
    return ConfigNav.back();
  }

  private back(): void {
    if (!ConfigNav.back()) {
      this.onClose();
    }
  }

  build() {
    Column() {
      if (!AppConfigStore.initialized) {
        // 上游 AppConfigStore 未 init 时读设置会直接抛错；这里渲染成可读的提示而不是崩界面。
        // 正常路径已由 entryability/AppConfigBootstrap.ets 在启动时 init（W1 接），这里只是兜底。
        ConfigPendingScreen({
          title: '设置',
          upstreamFile: 'AppConfigStore 未初始化：启动装配（entryability/AppConfigBootstrap.ets）未执行完',
          onBack: () => { this.onClose(); }
        })
      } else if (this.route === ConfigRoutes.READ) {
        ReadConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.OTHER) {
        OtherConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.DOWNLOAD_CACHE) {
        DownloadCacheConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.COVER) {
        CoverConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.BUBBLE) {
        BubbleConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.MANGA) {
        MangaConfigScreen({
          onBack: () => { this.back(); },
          onOpenCacheSettings: () => {
            ConfigNav.push(ConfigRoutes.DOWNLOAD_CACHE);
          }
        })
      } else if (this.route === ConfigRoutes.TRANSLATION) {
        TranslationConfigScreen({
          onBack: () => { this.back(); },
          onOpenAi: () => {
            // AI 设置页未移植：与上游 onNavigateToAi 对齐到同一路由，落到占位页
            ConfigNav.push(ConfigRoutes.AI);
          }
        })
      } else if (this.route === ConfigRoutes.ALOUD) {
        // 朗读设置挂「音色池」（cast/VoicePoolScreen.kt 的移植页）：无入参、自包含，进设置就能用。
        // 角色列表（CastRoleListScreen）与变声器/BGM（CastEffectBgmScreen）是「按书 / 按章」的页，
        // 需要 @Prop bookUrl(+chapterIndex)；设置上下文拿不到书，挂进来只会渲染成空页，
        // 所以它们仍从朗读播放器的「更多设置」进入（MainNavGraph 的 ROUTE_CAST_* 分支）。
        CastVoicePoolScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.SEARCH) {
        SettingsSearchScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.PRIVATE) {
        PrivateConfigRouteScreen({
          onBack: () => {
            this.back();
          }
        })
      } else if (this.route === ConfigRoutes.PENDING) {
        // 搜索页点中的未移植设置页：标题与上游文件由 ConfigNav.openPending 带过来
        ConfigPendingScreen({
          title: ConfigNav.pendingTitle(),
          upstreamFile: ConfigNav.pendingFile(),
          onBack: () => { this.back(); }
        })
      } else if (this.route === ConfigRoutes.THEME) {
        ThemeConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.BACKUP) {
        BackupConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.LAB) {
        LabConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.AI) {
        // AI 设置族（上游 ui/config/ai/**）：一级页 → 供应商/模型编辑 → 提示词/章节梗概
        AiConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.AI_PROVIDER) {
        AiProviderEditScreen({
          providerId: ConfigNav.aiProviderId(),
          onBack: () => { this.back(); }
        })
      } else if (this.route === ConfigRoutes.AI_MODEL) {
        AiModelEditScreen({
          providerId: ConfigNav.aiModelProviderId(),
          modelProfileId: ConfigNav.aiModelProfileId(),
          onBack: () => { this.back(); }
        })
      } else if (this.route === ConfigRoutes.AI_PROMPT) {
        AiPromptConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.AI_SUMMARY) {
        AiSummaryConfigScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.COVER_ALBUM) {
        CoverAlbumManageScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.CUSTOM_THEME) {
        CustomThemeScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.THEME_MANAGE) {
        ThemeManageScreen({ onBack: () => { this.back(); } })
      } else if (this.route === ConfigRoutes.HOME) {
        ConfigNavScreen({ onClose: () => { this.onClose(); } })
      } else {
        // 其余入口：按目录表落到「尚未移植」占位页，写明上游文件
        ConfigPendingScreen({
          title: ConfigHost.titleOf(this.route),
          upstreamFile: ConfigHost.upstreamFileOf(this.route),
          onBack: () => { this.back(); }
        })
      }
    }
    .width('100%')
    .height('100%')
  }

  private static titleOf(route: string): string {
    const info: ConfigRouteInfo | null = ConfigNav.infoOf(route);
    return info === null ? '设置' : info.title;
  }

  private static upstreamFileOf(route: string): string {
    const info: ConfigRouteInfo | null = ConfigNav.infoOf(route);
    return info === null ? '（未知上游文件）' : info.upstreamFile;
  }
}
