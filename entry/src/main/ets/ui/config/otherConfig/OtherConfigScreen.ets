import { ClickableSettingItem, DropdownSettingItem, InputSettingItem, SettingsGroup, SettingsPage, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { compatDsString } from '../../../help/config/ConfigPrefs';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { OtherSettings } from '../../../help/config/settings/OtherSettings';
import { ReadAloudSettings } from '../../../help/config/settings/ReadAloudSettings';
import { PreferKey } from '../../../constant/PreferKey';
import { AppModule } from '../../../di/AppModule';
import { Logger } from '../../../utils/AppLog';
import { MainNavigator } from '../../main/MainNavigator';
import { RuleSubParam, ROUTE_RULE_SUB } from '../../main/MainNavKey';

/**
 * 高级（其他）设置页。
 * Kotlin 源: ui/config/otherConfig/OtherConfigScreen.kt + OtherConfigViewModel.kt + OtherConfig.kt
 *
 * 四段与上游一致，条目顺序不动：
 *   ① 无标题组：语言 / 检查更新查找版本 / 更新源 / 启动时自动检测更新 / 启动应用时打开Web服务
 *   ② 标题「主界面」：自动刷新 / 默认打开书架
 *   ③ 标题「阅读」：书籍保存位置 / 抗锯齿 / 默认启用替换净化 / 全程响应耳机按键 /
 *      耳机按键启动朗读 / 忽略音频焦点 / 自动清除过期搜索数据 / 返回时提示放入书架
 *   ④ 标题「其他设置」：后台保活与电池优化 / WebService 唤醒锁 / 源编辑框最大行数 /
 *      直链上传规则 / Web 端口 / 清除 WebView 数据 / 阻止书源打开内置浏览器 /
 *      文字操作显示搜索 / 记录日志 / 记录堆转储
 *
 * 上游「阅读」组里 mediaButtonOnExit / readAloudByMediaButton / ignoreAudioFocus 属于
 * ReadAloudSettings（朗读 gateway），不是 OtherSettings；这里同样分开写，别混。
 *
 * 未移植依赖（入口保留，动作 TODO 并如实提示）：
 *   - 语言切换：AppLocaleGateway（改语言要重建界面）；这里只按上游 key=language 落值。
 *   - 书籍保存位置：SAF 目录选择（上游 defaultBookTreeUri）。
 *   - 后台保活与电池优化：Android 电池优化白名单，鸿蒙对应能力未接。
 *   - 直链上传规则：上游 OtherConfigOverlay.DirectLinkUpload 底部弹层。
 *   - 清除 WebView 数据：上游内置浏览器缓存。
 */
@Component
export struct OtherConfigScreen {
  onBack: () => void = () => {};
  @State private settings: OtherSettings = new OtherSettings();
  @State private aloud: ReadAloudSettings = new ReadAloudSettings();
  @State private language: string = 'auto';
  /** 上游 state.isBatteryIgnored（Android 电池优化状态，鸿蒙端未接） */
  @State private isBatteryIgnored: boolean = false;

  aboutToAppear(): void {
    this.settings = SettingsGateways.other.currentSettings;
    this.aloud = SettingsGateways.readAloud.currentSettings;
    this.language = compatDsString(AppConfigStore.preferences, PreferKey.language, 'auto');
  }

  private reload(): void {
    this.settings = SettingsGateways.other.currentSettings;
  }

  private reloadAloud(): void {
    this.aloud = SettingsGateways.readAloud.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  private save(transform: (settings: OtherSettings) => OtherSettings): void {
    SettingsGateways.other.update(transform);
    this.reload();
  }

  private saveAloud(transform: (settings: ReadAloudSettings) => ReadAloudSettings): void {
    SettingsGateways.readAloud.update(transform);
    this.reloadAloud();
  }

  build() {
    SettingsPage({ title: '高级', onBack: () => { this.onBack(); } }) {
      SettingsGroup() {
        DropdownSettingItem({
          title: '语言',
          selectedValue: this.language,
          displayEntries: ['跟随系统', '简体中文', '繁体中文', '英文'],
          entryValues: ['auto', 'zh', 'tw', 'en'],
          onValueChange: (value: string) => {
            // 上游 AppLocaleRepository.setLanguage：normalize → persistLanguage(PreferKey.language)
            // → 平台首选语言；鸿蒙端还没有多语言资源，界面语言暂时不变（上游要重建界面）。
            this.language = value;
            AppModule.appLocale.setLanguage(value).catch((err: Error) => {
              Logger.warn('语言设置写入失败：' + err.message);
            });
            this.toast('语言已记录，界面多语言尚未移植');
          }
        })
        DropdownSettingItem({
          title: '检查更新查找版本',
          description: '检查更新时查找其他签名版本',
          selectedValue: this.settings.updateToVariant,
          displayEntries: ['正式版', '测试版', '共存版（all_version）', '共存版'],
          entryValues: ['official_version', 'beta_release_version', 'all_version', 'beta_releaseA_version'],
          onValueChange: (value: string) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.updateToVariant = value;
              return next;
            });
          }
        })
        DropdownSettingItem({
          title: '更新源',
          description: '自动先直连 GitHub，失败后换镜像；也可固定只走其中一条',
          selectedValue: this.settings.updateEndpoint,
          displayEntries: ['自动（GitHub 优先，失败换镜像）', '仅 GitHub', '仅镜像'],
          entryValues: ['auto', 'github', 'mirror'],
          onValueChange: (value: string) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.updateEndpoint = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '启动时自动检测更新',
          description: '仅在应用进程完全重新启动时检测，从后台返回不会触发',
          checked: this.settings.autoCheckUpdateOnStart,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.autoCheckUpdateOnStart = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '启动应用时打开Web服务',
          checked: this.settings.webServiceAutoStart,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.webServiceAutoStart = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '规则订阅' }) {
        ClickableSettingItem({
          title: '规则订阅',
          description: '订阅书源 / 订阅源 / 替换规则（上游 RULE_SUB）',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_RULE_SUB, new RuleSubParam());
          }
        })
      }

      SettingsGroup({ title: '主界面' }) {
        SwitchSettingItem({
          title: '自动刷新',
          description: '打开软件时自动更新书籍',
          checked: this.settings.autoRefresh,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.autoRefresh = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '默认打开书架',
          description: '自动跳转最近阅读',
          checked: this.settings.defaultToRead,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.defaultToRead = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '阅读' }) {
        ClickableSettingItem({
          title: '书籍保存位置',
          // 上游 defaultBookTreeUri 是可空 String?（未设置过为 null），这里按空串展示
          description: this.settings.defaultBookTreeUri ?? '',
          onClickAction: () => {
            // TODO(SAF 目录选择)：上游 defaultBookTreeUri 记录 SAF 目录 URI；鸿蒙端用文件选择器另做。
            this.toast('书籍保存位置选择尚未移植');
          }
        })
        SwitchSettingItem({
          title: '抗锯齿',
          description: '绘制图片时抗锯齿',
          checked: this.settings.antiAlias,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.antiAlias = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '默认启用替换净化',
          description: '新加入书架的书是否启用替换净化',
          checked: this.settings.replaceEnableDefault,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.replaceEnableDefault = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '全程响应耳机按键',
          description: '即使退出软件也响应耳机按键',
          checked: this.aloud.mediaButtonOnExit,
          onCheckedChange: (value: boolean) => {
            this.saveAloud((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.mediaButtonOnExit = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '耳机按键启动朗读',
          description: '通过耳机按键来启动朗读',
          checked: this.aloud.readAloudByMediaButton,
          onCheckedChange: (value: boolean) => {
            this.saveAloud((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.readAloudByMediaButton = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '忽略音频焦点',
          description: '允许与其他应用同时播放音频',
          checked: this.aloud.ignoreAudioFocus,
          onCheckedChange: (value: boolean) => {
            this.saveAloud((current: ReadAloudSettings): ReadAloudSettings => {
              const next: ReadAloudSettings = current.clone();
              next.ignoreAudioFocus = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '自动清除过期搜索数据',
          description: '超过一天的搜索数据',
          checked: this.settings.autoClearExpired,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.autoClearExpired = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '返回时提示放入书架',
          description: '阅读未放入书架的书籍在返回时提示放入书架',
          checked: this.settings.showAddToShelfAlert,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.showAddToShelfAlert = value;
              return next;
            });
          }
        })
      }

      SettingsGroup({ title: '其他设置' }) {
        ClickableSettingItem({
          title: '后台保活与电池优化',
          description: this.isBatteryIgnored
            ? '已开启无限制（点击可检查厂商后台策略）'
            : '未开启无限制，后台可能被系统终止',
          onClickAction: () => {
            // TODO(电池优化)：上游 OtherConfigOverlay.BatteryOptimizationGuide；鸿蒙端后台策略不同，未接。
            this.toast('电池优化引导尚未移植');
          }
        })
        SwitchSettingItem({
          title: 'WebService 唤醒锁',
          description: '开启 Web 服务的时候启用唤醒锁，有些手机开启唤醒锁会被杀后台',
          checked: this.settings.webServiceWakeLock,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.webServiceWakeLock = value;
              return next;
            });
          }
        })
        InputSettingItem({
          title: '源编辑框最大行数',
          value: this.settings.sourceEditMaxLine.toString(),
          numeric: true,
          onConfirm: (value: string) => {
            // 上游 it.toIntOrNull() ?: 500
            const parsed: number = Number.parseInt(value, 10);
            const maxLine: number = Number.isNaN(parsed) ? 500 : parsed;
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.sourceEditMaxLine = maxLine;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: '直链上传规则',
          description: '用于导出书源书单时生成直链 URL',
          onClickAction: () => {
            // TODO(直链上传弹层)：上游 DirectLinkUploadBottomSheet。
            this.toast('直链上传规则尚未移植');
          }
        })
        InputSettingItem({
          title: 'Web 端口',
          value: this.settings.webPort.toString(),
          numeric: true,
          onConfirm: (value: string) => {
            // 上游 it.toInt()：解析失败直接抛出；这里与上游一致，不吞异常，只跳过非法输入
            const parsed: number = Number.parseInt(value, 10);
            if (Number.isNaN(parsed)) {
              return;
            }
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.webPort = parsed;
              return next;
            });
          }
        })
        ClickableSettingItem({
          title: '清除 WebView 数据',
          description: '清除内置浏览器所有数据',
          onClickAction: () => {
            // TODO(WebView)：上游清除内置浏览器数据后重启应用。
            this.toast('清除 WebView 数据尚未移植');
          }
        })
        SwitchSettingItem({
          title: '阻止书源打开内置浏览器',
          description: '开启后，书源无法通过 java.startBrowser 等接口弹出内置浏览器，等待网页结果的调用会直接报错',
          checked: this.settings.blockSourceBrowser,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.blockSourceBrowser = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '文字操作显示搜索',
          description: '长按文字在操作菜单中显示阅读 · 搜索',
          checked: this.settings.processText,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.processText = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '记录日志',
          description: '记录调试日志',
          checked: this.settings.recordLog,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.recordLog = value;
              return next;
            });
          }
        })
        SwitchSettingItem({
          title: '记录堆转储',
          description: '当应用发生OOM崩溃时保存堆转储',
          checked: this.settings.recordHeapDump,
          onCheckedChange: (value: boolean) => {
            this.save((current: OtherSettings): OtherSettings => {
              const next: OtherSettings = current.clone();
              next.recordHeapDump = value;
              return next;
            });
          }
        })
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const OTHER_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('other.language', '语言', '', ''),
  new SettingSpec('other.update_to_variant_title', '检查更新查找版本', '', '检查更新时查找其他签名版本'),
  new SettingSpec('other.update_endpoint_title', '更新源', '', '自动先直连 GitHub，失败后换镜像；也可固定只走其中一条'),
  new SettingSpec('other.auto_check_update_on_start_title', '启动时自动检测更新', '', '仅在应用进程完全重新启动时检测，从后台返回不会触发'),
  new SettingSpec('other.web_service_auto_start', '启动应用时打开Web服务', '', ''),
  new SettingSpec('other.pt_auto_refresh', '自动刷新', '主界面', '打开软件时自动更新书籍'),
  new SettingSpec('other.pt_default_read', '自动跳转最近阅读', '主界面', '默认打开书架'),
  new SettingSpec('other.book_tree_uri_t', '书籍保存位置', '阅读', ''),
  new SettingSpec('other.anti_alias', '抗锯齿', '阅读', '绘制图片时抗锯齿'),
  new SettingSpec('other.replace_enable_default_t', '默认启用替换净化', '阅读', '新加入书架的书是否启用替换净化'),
  new SettingSpec('other.media_button_on_exit_title', '全程响应耳机按键', '阅读', '即使退出软件也响应耳机按键'),
  new SettingSpec('other.read_aloud_by_media_button_title', '耳机按键启动朗读', '阅读', '通过耳机按键来启动朗读'),
  new SettingSpec('other.ignore_audio_focus_title', '忽略音频焦点', '阅读', '允许与其他应用同时播放音频'),
  new SettingSpec('other.auto_clear_expired', '自动清除过期搜索数据', '阅读', '超过一天的搜索数据'),
  new SettingSpec('other.show_add_to_shelf_alert_title', '返回时提示放入书架', '阅读', '阅读未放入书架的书籍在返回时提示放入书架'),
  new SettingSpec('other.background_battery_optimization_title', '后台保活与电池优化', '高级', ''),
  new SettingSpec('other.web_service_wake_lock', 'WebService 唤醒锁', '高级', '开启 Web 服务的时候启用唤醒锁，有些手机开启唤醒锁会被杀后台'),
  new SettingSpec('other.source_edit_text_max_line', '源编辑框最大行数', '高级', ''),
  new SettingSpec('other.direct_link_upload_rule', '直链上传规则', '高级', '用于导出书源书单时生成直链 URL'),
  new SettingSpec('other.web_port_title', 'Web 端口', '高级', ''),
  new SettingSpec('other.clear_webview_data', '清除 WebView 数据', '高级', '清除内置浏览器所有数据'),
  new SettingSpec('other.block_source_browser', '阻止书源打开内置浏览器', '高级', '开启后，书源无法通过 java.startBrowser 等接口弹出内置浏览器，等待网页结果的调用会直接报错'),
  new SettingSpec('other.add_to_text_context_menu_t', '文字操作显示搜索', '高级', '长按文字在操作菜单中显示阅读 · 搜索'),
  new SettingSpec('other.record_log', '记录日志', '高级', '记录调试日志'),
  new SettingSpec('other.record_heap_dump_t', '记录堆转储', '高级', '当应用发生OOM崩溃时保存堆转储'),
];
