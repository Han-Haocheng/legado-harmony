import { bundleManager, common } from '@kit.AbilityKit';
import { HdsListItemCard, PrefixSwitch, SuffixArrow } from '@kit.UIDesignKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { ContinueReadingCards } from './ContinueReadingCards';
import { ROUTE_DEBUG_INTERFACE, ROUTE_SETTINGS_BACKUP, ROUTE_SETTINGS_READ, ROUTE_SETTINGS_THEME } from '../MainNavKey';
import { ShellScroller } from '../FloatingTabBar';
import { Logger } from '../../../utils/AppLog';
import { MyUiState, MyViewModel, PrefClickEvent, PrefClickKind } from './MyViewModel';
import { HosColors, HosRadius, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { AppConfigStore } from '../../../help/config/AppConfigStore';

/**
 * 「我的」页签屏（issue #172 UI 重设计 W2 批 B，规格 v1 §4.7「我的 / 设置」）。
 *
 * 与旧屏（同路径旧实现，本 PR 内整体重写替换）的结构差异——按「口径强化」从 HDS 规格 IA 重新生长：
 *   - 顶栏不再页内自绘：标题上收 HdsNavigation.titleBar（MainShell.publishShellState 广播）；
 *     本页签顶栏=动作型右上齿轮（设置唯一入口，#183 IA-2/IA-11，MainShell 挂菜单）。
 *   - 阅读记录区（#183 总账 8 首页内容归位）：继续读横排大卡 1-3 本 + 统计两格，
 *     数据链见 ContinueReadingCards.ets 文件头。
 *   - 行卡统一 HdsListItemCard：primary=行名、secondary=说明、suffix=箭头；
 *     Web 服务块 = PrefixSwitch 行卡 + 运行时「拷贝 URL / 浏览器打开」两个按钮行。
 *   - 分组层级四组（#183 IA-7：阅读 / 主题 / 规则 / 其他），分组标题为列表节头，不用 Sheet 叠放分组。
 *   - 动作一律走 PrefClickEvent 回宿主（MainShell.handlePrefClick），本页不碰导航栈——
 *     接线层（MyViewModel / PrefClickEvent 面）零改动。
 *   - toast 走 ShellFeedback（W1 入口；本屏 toast 调用点已全部经该入口）。
 * 令牌：HosTokens 过渡层（用户裁决 4）；HDS 组件样式用内置默认。
 *
 * 设置首页/设置子页（ConfigHost/ConfigNav，ui/config/**）不在本车道写域内，本 PR 不动。
 */

/** 分组节头索引（#183 IA-7 四分组：阅读 / 主题 / 规则 / 其他） */
const GROUP_READ_THEME: number = 1;
const GROUP_THEME: number = 2;
const GROUP_RULES: number = 3;
const GROUP_TOOLS: number = 4;

@Component
export struct MyScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State uiState: MyUiState = new MyUiState();
  private viewModel: MyViewModel = new MyViewModel();

  onOpenSettings: () => void = () => {
  };
  /** 四分组设置子页直达（#183 IA-7：阅读/主题/备份），宿主按路由名 navigateToRoute */
  onOpenSettingsSection: (route: string) => void = () => {
  };
  onNavigateToChat: () => void = () => {
  };
  onNavigate: (event: PrefClickEvent) => void = () => {
  };
  /** 继续读卡点按 → 宿主 MainShell.openShelfBook 分派（video/manga/audio/text） */
  onOpenBook: (bookUrl: string) => void = () => {
  };
  /** issue #309：调试入口可见性（aboutToAppear 读 appProvisionType，仅 debug 构建显示） */
  @State debugEntryVisible: boolean = false;
  @State statsShelfCount: number = 0;
  @State statsFinishedCount: number = 0;
  @State refreshTick: number = 0;

  aboutToAppear(): void {
    this.debugEntryVisible = this.isDebugProvision();
    this.refreshStatus();
  }

  /** issue #309：调试入口门控——appProvisionType 实时读（AboutRouteScreen 同款 bundleManager 口径），release 不暴露 */
  private isDebugProvision(): boolean {
    try {
      const bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      return bundleInfo.appInfo.appProvisionType === 'debug';
    } catch (err) {
      Logger.error('MyScreen.isDebugProvision failed: ' + (err as Error).message);
      return false;
    }
  }

  refreshReading(): void {
    this.refreshTick = this.refreshTick + 1;
  }

  private async refreshStatus(): Promise<void> {
    try {
      await this.viewModel.refresh();
      this.uiState = this.viewModel.snapshot();
    } catch (err) {
      Logger.error('refresh web service status failed: ' + JSON.stringify(err));
    }
  }

  private abilityContext(): common.UIAbilityContext | undefined {
    const host = this.getUIContext().getHostContext();
    if (host === undefined) {
      return undefined;
    }
    return host as common.UIAbilityContext;
  }

  /** 按目标状态设置（Toggle 的 onChange 在程序化改 isOn 时也会触发，不能用翻转语义） */
  private async setWebService(run: boolean): Promise<void> {
    const message: string = await this.viewModel.setWebService(this.abilityContext(), run);
    if (message.length > 0) {
      ShellFeedback.show(this.getUIContext(), message);
    }
  }

  private webServiceDescription(): string {
    if (this.uiState.isWebServiceRun) {
      return this.uiState.webServiceAddress;
    }
    return '用浏览器写源或看书';
  }

  private async copyUrl(url: string): Promise<void> {
    try {
      const data: pasteboard.PasteData =
        pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      await pasteboard.getSystemPasteboard().setData(data);
      ShellFeedback.show(this.getUIContext(), '已拷贝 URL');
    } catch (err) {
      ShellFeedback.show(this.getUIContext(), '拷贝失败');
    }
  }

  @Builder
  groupTitle(title: string) {
    Text(title)
      .fontSize(HosType.subtitle2)
      .fontColor(HosColors.textSecondary)
      .width('100%')
      .padding({ left: HosSpacing.lg + HosSpacing.xs, right: HosSpacing.lg, top: HosSpacing.lg, bottom: HosSpacing.xs })
  }

  @Builder
  statCell(title: string, value: string, note: string) {
    Column() {
      Text(value)
        .fontSize(HosType.title2)
        .fontWeight(FontWeight.Medium)
        .fontColor(HosColors.textPrimary)
      Text(title)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
        .margin({ top: 2 })
      Text(note)
        .fontSize(HosType.caption)
        .fontColor(HosColors.textTertiary)
        .margin({ top: 2 })
    }
    .layoutWeight(1)
    .padding(HosSpacing.md)
    .backgroundColor(HosColors.surface)
    .borderRadius(HosRadius.card)
    .alignItems(HorizontalAlign.Center)
    .accessibilityText(title + value + '，' + note)
  }

  /** 阅读记录区（规格 §2.4）：继续读横排大卡 1-3 本 + 统计两格（书架口径） */
  @Builder
  readingSection() {
    Column() {
      ContinueReadingCards({
        refreshTick: this.refreshTick,
        onOpenBook: this.onOpenBook,
        onStatsReady: (shelfCount: number, finishedCount: number) => {
          this.statsShelfCount = shelfCount;
          this.statsFinishedCount = finishedCount;
        }
      })
      Row({ space: HosSpacing.sm }) {
        this.statCell('全部书籍', this.statsShelfCount.toString(), '书架口径')
        this.statCell('已读完', this.statsFinishedCount.toString(), '读到最后章')
      }
      .margin({ top: HosSpacing.sm })
      .width('100%')
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.sm })
  }

  @Builder
  webServiceBlock() {
    Column() {
      HdsListItemCard({
        prefixItem: new PrefixSwitch({
          isCheck: this.uiState.isWebServiceRun,
          onChange: (isCheck: boolean) => {
            this.setWebService(isCheck);
          }
        }),
        textItem: {
          primaryText: { text: 'Web 服务' },
          secondaryText: { text: this.webServiceDescription() }
        },
        onClick: () => {
          this.setWebService(!this.uiState.isWebServiceRun);
        },
        accessibilityOptions: {
          accessibilityText: 'Web 服务开关，当前' + (this.uiState.isWebServiceRun ? '已开启' : '已关闭')
        }
      })
      if (this.uiState.isWebServiceRun) {
        Row() {
          Blank()
          Button('拷贝 URL')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .accessibilityText('拷贝 Web 服务地址')
            .onClick(() => {
              this.copyUrl(this.uiState.webServiceAddress);
            })
          Button('浏览器打开')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .margin({ left: HosSpacing.sm })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .accessibilityText('用浏览器打开 Web 服务地址')
            .onClick(() => {
              this.onNavigate(PrefClickEvent.openUrl(this.uiState.webServiceAddress));
            })
        }
        .width('100%')
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.md })
      }
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md })
  }

  /** 「主题外观」行摘要：当前深浅色模式（数据链 SettingsGateways.appShell.currentSettings.themeMode，
   *  同 SettingsTheme.isDark 的取值口径；门禁未初始化时返回空串不给假值） */
  private themeModeLabel(): string {
    if (!AppConfigStore.initialized) {
      return '';
    }
    const mode: string = SettingsGateways.appShell.currentSettings.themeMode;
    if (mode === '1') {
      return '浅色';
    }
    if (mode === '2') {
      return '深色';
    }
    return '跟随系统';
  }

  @Builder
  navRowCard(title: string, description: string, action: () => void) {
    ListItem() {
      HdsListItemCard({
        textItem: {
          primaryText: { text: title },
          secondaryText: description.length > 0 ? { text: description } : { text: ' ' }
        },
        suffixItem: new SuffixArrow({}),
        onClick: () => {
          action();
        },
        accessibilityOptions: {
          accessibilityText: title + (description.length > 0 ? '，' + description : '')
        }
      })
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
  }

  @Builder
  rowsGroup(group: number) {
    if (group === GROUP_READ_THEME) {
      // 阅读组（#183 IA-7 四分组）：阅读偏好 + 阅读记录
      this.navRowCard('阅读偏好', '', (): void => {
        this.onOpenSettingsSection(ROUTE_SETTINGS_READ);
      })
      this.navRowCard('阅读记录', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_READ_RECORD));
      })
    } else if (group === GROUP_THEME) {
      // 主题组（#183 IA-7）：主题外观 + 备份恢复（书架菜单备份入口保留，本组为第二入口）
      // 行摘要 = 当前深浅色模式（W4-v2 规格核对批补：themeMode '1' 浅色 / '2' 深色 / 其它跟随系统）。
      // 设置子页改值后经页签重挂载（aboutToAppear→refreshStatus）刷新。
      this.navRowCard('主题外观', this.themeModeLabel(), (): void => {
        this.onOpenSettingsSection(ROUTE_SETTINGS_THEME);
      })
      this.navRowCard('备份恢复', '', (): void => {
        this.onOpenSettingsSection(ROUTE_SETTINGS_BACKUP);
      })
    } else if (group === GROUP_RULES) {
      this.navRowCard('替换净化', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_REPLACE_RULES));
      })
      this.navRowCard('TXT 目录规则', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_TXT_TOC_RULE));
      })
      this.navRowCard('字典规则', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_DICT_RULE));
      })
      this.navRowCard('标签规则', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_HIGHLIGHT_TAG_RULE));
      })
    } else {
      // 「其他」组（P6 拍板：工具页全收；dispatch 面零缩，入口语义不变；阅读记录行已迁「阅读」组）
      this.navRowCard('AI 对话', '', (): void => {
        this.onNavigateToChat();
      })
      this.navRowCard('缓存管理', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_BOOK_CACHE_MANAGE));
      })
      this.navRowCard('文件管理', '上游走独立 Activity（ui/file/FileManageActivity）', (): void => {
        this.onNavigate(PrefClickEvent.startActivity('FileManageActivity'));
      })
      // TODO(正式版移除): 调试入口，冒烟结束后删除
      this.navRowCard('组件自检（调试）', '开发用组件库自检页', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_DEBUG_WIDGET_GALLERY));
      })
      // issue #309：应用内调试页（门控=仅 debug 构建可见，release 不暴露；选择依据见 PR 正文）
      if (this.debugEntryVisible) {
        this.navRowCard('调试', '应用内调试页（debug 构建）', (): void => {
          this.onOpenSettingsSection(ROUTE_DEBUG_INTERFACE);
        })
      }
      this.navRowCard('退出', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.EXIT_APP));
      })
      // 关于沉底（#183 IA-7）
      this.navRowCard('关于', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_ABOUT));
      })
    }
  }

  build() {
    Scroll(ShellScroller.scroller) {
      Column() {
        this.readingSection()

        this.webServiceBlock()

        this.groupTitle('阅读')
        this.rowsGroup(GROUP_READ_THEME)

        this.groupTitle('主题')
        this.rowsGroup(GROUP_THEME)

        this.groupTitle('规则')
        this.rowsGroup(GROUP_RULES)

        this.groupTitle('其他')
        this.rowsGroup(GROUP_TOOLS)

        Row().width('100%').height(HosSizes.pageContentBottom)
      }
      .width('100%')
    }
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}

