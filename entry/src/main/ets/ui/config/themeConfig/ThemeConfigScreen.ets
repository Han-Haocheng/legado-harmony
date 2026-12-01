import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsHintText, SettingsPage, SliderSettingItem, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { AppShellSettings } from '../../../help/config/settings/AppShellSettings';
import { NavigationAnimationStyle } from '../../../help/config/settings/SettingsEnums';
import { ConfigNav, ConfigRoutes } from '../ConfigNav';
import { ThemeSettings } from '../../../help/config/settings/ThemeSettings';
import { AppThemeMode } from '../../theme/AppThemeMode';
import { ThemeEngine } from '../../theme/ThemeEngine';
import { MainNavigator } from '../../main/MainNavigator';

/**
 * 外观（主题设置）页 —— 卡①：先落「界面组」。
 * Kotlin 源: ui/config/themeConfig/ThemeConfigScreen.kt（1541 行）
 *
 * 本次只搬与选项表有关、不依赖主题色板的条目，顺序与上游一致：
 *   组「主题模式」：深色模式（themeMode）
 *   组「主题」（上游这一段在同名组下的无标题续组）：主题风格（composeEngine）/
 *     导航动画（navigationAnimation）/ 预见性返回手势（predictiveBack）/
 *     阅读界面共享元素动画（readerSharedElement）/ 字体大小（fontScale）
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
 *   深色模式：上游 ThemeModeSelector 是三段选择器，这里用下拉（同一个 theme_mode_v 值表、同一个落库键）。
 */
@Component
export struct ThemeConfigScreen {
  onBack: () => void = () => {};
  @State private appShell: AppShellSettings = SettingsGateways.appShell.currentSettings;
  @State private themeSettings: ThemeSettings = SettingsGateways.theme.currentSettings;

  private reload(): void {
    this.appShell = SettingsGateways.appShell.currentSettings;
    this.themeSettings = SettingsGateways.theme.currentSettings;
  }

  private saveTheme(transform: (settings: ThemeSettings) => ThemeSettings): void {
    SettingsGateways.theme.update(transform);
    this.reload();
  }

  /** 上游 ThemeResolver + ThemeEngine：本端不支持的模式给出如实说明 */
  private degradationText(): string {
    return ThemeEngine.degradationOf(this.themeSettings.appTheme);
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
    SettingsPage({ title: '外观', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: '主题模式' }) {
        DropdownSettingItem({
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
        DropdownSettingItem({
          title: '主题模式（预设色板）',
          selectedValue: this.themeSettings.appTheme,
          displayEntries: AppThemeMode.labels(),
          entryValues: AppThemeMode.values(),
          onValueChange: (value: string) => {
            this.saveTheme((current: ThemeSettings): ThemeSettings => {
              const next: ThemeSettings = current.clone();
              next.appTheme = value;
              return next;
            });
          }
        })
        if (this.degradationText().length > 0) {
          SettingsHintText({ text: this.degradationText() })
        }
        SwitchSettingItem({
          title: '纯黑深色模式',
          checked: this.themeSettings.isPureBlack,
          onCheckedChange: (value: boolean) => {
            this.saveTheme((current: ThemeSettings): ThemeSettings => {
              const next: ThemeSettings = current.clone();
              next.isPureBlack = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: '主题风格',
          selectedValue: this.appShell.composeEngine,
          displayEntries: ['Material Design', 'Miuix', 'Mochi'],
          entryValues: ['material', 'miuix', 'mochi'],
          onValueChange: (value: string) => {
            this.save((current: AppShellSettings): AppShellSettings => {
              const next: AppShellSettings = current.clone();
              next.composeEngine = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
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
        SwitchSettingItem({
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
        SwitchSettingItem({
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
        SliderSettingItem({
          title: '字体大小',
          value: this.appShell.fontScale,
          defaultValue: 10,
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

        // 上游：仅 appTheme == "12"（自定义）时出现，跳「自定义颜色」页
        if (this.themeSettings.appTheme === '12') {
          ClickableSettingItem({
            title: '自定义颜色',
            onClickAction: () => {
              ConfigNav.push(ConfigRoutes.CUSTOM_THEME);
            }
          })
        }      }

      SettingsGroup({ title: '主界面' }) {
        SwitchSettingItem({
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
        SwitchSettingItem({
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
        DropdownSettingItem({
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
        DropdownSettingItem({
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
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const THEME_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('theme.theme_mode', '深色模式', '主题模式', ''),
  new SettingSpec('theme.custom_theme_colors', '自定义颜色', '主题', '仅在「主题模式」选到「自定义」时可用'),
  new SettingSpec('theme.compose_engine', '主题风格', '', ''),
  new SettingSpec('theme.navigation_animation', '导航动画', '', ''),
  new SettingSpec('theme.predictive_back', '预见性返回手势', '', '启用系统预见性返回手势'),
  new SettingSpec('theme.reader_shared_element', '阅读界面共享元素动画', '', '进入阅读界面时从封面展开，关闭后使用渐变过渡'),
  new SettingSpec('theme.font_scale', '字体大小', '', ''),
  new SettingSpec('theme.show_status', '显示状态栏', '主界面', ''),
  new SettingSpec('theme.show_swipe_animation', '启用滑动时动画', '主界面', ''),
  new SettingSpec('theme.tabletInterface', '导航布局', '主界面', ''),
  new SettingSpec('theme.multi_pane_layout', '多栏布局', '主界面', ''),
];
