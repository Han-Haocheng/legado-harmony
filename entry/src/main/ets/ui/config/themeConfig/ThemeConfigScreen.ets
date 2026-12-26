import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { AppShellSettings } from '../../../help/config/settings/AppShellSettings';
import { NavigationAnimationStyle } from '../../../help/config/settings/SettingsEnums';
import { MainNavigator } from '../../../ui/main/MainNavigator';
import { ConfigNav } from '../ConfigNav';
import { SecondaryPage, SettingsGroup, SettingsHintText, NavRow, DropdownRow, SwitchRow, SliderRow } from '../../common';

/**
 * 外观（主题设置）页 —— 卡①：先落「界面组」。
 * Kotlin 源: ui/config/themeConfig/ThemeConfigScreen.kt（1541 行）
 *
 * 本次只搬与选项表有关、不依赖主题色板的条目，顺序与上游一致：
 *   组「主题模式」：深色模式（themeMode）
 *   组「主题」：导航动画（navigationAnimation）/ 预见性返回手势（predictiveBack）/
 *     阅读界面共享元素动画（readerSharedElement）/ 字体大小（fontScale）
 *     （上游同组的「主题模式（14 套预设色板）」「主题风格（composeEngine）」「纯黑深色模式」
 *      三个入口 2026-12-01 按 Lead 裁决隐藏；2026-12-02 批2 按 Lead 指示只恢复「自定义主题颜色」
 *      与「主题管理」两个入口，上面三个仍隐藏。颜色槽位仍不参与渲染，两页内都有明示）
 *   组「主界面」：显示状态栏（showStatusBar）/ 启用滑动时动画（swipeAnimation）/
 *     导航布局（tabletInterface）/ 多栏布局（multiPaneMode）
 *
 * 取值表全部从上游 arrays 取出，未改值：
 *   theme_mode        = 跟随系统|亮色主题|暗色主题        theme_mode_v   = 0|1|2
 *   composeEngine     = Material Design|Miuix|Mochi      composeEngine_value = material|miuix|mochi
 *   navigation_animation 显示名按 NavigationAnimationStyle.entries 逐项映射：
 *     Default -> R.string.text_default（默认）、Miuix -> "Miuix"、Scale -> R.string.navigation_animation_scale（缩放）
 *     存储值 = default|miuix|scale（W6 SettingsEnums.NavigationAnimationStyle）
 *   tabletInterface   = 自动|侧栏导航（空间足够时）|横向窗口使用侧栏|底部导航
 *   tabletInterface_value = auto|always|landscape|off
 *   multi_pane_layout_entries = 自动（宽窗口）|横屏开启（宽窗口）|始终开启（空间足够时）|关闭
 *   multi_pane_layout_values  = auto|landscape|always|off
 *   字体大小：valueRange 8..16，steps 7，默认 10，标签 R.string.font_scale_summary = "当前字体大小: %.1f"（值 / 10）
 *
 * 本页未搬的上游条目（等后续卡，不要在这里补假数据）：
 *   主题色板与 14 套主题选择器（ThemeColorSelector/ThemeModeSelector 分段选择器 → 依赖 ui/theme 色板）、
 *   miuix_monet / appTheme（同左）、纯黑、字体设置、自定义颜色、切换图标、文字动画（TextAnimationSettings）、
 *   主题管理、背景图片、首页与导航、顶栏与底栏、书籍详情页组、护眼模式组、模糊效果组、容器/卡片/边框组。
 *
 * 与上游的差异（ArkUI 适配，不是行为改进）：
 *   1) 深色模式：上游 ThemeModeSelector 是三段选择器，这里用下拉（同一个 theme_mode_v 值表、同一个落库键）。
 *   2) 2026-12-01 隐藏四个入口（Lead 裁决 1，含同原则延伸）：主题模式（appTheme，14 套预设色板）/
 *      主题风格（composeEngine）/ 纯黑深色模式（isPureBlack）/ 自定义颜色（appTheme == "12" 时的入口）。
 *      改完后 UI 颜色全部来自 ui/theme/HosTokens 的 $r('sys.color.*')，这四项在 UI 侧**零消费者**，
 *      留着就是「点了没反应」的假设置。数据面保留：存盘键、ThemeSettings.appTheme/isPureBlack 与 12 个槽位字段、
 *      ui/theme/ColorScheme*（上游 M3 47 角色 + 12 套预设）一律未动；
 *      `customTheme/CustomThemeScreen.ets` 本身已按可达图整块删除（先隐藏入口、再删文件/路由/导出，grep 0 命中）；
 *      偏差登记见 docs/known-deviations.md 的「UI 配色走系统色板」C 类条目。
 */