/**
 * ===== 预览段（issue #172 用户令：每屏附 @Preview 静态预览入口）=====
 * 以下预览不依赖 MyViewModel 运行时（mock MyUiState 直填）。
 */
class MyScreenPreview {
  static state(): MyUiState {
    const state: MyUiState = new MyUiState();
    state.isWebServiceRun = true;
    state.webServiceAddress = 'http://192.168.1.10:1122';
    return state;
  }
}

@Preview({ title: 'MyScreenGroups', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewMyScreen {
  private state: MyUiState = MyScreenPreview.state();
  private read: string[] = ['阅读偏好', '阅读记录'];
  private theme: string[] = ['主题外观', '备份恢复'];
  private rules: string[] = ['替换净化', 'TXT 目录规则', '字典规则', '标签规则'];
  private other: string[] = ['AI 对话', '书签', '缓存管理', '文件管理', '退出', '关于'];

  @Builder
  previewRow(title: string) {
    Row() {
      Text(title)
        .fontSize(HosType.subtitle1)
        .fontColor(HosColors.textPrimary)
        .layoutWeight(1)
      Text('>')
        .fontSize(HosType.subtitle2)
        .fontColor(HosColors.textTertiary)
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.md, bottom: HosSpacing.md })
  }

  build() {
    Scroll() {
      Column() {
        Row() {
          Column() {
            Text('Web 服务')
              .fontSize(HosType.subtitle1)
              .fontColor(HosColors.textPrimary)
            Text(this.state.webServiceAddress)
              .fontSize(HosType.body3)
              .fontColor(HosColors.textSecondary)
              .margin({ top: HosSpacing.xs })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Toggle({ type: ToggleType.Switch, isOn: this.state.isWebServiceRun })
        }
        .width('100%')
        .padding(HosSpacing.lg)

        Text('阅读')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        ForEach(this.read, (title: string) => {
          this.previewRow(title)
        }, (title: string) => 'rd_' + title)

        Text('主题')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        ForEach(this.theme, (title: string) => {
          this.previewRow(title)
        }, (title: string) => 'th_' + title)

        Text('规则')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        ForEach(this.rules, (title: string) => {
          this.previewRow(title)
        }, (title: string) => 'r_' + title)

        Text('其他')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        ForEach(this.other, (title: string) => {
          this.previewRow(title)
        }, (title: string) => 'o_' + title)
      }
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
