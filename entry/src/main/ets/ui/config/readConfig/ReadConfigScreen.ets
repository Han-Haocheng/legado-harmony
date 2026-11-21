import { ClickableSettingItem, DropdownSettingItem, SettingsGroup, SettingsPage, SliderSettingItem, SwitchSettingItem } from '../components/SettingItems';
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
    SettingsPage({ title: '阅读界面', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: '屏幕显示与亮度' }) {
        DropdownSettingItem({
          title: '屏幕方向',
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
          title: '屏幕超时',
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
          title: '隐藏状态栏',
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
          title: '隐藏导航栏',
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
          title: '填充刘海区域',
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
          title: '菜单标题显示方式',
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
          title: '菜单不透明度',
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
          title: '扩展到刘海',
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
          title: '换源按钮默认弹出整书换源',
          description: '反之则默认弹出单章换源',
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
          title: '文字两端对齐',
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
          title: '文字底部对齐',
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
          title: '适配特殊样式',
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
          title: '使用自定义中文分行',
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
          title: '护眼模式',
          option: this.eyeProtectionConfigured ? '已启用' : '已禁用',
          onClickAction: () => {
            // TODO(护眼模式弹层)：上游跳到护眼计划设置（eyeProtectionStartTime/EndTime/Schedule）。
            this.toast('护眼模式设置尚未移植');
          }
        })
        DropdownSettingItem({
          title: '显示亮度调节控件',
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
            title: '亮度条位置',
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
          title: '总是使用下划线表示强调文本',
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

      SettingsGroup({ title: '翻页控制' }) {
        DropdownSettingItem({
          title: '滑动条显示样式',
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
          title: '平板/横屏双页',
          selectedValue: this.settings.doubleHorizontalPage,
          displayEntries: ['全局单页', '全局双页', '横屏双页', '平板/横屏双页'],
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
          title: '进度条行为',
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
          title: '鼠标滚轮翻页',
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
          title: '音量键翻页',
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
          title: '朗读时音量键翻页',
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
          title: '按键长按翻页',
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
          title: '滑动翻页阈值',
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

      SettingsGroup({ title: '其它' }) {
        SwitchSettingItem({
          title: '滑动进度条时震动',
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
          title: '使用新版目录',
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
          title: '无规则匹配时章节分割字数',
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
          title: '选择文本时震动',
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
          title: '自动换源',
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
          title: '主题模式切换提醒',
          description: '根据环境光提醒切换浅色/深色模式',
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
          title: '阅读锚点',
          description: '跳转章节两次及以上后，显示返回原阅读位置的悬浮按钮',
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
          title: '朗读脱离提示',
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
          title: '长按选择文本',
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
          title: '禁用滚动点击动画',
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
          title: '点击图片行为',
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
          title: '启用绘制优化',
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
          title: '点击区域设置',
          onClickAction: () => {
            // TODO(点击区域子页)：上游 ClickActionSheet，9 个区域各配动作（clickActionTL..BR 已在上游 ReadSettings 里）。
            this.toast('点击区域设置尚未移植');
          }
        })
        SwitchSettingItem({
          title: '禁用返回键',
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
          title: '自定义翻页按键',
          onClickAction: () => {
            // TODO(翻页按键子页)：上游 PageKeySheet，对应 prevKeys / nextKeys。
            this.toast('自定义翻页按键尚未移植');
          }
        })
        SwitchSettingItem({
          title: '展示顶部工具栏附加区域',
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
          title: '展示菜单项图标',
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

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const READ_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('reading.orientation', '屏幕方向', '屏幕显示与亮度', ''),
  new SettingSpec('reading.keep_light', '屏幕超时', '屏幕显示与亮度', ''),
  new SettingSpec('reading.hide_status_bar', '隐藏状态栏', '屏幕显示与亮度', ''),
  new SettingSpec('reading.hide_navigation_bar', '隐藏导航栏', '屏幕显示与亮度', ''),
  new SettingSpec('reading.display_cutouts', '填充刘海区域', '屏幕显示与亮度', ''),
  new SettingSpec('reading.title_bar', '菜单标题显示方式', '屏幕显示与亮度', ''),
  new SettingSpec('reading.menu_opacity', '菜单不透明度', '屏幕显示与亮度', ''),
  new SettingSpec('reading.body_line_height', '扩展到刘海', '屏幕显示与亮度', ''),
  new SettingSpec('reading.change_all_sources', '换源按钮默认弹出整书换源', '屏幕显示与亮度', ''),
  new SettingSpec('reading.full_justify', '文字两端对齐', '屏幕显示与亮度', ''),
  new SettingSpec('reading.bottom_justify', '文字底部对齐', '屏幕显示与亮度', ''),
  new SettingSpec('reading.special_style', '适配特殊样式', '屏幕显示与亮度', ''),
  new SettingSpec('reading.chinese_layout', '使用自定义中文分行', '屏幕显示与亮度', ''),
  new SettingSpec('reading.eye_protection', '护眼模式', '屏幕显示与亮度', ''),
  new SettingSpec('reading.brightness_mode', '显示亮度调节控件', '屏幕显示与亮度', ''),
  new SettingSpec('reading.brightness_position', '亮度条位置', '屏幕显示与亮度', ''),
  new SettingSpec('reading.underline', '总是使用下划线表示强调文本', '屏幕显示与亮度', ''),
  new SettingSpec('reading.slider_mode', '滑动条显示样式', '翻页控制', ''),
  new SettingSpec('reading.double_page', '平板/横屏双页', '翻页控制', ''),
  new SettingSpec('reading.progress_bar', '进度条行为', '翻页控制', ''),
  new SettingSpec('reading.mouse_wheel', '鼠标滚轮翻页', '翻页控制', ''),
  new SettingSpec('reading.volume_keys', '音量键翻页', '翻页控制', ''),
  new SettingSpec('reading.volume_keys_playing', '朗读时音量键翻页', '翻页控制', ''),
  new SettingSpec('reading.long_press_keys', '按键长按翻页', '翻页控制', ''),
  new SettingSpec('reading.touch_slop', '滑动翻页阈值', '翻页控制', ''),
  new SettingSpec('reading.slider_vibration', '滑动进度条时震动', '其它', ''),
  new SettingSpec('reading.toc_sheet', '使用新版目录', '其它', ''),
  new SettingSpec('reading.toc_split_length', '无规则匹配时章节分割字数', '其它', ''),
  new SettingSpec('reading.selection_vibration', '选择文本时震动', '其它', ''),
  new SettingSpec('reading.auto_change_source', '自动换源', '其它', ''),
  new SettingSpec('reading.theme_reminder', '主题模式切换提醒', '其它', ''),
  new SettingSpec('reading.anchor', '阅读锚点', '其它', ''),
  new SettingSpec('reading.aloud_detach_reminder', '朗读脱离提示', '其它', ''),
  new SettingSpec('reading.select_text', '长按选择文本', '其它', ''),
  new SettingSpec('reading.scroll_animation', '禁用滚动点击动画', '其它', ''),
  new SettingSpec('reading.image_click', '点击图片行为', '其它', ''),
  new SettingSpec('reading.optimize_render', '启用绘制优化', '其它', ''),
  new SettingSpec('reading.click_regions', '点击区域设置', '其它', ''),
  new SettingSpec('reading.disable_back', '禁用返回键', '其它', ''),
  new SettingSpec('reading.page_keys', '自定义翻页按键', '其它', ''),
  new SettingSpec('reading.title_addition', '展示顶部工具栏附加区域', '其它', ''),
  new SettingSpec('reading.menu_icons', '展示菜单项图标', '其它', ''),
];
