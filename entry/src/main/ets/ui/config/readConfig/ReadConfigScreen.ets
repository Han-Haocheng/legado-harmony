import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsPage, SettingsTheme, SliderSettingItem, SwitchSettingItem } from '../components/SettingItems';
import { AppBackground } from '../../theme/AppBackground';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ReadSettings } from '../../../help/config/settings/ReadSettings';

/**
 * 阅读界面设置页。
 * Kotlin 源: ui/config/readConfig/ReadConfigScreen.kt + ReadConfigViewModel.kt +
 *            feature/settings/reading/ReadSetting.kt（条目表）+ ReadSettings.kt（字段与默认值）
 *
 * 三段与上游 ReadSettingSection 一一对应，条目顺序与 ReadSetting 枚举声明顺序一致：
 *   ① 屏幕显示与亮度（Screen）：屏幕方向 / 屏幕超时 / 隐藏状态栏 / 隐藏导航栏 / 填充刘海区域 /
 *      菜单标题显示方式 / 菜单不透明度 / 扩展到刘海 / 换源按钮默认弹出整书换源 / 文字两端对齐 /
 *      文字底部对齐 / 适配特殊样式 / 使用自定义中文分行 / 护眼模式 / 显示亮度调节控件 /
 *      （仅当显示亮度调节控件 = 竖排时）亮度条位置 / 总是使用下划线表示强调文本
 *   ② 翻页控制（PageControl）：滑动条显示样式 / 平板·横屏双页 / 进度条行为 / 鼠标滚轮翻页 /
 *      音量键翻页 / 朗读时音量键翻页 / 按键长按翻页 / 滑动翻页阈值
 *   ③ 其它（Other）：滑动进度条时震动 / 使用新版目录 / 无规则匹配时章节分割字数 / 选择文本时震动 /
 *      自动换源 / 主题模式切换提醒 / 阅读锚点 / 朗读脱离提示 / 长按选择文本 / 禁用滚动点击动画 /
 *      点击图片行为 / 启用绘制优化 / 点击区域设置 / 禁用返回键 / 自定义翻页按键 /
 *      展示顶部工具栏附加区域 / 展示菜单项图标
 *
 * 滑杆与下拉的默认值/值域/选项表全部按上游 ReadConfigScreen 与 arrays.xml 抄：
 *   菜单不透明度 0..100 默认 60（注意字段是 ReadSettings.readMenuBlurAlpha，不是 menuAlpha）；
 *   滑动翻页阈值 0..1000 默认 0；章节分割字数 3000..100000 默认 3000；
 *   屏幕方向 0..5、屏幕超时 0/60/300/600/-1、标题显示方式 0..3、滑动条样式 0/1、
 *   双页 0..3、进度条行为 page/chapter、点击图片行为 0..4、亮度控件 0..2、亮度条位置 0/1。
 *
 * 未移植依赖（入口保留，动作 TODO 并如实提示）：
 *   护眼模式弹层、点击区域设置（ClickActionSheet）、自定义翻页按键（PageKeySheet）三个子页/子表。
 *   护眼模式那一行仍读 LabSettings.eyeProtection（PreferKey.labEyeProtection）来显示已启用/已禁用，
 *   与上游 state.eyeProtection.configured 同源。
 */
@Component
export struct ReadConfigScreen {
  onBack: () => void = () => {};
  @State private settings: ReadSettings = new ReadSettings();
  @State private eyeProtectionConfigured: boolean = false;

  aboutToAppear(): void {
    this.settings = SettingsGateways.read.currentSettings;
    this.eyeProtectionConfigured = SettingsGateways.lab.currentSettings.eyeProtection;
  }