@Component
export struct ThemeConfigScreen {
  onBack: () => void = () => {};
  @State private appShell: AppShellSettings = SettingsGateways.appShell.currentSettings;

  private reload(): void {
    this.appShell = SettingsGateways.appShell.currentSettings;
  }

  private save(transform: (settings: AppShellSettings) => AppShellSettings): void {
    SettingsGateways.appShell.update(transform);
    this.reload();
  }

  /** 上游 navigation_animation 的显示名：Default→text_default、Miuix→"Miuix"、Scale→navigation_animation_scale */
  private navigationAnimationLabels(): string[] {
    return ['默认', 'Miuix', '缩放'];
  }

  /** 上游 NavigationAnimationStyle.entries 的 storedValue 顺序：Default、Miuix、Scale */
  private navigationAnimationValues(): string[] {
    return [NavigationAnimationStyle.Default, NavigationAnimationStyle.Miuix, NavigationAnimationStyle.Scale];
  }

  /** 上游 font_scale_summary = "当前字体大小: %.1f"，value 是 10 倍整型 */
  private fontScaleText(value: number): string {
    return '当前字体大小: ' + (value / 10).toFixed(1);
  }

  build() {
    SecondaryPage({ title: '外观', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: '主题模式' }) {
        DropdownRow({
          title: '深色模式',
          selectedValue: this.appShell.themeMode,
          displayEntries: ['跟随系统', '亮色主题', '暗色主题'],
          entryValues: ['0', '1', '2'],
          onValueChange: (value: string) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.themeMode = value;
              return next;
            });
            // 立刻生效：写进系统 colorMode（sys.color.* 取色随之切换），否则要等下次启动才变
            const host = this.getUIContext().getHostContext();
            if (host !== undefined) {
              MainNavigator.applyThemeMode(host, value);
            }
          }
        })
      }

      SettingsGroup({ title: '主题' }) {
        // 2026-12-01（Lead 裁决 1）：三个入口隐藏，改为说明性文字。
        // 判据 = 「宁可没有入口，也不留点了没反应的开关」：UI 已全部改走系统色板（ui/theme/HosTokens），
        // appTheme / composeEngine / isPureBlack 在 UI 侧零消费者；数据面与存盘键未动。
        SettingsHintText({
          text: '本端外观由系统色板决定：页面底色、强调色与深浅色跟随系统（上面「深色模式」可切亮/暗）。'
            + '上游的预设色板与纯黑模式在本端没有对应渲染能力，故不提供入口。'
        })
        DropdownRow({
          title: '导航动画',
          selectedValue: this.appShell.navigationAnimationStyle,
          displayEntries: this.navigationAnimationLabels(),
          entryValues: this.navigationAnimationValues(),
          onValueChange: (value: string) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              // 上游 SetNavigationAnimationStyle(NavigationAnimationStyle.fromStoredValue(it))
              next.navigationAnimationStyle = NavigationAnimationStyle.fromStoredValue(value);
              return next;
            });
          }
        })
        SwitchRow({
          title: '预见性返回手势',
          description: '启用系统预见性返回手势',
          checked: this.appShell.predictiveBackEnabled,
          onCheckedChange: (value: boolean) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.predictiveBackEnabled = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '阅读界面共享元素动画',
          description: '进入阅读界面时从封面展开，关闭后使用渐变过渡',
          checked: this.appShell.readerSharedElementEnabled,
          onCheckedChange: (value: boolean) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.readerSharedElementEnabled = value;
              return next;
            });
          }
        })
        SliderRow({
          title: '字体大小',
          value: this.appShell.fontScale,
          min: 8,
          max: 16,
          step: 1,
          formatValue: (value: number): string => this.fontScaleText(value),
          onValueChange: (value: number) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.fontScale = Math.round(value);
              return next;
            });
            // 立刻生效：HosType / WidgetTypography 的 getter 读 AppStorage['appFontScale']，
            // 发布后本页与之后构建的页面按新倍数排版（上游同样是改完即生效，不用重启）
            MainNavigator.publishFontScale(this.appShell.fontScale);
          }
        })

        // 2026-12-01（Lead 裁决 1 延伸）：上游「自定义颜色」入口（仅 appTheme == "12" 时出现）一并隐藏。
        // 它保存的 12 个槽位颜色在本端**不参与渲染**（UI 颜色全部取系统色板 $r('sys.color.*')），
        // 属同一类假设置；页面文件、CUSTOM_THEME 路由与 CUSTOM_SETTING_SPECS 已按可达图整块删除，
        // 只保留 ThemeSettings 的槽位字段（数据面）。口径见 ui/config/PORTING.md 与 docs/known-deviations.md。
      }

      // 2026-12-02 批2（Lead 指示）：恢复「自定义主题颜色」与「主题管理」两个入口。
      // 颜色槽位仍不参与渲染（C 类偏差），CustomThemeScreen 页顶与每行都有说明；主题管理只开放设置快照导出/导入。
      SettingsGroup({ title: '主题包' }) {
        NavRow({
          title: '自定义主题颜色',
          description: '12 个颜色槽位 + 种子色/色板风格/对比度/Material 版本（保存后当前界面不变色，页面内有说明）',
          onClickAction: () => {
            ConfigNav.openCustomTheme();
          }
        })
        NavRow({
          title: '主题管理',
          description: '导出/导入主题设置快照（.json）；已保存主题列表暂不可用',
          onClickAction: () => {
            ConfigNav.openThemeManage();
          }
        })
      }

      SettingsGroup({ title: '主界面' }) {
        SwitchRow({
          title: '显示状态栏',
          checked: this.appShell.showStatusBar,
          onCheckedChange: (value: boolean) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.showStatusBar = value;
              return next;
            });
          }
        })
        SwitchRow({
          title: '启用滑动时动画',
          checked: this.appShell.swipeAnimation,
          onCheckedChange: (value: boolean) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.swipeAnimation = value;
              return next;
            });
          }
        })
        DropdownRow({
          title: '导航布局',
          selectedValue: this.appShell.tabletInterface,
          displayEntries: ['自动', '侧栏导航（空间足够时）', '横向窗口使用侧栏', '底部导航'],
          entryValues: ['auto', 'always', 'landscape', 'off'],
          onValueChange: (value: string) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.tabletInterface = value;
              return next;
            });
          }
        })
        DropdownRow({
          title: '多栏布局',
          selectedValue: this.appShell.multiPaneMode,
          displayEntries: ['自动（宽窗口）', '横屏开启（宽窗口）', '始终开启（空间足够时）', '关闭'],
          entryValues: ['auto', 'landscape', 'always', 'off'],
          onValueChange: (value: string) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.multiPaneMode = value;
              return next;
            });
          }
        })
        SwitchRow({
          // #183 UI-v2 新增开关（UI 设计指令 3，2026-12-13）：沉浸光感导航栏顶栏。
          // 双写口径（对齐 #212 壳车道约定，见 MainShell.ets materialEnabled 注释）：
          //   ① AppShellSettings.useFloatingBottomBar 落库（1:1 面既有字段，随设置导出/导入）；
          //   ② AppStorage 'shellImmersiveMaterial' 即时发布（Index.ets persistProp 注册持久化，
          //      MainShell @StorageProp 只读）——写完即全壳响应，不用重启。
          // 本端无上游对应物（上游 Android 无此渲染能力），属鸿蒙壳层增强项。
          title: '沉浸光感导航栏顶栏',
          description: '底栏与顶栏采用沉浸光感材质（与系统背景融合）',
          checked: this.appShell.useFloatingBottomBar,
          onCheckedChange: (value: boolean) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.useFloatingBottomBar = value;
              return next;
            });
            AppStorage.setOrCreate<boolean>('shellImmersiveMaterial', value);
          }
        })
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const THEME_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('theme.theme_mode', '深色模式', '主题模式', ''),
  new SettingSpec('theme.navigation_animation', '导航动画', '', ''),
  new SettingSpec('theme.predictive_back', '预见性返回手势', '', '启用系统预见性返回手势'),
  new SettingSpec('theme.reader_shared_element', '阅读界面共享元素动画', '', '进入阅读界面时从封面展开，关闭后使用渐变过渡'),
  new SettingSpec('theme.font_scale', '字体大小', '', ''),
  new SettingSpec('theme.show_status', '显示状态栏', '主界面', ''),
  new SettingSpec('theme.show_swipe_animation', '启用滑动时动画', '主界面', ''),
  new SettingSpec('theme.tabletInterface', '导航布局', '主界面', ''),
  new SettingSpec('theme.multi_pane_layout', '多栏布局', '主界面', ''),
  new SettingSpec('theme.immersive_material', '沉浸光感导航栏顶栏', '主界面', '底栏与顶栏采用沉浸光感材质（与系统背景融合）'),
  new SettingSpec('theme.custom_theme_colors', '自定义主题颜色', '主题包', '12 个颜色槽位（保存后当前界面不变色）'),
  new SettingSpec('theme.theme_manage', '主题管理', '主题包', '导出/导入主题设置快照'),
];