/**
 * 设置体系的路由与导航栈。
 * Kotlin 源: ui/config/ConfigNavScreen.kt（13 个入口）+ ui/main/MainNavKey.kt 里 MainRouteSettings* 系列。
 *
 * 为什么用 AppStorage 而不是组件的 @State：设置是整屏替换（不是半模态），返回手势必须能回退一层。
 * 宿主页面（pages/Index.ets）在 onBackPress 里调 ConfigNav.back() 即可，不需要把组件内部状态
 * 反向暴露出来。三个键都是私有前缀 uiConfig*，不与别的模块抢。
 */
export class ConfigRoutes {
  static readonly HOME: string = 'settings';
  static readonly SEARCH: string = 'settingsSearch';
  static readonly THEME: string = 'settingsTheme';
  static readonly OTHER: string = 'settingsOther';
  static readonly READ: string = 'settingsRead';
  static readonly MANGA: string = 'settingsManga';
  static readonly ALOUD: string = 'settingsAloud';
  static readonly COVER: string = 'settingsCover';
  static readonly BUBBLE: string = 'settingsBubble';
  static readonly DOWNLOAD_CACHE: string = 'settingsDownloadCache';
  static readonly BACKUP: string = 'settingsBackup';
  static readonly AI: string = 'settingsAi';
  static readonly TRANSLATION: string = 'settingsTranslation';
  static readonly PRIVATE: string = 'settingsPrivate';
  static readonly LAB: string = 'settingsLabConfig';
  /** 封面相册管理（上游 coverConfig/CoverAlbumManageScreen.kt） */
  static readonly COVER_ALBUM: string = 'settingsCoverAlbum';
  /** 自定义主题颜色（上游 customTheme/CustomThemeScreen.kt） */
  static readonly CUSTOM_THEME: string = 'settingsCustomTheme';
  /** 主题管理（上游 themeManage/ThemeManageScreen.kt） */
  static readonly THEME_MANAGE: string = 'settingsThemeManage';
  /** AI 设置族（ui/config/ai/**：一级页 + 供应商编辑 + 模型编辑 + 提示词 + 章节梗概；#278 起提示词/章节梗概已真接） */
  static readonly AI_PROVIDER: string = 'settingsAiProvider';
  static readonly AI_MODEL: string = 'settingsAiModel';
  static readonly AI_PROMPT: string = 'settingsAiPrompt';
  static readonly AI_SUMMARY: string = 'settingsAiSummary';
  /** 未移植设置页的占位路由（搜索页点中的未移植项走这里） */
  static readonly PENDING: string = 'settingsPending';
}

/** 设置页目录项（一个入口一条，字段对应上游 RouteScreen 的标题/说明/目标） */
export class ConfigRouteInfo {
  id: string = '';
  /** 上游 titleRes 的简体中文取值 */
  title: string = '';
  /** 上游 description（只有朗读/气泡两行有） */
  description: string = '';
  /**
   * 本次是否已移植。**唯一的读取点是 ConfigNavScreen 的目录行尾标记**（false 时显示「未实现」）；
   * 真正决定「进真页面还是进占位页」的是 ConfigHost.build 的 if/else 分支，不是这个字段。
   * 因此改它就是改 UI 上的可信度：新增页面时必须同时改这里与 ConfigHost 的分支，否则界面会撒谎
   * （2026-12-01 就出过一次：AI 页标 false 被当成「AI 未实现」）。
   */
  implemented: boolean = false;
  /** 上游实现文件，占位页展示它，方便按页派工 */
  upstreamFile: string = '';

  constructor(id: string, title: string, description: string, implemented: boolean, upstreamFile: string) {
    this.id = id;
    this.title = title;
    this.description = description;
    this.implemented = implemented;
    this.upstreamFile = upstreamFile;
  }
}

/**
 * 设置目录：顺序与上游 ConfigNavScreen.kt 的 SplicedColumnGroup 内 ClickableSettingItem 逐个一致
 * （issue #278，2026-12-14 对齐：外观/高级/阅读/漫画/朗读/封面/段评气泡/下载缓存/备份/AI/翻译/隐私/实验室）。
 * 顺序是界面契约，不要按「先做哪个」重排。搜索入口只在顶栏动作（与上游一致），不占目录行——
 * SEARCH 路由仍保留（ConfigNavScreen 顶栏 + ConfigHost 分支），只是不再出现在 entries() 里。
 */
export class ConfigCatalog {
  static entries(): ConfigRouteInfo[] {
    return [
      new ConfigRouteInfo(ConfigRoutes.THEME, '外观', '', true,
        'ui/config/themeConfig/ThemeConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.OTHER, '高级', '', true,
        'ui/config/otherConfig/OtherConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.READ, '阅读界面', '', true,
        'ui/config/readConfig/ReadConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.MANGA, '漫画设置', '', true,
        'feature/settings/manga/MangaConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.ALOUD, '朗读设置',
        '子页已通：角色声音池、背景音乐池、变声器、正则角色规则、朗读胶囊设置、多角色识别；朗读引擎与音色未建（hub 内如实标注）', true,
        'ui/book/readaloud/cast/VoicePoolScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.COVER, '封面设置', '', true,
        'ui/config/coverConfig/CoverConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.BUBBLE, '段评气泡', '段评入口使用的气泡样式', true,
        'ui/config/bubble/BubbleConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.DOWNLOAD_CACHE, '下载与缓存', '', true,
        'ui/config/downloadCacheConfig/DownloadCacheConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.BACKUP, '备份与恢复', '', true,
        'ui/config/backupConfig/BackupConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.AI, 'AI 设置', '', true,
        'ui/config/ai/AiConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.TRANSLATION, '翻译设置', '', true,
        'ui/config/translation/TranslationConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.PRIVATE, '隐私', '私密内容验证、验证时机', true,
        'ui/config/privateConfig/PrivateConfigScreen.kt'),
      new ConfigRouteInfo(ConfigRoutes.LAB, '实验室', '', true,
        'ui/config/labConfig/LabConfigScreen.kt')
    ];
  }
}

