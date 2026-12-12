import { common } from '@kit.AbilityKit';
import { HdsListItemCard, PrefixSwitch, SuffixArrow } from '@kit.UIDesignKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { ReadTheme } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { MyUiState, MyViewModel, PrefClickEvent, PrefClickKind } from './MyViewModel';
import { HosColors, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';

/**
 * 「我的」页签屏（issue #172 UI 重设计 W2 批 B，规格 v1 §4.7「我的 / 设置」）。
 *
 * 与旧屏（同路径旧实现，本 PR 内整体重写替换）的结构差异——按「口径强化」从 HDS 规格 IA 重新生长：
 *   - 顶栏不再页内自绘：标题上收 HdsNavigation.titleBar（MainShell.publishShellState 广播）；
 *     本页签无菜单动作（Web 服务开关与全部入口都是页内行卡）。
 *   - 行卡统一 HdsListItemCard：primary=行名、secondary=说明、suffix=箭头；
 *     Web 服务块 = PrefixSwitch 行卡 + 运行时「拷贝 URL / 浏览器打开」两个按钮行。
 *   - 分组层级照旧三组（Web 服务 / 规则 / 其它），分组标题为列表节头，不用 Sheet 叠放分组。
 *   - 动作一律走 PrefClickEvent 回宿主（MainShell.handlePrefClick），本页不碰导航栈——
 *     接线层（MyViewModel / PrefClickEvent 面）零改动。
 *   - toast 走 ShellFeedback（W1 入口；本屏 toast 调用点已全部经该入口）。
 * 令牌：HosTokens 过渡层（用户裁决 4）；HDS 组件样式用内置默认。
 *
 * 设置首页/设置子页（ConfigHost/ConfigNav，ui/config/**）不在本车道写域内，本 PR 不动。
 */

/** 分组节头索引（本屏固定三组） */
const GROUP_RULES: number = 1;
const GROUP_OTHER: number = 2;

@Component
export struct MyScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  @State uiState: MyUiState = new MyUiState();
  private viewModel: MyViewModel = new MyViewModel();

  onOpenSettings: () => void = () => {
  };
  onNavigateToChat: () => void = () => {
  };
  onNavigate: (event: PrefClickEvent) => void = () => {
  };

  aboutToAppear(): void {
    this.refreshStatus();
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
    if (group === GROUP_RULES) {
      this.navRowCard('书源管理', '新建 • 导入 • 编辑或管理书源', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_BOOK_SOURCE_MANAGE));
      })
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
      this.navRowCard('AI 对话', '', (): void => {
        this.onNavigateToChat();
      })
      this.navRowCard('设置', '', (): void => {
        this.onOpenSettings();
      })
      this.navRowCard('书签', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_ALL_BOOKMARK));
      })
      this.navRowCard('阅读记录', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_READ_RECORD));
      })
      this.navRowCard('缓存管理', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_BOOK_CACHE_MANAGE));
      })
      this.navRowCard('文件管理', '上游走独立 Activity（ui/file/FileManageActivity）', (): void => {
        this.onNavigate(PrefClickEvent.startActivity('FileManageActivity'));
      })
      this.navRowCard('关于', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_ABOUT));
      })
      // TODO(正式版移除): 调试入口，冒烟结束后删除
      this.navRowCard('组件自检（调试）', '开发用组件库自检页', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_DEBUG_WIDGET_GALLERY));
      })
      this.navRowCard('退出', '', (): void => {
        this.onNavigate(PrefClickEvent.simple(PrefClickKind.EXIT_APP));
      })
    }
  }

  build() {
    Scroll() {
      Column() {
        this.webServiceBlock()

        this.groupTitle('规则')
        this.rowsGroup(GROUP_RULES)

        this.groupTitle('其它')
        this.rowsGroup(GROUP_OTHER)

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

@Preview({ title: 'MyScreenGroups', width: 720, height: 1280, deviceType: 'Phone' })
@Component
struct PreviewMyScreen {
  private state: MyUiState = MyScreenPreview.state();
  private rules: string[] = ['书源管理', '替换净化', 'TXT 目录规则', '字典规则', '标签规则'];
  private other: string[] = ['AI 对话', '设置', '书签', '阅读记录', '缓存管理', '文件管理', '关于', '退出'];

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

        Text('规则')
          .fontSize(HosType.subtitle2)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        ForEach(this.rules, (title: string) => {
          this.previewRow(title)
        }, (title: string) => 'r_' + title)

        Text('其它')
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