  private reload(): void {
    this.settings = SettingsGateways.read.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private save(transform: (settings: ReadSettings) => ReadSettings): void {
    SettingsGateways.read.update(transform);
    this.reload();
  }

  build() {
    AppBackground({ darkTheme: SettingsTheme.isDark() }) {
    SettingsPage({ title: $r('app.string.read_config'), onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: $r('app.string.screen_settings') }) {
        DropdownSettingItem({
          title: $r('app.string.screen_direction'),
          selectedValue: this.settings.screenOrientation,
          displayEntries: ['跟随系统', '竖向', '横向', '跟随传感器', '反向竖屏', '反向横屏'],
          entryValues: ['0', '1', '2', '3', '4', '5'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.screenOrientation = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: $r('app.string.keep_light'),
          selectedValue: this.settings.keepLight,
          displayEntries: ['默认', '1分钟', '5分钟', '10分钟', '常亮'],
          entryValues: ['0', '60', '300', '600', '-1'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.keepLight = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.pt_hide_status_bar'),
          checked: this.settings.hideStatusBar,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.hideStatusBar = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.pt_hide_navigation_bar'),
          checked: this.settings.hideNavigationBar,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.hideNavigationBar = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.padding_display_cutouts'),
          checked: this.settings.paddingDisplayCutouts,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.paddingDisplayCutouts = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: $r('app.string.title_bar_mode'),
          selectedValue: this.settings.titleBarMode,
          displayEntries: ['在应用栏上显示', '在独立行上显示', '仅显示标题', '不显示'],
          entryValues: ['0', '1', '2', '3'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.titleBarMode = value;
              return next;
            });
          }
        })
        SliderSettingItem({
          title: $r('app.string.menu_alpha'),
          description: '当前 ' + Math.round(this.settings.readMenuBlurAlpha).toString() + '%',
          value: this.settings.readMenuBlurAlpha,
          defaultValue: 60,
          min: 0,
          max: 100,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString() + '%',
          onValueChange: (value: number) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.readMenuBlurAlpha = Math.round(value);
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.read_body_to_lh'),
          checked: this.settings.readBodyToLh,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.readBodyToLh = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.read_change_all'),
          description: $r('app.string.read_change_all_s'),
          checked: this.settings.defaultSourceChangeAll,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.defaultSourceChangeAll = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.text_full_justify'),
          checked: this.settings.textFullJustify,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.textFullJustify = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.text_bottom_justify'),
          checked: this.settings.textBottomJustify,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.textBottomJustify = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.adapt_special_style'),
          checked: this.settings.adaptSpecialStyle,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.adaptSpecialStyle = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.use_zh_layout'),
          checked: this.settings.useZhLayout,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.useZhLayout = value;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: $r('app.string.eye_protection'),
          option: this.eyeProtectionConfigured ? '已启用' : '已禁用',
          onClickAction: () => {
            // TODO(护眼模式弹层)：上游跳到护眼计划设置（eyeProtectionStartTime/EndTime/Schedule）。
            this.toast('护眼模式设置尚未移植');
          }
        })
        DropdownSettingItem({
          title: $r('app.string.show_brightness_view'),
          selectedValue: this.settings.showBrightnessView,
          displayEntries: ['关闭', '横排', '竖排'],
          entryValues: ['0', '1', '2'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.showBrightnessView = value;
              return next;
            });
          }
        })
        if (this.settings.showBrightnessView === '2') {
          DropdownSettingItem({
            title: $r('app.string.brightness_bar_position'),
            selectedValue: this.settings.brightnessVwPos,
            displayEntries: ['左侧', '右侧'],
            entryValues: ['0', '1'],
            onValueChange: (value: string) => {
              this.save((current: ReadSettings): ReadSettings => {
                const next: ReadSettings = current.clone();
                next.brightnessVwPos = value;
                return next;
              });
            }
          })
        }
        SwitchSettingItem({
          title: $r('app.string.use_underline'),
          checked: this.settings.useUnderline,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.useUnderline = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: $r('app.string.page_control') }) {
        DropdownSettingItem({
          title: $r('app.string.read_slider_mode'),
          selectedValue: this.settings.readSliderMode,
          displayEntries: ['常驻', '不显示'],
          entryValues: ['0', '1'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.readSliderMode = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          // 上游 title = ReadSetting.DoublePage.titleRes = R.string.double_page_horizontal（中文确实叫「平板/横屏双页」）
          // 选项来自 R.array.double_page_title（4 项，含「横屏双页」，没有独立 string key）→ 直接吃 strarray
          title: $r('app.string.double_page_horizontal'),
          selectedValue: this.settings.doubleHorizontalPage,
          displayEntries: [$r('app.string.arr_single_page'), $r('app.string.arr_double_page'),
            $r('app.string.arr_double_page_in_landscape'), $r('app.string.double_page_horizontal')],
          entryValues: ['0', '1', '2', '3'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.doubleHorizontalPage = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: $r('app.string.progress_bar_behavior'),
          selectedValue: this.settings.progressBarBehavior,
          displayEntries: ['调整本章页数', '调整章节位置'],
          entryValues: ['page', 'chapter'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.progressBarBehavior = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.mouse_wheel_page'),
          checked: this.settings.mouseWheelPage,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.mouseWheelPage = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.volume_key_page'),
          checked: this.settings.volumeKeyPage,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.volumeKeyPage = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.volume_key_page_on_play'),
          checked: this.settings.volumeKeyPageOnPlay,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.volumeKeyPageOnPlay = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.key_page_on_long_press'),
          checked: this.settings.keyPageOnLongPress,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.keyPageOnLongPress = value;
              return next;
            });
          }
        })
        SliderSettingItem({
          title: $r('app.string.page_touch_slop_title'),
          description: '滑动多长距离才会触发滑动翻页（系统默认值 '
            + this.settings.pageTouchSlop.toString() + ' px）',
          value: this.settings.pageTouchSlop,
          defaultValue: 0,
          min: 0,
          max: 1000,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.pageTouchSlop = Math.round(value);
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: $r('app.string.other') }) {
        SwitchSettingItem({
          title: $r('app.string.enable_slider_vibrator'),
          checked: this.settings.sliderVibrator,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.sliderVibrator = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.use_new_toc_sheet'),
          checked: this.settings.useNewTocSheet,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.useNewTocSheet = value;
              return next;
            });
          }
        })
        SliderSettingItem({
          title: $r('app.string.no_toc_split_length_title'),
          description: '未匹配到目录规则时每个章节的分割字数（当前 '
            + this.settings.maxLengthWithNoToc.toString() + ' 字）',
          value: this.settings.maxLengthWithNoToc,
          defaultValue: 3000,
          min: 3000,
          max: 100000,
          step: 1000,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.maxLengthWithNoToc = Math.round(value);
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.enable_select_vibrator'),
          checked: this.settings.selectVibrator,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.selectVibrator = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.auto_change_source'),
          checked: this.settings.autoChangeSource,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.autoChangeSource = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.auto_switch_theme_reminder_title'),
          description: $r('app.string.auto_switch_theme_reminder_desc'),
          checked: this.settings.autoSuggestDayNight,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.autoSuggestDayNight = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.reading_anchor'),
          description: $r('app.string.reading_anchor_summary'),
          checked: this.settings.readingAnchorEnabled,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.readingAnchorEnabled = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.read_aloud_detach_reminder'),
          description: '开启时朗读位置离开当前页会显示"回到朗读位置"悬浮按钮；关闭时手动翻页后朗读跟随新页面',
          checked: this.settings.readAloudDetachReminderEnabled,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.readAloudDetachReminderEnabled = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.selectText'),
          checked: this.settings.selectText,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.selectText = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.no_anim_scroll_page'),
          checked: this.settings.noAnimScrollPage,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.noAnimScrollPage = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: $r('app.string.click_image_way'),
          selectedValue: this.settings.clickImgWay,
          displayEntries: ['新版行为', '预览图片', '经典', '禁用点击', '双击'],
          entryValues: ['0', '1', '2', '3', '4'],
          onValueChange: (value: string) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.clickImgWay = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.enable_optimize_render'),
          checked: this.settings.optimizeRender,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.optimizeRender = value;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: $r('app.string.click_regional_config'),
          onClickAction: () => {
            // TODO(点击区域子页)：上游 ClickActionSheet，9 个区域各配动作（clickActionTL..BR 已在上游 ReadSettings 里）。
            this.toast('点击区域设置尚未移植');
          }
        })
        SwitchSettingItem({
          title: $r('app.string.disable_return_key'),
          checked: this.settings.disableReturnKey,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.disableReturnKey = value;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: $r('app.string.custom_page_key'),
          onClickAction: () => {
            // TODO(翻页按键子页)：上游 PageKeySheet，对应 prevKeys / nextKeys。
            this.toast('自定义翻页按键尚未移植');
          }
        })
        SwitchSettingItem({
          title: $r('app.string.show_read_title_addition'),
          checked: this.settings.showReadTitleAddition,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.showReadTitleAddition = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: $r('app.string.show_menu_icon'),
          checked: this.settings.showMenuIcon,
          onCheckedChange: (value: boolean) => {
            this.save((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.showMenuIcon = value;
              return next;
            });
          }
        })
      }
    }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const READ_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('reading.orientation', '', '', '', '', $r('app.string.screen_direction'), $r('app.string.screen_settings')),
  new SettingSpec('reading.keep_light', '', '', '', '', $r('app.string.keep_light'), $r('app.string.screen_settings')),
  new SettingSpec('reading.hide_status_bar', '', '', '', '', $r('app.string.pt_hide_status_bar'), $r('app.string.screen_settings')),
  new SettingSpec('reading.hide_navigation_bar', '', '', '', '', $r('app.string.pt_hide_navigation_bar'), $r('app.string.screen_settings')),
  new SettingSpec('reading.display_cutouts', '', '', '', '', $r('app.string.padding_display_cutouts'), $r('app.string.screen_settings')),
  new SettingSpec('reading.title_bar', '', '', '', '', $r('app.string.title_bar_mode'), $r('app.string.screen_settings')),
  new SettingSpec('reading.menu_opacity', '', '', '', '', $r('app.string.menu_alpha'), $r('app.string.screen_settings')),
  new SettingSpec('reading.body_line_height', '', '', '', '', $r('app.string.read_body_to_lh'), $r('app.string.screen_settings')),
  new SettingSpec('reading.change_all_sources', '', '', '', '', $r('app.string.read_change_all'), $r('app.string.screen_settings')),
  new SettingSpec('reading.full_justify', '', '', '', '', $r('app.string.text_full_justify'), $r('app.string.screen_settings')),
  new SettingSpec('reading.bottom_justify', '', '', '', '', $r('app.string.text_bottom_justify'), $r('app.string.screen_settings')),
  new SettingSpec('reading.special_style', '', '', '', '', $r('app.string.adapt_special_style'), $r('app.string.screen_settings')),
  new SettingSpec('reading.chinese_layout', '', '', '', '', $r('app.string.use_zh_layout'), $r('app.string.screen_settings')),
  new SettingSpec('reading.eye_protection', '', '', '', '', $r('app.string.eye_protection'), $r('app.string.screen_settings')),
  new SettingSpec('reading.brightness_mode', '', '', '', '', $r('app.string.show_brightness_view'), $r('app.string.screen_settings')),
  new SettingSpec('reading.brightness_position', '', '', '', '', $r('app.string.brightness_bar_position'), $r('app.string.screen_settings')),
  new SettingSpec('reading.underline', '', '', '', '', $r('app.string.use_underline'), $r('app.string.screen_settings')),
  new SettingSpec('reading.slider_mode', '', '', '', '', $r('app.string.read_slider_mode'), $r('app.string.page_control')),
  new SettingSpec('reading.double_page', '', '', '', '', $r('app.string.double_page_horizontal'), $r('app.string.page_control')),
  new SettingSpec('reading.progress_bar', '', '', '', '', $r('app.string.progress_bar_behavior'), $r('app.string.page_control')),
  new SettingSpec('reading.mouse_wheel', '', '', '', '', $r('app.string.mouse_wheel_page'), $r('app.string.page_control')),
  new SettingSpec('reading.volume_keys', '', '', '', '', $r('app.string.volume_key_page'), $r('app.string.page_control')),
  new SettingSpec('reading.volume_keys_playing', '', '', '', '', $r('app.string.volume_key_page_on_play'), $r('app.string.page_control')),
  new SettingSpec('reading.long_press_keys', '', '', '', '', $r('app.string.key_page_on_long_press'), $r('app.string.page_control')),
  new SettingSpec('reading.touch_slop', '', '', '', '', $r('app.string.page_touch_slop_title'), $r('app.string.page_control')),
  new SettingSpec('reading.slider_vibration', '', '', '', '', $r('app.string.enable_slider_vibrator'), $r('app.string.other')),
  new SettingSpec('reading.toc_sheet', '', '', '', '', $r('app.string.use_new_toc_sheet'), $r('app.string.other')),
  new SettingSpec('reading.toc_split_length', '', '', '', '', $r('app.string.no_toc_split_length_title'), $r('app.string.other')),
  new SettingSpec('reading.selection_vibration', '', '', '', '', $r('app.string.enable_select_vibrator'), $r('app.string.other')),
  new SettingSpec('reading.auto_change_source', '', '', '', '', $r('app.string.auto_change_source'), $r('app.string.other')),
  new SettingSpec('reading.theme_reminder', '', '', '', '', $r('app.string.auto_switch_theme_reminder_title'), $r('app.string.other')),
  new SettingSpec('reading.anchor', '', '', '', '', $r('app.string.reading_anchor'), $r('app.string.other')),
  new SettingSpec('reading.aloud_detach_reminder', '', '', '', '', $r('app.string.read_aloud_detach_reminder'), $r('app.string.other')),
  new SettingSpec('reading.select_text', '', '', '', '', $r('app.string.selectText'), $r('app.string.other')),
  new SettingSpec('reading.scroll_animation', '', '', '', '', $r('app.string.no_anim_scroll_page'), $r('app.string.other')),
  new SettingSpec('reading.image_click', '', '', '', '', $r('app.string.click_image_way'), $r('app.string.other')),
  new SettingSpec('reading.optimize_render', '', '', '', '', $r('app.string.enable_optimize_render'), $r('app.string.other')),
  new SettingSpec('reading.click_regions', '', '', '', '', $r('app.string.click_regional_config'), $r('app.string.other')),
  new SettingSpec('reading.disable_back', '', '', '', '', $r('app.string.disable_return_key'), $r('app.string.other')),
  new SettingSpec('reading.page_keys', '', '', '', '', $r('app.string.custom_page_key'), $r('app.string.other')),
  new SettingSpec('reading.title_addition', '', '', '', '', $r('app.string.show_read_title_addition'), $r('app.string.other')),
  new SettingSpec('reading.menu_icons', '', '', '', '', $r('app.string.show_menu_icon'), $r('app.string.other')),
];