/** 设置导航栈：AppStorage 里的 route + stack，供宿主与设置宿主组件共用 */
export class ConfigNav {
  /** 宿主页面也可用它直接判断/复位设置路由 */
  static readonly KEY_ROUTE: string = 'uiConfigRoute';
  /** 占位页标题 / 上游文件（搜索页跳未移植页时写入） */
  private static readonly KEY_PENDING_TITLE: string = 'uiConfigPendingTitle';
  private static readonly KEY_PENDING_FILE: string = 'uiConfigPendingFile';
  private static readonly KEY_STACK: string = 'uiConfigStack';
  /** AI 设置子页的入参（供应商 / 模型 id；宿主 ConfigHost 读） */
  private static readonly KEY_AI_PROVIDER: string = 'uiConfigAiProviderId';
  private static readonly KEY_AI_MODEL_PROVIDER: string = 'uiConfigAiModelProviderId';
  private static readonly KEY_AI_MODEL_PROFILE: string = 'uiConfigAiModelProfileId';

  static current(): string {
    const route: string | undefined = AppStorage.get<string>(ConfigNav.KEY_ROUTE);
    return route === undefined || route.length === 0 ? ConfigRoutes.HOME : route;
  }

  static push(route: string): void {
    const stack: string[] = ConfigNav.stack();
    stack.push(ConfigNav.current());
    AppStorage.setOrCreate<string[]>(ConfigNav.KEY_STACK, stack);
    AppStorage.setOrCreate<string>(ConfigNav.KEY_ROUTE, route);
  }

  /** 返回一层；已在根页返回 false，调用方据此关闭整屏设置 */
  static back(): boolean {
    const stack: string[] = ConfigNav.stack();
    if (stack.length === 0) {
      return false;
    }
    const prev: string = stack.pop() as string;
    AppStorage.setOrCreate<string[]>(ConfigNav.KEY_STACK, stack);
    AppStorage.setOrCreate<string>(ConfigNav.KEY_ROUTE, prev);
    return true;
  }

  /** 打开「尚未移植的设置页」占位页：带上页面标题与上游实现文件 */
  static openPending(title: string, upstreamFile: string): void {
    AppStorage.setOrCreate<string>(ConfigNav.KEY_PENDING_TITLE, title);
    AppStorage.setOrCreate<string>(ConfigNav.KEY_PENDING_FILE, upstreamFile);
    ConfigNav.push(ConfigRoutes.PENDING);
  }

  static pendingTitle(): string {
    const title: string | undefined = AppStorage.get<string>(ConfigNav.KEY_PENDING_TITLE);
    return title === undefined ? '设置' : title;
  }

  static pendingFile(): string {
    const file: string | undefined = AppStorage.get<string>(ConfigNav.KEY_PENDING_FILE);
    return file === undefined ? '（未知上游文件）' : file;
  }

  /** 打开供应商编辑页（providerId 为空串 = 新建） */
  static openAiProvider(providerId: string): void {
    AppStorage.setOrCreate<string>(ConfigNav.KEY_AI_PROVIDER, providerId);
    ConfigNav.push(ConfigRoutes.AI_PROVIDER);
  }

  /** 打开模型编辑页（modelProfileId 为空串 = 新建） */
  static openAiModel(providerId: string, modelProfileId: string): void {
    AppStorage.setOrCreate<string>(ConfigNav.KEY_AI_MODEL_PROVIDER, providerId);
    AppStorage.setOrCreate<string>(ConfigNav.KEY_AI_MODEL_PROFILE, modelProfileId);
    ConfigNav.push(ConfigRoutes.AI_MODEL);
  }

  /** 打开封面相册管理 */
  static openCoverAlbum(): void {
    ConfigNav.push(ConfigRoutes.COVER_ALBUM);
  }

  /** 打开自定义主题颜色 */
  static openCustomTheme(): void {
    ConfigNav.push(ConfigRoutes.CUSTOM_THEME);
  }

  /** 打开主题管理 */
  static openThemeManage(): void {
    ConfigNav.push(ConfigRoutes.THEME_MANAGE);
  }

  static aiProviderId(): string {
    const value: string | undefined = AppStorage.get<string>(ConfigNav.KEY_AI_PROVIDER);
    return value === undefined ? '' : value;
  }

  static aiModelProviderId(): string {
    const value: string | undefined = AppStorage.get<string>(ConfigNav.KEY_AI_MODEL_PROVIDER);
    return value === undefined ? '' : value;
  }

  static aiModelProfileId(): string {
    const value: string | undefined = AppStorage.get<string>(ConfigNav.KEY_AI_MODEL_PROFILE);
    return value === undefined ? '' : value;
  }

  static reset(): void {
    AppStorage.setOrCreate<string[]>(ConfigNav.KEY_STACK, []);
    AppStorage.setOrCreate<string>(ConfigNav.KEY_ROUTE, ConfigRoutes.HOME);
  }

  static stack(): string[] {
    const stack: string[] | undefined = AppStorage.get<string[]>(ConfigNav.KEY_STACK);
    return stack === undefined ? [] : stack;
  }

  static depth(): number {
    return ConfigNav.stack().length;
  }

  /** 按 id 取目录项（占位页要显示上游文件路径） */
  static infoOf(route: string): ConfigRouteInfo | null {
    const list: ConfigRouteInfo[] = ConfigCatalog.entries();
    for (const item of list) {
      if (item.id === route) {
        return item;
      }
    }
    return null;
  }
}
