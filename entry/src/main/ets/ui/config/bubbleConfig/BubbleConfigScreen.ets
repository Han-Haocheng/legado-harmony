import { HosFontScale } from '../../theme/HosTokens';
import { ClickableSettingItem, SettingsGroup, SettingsHintText, SettingsPage, SettingsTheme, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { ReadSettings } from '../../../help/config/settings/ReadSettings';

/**
 * 段评气泡设置页。
 * Kotlin 源: ui/config/bubble/BubbleConfigScreen.kt（577 行）+ BubbleConfigViewModel.kt（204 行）
 *            + BubbleConfigContract.kt + BubblePreviewCache.kt（111 行）
 *            + help/config/BubblePackageManager.kt（513 行，未移植）
 *
 * 【渲染边界】上游这 577 行里绝大部分是「气泡包列表 + 每个包的预览/应用/编辑/删除/导出 + 导入弹窗」，
 * 数据全部来自 BubblePackageManager（目录枚举 + 内置包 + SVG 模板解析 + 预览位图缓存）。该管理器未移植，
 * 按实际能渲染的部分落地，其余明确留空并写清依赖：
 *   已渲染：说明文案（bubble_config_summary）、强制使用软件气泡开关（ReadSettings.forceSoftwareParagraphBubble，
 *     与上游 BubbleSettings 同源，走 read gateway）、空状态（bubble_empty，上游本来就有 entries 为空的这一支）、
 *     手动创建（bubble_add_manual，位置保留，点击如实提示依赖未移植）、模板占位符帮助（bubble_help_*，纯文案）。
 *   不渲染：气泡包列表行、应用/编辑/导出/删除、导入（URL/文件）、新建向导的模板写入、缩略图缓存
 *     —— 全部依赖 BubblePackageManager，没有就不编造包数据。
 */
@Component
export struct BubbleConfigScreen {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 上游模板占位符里的美元符号：ArkTS 单引号串里直接写也能用，但拆出来避免和模板字符串混淆 */
  private static readonly DOLLAR: string = '$';

  onBack: () => void = () => {};
  @State private settings: ReadSettings = SettingsGateways.read.currentSettings;
  /** 上游 BubbleHelpGroup 的 expanded */
  @State private helpExpanded: boolean = false;

  aboutToAppear(): void {
    this.reload();
  }

  private reload(): void {
    this.settings = SettingsGateways.read.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 上游 bubble_help_summary = "${num} 与 ${color} 怎么用"（这里用拼接写死美元符，避免转义歧义） */
  private helpSummary(): string {
    return BubbleConfigScreen.DOLLAR + '{num} 与 ' + BubbleConfigScreen.DOLLAR + '{color} 怎么用';
  }

  /** 上游 bubble_help_body：模板占位符怎么被替换 */
  private helpBody(): string {
    const dollar: string = BubbleConfigScreen.DOLLAR;
    return '书源把段评入口写成 <img src="dp:12,{...}">，其中的 12 会替换模板里的 '
      + dollar + '{num}；' + dollar + '{color} 会被替换成上面配置的颜色（status=emphasis 时用强调色）。'
      + '气泡包还可以把图片、字体放在 assets/ 下，用 asset://名称 引用。';
  }

  build() {
    SettingsPage({ title: '段评气泡', onBack: () => { this.onBack(); } }) {
      Column() {
        Text('段评气泡把书源里的段评数字转成原生 SVG 气泡。点一下某个样式即可应用。')
          .fontSize(HosFontScale.px(12))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 4, bottom: 4 })

      SettingsGroup() {
        SwitchSettingItem({
          title: '强制使用软件气泡',
          description: '识别正文图片形式的段评入口，并使用当前气泡样式渲染',
          checked: this.settings.forceSoftwareParagraphBubble,
          onCheckedChange: (value: boolean) => {
            SettingsGateways.read.update((current: ReadSettings): ReadSettings => {
              const next: ReadSettings = current.clone();
              next.forceSoftwareParagraphBubble = value;
              return next;
            });
            this.reload();
          }
        })
      }

      Column() {
        Text('还没有气泡样式')
          .fontSize(HosFontScale.px(14))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .textAlign(TextAlign.Start)
        Text('（气泡包管理器 BubblePackageManager 未移植，列表恒为空：内置包与导入包都不可见）')
          .fontSize(HosFontScale.px(12))
          .fontColor(SettingsTheme.subText())
          .width('100%')
          .textAlign(TextAlign.Start)
          .margin({ top: 6 })
      }
      .width('100%')
      .padding({ left: 18, right: 18, top: 16, bottom: 16 })

      SettingsGroup() {
        ClickableSettingItem({
          title: '手动创建',
          description: '以内置气泡为起点改它的 SVG 模板',
          onClickAction: () => {
            // TODO(BubblePackageManager)：上游 StartCreate → 以内置包为模板新建目录并进编辑。
            this.toast('气泡包管理器尚未移植，无法创建气泡');
          }
        })
      }

      SettingsGroup() {
        ClickableSettingItem({
          title: '模板占位符',
          description: this.helpSummary(),
          onClickAction: () => {
            this.helpExpanded = !this.helpExpanded;
          }
        })
        if (this.helpExpanded) {
          Column() {
            Text(this.helpBody())
              .fontSize(HosFontScale.px(12))
              .fontColor(SettingsTheme.subText())
              .width('100%')
              .textAlign(TextAlign.Start)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 8, bottom: 12 })
        }
      }

      SettingsHintText({ text: '气泡包的导入/编辑/删除待 BubblePackageManager 移植' })
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const BUBBLE_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('bubble.bubble_force_software', '强制使用软件气泡', '',
    '识别正文图片形式的段评入口，并使用当前气泡样式渲染'),
  new SettingSpec('bubble.bubble_add_manual', '手动创建', '', '以内置气泡为起点改它的 SVG 模板'),
];
