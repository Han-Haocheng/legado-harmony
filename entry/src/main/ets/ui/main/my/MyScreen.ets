import { common } from '@kit.AbilityKit';
import { ReadTheme } from '../../../common/Constants';
import { Logger } from '../../../utils/AppLog';
import { MyUiState, MyViewModel, PrefClickEvent, PrefClickKind } from './MyViewModel';
import { ClickableSettingItem, SwitchSettingItem } from '../../config/components/SettingItems';
import { HosColors, HosType, HosRadius } from '../../theme/HosTokens';
import { WidgetColors } from '../../widget/WidgetTheme';

/**
 * 「我的」页。上游：ui/main/my/MyScreen.kt
 *
 * 分组层级逐条照抄上游：
 *   1. WebServiceSettingBlock：Web 服务开关 + 运行时的地址/拷贝/浏览器打开
 *   2. SplicedColumnGroup(规则)：书源管理、替换净化、TXT 目录规则、字典规则、标签规则
 *   3. SplicedColumnGroup(其它)：AI 对话、设置、书签、阅读记录、缓存管理、文件管理、关于、退出
 *
 * 动作一律走 PrefClickEvent 回给宿主（上游 MainScreen 的 onNavigate lambda），
 * 本页不直接碰导航栈。
 */
@Component
export struct MyScreen {
  @State uiState: MyUiState = new MyUiState();
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  private viewModel: MyViewModel = new MyViewModel();

  onOpenSettings: () => void = () => {};
  onNavigateToChat: () => void = () => {};
  onNavigate: (event: PrefClickEvent) => void = () => {};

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

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2000 });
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
      this.toast(message);
    }
  }

  private async toggleWebService(): Promise<void> {
    const message: string = await this.viewModel.toggleWebService(this.abilityContext());
    this.uiState = this.viewModel.snapshot();
    if (message.length > 0) {
      this.toast(message);
    }
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private bg(): ResourceColor {
    return this.colors().background;
  }

  private textColor(): ResourceColor {
    return this.colors().text;
  }

  private subColor(): ResourceColor {
    return this.colors().subText;
  }

  private groupBg(): ResourceColor {
    return this.colors().surface;
  }

  private webServiceDescription(): string {
    if (this.uiState.isWebServiceRun) {
      return this.uiState.webServiceAddress;
    }
    return '用浏览器写源或看书';
  }

  @Builder
  groupTitle(title: string) {
    Text(title)
      .fontSize(HosType.body2)
      .fontColor(this.subColor())
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 6 })
      .textAlign(TextAlign.Start)
  }

  /** 上游 WebServiceSettingBlock：开关 + 运行时展开「拷贝 URL / 浏览器打开」 */
  @Builder
  webServiceBlock() {
    Column() {
      SwitchSettingItem({
        title: 'Web 服务',
        description: this.webServiceDescription(),
        checked: this.uiState.isWebServiceRun,
        onCheckedChange: (checked: boolean) => {
          this.setWebService(checked);
        }
      })

      if (this.uiState.isWebServiceRun) {
        Row() {
          Blank()
          Button('拷贝 URL')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 32 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .accessibilityText('拷贝 Web 服务地址')
            .onClick(() => {
              this.onNavigate(PrefClickEvent.copyUrl(this.uiState.webServiceAddress));
            })
          Button('浏览器打开')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: 32 })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .margin({ left: 12 })
            .accessibilityText('用浏览器打开 Web 服务地址')
            .onClick(() => {
              this.onNavigate(PrefClickEvent.openUrl(this.uiState.webServiceAddress));
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 12 })
      }
    }
    .width('100%')
    .backgroundColor(this.groupBg())
    .borderRadius(HosRadius.card)
  }

  build() {
    Column() {
      Column() {
        Text('我的')
          .fontSize(HosType.title2)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor())
          .width('100%')
          .padding({ left: 16, right: 16, top: 16, bottom: 8 })
      }
      .width('100%')

      Scroll() {
        Column() {
          this.webServiceBlock()

          this.groupTitle('规则')
          Column() {
            ClickableSettingItem({
              title: '书源管理',
              description: '新建 • 导入 • 编辑或管理书源',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_BOOK_SOURCE_MANAGE));
              }
            })
            ClickableSettingItem({
              title: '替换净化',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_REPLACE_RULES));
              }
            })
            ClickableSettingItem({
              title: 'TXT 目录规则',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_TXT_TOC_RULE));
              }
            })
            ClickableSettingItem({
              title: '字典规则',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_DICT_RULE));
              }
            })
            ClickableSettingItem({
              title: '标签规则',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_HIGHLIGHT_TAG_RULE));
              }
            })
          }
          .width('100%')
          .backgroundColor(this.groupBg())
          .borderRadius(HosRadius.card)

          this.groupTitle('其它')
          Column() {
            ClickableSettingItem({
              title: 'AI 对话',
              onClickAction: () => {
                this.onNavigateToChat();
              }
            })
            ClickableSettingItem({
              title: '设置',
              onClickAction: () => {
                this.onOpenSettings();
              }
            })
            ClickableSettingItem({
              title: '书签',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_ALL_BOOKMARK));
              }
            })
            ClickableSettingItem({
              title: '阅读记录',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_READ_RECORD));
              }
            })
            ClickableSettingItem({
              title: '缓存管理',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_BOOK_CACHE_MANAGE));
              }
            })
            ClickableSettingItem({
              title: '文件管理',
              description: '上游走独立 Activity（ui/file/FileManageActivity）',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.startActivity('FileManageActivity'));
              }
            })
            ClickableSettingItem({
              title: '关于',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_ABOUT));
              }
            })
            // TODO(正式版移除): 调试入口，冒烟结束后删除
            ClickableSettingItem({
              title: $r('app.string.dev_component_gallery_title'),
              description: $r('app.string.dev_component_gallery_desc'),
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.OPEN_DEBUG_WIDGET_GALLERY));
              }
            })
            ClickableSettingItem({
              title: '退出',
              onClickAction: () => {
                this.onNavigate(PrefClickEvent.simple(PrefClickKind.EXIT_APP));
              }
            })
          }
          .width('100%')
          .backgroundColor(this.groupBg())
          .borderRadius(HosRadius.card)

          Row()
            .width('100%')
            .height(80)
        }
        .width('100%')
        .padding({ left: 12, right: 12 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bg())
  }
}
